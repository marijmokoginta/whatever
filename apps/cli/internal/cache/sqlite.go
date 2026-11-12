// Package cache stores quotes in SQLite (CONTRACTS §7).
package cache

import (
	"context"
	"database/sql"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/m2code/whatever/apps/cli/internal/domain"
	"github.com/m2code/whatever/apps/cli/internal/quote"

	_ "modernc.org/sqlite"
)

// ErrEmpty means the cache holds no matching quote.
var ErrEmpty = errors.New("cache is empty")

// ErrNoTranslation means the cache holds no translation for that quote/language.
var ErrNoTranslation = errors.New("translation not cached")

const schema = `
CREATE TABLE IF NOT EXISTS quotes (
  id           TEXT PRIMARY KEY,
  content      TEXT NOT NULL,
  author       TEXT NOT NULL DEFAULT '',
  work         TEXT,
  categories   TEXT NOT NULL DEFAULT '',
  content_hash TEXT NOT NULL,
  source       TEXT NOT NULL,
  fetched_at   TEXT NOT NULL,
  last_seen_at TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_quotes_content_hash ON quotes(content_hash);
CREATE INDEX IF NOT EXISTS idx_quotes_last_seen_at ON quotes(last_seen_at);

CREATE TABLE IF NOT EXISTS quote_translations (
  id                 TEXT PRIMARY KEY,
  quote_id           TEXT NOT NULL,
  target_language    TEXT NOT NULL,
  translated_content TEXT NOT NULL,
  provider           TEXT NOT NULL,
  translated_at      TEXT NOT NULL,
  updated_at         TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_translations_quote_language
  ON quote_translations(quote_id, target_language);
`

// Store is the SQLite repository.
type Store struct {
	db *sql.DB
}

// Open creates the DB file and its directory (0700) if needed.
func Open(path string) (*Store, error) {
	if dir := filepath.Dir(path); dir != "" && dir != "." {
		if err := os.MkdirAll(dir, 0o700); err != nil {
			return nil, err
		}
	}

	db, err := sql.Open("sqlite", path)
	if err != nil {
		return nil, err
	}
	// Single connection keeps WAL happy for a short-lived CLI process.
	db.SetMaxOpenConns(1)

	for _, pragma := range []string{
		"PRAGMA journal_mode=WAL",
		"PRAGMA busy_timeout=5000",
	} {
		if _, err := db.Exec(pragma); err != nil {
			db.Close()
			return nil, err
		}
	}
	if _, err := db.Exec(schema); err != nil {
		db.Close()
		return nil, err
	}
	return &Store{db: db}, nil
}

// Close releases the database handle.
func (s *Store) Close() error { return s.db.Close() }

// Save inserts a quote, refreshing last_seen_at on content_hash conflicts, and
// returns the canonical row id. A re-fetched quote keeps its original id, which
// is what translations are attached to (CONTRACTS §10).
func (s *Store) Save(ctx context.Context, q domain.Quote) (string, error) {
	var work any
	if q.Work != nil {
		work = *q.Work
	}
	var id string
	err := s.db.QueryRowContext(ctx, `
INSERT INTO quotes (id, content, author, work, categories, content_hash, source, fetched_at, last_seen_at)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(content_hash) DO UPDATE SET last_seen_at = excluded.last_seen_at
RETURNING id`,
		q.ID, q.Content, q.Author, work,
		strings.Join(quote.NormalizeCategories(q.Categories), ","),
		domain.ContentHash(q.Content), string(q.Source),
		fmtTime(q.FetchedAt), fmtTime(q.LastSeenAt),
	).Scan(&id)
	return id, err
}

// Random returns one cached quote, optionally filtered by categories (OR match).
// Empty categories = any row.
func (s *Store) Random(ctx context.Context, categories []string) (domain.Quote, error) {
	query := `SELECT id, content, author, work, categories, source, fetched_at, last_seen_at FROM quotes`
	args := make([]any, 0, len(categories))
	if len(categories) > 0 {
		conds := make([]string, 0, len(categories))
		for _, c := range categories {
			conds = append(conds, `',' || categories || ',' LIKE ?`)
			args = append(args, "%,"+strings.ToLower(strings.TrimSpace(c))+",%")
		}
		query += ` WHERE ` + strings.Join(conds, " OR ")
	}
	query += ` ORDER BY RANDOM() LIMIT 1`

	var (
		q          domain.Quote
		work       sql.NullString
		cats       string
		source     string
		fetchedAt  string
		lastSeenAt string
	)
	err := s.db.QueryRowContext(ctx, query, args...).Scan(
		&q.ID, &q.Content, &q.Author, &work, &cats, &source, &fetchedAt, &lastSeenAt,
	)
	if errors.Is(err, sql.ErrNoRows) {
		return domain.Quote{}, ErrEmpty
	}
	if err != nil {
		return domain.Quote{}, err
	}

	if work.Valid {
		q.Work = &work.String
	}
	if cats != "" {
		q.Categories = strings.Split(cats, ",")
	}
	q.Source = domain.Source(source)
	q.FetchedAt, _ = time.Parse(time.RFC3339Nano, fetchedAt)
	q.LastSeenAt, _ = time.Parse(time.RFC3339Nano, lastSeenAt)
	return q, nil
}

// Touch updates last_seen_at when a cached quote is served.
func (s *Store) Touch(ctx context.Context, id string, at time.Time) error {
	_, err := s.db.ExecContext(ctx, `UPDATE quotes SET last_seen_at = ? WHERE id = ?`, fmtTime(at), id)
	return err
}

func fmtTime(t time.Time) string { return t.UTC().Format(time.RFC3339Nano) }

// Translation loads one cached translation (CONTRACTS §10). Only the exact
// quote + language pair is ever read.
func (s *Store) Translation(ctx context.Context, quoteID, lang string) (domain.Translation, error) {
	var (
		t                     domain.Translation
		translatedAt, updated string
	)
	err := s.db.QueryRowContext(ctx, `
SELECT id, quote_id, target_language, translated_content, provider, translated_at, updated_at
FROM quote_translations
WHERE quote_id = ? AND target_language = ?`,
		quoteID, lang,
	).Scan(&t.ID, &t.QuoteID, &t.TargetLanguage, &t.Content, &t.Provider, &translatedAt, &updated)
	if errors.Is(err, sql.ErrNoRows) {
		return domain.Translation{}, ErrNoTranslation
	}
	if err != nil {
		return domain.Translation{}, err
	}
	t.TranslatedAt, _ = time.Parse(time.RFC3339Nano, translatedAt)
	t.UpdatedAt, _ = time.Parse(time.RFC3339Nano, updated)
	return t, nil
}

// SaveTranslation inserts a translation, refreshing content/provider/updated_at
// on a (quote_id, target_language) conflict. The original id and translated_at
// are kept so the translation identity stays stable.
func (s *Store) SaveTranslation(ctx context.Context, t domain.Translation) error {
	_, err := s.db.ExecContext(ctx, `
INSERT INTO quote_translations (id, quote_id, target_language, translated_content, provider, translated_at, updated_at)
VALUES (?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(quote_id, target_language) DO UPDATE SET
  translated_content = excluded.translated_content,
  provider           = excluded.provider,
  updated_at         = excluded.updated_at`,
		t.ID, t.QuoteID, t.TargetLanguage, t.Content, t.Provider,
		fmtTime(t.TranslatedAt), fmtTime(t.UpdatedAt),
	)
	return err
}
