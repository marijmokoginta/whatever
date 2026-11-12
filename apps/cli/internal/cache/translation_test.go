package cache

import (
	"context"
	"database/sql"
	"errors"
	"path/filepath"
	"testing"
	"time"

	"github.com/m2code/whatever/apps/cli/internal/domain"
)

func newTranslation(quoteID, lang, content string, at time.Time) domain.Translation {
	return domain.Translation{
		ID:             domain.NewID(),
		QuoteID:        quoteID,
		TargetLanguage: lang,
		Content:        content,
		Provider:       "azure",
		TranslatedAt:   at,
		UpdatedAt:      at,
	}
}

func TestTranslationMissing(t *testing.T) {
	s := openTest(t)
	_, err := s.Translation(context.Background(), "nope", "id")
	if !errors.Is(err, ErrNoTranslation) {
		t.Fatalf("want ErrNoTranslation, got %v", err)
	}
}

func TestSaveTranslationDedupesAndRefreshes(t *testing.T) {
	s := openTest(t)
	ctx := context.Background()
	q := sample("Be kind.", "life")
	if _, err := s.Save(ctx, q); err != nil {
		t.Fatal(err)
	}

	at := time.Now().UTC().Add(-time.Hour).Truncate(time.Microsecond)
	first := newTranslation(q.ID, "id", "Jadilah baik.", at)
	if err := s.SaveTranslation(ctx, first); err != nil {
		t.Fatalf("SaveTranslation: %v", err)
	}

	later := at.Add(time.Minute)
	second := newTranslation(q.ID, "id", "Jadilah sangat baik.", later)
	if err := s.SaveTranslation(ctx, second); err != nil {
		t.Fatalf("SaveTranslation: %v", err)
	}

	var count int
	if err := s.db.QueryRow(`SELECT COUNT(*) FROM quote_translations`).Scan(&count); err != nil {
		t.Fatal(err)
	}
	if count != 1 {
		t.Fatalf("rows = %d, want 1", count)
	}

	got, err := s.Translation(ctx, q.ID, "id")
	if err != nil {
		t.Fatalf("Translation: %v", err)
	}
	if got.Content != "Jadilah sangat baik." || !got.UpdatedAt.Equal(later) {
		t.Errorf("not refreshed: %+v", got)
	}
	if got.ID != first.ID || !got.TranslatedAt.Equal(at) {
		t.Errorf("identity changed on conflict: %+v", got)
	}
}

func TestTranslationPerLanguageAndQuoteUntouched(t *testing.T) {
	s := openTest(t)
	ctx := context.Background()
	q := sample("Be kind.", "life")
	if _, err := s.Save(ctx, q); err != nil {
		t.Fatal(err)
	}
	at := time.Now().UTC().Truncate(time.Microsecond)
	for _, lang := range []string{"id", "en", "ja"} {
		if err := s.SaveTranslation(ctx, newTranslation(q.ID, lang, "text-"+lang, at)); err != nil {
			t.Fatal(err)
		}
	}

	for _, lang := range []string{"id", "en", "ja"} {
		got, err := s.Translation(ctx, q.ID, lang)
		if err != nil {
			t.Fatalf("Translation(%s): %v", lang, err)
		}
		if got.Content != "text-"+lang {
			t.Errorf("lang %s = %q", lang, got.Content)
		}
	}
	if _, err := s.Translation(ctx, q.ID, "fr"); !errors.Is(err, ErrNoTranslation) {
		t.Errorf("want ErrNoTranslation for unresolvable lang, got %v", err)
	}

	stored, err := s.Random(ctx, nil)
	if err != nil {
		t.Fatal(err)
	}
	if stored.ID != q.ID || stored.Content != q.Content || !stored.LastSeenAt.Equal(q.LastSeenAt) {
		t.Errorf("quote row was modified: %+v", stored)
	}
}

func TestOpenV1DatabaseAddsTranslationTable(t *testing.T) {
	path := filepath.Join(t.TempDir(), "v1.db")

	legacy, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	oldSchema := `
CREATE TABLE quotes (
  id TEXT PRIMARY KEY, content TEXT NOT NULL, author TEXT NOT NULL DEFAULT '',
  work TEXT, categories TEXT NOT NULL DEFAULT '', content_hash TEXT NOT NULL,
  source TEXT NOT NULL, fetched_at TEXT NOT NULL, last_seen_at TEXT NOT NULL
);`
	if _, err := legacy.Exec(oldSchema); err != nil {
		t.Fatal(err)
	}
	now := time.Now().UTC().Truncate(time.Microsecond)
	if _, err := legacy.Exec(`INSERT INTO quotes VALUES (?,?,?,?,?,?,?,?,?)`,
		"legacy", "Old", "A", nil, "life", "hash", "api_ninjas",
		fmtTime(now), fmtTime(now)); err != nil {
		t.Fatal(err)
	}
	legacy.Close()

	s, err := Open(path)
	if err != nil {
		t.Fatalf("Open v1: %v", err)
	}
	defer s.Close()

	ctx := context.Background()
	if _, err := s.Translation(ctx, "legacy", "id"); !errors.Is(err, ErrNoTranslation) {
		t.Fatalf("want ErrNoTranslation, got %v", err)
	}
	if err := s.SaveTranslation(ctx, newTranslation("legacy", "id", "Lama", now)); err != nil {
		t.Fatalf("SaveTranslation on migrated db: %v", err)
	}
	got, err := s.Translation(ctx, "legacy", "id")
	if err != nil || got.Content != "Lama" {
		t.Fatalf("translation after migration: %+v, %v", got, err)
	}

	// The pre-existing quote row survived.
	q, err := s.Random(ctx, nil)
	if err != nil || q.ID != "legacy" || q.Content != "Old" {
		t.Fatalf("legacy quote lost: %+v, %v", q, err)
	}
}
