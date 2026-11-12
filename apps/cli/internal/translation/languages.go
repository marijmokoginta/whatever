// Package translation adapts the Azure Translator text endpoint and owns the
// closed language registry (CONTRACTS §10-§11).
package translation

import "strings"

// Default is the target language when the user has not chosen one.
const Default = "id"

// Source is the language API Ninjas quotes arrive in.
const Source = "en"

// Languages is the closed Azure `to` registry. Unknown codes are rejected
// before any request is made.
var Languages = []string{
	"id", "en", "ms", "zh-Hans", "ja", "ko", "hi", "ar", "th", "vi",
	"es", "pt", "fr", "de", "it", "nl", "pl", "ru", "tr", "uk",
}

var languageSet = func() map[string]struct{} {
	m := make(map[string]struct{}, len(Languages))
	for _, code := range Languages {
		m[code] = struct{}{}
	}
	return m
}()

// Valid reports whether code is in the closed registry.
func Valid(code string) bool {
	_, ok := languageSet[strings.TrimSpace(code)]
	return ok
}

// Codes returns a copy of the registry for user-facing help text.
func Codes() []string {
	return append([]string(nil), Languages...)
}
