package provider

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"testing"
	"time"
)

func newTestClient(t *testing.T, h http.HandlerFunc) *Ninjas {
	t.Helper()
	srv := httptest.NewServer(h)
	t.Cleanup(srv.Close)
	n := New("test-key", "whatever-cli/test")
	n.baseURL = srv.URL
	return n
}

func TestFetchValid(t *testing.T) {
	var gotPath, gotKey, gotAccept, gotUA string
	n := newTestClient(t, func(w http.ResponseWriter, r *http.Request) {
		gotPath = r.URL.RawQuery
		gotKey = r.Header.Get("X-Api-Key")
		gotAccept = r.Header.Get("Accept")
		gotUA = r.Header.Get("User-Agent")
		w.Write([]byte(`[{"quote":"  Be kind  ","author":" Someone ","work":"","categories":["Life","LIFE"," freedom "]}]`))
	})

	q, err := n.Fetch(context.Background(), "life")
	if err != nil {
		t.Fatalf("Fetch: %v", err)
	}
	if q.Content != "Be kind" || q.Author != "Someone" {
		t.Errorf("unexpected content/author: %q / %q", q.Content, q.Author)
	}
	if q.Work != nil {
		t.Errorf("empty work should be nil, got %q", *q.Work)
	}
	if !slices.Equal(q.Categories, []string{"freedom", "life"}) {
		t.Errorf("categories = %v", q.Categories)
	}
	if q.Source != "api_ninjas" {
		t.Errorf("source = %q", q.Source)
	}
	if gotPath != "categories=life" {
		t.Errorf("query = %q, want categories=life", gotPath)
	}
	if gotKey != "test-key" || gotAccept != "application/json" || gotUA != "whatever-cli/test" {
		t.Errorf("headers: key=%q accept=%q ua=%q", gotKey, gotAccept, gotUA)
	}
}

func TestFetchNoCategorySendsNoQuery(t *testing.T) {
	n := newTestClient(t, func(w http.ResponseWriter, r *http.Request) {
		if r.URL.RawQuery != "" {
			t.Errorf("unexpected query %q", r.URL.RawQuery)
		}
		w.Write([]byte(`[{"quote":"x","author":"a"}]`))
	})
	if _, err := n.Fetch(context.Background(), ""); err != nil {
		t.Fatalf("Fetch: %v", err)
	}
}

func TestFetchDecodeFailures(t *testing.T) {
	cases := map[string]string{
		"empty array":  `[]`,
		"blank quote":  `[{"quote":"   ","author":"a"}]`,
		"not an array": `{"quote":"x"}`,
		"not json":     `<html>nope</html>`,
	}
	for name, body := range cases {
		t.Run(name, func(t *testing.T) {
			n := newTestClient(t, func(w http.ResponseWriter, _ *http.Request) {
				w.Write([]byte(body))
			})
			_, err := n.Fetch(context.Background(), "life")
			if !IsPayload(err) {
				t.Fatalf("want payload error, got %v", err)
			}
		})
	}
}

func TestFetchMissingOptionalFields(t *testing.T) {
	n := newTestClient(t, func(w http.ResponseWriter, _ *http.Request) {
		w.Write([]byte(`[{"quote":"Only text"}]`))
	})
	q, err := n.Fetch(context.Background(), "life")
	if err != nil {
		t.Fatalf("Fetch: %v", err)
	}
	if q.Author != "" || q.Work != nil || len(q.Categories) != 0 {
		t.Errorf("optional fields not empty: %+v", q)
	}
}

func TestFetchStatusMapping(t *testing.T) {
	cases := []struct {
		status int
		kind   Kind
	}{
		{http.StatusBadRequest, KindAuth},
		{http.StatusForbidden, KindAuth},
		{http.StatusTooManyRequests, KindRateLimited},
		{http.StatusInternalServerError, KindUnreachable},
		{http.StatusNotFound, KindUnreachable},
	}
	for _, c := range cases {
		t.Run(http.StatusText(c.status), func(t *testing.T) {
			n := newTestClient(t, func(w http.ResponseWriter, _ *http.Request) {
				w.WriteHeader(c.status)
				w.Write([]byte(`{"error":"something went wrong"}`))
			})
			_, err := n.Fetch(context.Background(), "life")
			var pe *Error
			if !errors.As(err, &pe) || pe.Kind != c.kind {
				t.Fatalf("status %d: got %v, want kind %d", c.status, err, c.kind)
			}
		})
	}
}

func TestFetchTimeout(t *testing.T) {
	n := newTestClient(t, func(w http.ResponseWriter, _ *http.Request) {
		time.Sleep(200 * time.Millisecond)
		w.Write([]byte(`[{"quote":"late"}]`))
	})
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Millisecond)
	defer cancel()

	_, err := n.Fetch(ctx, "life")
	var pe *Error
	if !errors.As(err, &pe) || pe.Kind != KindUnreachable {
		t.Fatalf("want unreachable on timeout, got %v", err)
	}
}

func TestErrorMessagesNeverLeakKey(t *testing.T) {
	const secret = "sk-super-secret"
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusBadRequest)
		w.Write([]byte(`{"error":"invalid key ` + secret + `"}`))
	}))
	defer srv.Close()

	n := New(secret, "whatever-cli/test")
	n.baseURL = srv.URL
	_, err := n.Fetch(context.Background(), "life")
	if err == nil {
		t.Fatal("expected error")
	}
	if strings.Contains(err.Error(), secret) {
		t.Fatalf("error leaks key: %v", err)
	}
}
