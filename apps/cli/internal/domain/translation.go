package domain

import "time"

// Translation is one quote rendered in one target language (CONTRACTS §10).
// The original quote content is never replaced.
type Translation struct {
	ID             string
	QuoteID        string
	TargetLanguage string
	Content        string
	Provider       string
	TranslatedAt   time.Time
	UpdatedAt      time.Time
}
