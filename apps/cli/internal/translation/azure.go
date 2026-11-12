package translation

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/url"
	"strings"
)

const (
	endpoint    = "https://api.cognitive.microsofttranslator.com/translate"
	maxBodySize = 1 << 20
)

// Kind classifies a translation failure (CONTRACTS §11).
type Kind int

const (
	KindNotConfigured Kind = iota
	KindInvalidCredentials
	KindUnsupportedLanguage
	KindRateLimited
	KindNetwork
	KindInvalidPayload
)

// Error is a typed translation failure. Messages are static: the key and the
// upstream body are never included.
type Error struct{ Kind Kind }

func (e *Error) Error() string {
	switch e.Kind {
	case KindNotConfigured:
		return "translation is not configured"
	case KindInvalidCredentials:
		return "translation credentials are missing, invalid, or the quota is exhausted"
	case KindUnsupportedLanguage:
		return "translation language is not supported"
	case KindRateLimited:
		return "translation service is rate limited, try again later"
	case KindInvalidPayload:
		return "the translation service returned an unusable response"
	default:
		return "can't reach the translation service"
	}
}

// Client calls Azure Translator. The timeout comes from the caller's context.
type Client struct {
	http    *http.Client
	baseURL string
}

// New builds a translation client.
func New() *Client {
	return &Client{http: &http.Client{}, baseURL: endpoint}
}

type requestItem struct {
	Text string `json:"Text"`
}

type responseItem struct {
	Translations []struct {
		Text string `json:"text"`
		To   string `json:"to"`
	} `json:"translations"`
}

// Translate renders text into target. region may be empty for a global
// resource; the header is omitted then.
func (c *Client) Translate(ctx context.Context, key, region, target, text string) (string, error) {
	if strings.TrimSpace(key) == "" {
		return "", &Error{Kind: KindNotConfigured}
	}
	target = strings.TrimSpace(target)
	if !Valid(target) {
		return "", &Error{Kind: KindUnsupportedLanguage}
	}
	text = strings.TrimSpace(text)
	if text == "" {
		return "", &Error{Kind: KindInvalidPayload}
	}

	u, err := url.Parse(c.baseURL)
	if err != nil {
		return "", &Error{Kind: KindNetwork}
	}
	q := u.Query()
	q.Set("api-version", "3.0")
	q.Set("from", "en")
	q.Set("to", target)
	u.RawQuery = q.Encode()

	body, err := json.Marshal([]requestItem{{Text: text}})
	if err != nil {
		return "", &Error{Kind: KindInvalidPayload}
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, u.String(), bytes.NewReader(body))
	if err != nil {
		return "", &Error{Kind: KindNetwork}
	}
	req.Header.Set("Ocp-Apim-Subscription-Key", key)
	if r := strings.TrimSpace(region); r != "" {
		req.Header.Set("Ocp-Apim-Subscription-Region", r)
	}
	req.Header.Set("Content-Type", "application/json; charset=UTF-8")

	resp, err := c.http.Do(req)
	if err != nil {
		return "", &Error{Kind: KindNetwork}
	}
	defer resp.Body.Close()

	raw, err := io.ReadAll(io.LimitReader(resp.Body, maxBodySize+1))
	if err != nil {
		return "", &Error{Kind: KindNetwork}
	}
	if len(raw) > maxBodySize {
		return "", &Error{Kind: KindInvalidPayload}
	}

	if resp.StatusCode < 200 || resp.StatusCode > 299 {
		return "", classify(resp.StatusCode)
	}

	var items []responseItem
	if err := json.Unmarshal(raw, &items); err != nil || len(items) == 0 || len(items[0].Translations) == 0 {
		return "", &Error{Kind: KindInvalidPayload}
	}
	out := strings.TrimSpace(items[0].Translations[0].Text)
	if out == "" {
		return "", &Error{Kind: KindInvalidPayload}
	}
	return out, nil
}

func classify(status int) error {
	switch {
	case status == http.StatusBadRequest:
		return &Error{Kind: KindUnsupportedLanguage}
	case status == http.StatusUnauthorized, status == http.StatusForbidden:
		return &Error{Kind: KindInvalidCredentials}
	case status == http.StatusTooManyRequests:
		return &Error{Kind: KindRateLimited}
	default:
		// 408, 5xx and anything unexpected collapse to a reachability error.
		return &Error{Kind: KindNetwork}
	}
}
