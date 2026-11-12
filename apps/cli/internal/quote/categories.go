// Package quote holds the verified category registry (CONTRACTS §3).
package quote

import (
	"math/rand/v2"
	"sort"
	"strings"
)

// All is the full 20-category registry verified against API Ninjas (2026-11).
var All = []string{
	"wisdom", "philosophy", "life", "truth", "inspirational",
	"relationships", "love", "faith", "humor", "success",
	"courage", "happiness", "art", "writing", "fear",
	"nature", "time", "freedom", "death", "leadership",
}

// RandomCategory picks the single category sent per request (AND semantics).
func RandomCategory() string {
	return RandomFrom(All)
}

// RandomFrom picks one category from a non-empty pool, such as a mood's.
func RandomFrom(pool []string) string {
	return pool[rand.IntN(len(pool))]
}

// NormalizeCategories trims, lowercases, dedupes and sorts provider tags.
func NormalizeCategories(in []string) []string {
	seen := make(map[string]struct{}, len(in))
	out := make([]string, 0, len(in))
	for _, c := range in {
		c = strings.ToLower(strings.TrimSpace(c))
		if c == "" {
			continue
		}
		if _, ok := seen[c]; ok {
			continue
		}
		seen[c] = struct{}{}
		out = append(out, c)
	}
	sort.Strings(out)
	return out
}
