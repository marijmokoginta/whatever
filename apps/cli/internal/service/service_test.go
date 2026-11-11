package service

import (
	"context"
	"errors"
	"path/filepath"
	"testing"
	"time"

	"github.com/m2code/whatever/apps/cli/internal/cache"
	"github.com/m2code/whatever/apps/cli/internal/domain"
)

type fakeProvider struct {
	quote domain.Quote
	err   error
	calls int
}

func (f *fakeProvider) Fetch(context.Context, string) (domain.Quote, error) {
	f.calls++
	return f.quote, f.err
}

func newStore(t *testing.T) *cache.Store {
	t.Helper()
	s, err := cache.Open(filepath.Join(t.TempDir(), "test.db"))
	if err != nil {
		t.Fatalf("cache.Open: %v", err)
	}
	t.Cleanup(func() { s.Close() })
	return s
}

func seed(t *testing.T, s *cache.Store, content string) domain.Quote {
	t.Helper()
	now := time.Now().UTC().Add(-time.Hour)
	q := domain.Quote{
		ID:         domain.NewID(),
		Content:    content,
		Author:     "Author",
		Categories: []string{"life"},
		Source:     domain.SourceAPINinjas,
		FetchedAt:  now,
		LastSeenAt: now,
	}
	if err := s.Save(context.Background(), q); err != nil {
		t.Fatalf("seed: %v", err)
	}
	return q
}

func TestNextFreshStoresQuote(t *testing.T) {
	store := newStore(t)
	p := &fakeProvider{quote: domain.Quote{Content: "Fresh", Author: "A"}}
	svc := New(p, store)

	res, err := svc.Next(context.Background(), false)
	if err != nil {
		t.Fatalf("Next: %v", err)
	}
	if res.Cached || res.ProviderErr != nil {
		t.Errorf("unexpected result flags: %+v", res)
	}
	if res.Quote.Source != domain.SourceAPINinjas || res.Quote.ID == "" {
		t.Errorf("quote not finalized: %+v", res.Quote)
	}

	cached, err := store.Random(context.Background(), nil)
	if err != nil {
		t.Fatalf("quote was not stored: %v", err)
	}
	if cached.Content != "Fresh" {
		t.Errorf("stored content = %q", cached.Content)
	}
}

func TestNextFallsBackToCacheOnProviderError(t *testing.T) {
	store := newStore(t)
	seeded := seed(t, store, "Old but gold")
	p := &fakeProvider{err: errors.New("boom")}
	svc := New(p, store)

	res, err := svc.Next(context.Background(), false)
	if err != nil {
		t.Fatalf("Next: %v", err)
	}
	if !res.Cached || res.ProviderErr == nil {
		t.Errorf("expected cached fallback, got %+v", res)
	}
	if res.Quote.Content != "Old but gold" {
		t.Errorf("content = %q", res.Quote.Content)
	}
	if res.Quote.Source != domain.SourceCache {
		t.Errorf("source = %q, want cache", res.Quote.Source)
	}
	cached, err := store.Random(context.Background(), nil)
	if err != nil {
		t.Fatal(err)
	}
	if !cached.LastSeenAt.After(seeded.LastSeenAt) {
		t.Errorf("last_seen_at not refreshed: %v (was %v)", cached.LastSeenAt, seeded.LastSeenAt)
	}
}

func TestNextProviderErrorAndEmptyCache(t *testing.T) {
	store := newStore(t)
	svc := New(&fakeProvider{err: errors.New("boom")}, store)

	_, err := svc.Next(context.Background(), false)
	if !errors.Is(err, ErrNoQuote) {
		t.Fatalf("want ErrNoQuote, got %v", err)
	}
}

func TestNextOfflineSkipsProvider(t *testing.T) {
	store := newStore(t)
	seed(t, store, "Cached only")
	p := &fakeProvider{quote: domain.Quote{Content: "Network"}}
	svc := New(p, store)

	res, err := svc.Next(context.Background(), true)
	if err != nil {
		t.Fatalf("Next: %v", err)
	}
	if p.calls != 0 {
		t.Errorf("provider called %d times in offline mode", p.calls)
	}
	if !res.Cached || res.Quote.Content != "Cached only" {
		t.Errorf("unexpected result: %+v", res)
	}
}

func TestNextOfflineEmptyCache(t *testing.T) {
	svc := New(&fakeProvider{}, newStore(t))
	if _, err := svc.Next(context.Background(), true); !errors.Is(err, ErrNoQuote) {
		t.Fatalf("want ErrNoQuote, got %v", err)
	}
}
