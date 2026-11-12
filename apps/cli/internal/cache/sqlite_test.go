package cache

import (
	"context"
	"errors"
	"path/filepath"
	"testing"
	"time"

	"github.com/m2code/whatever/apps/cli/internal/domain"
)

func openTest(t *testing.T) *Store {
	t.Helper()
	s, err := Open(filepath.Join(t.TempDir(), "sub", "test.db"))
	if err != nil {
		t.Fatalf("Open: %v", err)
	}
	t.Cleanup(func() { s.Close() })
	return s
}

func sample(content string, cats ...string) domain.Quote {
	now := time.Now().UTC().Truncate(time.Millisecond)
	work := "Some Work"
	return domain.Quote{
		ID:         domain.NewID(),
		Content:    content,
		Author:     "Author",
		Work:       &work,
		Categories: cats,
		Source:     domain.SourceAPINinjas,
		FetchedAt:  now,
		LastSeenAt: now,
	}
}

func TestSaveAndRandom(t *testing.T) {
	s := openTest(t)
	ctx := context.Background()
	q := sample("Be kind.", "Life", "FREEDOM")

	if _, err := s.Save(ctx, q); err != nil {
		t.Fatalf("Save: %v", err)
	}
	got, err := s.Random(ctx, nil)
	if err != nil {
		t.Fatalf("Random: %v", err)
	}
	if got.Content != q.Content || got.Author != q.Author {
		t.Errorf("content/author = %q/%q", got.Content, got.Author)
	}
	if got.Work == nil || *got.Work != "Some Work" {
		t.Errorf("work = %v", got.Work)
	}
	want := []string{"freedom", "life"}
	if len(got.Categories) != 2 || got.Categories[0] != want[0] || got.Categories[1] != want[1] {
		t.Errorf("categories = %v, want %v", got.Categories, want)
	}
	if !got.FetchedAt.Equal(q.FetchedAt) {
		t.Errorf("fetched_at = %v, want %v", got.FetchedAt, q.FetchedAt)
	}
}

func TestSaveDedupesByHash(t *testing.T) {
	s := openTest(t)
	ctx := context.Background()

	first := sample("Be  kind.")
	first.LastSeenAt = time.Now().UTC().Add(-time.Hour).Truncate(time.Millisecond)
	firstID, err := s.Save(ctx, first)
	if err != nil {
		t.Fatalf("Save: %v", err)
	}

	second := sample("  be KIND.  ")
	if second.ID == first.ID {
		t.Fatal("test setup: ids must differ")
	}
	secondID, err := s.Save(ctx, second)
	if err != nil {
		t.Fatalf("Save: %v", err)
	}
	if firstID != first.ID || secondID != first.ID {
		t.Errorf("Save ids = %s, %s, want %s for both", firstID, secondID, first.ID)
	}

	var count int
	if err := s.db.QueryRow(`SELECT COUNT(*) FROM quotes`).Scan(&count); err != nil {
		t.Fatalf("count: %v", err)
	}
	if count != 1 {
		t.Fatalf("rows = %d, want 1", count)
	}

	got, err := s.Random(ctx, nil)
	if err != nil {
		t.Fatalf("Random: %v", err)
	}
	if got.ID != first.ID {
		t.Errorf("row was replaced instead of deduped: id=%s", got.ID)
	}
	if !got.LastSeenAt.After(first.LastSeenAt) {
		t.Errorf("last_seen_at not refreshed: %v", got.LastSeenAt)
	}
}

func TestRandomCategoryFilter(t *testing.T) {
	s := openTest(t)
	ctx := context.Background()
	if _, err := s.Save(ctx, sample("Life quote", "life")); err != nil {
		t.Fatal(err)
	}
	if _, err := s.Save(ctx, sample("Freedom quote", "freedom", "nature")); err != nil {
		t.Fatal(err)
	}

	got, err := s.Random(ctx, []string{"nature"})
	if err != nil {
		t.Fatalf("Random: %v", err)
	}
	if got.Content != "Freedom quote" {
		t.Errorf("got %q, want the nature quote", got.Content)
	}

	if _, err := s.Random(ctx, []string{"humor"}); !errors.Is(err, ErrEmpty) {
		t.Fatalf("want ErrEmpty for unmatched category, got %v", err)
	}
}

func TestRandomEmpty(t *testing.T) {
	s := openTest(t)
	if _, err := s.Random(context.Background(), nil); !errors.Is(err, ErrEmpty) {
		t.Fatalf("want ErrEmpty, got %v", err)
	}
}

func TestTouch(t *testing.T) {
	s := openTest(t)
	ctx := context.Background()
	q := sample("Touch me", "life")
	if _, err := s.Save(ctx, q); err != nil {
		t.Fatal(err)
	}

	at := q.LastSeenAt.Add(2 * time.Hour)
	if err := s.Touch(ctx, q.ID, at); err != nil {
		t.Fatalf("Touch: %v", err)
	}
	got, err := s.Random(ctx, nil)
	if err != nil {
		t.Fatal(err)
	}
	if !got.LastSeenAt.Equal(at) {
		t.Errorf("last_seen_at = %v, want %v", got.LastSeenAt, at)
	}
}
