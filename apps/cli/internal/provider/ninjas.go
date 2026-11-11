// Package provider adapts the API Ninjas randomquotes endpoint.
package provider

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/m2code/whatever/apps/cli/internal/domain"
	"github.com/m2code/whatever/apps/cli/internal/quote"
)

const (
	endpoint    = "https://api.api-ninjas.com/v2/randomquotes"
	maxBodySize = 1 << 20
)

// Kind classifies a provider failure for user-facing messaging (CONTRACTS §4).
type Kind int

const (
	KindUnreachable Kind = iota
	KindRateLimited
	KindAuth
	KindPayload
)

// Error is a typed provider failure. Messages never include the API key.
type Error struct {
	Kind Kind
}

func (e *Error) Error() string {
	switch e.Kind {
	case KindRateLimited:
		return "rate limited by API Ninjas, try again later"
	case KindAuth:
		return "API key missing, invalid, or quota exceeded (run `whatever config set-key <KEY>` or set WHATEVER_API_KEY)"
	case KindPayload:
		return "the quote service returned an unusable response"
	default:
		return "can't reach the quote service"
	}
}

// Ninjas is the HTTP adapter.
type Ninjas struct {
	key       string
	userAgent string
	http      *http.Client
	baseURL   string
}

// New builds an adapter. timeout is enforced by the caller's context.
func New(key, userAgent string) *Ninjas {
	return &Ninjas{
		key:       key,
		userAgent: userAgent,
		http:      &http.Client{},
		baseURL:   endpoint,
	}
}

type apiQuote struct {
	Quote      string   `json:"quote"`
	Author     string   `json:"author"`
	Work       string   `json:"work"`
	Categories []string `json:"categories"`
}

// Fetch requests exactly one quote for one category (empty category = whole pool).
func (n *Ninjas) Fetch(ctx context.Context, category string) (domain.Quote, error) {
	u := n.baseURL
	if category != "" {
		u += "?categories=" + url.QueryEscape(category)
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, u, nil)
	if err != nil {
		return domain.Quote{}, &Error{Kind: KindUnreachable}
	}
	req.Header.Set("X-Api-Key", n.key)
	req.Header.Set("Accept", "application/json")
	req.Header.Set("User-Agent", n.userAgent)

	resp, err := n.http.Do(req)
	if err != nil {
		return domain.Quote{}, &Error{Kind: KindUnreachable}
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(io.LimitReader(resp.Body, maxBodySize))
	if err != nil {
		return domain.Quote{}, &Error{Kind: KindUnreachable}
	}

	if resp.StatusCode < 200 || resp.StatusCode > 299 {
		return domain.Quote{}, classify(resp.StatusCode)
	}

	var items []apiQuote
	if err := json.Unmarshal(body, &items); err != nil {
		return domain.Quote{}, &Error{Kind: KindPayload}
	}
	if len(items) == 0 {
		return domain.Quote{}, &Error{Kind: KindPayload}
	}

	first := items[0]
	content := strings.TrimSpace(first.Quote)
	if content == "" {
		return domain.Quote{}, &Error{Kind: KindPayload}
	}

	now := time.Now().UTC()
	q := domain.Quote{
		Content:    content,
		Author:     strings.TrimSpace(first.Author),
		Categories: quote.NormalizeCategories(first.Categories),
		Source:     domain.SourceAPINinjas,
		FetchedAt:  now,
		LastSeenAt: now,
	}
	if w := strings.TrimSpace(first.Work); w != "" {
		q.Work = &w
	}
	return q, nil
}

// classify maps HTTP status to the contract taxonomy. The body is not echoed:
// it can contain upstream text we do not want to expose.
func classify(status int) error {
	switch {
	case status == http.StatusTooManyRequests:
		return &Error{Kind: KindRateLimited}
	case status == http.StatusBadRequest, status == http.StatusForbidden:
		return &Error{Kind: KindAuth}
	default:
		return &Error{Kind: KindUnreachable}
	}
}

// IsPayload reports whether err is an unusable-response failure.
func IsPayload(err error) bool {
	var e *Error
	return errors.As(err, &e) && e.Kind == KindPayload
}
