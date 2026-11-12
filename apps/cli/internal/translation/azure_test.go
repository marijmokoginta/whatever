package translation

import (
	"context"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

const testKey = "super-secret-key-123"

func newTestClient(t *testing.T, h http.HandlerFunc) *Client {
	t.Helper()
	srv := httptest.NewServer(h)
	t.Cleanup(srv.Close)
	c := New()
	c.baseURL = srv.URL
	return c
}

func kindOf(t *testing.T, err error) Kind {
	t.Helper()
	var e *Error
	if !errors.As(err, &e) {
		t.Fatalf("want *Error, got %v", err)
	}
	if strings.Contains(err.Error(), testKey) {
		t.Fatalf("error leaked the key: %q", err)
	}
	return e.Kind
}

func TestTranslateSuccess(t *testing.T) {
	var gotQuery, gotKey, gotRegion, gotType, gotBody string
	c := newTestClient(t, func(w http.ResponseWriter, r *http.Request) {
		gotQuery = r.URL.RawQuery
		gotKey = r.Header.Get("Ocp-Apim-Subscription-Key")
		gotRegion = r.Header.Get("Ocp-Apim-Subscription-Region")
		gotType = r.Header.Get("Content-Type")
		b, _ := io.ReadAll(r.Body)
		gotBody = string(b)
		w.Write([]byte(`[{"translations":[{"text":"  Jadilah baik.  ","to":"id"}]}]`))
	})

	out, err := c.Translate(context.Background(), testKey, "eastasia", "id", "Be kind.")
	if err != nil {
		t.Fatalf("Translate: %v", err)
	}
	if out != "Jadilah baik." {
		t.Errorf("out = %q", out)
	}
	if !strings.Contains(gotQuery, "to=id") || !strings.Contains(gotQuery, "from=en") || !strings.Contains(gotQuery, "api-version=3.0") {
		t.Errorf("query = %q", gotQuery)
	}
	if gotKey != testKey || gotRegion != "eastasia" {
		t.Errorf("headers key=%q region=%q", gotKey, gotRegion)
	}
	if !strings.HasPrefix(gotType, "application/json") {
		t.Errorf("content-type = %q", gotType)
	}
	if gotBody != `[{"Text":"Be kind."}]` {
		t.Errorf("body = %q", gotBody)
	}
}

func TestTranslateOmitsRegionWhenEmpty(t *testing.T) {
	var present bool
	c := newTestClient(t, func(w http.ResponseWriter, r *http.Request) {
		_, present = r.Header["Ocp-Apim-Subscription-Region"]
		w.Write([]byte(`[{"translations":[{"text":"x","to":"id"}]}]`))
	})
	if _, err := c.Translate(context.Background(), testKey, "", "id", "hi"); err != nil {
		t.Fatalf("Translate: %v", err)
	}
	if present {
		t.Error("region header must be omitted for a global resource")
	}
}

func TestTranslateMissingKey(t *testing.T) {
	c := New()
	_, err := c.Translate(context.Background(), "  ", "r", "id", "hi")
	if k := kindOf(t, err); k != KindNotConfigured {
		t.Errorf("kind = %v", k)
	}
}

func TestTranslateRejectsUnknownLanguageBeforeRequest(t *testing.T) {
	c := newTestClient(t, func(w http.ResponseWriter, r *http.Request) {
		t.Error("unexpected request for an invalid language")
	})
	_, err := c.Translate(context.Background(), testKey, "", "xx", "hi")
	if k := kindOf(t, err); k != KindUnsupportedLanguage {
		t.Errorf("kind = %v", k)
	}
}

func TestTranslateStatusMapping(t *testing.T) {
	tests := []struct {
		name string
		code int
		want Kind
	}{
		{"bad request", http.StatusBadRequest, KindUnsupportedLanguage},
		{"unauthorized", http.StatusUnauthorized, KindInvalidCredentials},
		{"forbidden", http.StatusForbidden, KindInvalidCredentials},
		{"timeout status", http.StatusRequestTimeout, KindNetwork},
		{"rate limited", http.StatusTooManyRequests, KindRateLimited},
		{"server error", http.StatusInternalServerError, KindNetwork},
		{"unavailable", http.StatusServiceUnavailable, KindNetwork},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			c := newTestClient(t, func(w http.ResponseWriter, r *http.Request) {
				w.WriteHeader(tt.code)
				w.Write([]byte(`{"error":{"code":"x"}}`))
			})
			_, err := c.Translate(context.Background(), testKey, "", "id", "hi")
			if k := kindOf(t, err); k != tt.want {
				t.Errorf("kind = %v, want %v", k, tt.want)
			}
		})
	}
}

func TestTranslatePayloadFailures(t *testing.T) {
	tests := []struct {
		name string
		body string
	}{
		{"malformed", `{`},
		{"empty array", `[]`},
		{"no translations", `[{"translations":[]}]`},
		{"missing text", `[{"translations":[{"to":"id"}]}]`},
		{"blank text", `[{"translations":[{"text":"   ","to":"id"}]}]`},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			c := newTestClient(t, func(w http.ResponseWriter, r *http.Request) {
				w.Write([]byte(tt.body))
			})
			_, err := c.Translate(context.Background(), testKey, "", "id", "hi")
			if k := kindOf(t, err); k != KindInvalidPayload {
				t.Errorf("kind = %v, want invalidPayload", k)
			}
		})
	}
}

func TestTranslateOversizeBody(t *testing.T) {
	c := newTestClient(t, func(w http.ResponseWriter, r *http.Request) {
		w.Write([]byte(strings.Repeat("a", maxBodySize+1)))
	})
	_, err := c.Translate(context.Background(), testKey, "", "id", "hi")
	if k := kindOf(t, err); k != KindInvalidPayload {
		t.Errorf("kind = %v, want invalidPayload", k)
	}
}

func TestTranslateTimeout(t *testing.T) {
	c := newTestClient(t, func(w http.ResponseWriter, r *http.Request) {
		time.Sleep(200 * time.Millisecond)
		w.Write([]byte(`[{"translations":[{"text":"late","to":"id"}]}]`))
	})
	ctx, cancel := context.WithTimeout(context.Background(), 50*time.Millisecond)
	defer cancel()

	_, err := c.Translate(ctx, testKey, "", "id", "hi")
	if k := kindOf(t, err); k != KindNetwork {
		t.Errorf("kind = %v, want network", k)
	}
}
