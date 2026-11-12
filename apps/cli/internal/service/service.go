package service

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/m2code/whatever/apps/cli/internal/cache"
	"github.com/m2code/whatever/apps/cli/internal/domain"
	"github.com/m2code/whatever/apps/cli/internal/quote"
	"github.com/m2code/whatever/apps/cli/internal/translation"
)

// ErrNoQuote means there is nothing to show: the source failed and the cache is empty.
var ErrNoQuote = errors.New("no quote available: provider failed and cache is empty")

// Provider is the network seam used by tests.
type Provider interface {
	Fetch(ctx context.Context, category string) (domain.Quote, error)
}

// Translator is the translation seam used by tests.
type Translator interface {
	Translate(ctx context.Context, key, region, target, text string) (string, error)
}

// Service ties the provider and the cache together.
type Service struct {
	provider Provider
	store    *cache.Store
	category func() string
	now      func() time.Time

	translator  Translator
	azureKey    string
	azureRegion string
	language    string
}

// New builds the service.
func New(p Provider, store *cache.Store) *Service {
	return &Service{
		provider: p,
		store:    store,
		category: quote.RandomCategory,
		now:      func() time.Time { return time.Now().UTC() },
	}
}

// WithCategories restricts the random category to a mood pool (CONTRACTS §2).
// An empty pool keeps the full registry.
func (s *Service) WithCategories(categories []string) *Service {
	if len(categories) > 0 {
		s.category = func() string { return quote.RandomFrom(categories) }
	}
	return s
}

// WithTranslation enables translation resolution for this service.
func (s *Service) WithTranslation(t Translator, key, region, language string) *Service {
	s.translator = t
	s.azureKey = key
	s.azureRegion = region
	s.language = language
	return s
}

// Result carries the quote plus why it may be cached.
type Result struct {
	Quote          domain.Quote
	Cached         bool
	ProviderErr    error
	Translation    *domain.Translation
	TranslationErr error
}

// Next fetches and stores a fresh quote, falling back to any cached quote.
// offline skips the network entirely (--offline and the no-key path).
func (s *Service) Next(ctx context.Context, offline bool) (Result, error) {
	if !offline {
		q, err := s.provider.Fetch(ctx, s.category())
		if err == nil {
			q.ID = domain.NewID()
			q.Source = domain.SourceAPINinjas
			q.FetchedAt = s.now()
			q.LastSeenAt = q.FetchedAt
			// A cache write failure never blocks showing the quote, but without
			// a persisted row there is no stable id to attach a translation to.
			id, err := s.store.Save(ctx, q)
			if err != nil {
				return Result{Quote: q}, nil
			}
			q.ID = id
			return s.withTranslation(ctx, q, true), nil
		}

		cached, cacheErr := s.store.Random(ctx, nil)
		if cacheErr != nil {
			return Result{ProviderErr: err}, fmt.Errorf("%w: %v", ErrNoQuote, err)
		}
		res := s.withTranslation(ctx, s.present(ctx, cached), true)
		res.Cached = true
		res.ProviderErr = err
		return res, nil
	}

	cached, err := s.store.Random(ctx, nil)
	if err != nil {
		return Result{}, ErrNoQuote
	}
	res := s.withTranslation(ctx, s.present(ctx, cached), false)
	res.Cached = true
	return res, nil
}

// withTranslation resolves (quote_id, language) per CONTRACTS §12. Cache hit
// wins; a miss translates only when allowed, credentials exist and the language
// is valid. Any failure leaves the original untouched.
func (s *Service) withTranslation(ctx context.Context, q domain.Quote, allowNetwork bool) Result {
	res := Result{Quote: q}
	if s.translator == nil || s.language == "" {
		return res
	}
	// Translating English into English adds nothing; show the original only.
	if s.language == translation.Source {
		return res
	}

	cached, err := s.store.Translation(ctx, q.ID, s.language)
	if err == nil {
		res.Translation = &cached
		return res
	}
	if !errors.Is(err, cache.ErrNoTranslation) {
		res.TranslationErr = err
		return res
	}
	if !allowNetwork || s.azureKey == "" || !translation.Valid(s.language) {
		return res
	}

	content, err := s.translator.Translate(ctx, s.azureKey, s.azureRegion, s.language, q.Content)
	if err != nil {
		res.TranslationErr = err
		return res
	}
	now := s.now()
	t := domain.Translation{
		ID:             domain.NewID(),
		QuoteID:        q.ID,
		TargetLanguage: s.language,
		Content:        content,
		Provider:       "azure",
		TranslatedAt:   now,
		UpdatedAt:      now,
	}
	if err := s.store.SaveTranslation(ctx, t); err != nil {
		res.TranslationErr = err
		return res
	}
	res.Translation = &t
	return res
}

// present marks a cached row and refreshes its last_seen_at.
func (s *Service) present(ctx context.Context, q domain.Quote) domain.Quote {
	now := s.now()
	q.Source = domain.SourceCache
	q.LastSeenAt = now
	_ = s.store.Touch(ctx, q.ID, now)
	return q
}
