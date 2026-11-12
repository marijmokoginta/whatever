package service

import (
	"context"
	"errors"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/m2code/whatever/apps/cli/internal/cache"
	"github.com/m2code/whatever/apps/cli/internal/domain"
	"github.com/m2code/whatever/apps/cli/internal/mood"
	"github.com/m2code/whatever/apps/cli/internal/quote"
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
	if _, err := s.Save(context.Background(), q); err != nil {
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

type fakeTranslator struct {
	out    string
	err    error
	calls  int
	key    string
	region string
	target string
	text   string
}

func (f *fakeTranslator) Translate(_ context.Context, key, region, target, text string) (string, error) {
	f.calls++
	f.key, f.region, f.target, f.text = key, region, target, text
	return f.out, f.err
}

func seedTranslation(t *testing.T, s *cache.Store, quoteID, lang, content string) {
	t.Helper()
	now := time.Now().UTC()
	if err := s.SaveTranslation(context.Background(), domain.Translation{
		ID: domain.NewID(), QuoteID: quoteID, TargetLanguage: lang,
		Content: content, Provider: "azure", TranslatedAt: now, UpdatedAt: now,
	}); err != nil {
		t.Fatalf("seed translation: %v", err)
	}
}

func TestTranslationCacheHitSkipsNetwork(t *testing.T) {
	store := newStore(t)
	q := seed(t, store, "Be kind.")
	seedTranslation(t, store, q.ID, "id", "Jadilah baik.")

	tr := &fakeTranslator{out: "should not be used"}
	svc := New(&fakeProvider{}, store).WithTranslation(tr, "azure-key", "", "id")

	res, err := svc.Next(context.Background(), true)
	if err != nil {
		t.Fatalf("Next: %v", err)
	}
	if tr.calls != 0 {
		t.Errorf("translator called %d times on a cache hit", tr.calls)
	}
	if res.Translation == nil || res.Translation.Content != "Jadilah baik." {
		t.Errorf("translation = %+v", res.Translation)
	}
	if res.TranslationErr != nil {
		t.Errorf("unexpected translation error: %v", res.TranslationErr)
	}
}

func TestTranslationMissTranslatesAndSaves(t *testing.T) {
	store := newStore(t)
	p := &fakeProvider{quote: domain.Quote{Content: "Be kind.", Author: "A"}}
	tr := &fakeTranslator{out: "Jadilah baik."}
	svc := New(p, store).WithTranslation(tr, "azure-key", "eastasia", "id")

	res, err := svc.Next(context.Background(), false)
	if err != nil {
		t.Fatalf("Next: %v", err)
	}
	if tr.calls != 1 {
		t.Fatalf("translator calls = %d", tr.calls)
	}
	if tr.key != "azure-key" || tr.region != "eastasia" || tr.target != "id" || tr.text != "Be kind." {
		t.Errorf("translator args = %q/%q/%q/%q", tr.key, tr.region, tr.target, tr.text)
	}
	if res.Translation == nil || res.Translation.Content != "Jadilah baik." || res.Translation.TargetLanguage != "id" {
		t.Fatalf("translation = %+v", res.Translation)
	}
	stored, err := store.Translation(context.Background(), res.Quote.ID, "id")
	if err != nil {
		t.Fatalf("translation not saved: %v", err)
	}
	if stored.Content != "Jadilah baik." {
		t.Errorf("stored = %q", stored.Content)
	}
	if res.Quote.Content != "Be kind." {
		t.Errorf("original content changed: %q", res.Quote.Content)
	}
}

func TestTranslationFailureKeepsQuote(t *testing.T) {
	store := newStore(t)
	tr := &fakeTranslator{err: errors.New("boom")}
	svc := New(&fakeProvider{quote: domain.Quote{Content: "Be kind."}}, store).
		WithTranslation(tr, "azure-key", "", "id")

	res, err := svc.Next(context.Background(), false)
	if err != nil {
		t.Fatalf("Next: %v", err)
	}
	if res.Translation != nil {
		t.Errorf("translation should be nil: %+v", res.Translation)
	}
	if res.TranslationErr == nil {
		t.Error("translation error not surfaced")
	}
	if res.Quote.Content != "Be kind." {
		t.Errorf("quote damaged: %q", res.Quote.Content)
	}
	if _, err := store.Translation(context.Background(), res.Quote.ID, "id"); !errors.Is(err, cache.ErrNoTranslation) {
		t.Errorf("failed translation was cached: %v", err)
	}
}

func TestTranslationTargetEnglishSkipsRequest(t *testing.T) {
	store := newStore(t)
	seed(t, store, "Cached only")
	tr := &fakeTranslator{out: "same"}
	svc := New(&fakeProvider{quote: domain.Quote{
		Content: "Be kind.",
		Author:  "Someone",
	}}, store).WithTranslation(tr, "azure-key", "", "en")

	res, err := svc.Next(context.Background(), false)
	if err != nil {
		t.Fatalf("Next: %v", err)
	}
	if tr.calls != 0 {
		t.Errorf("en->en requested a translation: %d", tr.calls)
	}
	if res.Translation != nil {
		t.Errorf("en target should show the original only")
	}
}

func TestTranslationMissingKeySkipsRequest(t *testing.T) {
	store := newStore(t)
	seed(t, store, "Cached only")
	tr := &fakeTranslator{out: "x"}
	svc := New(&fakeProvider{}, store).WithTranslation(tr, "", "", "id")

	res, err := svc.Next(context.Background(), true)
	if err != nil {
		t.Fatalf("Next: %v", err)
	}
	if tr.calls != 0 {
		t.Errorf("translator called without a key: %d", tr.calls)
	}
	if res.TranslationErr != nil {
		t.Errorf("missing key should not be an error: %v", res.TranslationErr)
	}
	if res.Quote.Content != "Cached only" {
		t.Errorf("quote = %q", res.Quote.Content)
	}
}

func TestCachedQuoteUsesCachedTranslation(t *testing.T) {
	store := newStore(t)
	q := seed(t, store, "Old but gold")
	seedTranslation(t, store, q.ID, "id", "Lama tapi emas")
	tr := &fakeTranslator{out: "live"}
	svc := New(&fakeProvider{err: errors.New("offline")}, store).
		WithTranslation(tr, "azure-key", "", "id")

	res, err := svc.Next(context.Background(), false)
	if err != nil {
		t.Fatalf("Next: %v", err)
	}
	if !res.Cached || res.ProviderErr == nil {
		t.Fatalf("expected cached fallback: %+v", res)
	}
	if tr.calls != 0 {
		t.Errorf("translator called on a cached translation: %d", tr.calls)
	}
	if res.Translation == nil || res.Translation.Content != "Lama tapi emas" {
		t.Errorf("translation = %+v", res.Translation)
	}
}

func TestLanguageSwitchResolvesRightLanguage(t *testing.T) {
	store := newStore(t)
	q := seed(t, store, "Be kind.")
	seedTranslation(t, store, q.ID, "id", "Jadilah baik.")
	seedTranslation(t, store, q.ID, "ja", "親切に。")
	tr := &fakeTranslator{out: "unused"}
	svc := New(&fakeProvider{}, store).WithTranslation(tr, "azure-key", "", "ja")

	res, err := svc.Next(context.Background(), true)
	if err != nil {
		t.Fatalf("Next: %v", err)
	}
	if tr.calls != 0 {
		t.Errorf("translator called: %d", tr.calls)
	}
	if res.Translation == nil || res.Translation.TargetLanguage != "ja" || res.Translation.Content != "親切に。" {
		t.Errorf("wrong language resolved: %+v", res.Translation)
	}
}

func TestOfflineMissDoesNotTranslate(t *testing.T) {
	store := newStore(t)
	seed(t, store, "Cached only")
	tr := &fakeTranslator{out: "network"}
	svc := New(&fakeProvider{}, store).WithTranslation(tr, "azure-key", "", "id")

	res, err := svc.Next(context.Background(), true)
	if err != nil {
		t.Fatalf("Next: %v", err)
	}
	if tr.calls != 0 {
		t.Errorf("offline mode made a translation request: %d", tr.calls)
	}
	if res.Translation != nil {
		t.Errorf("offline miss produced a translation: %+v", res.Translation)
	}
	if res.Quote.Content != "Cached only" {
		t.Errorf("quote = %q", res.Quote.Content)
	}
}

// A re-fetched quote dedupes on content_hash and keeps its original row id, so
// the translation stays attached and is not requested a second time (M1).
func TestRefetchedQuoteReusesTranslation(t *testing.T) {
	store := newStore(t)
	p := &fakeProvider{quote: domain.Quote{Content: "Be kind.", Author: "A"}}
	tr := &fakeTranslator{out: "Jadilah baik."}
	svc := New(p, store).WithTranslation(tr, "azure-key", "", "id")

	first, err := svc.Next(context.Background(), false)
	if err != nil {
		t.Fatalf("first Next: %v", err)
	}
	if tr.calls != 1 || first.Translation == nil {
		t.Fatalf("first quote: calls=%d translation=%+v", tr.calls, first.Translation)
	}

	second, err := svc.Next(context.Background(), false)
	if err != nil {
		t.Fatalf("second Next: %v", err)
	}
	if tr.calls != 1 {
		t.Errorf("re-fetched quote translated again: calls=%d", tr.calls)
	}
	if second.Quote.ID != first.Quote.ID {
		t.Errorf("quote id changed: %s != %s", second.Quote.ID, first.Quote.ID)
	}
	if second.Translation == nil || second.Translation.Content != "Jadilah baik." {
		t.Errorf("translation not reused: %+v", second.Translation)
	}
}

// recordingProvider keeps every category it is asked for (mood parity seam).
type recordingProvider struct {
	asked []string
	quote domain.Quote
}

func (p *recordingProvider) Fetch(_ context.Context, category string) (domain.Quote, error) {
	p.asked = append(p.asked, category)
	return p.quote, nil
}

func TestCategoriesStayInsideMoodPool(t *testing.T) {
	store := newStore(t)
	p := &recordingProvider{quote: domain.Quote{Content: "Be kind.", Author: "A"}}
	svc := New(p, store).WithCategories(mood.Fuck.Categories)

	const runs = 8
	for i := 0; i < runs; i++ {
		if _, err := svc.Next(context.Background(), false); err != nil {
			t.Fatalf("Next: %v", err)
		}
	}

	for _, c := range p.asked {
		if !slices.Contains(mood.Fuck.Categories, c) {
			t.Fatalf("requested %q, outside the fuck pool %v", c, mood.Fuck.Categories)
		}
	}
}

func TestEmptyCategoriesKeepsFullRegistry(t *testing.T) {
	p := &recordingProvider{quote: domain.Quote{Content: "Be kind."}}
	svc := New(p, newStore(t)).WithCategories(nil)

	if _, err := svc.Next(context.Background(), false); err != nil {
		t.Fatalf("Next: %v", err)
	}
	if len(p.asked) != 1 || !slices.Contains(quote.All, p.asked[0]) {
		t.Errorf("asked = %v, want one registry category", p.asked)
	}
}
