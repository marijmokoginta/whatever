package service

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/m2code/whatever/apps/cli/internal/cache"
	"github.com/m2code/whatever/apps/cli/internal/domain"
	"github.com/m2code/whatever/apps/cli/internal/quote"
)

// ErrNoQuote means there is nothing to show: the source failed and the cache is empty.
var ErrNoQuote = errors.New("no quote available: provider failed and cache is empty")

// Provider is the network seam used by tests.
type Provider interface {
	Fetch(ctx context.Context, category string) (domain.Quote, error)
}

// Service ties the provider and the cache together.
type Service struct {
	provider Provider
	store    *cache.Store
	category func() string
	now      func() time.Time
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

// Result carries the quote plus why it may be cached.
type Result struct {
	Quote       domain.Quote
	Cached      bool
	ProviderErr error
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
			// A cache write failure never blocks showing the quote.
			_ = s.store.Save(ctx, q)
			return Result{Quote: q}, nil
		}

		cached, cacheErr := s.store.Random(ctx, nil)
		if cacheErr != nil {
			return Result{ProviderErr: err}, fmt.Errorf("%w: %v", ErrNoQuote, err)
		}
		return Result{Quote: s.present(ctx, cached), Cached: true, ProviderErr: err}, nil
	}

	cached, err := s.store.Random(ctx, nil)
	if err != nil {
		return Result{}, ErrNoQuote
	}
	return Result{Quote: s.present(ctx, cached), Cached: true}, nil
}

// present marks a cached row and refreshes its last_seen_at.
func (s *Service) present(ctx context.Context, q domain.Quote) domain.Quote {
	now := s.now()
	q.Source = domain.SourceCache
	q.LastSeenAt = now
	_ = s.store.Touch(ctx, q.ID, now)
	return q
}
