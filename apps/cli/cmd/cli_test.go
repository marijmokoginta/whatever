package cmd

import (
	"bytes"
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/m2code/whatever/apps/cli/internal/cache"
	"github.com/m2code/whatever/apps/cli/internal/domain"
	"github.com/m2code/whatever/apps/cli/internal/mood"
	"github.com/m2code/whatever/apps/cli/internal/service"
)

// run executes the CLI in-process with isolated config and output buffers.
func run(t *testing.T, env map[string]string, args ...string) (code int, stdout, stderr string) {
	t.Helper()
	return runWith(t, env, nil, args...)
}

// runWith is run plus a hook that can override the terminal/mood/provider seams
// after the non-interactive defaults are installed.
func runWith(t *testing.T, env map[string]string, setup func(), args ...string) (code int, stdout, stderr string) {
	t.Helper()

	// Never touch the real OS keyring from tests.
	defaults := map[string]string{
		"WHATEVER_NO_KEYRING":           "1",
		"WHATEVER_AZURE_KEY":            "",
		"WHATEVER_AZURE_REGION":         "",
		"WHATEVER_TRANSLATION_LANGUAGE": "",
	}
	for k, v := range defaults {
		if _, ok := env[k]; !ok {
			t.Setenv(k, v)
		}
	}
	for k, v := range env {
		t.Setenv(k, v)
	}
	flagOffline, flagPlain, flagNoSpinner = false, false, false
	flagDB, flagTimeout, flagMood = "", 8*time.Second, ""

	// Tests never see a TTY, a real selector or the real API.
	prevStdin, prevStdout, prevStderr := stdinIsTTY, stdoutIsTTY, stderrIsTTY
	prevSelect, prevProvider := selectMood, newProvider
	t.Cleanup(func() {
		stdinIsTTY, stdoutIsTTY, stderrIsTTY = prevStdin, prevStdout, prevStderr
		selectMood, newProvider = prevSelect, prevProvider
	})
	stdinIsTTY = func() bool { return false }
	stdoutIsTTY = func() bool { return false }
	stderrIsTTY = func() bool { return false }
	selectMood = func(io.Reader, io.Writer, bool, int, int) (mood.Mood, bool, error) {
		t.Error("selector started without a forced seam")
		return mood.Mood{}, false, nil
	}
	if setup != nil {
		setup()
	}

	var out, errBuf bytes.Buffer
	rootCmd.SetOut(&out)
	rootCmd.SetErr(&errBuf)
	rootCmd.SetArgs(args)
	t.Cleanup(func() {
		rootCmd.SetOut(nil)
		rootCmd.SetErr(nil)
		rootCmd.SetArgs(nil)
	})

	code = Execute()
	return code, out.String(), errBuf.String()
}

func TestConfigSetKeyThenShow(t *testing.T) {
	dir := t.TempDir()
	env := map[string]string{"XDG_CONFIG_HOME": dir, "WHATEVER_API_KEY": ""}

	code, _, stderr := run(t, env, "config", "set-key", "sk-test-secret")
	if code != 0 {
		t.Fatalf("set-key exit = %d, stderr = %q", code, stderr)
	}

	path := filepath.Join(dir, "whatever", "config.toml")
	info, err := os.Stat(path)
	if err != nil {
		t.Fatalf("stat: %v", err)
	}
	if perm := info.Mode().Perm(); perm != 0o600 {
		t.Errorf("config mode = %o, want 600", perm)
	}

	code, stdout, _ := run(t, env, "config", "show")
	if code != 0 {
		t.Fatalf("show exit = %d", code)
	}
	if !strings.Contains(stdout, path) || !strings.Contains(stdout, "api key: set") {
		t.Errorf("unexpected show output: %q", stdout)
	}
	if strings.Contains(stdout, "sk-test-secret") {
		t.Fatalf("show leaked the key: %q", stdout)
	}
}

func TestConfigShowWithoutKey(t *testing.T) {
	env := map[string]string{"XDG_CONFIG_HOME": t.TempDir(), "WHATEVER_API_KEY": ""}
	code, stdout, _ := run(t, env, "config", "show")
	if code != 0 {
		t.Fatalf("show exit = %d", code)
	}
	if !strings.Contains(stdout, "api key: not set") {
		t.Errorf("unexpected output: %q", stdout)
	}
}

func TestConfigSetEmptyKeyFails(t *testing.T) {
	env := map[string]string{"XDG_CONFIG_HOME": t.TempDir(), "WHATEVER_API_KEY": ""}
	code, _, stderr := run(t, env, "config", "set-key", "   ")
	if code != 2 {
		t.Fatalf("exit = %d, want 2", code)
	}
	if !strings.Contains(stderr, "empty") {
		t.Errorf("unexpected stderr: %q", stderr)
	}
}

func TestOfflineEmptyCacheWithoutKeyExits2(t *testing.T) {
	dir := t.TempDir()
	env := map[string]string{
		"XDG_CONFIG_HOME":  dir,
		"XDG_DATA_HOME":    dir,
		"WHATEVER_API_KEY": "",
	}
	db := filepath.Join(t.TempDir(), "x.db")
	code, stdout, stderr := run(t, env, "--offline", "--db", db)
	if code != 2 {
		t.Fatalf("exit = %d, want 2 (stderr %q)", code, stderr)
	}
	if stdout != "" {
		t.Errorf("no quote expected, got %q", stdout)
	}
	if !strings.Contains(stderr, "set-key") || !strings.Contains(stderr, "no cached quotes") {
		t.Errorf("missing actionable messages: %q", stderr)
	}
}

func TestOfflineEmptyCacheWithKeyExits1(t *testing.T) {
	dir := t.TempDir()
	env := map[string]string{
		"XDG_CONFIG_HOME":  dir,
		"XDG_DATA_HOME":    dir,
		"WHATEVER_API_KEY": "sk-test",
	}
	db := filepath.Join(t.TempDir(), "x.db")
	code, _, stderr := run(t, env, "--offline", "--db", db)
	if code != 1 {
		t.Fatalf("exit = %d, want 1 (stderr %q)", code, stderr)
	}
	if strings.Contains(stderr, "sk-test") {
		t.Fatalf("stderr leaked the key: %q", stderr)
	}
}

func TestVersionCommand(t *testing.T) {
	code, stdout, _ := run(t, map[string]string{"XDG_CONFIG_HOME": t.TempDir()}, "version")
	if code != 0 {
		t.Fatalf("exit = %d", code)
	}
	if !strings.Contains(stdout, Version) {
		t.Errorf("version output = %q", stdout)
	}
}

func TestConfigAzureKeyRegionAndLanguage(t *testing.T) {
	dir := t.TempDir()
	env := map[string]string{"XDG_CONFIG_HOME": dir}

	if code, _, stderr := run(t, env, "config", "set-azure-key", "azure-secret"); code != 0 {
		t.Fatalf("set-azure-key exit = %d, stderr = %q", code, stderr)
	}
	if code, _, stderr := run(t, env, "config", "set-azure-region", "eastus"); code != 0 {
		t.Fatalf("set-azure-region exit = %d, stderr = %q", code, stderr)
	}
	if code, _, stderr := run(t, env, "config", "set-language", "ja"); code != 0 {
		t.Fatalf("set-language exit = %d, stderr = %q", code, stderr)
	}

	code, stdout, _ := run(t, env, "config", "show")
	if code != 0 {
		t.Fatalf("show exit = %d", code)
	}
	for _, want := range []string{"azure key: set (file)", "azure region: eastus", "translation language: ja"} {
		if !strings.Contains(stdout, want) {
			t.Errorf("show missing %q: %q", want, stdout)
		}
	}
	if strings.Contains(stdout, "azure-secret") {
		t.Fatalf("show leaked the Azure key: %q", stdout)
	}
}

func TestConfigShowEnvBackend(t *testing.T) {
	env := map[string]string{
		"XDG_CONFIG_HOME":    t.TempDir(),
		"WHATEVER_API_KEY":   "env-ninjas-secret",
		"WHATEVER_AZURE_KEY": "env-azure-secret",
	}
	code, stdout, _ := run(t, env, "config", "show")
	if code != 0 {
		t.Fatalf("show exit = %d", code)
	}
	if !strings.Contains(stdout, "api key: set (env)") || !strings.Contains(stdout, "azure key: set (env)") {
		t.Errorf("backend not reported: %q", stdout)
	}
	if strings.Contains(stdout, "env-ninjas-secret") || strings.Contains(stdout, "env-azure-secret") {
		t.Fatalf("show leaked a value: %q", stdout)
	}
}

func TestConfigSetLanguageRejectsUnknown(t *testing.T) {
	env := map[string]string{"XDG_CONFIG_HOME": t.TempDir()}
	code, _, stderr := run(t, env, "config", "set-language", "xx")
	if code != 2 {
		t.Fatalf("exit = %d, want 2", code)
	}
	if !strings.Contains(stderr, "unsupported language") || !strings.Contains(stderr, "zh-Hans") {
		t.Errorf("missing available codes: %q", stderr)
	}
}

func TestConfigShowNeverPrintsFileKeys(t *testing.T) {
	dir := t.TempDir()
	env := map[string]string{"XDG_CONFIG_HOME": dir}
	if code, _, _ := run(t, env, "config", "set-key", "ninjas-secret"); code != 0 {
		t.Fatal("set-key failed")
	}
	if code, _, _ := run(t, env, "config", "set-azure-key", "azure-secret"); code != 0 {
		t.Fatal("set-azure-key failed")
	}
	_, stdout, _ := run(t, env, "config", "show")
	for _, secret := range []string{"ninjas-secret", "azure-secret"} {
		if strings.Contains(stdout, secret) {
			t.Fatalf("show leaked %q: %q", secret, stdout)
		}
	}
	if !strings.Contains(stdout, "api key: set (file)") {
		t.Errorf("file backend not reported: %q", stdout)
	}
}

func seedDB(t *testing.T, path, content string) {
	t.Helper()
	store, err := cache.Open(path)
	if err != nil {
		t.Fatalf("cache.Open: %v", err)
	}
	defer store.Close()

	now := time.Now().UTC()
	if _, err := store.Save(context.Background(), domain.Quote{
		ID:         domain.NewID(),
		Content:    content,
		Author:     "Author",
		Categories: []string{"life"},
		Source:     domain.SourceAPINinjas,
		FetchedAt:  now,
		LastSeenAt: now,
	}); err != nil {
		t.Fatalf("seed: %v", err)
	}
}

// A piped/--plain run must be padding-free, ANSI-free and never prompt.
func TestPlainRunIsQuietAndUnpadded(t *testing.T) {
	env := map[string]string{"XDG_CONFIG_HOME": t.TempDir(), "WHATEVER_API_KEY": ""}
	db := filepath.Join(t.TempDir(), "x.db")
	seedDB(t, db, "Be kind.")

	code, stdout, _ := run(t, env, "--plain", "--offline", "--db", db)
	if code != 0 {
		t.Fatalf("exit = %d, want 0", code)
	}
	if strings.Contains(stdout, "\x1b") {
		t.Fatalf("plain output contains ESC bytes: %q", stdout)
	}
	if !strings.HasPrefix(stdout, `"Be kind."`) {
		t.Errorf("plain output is padded: %q", stdout)
	}
	if !strings.Contains(stdout, "offline - cached") {
		t.Errorf("missing cached marker: %q", stdout)
	}
}

func TestPlainSkipsSelectorEvenOnTTY(t *testing.T) {
	env := map[string]string{"XDG_CONFIG_HOME": t.TempDir(), "WHATEVER_API_KEY": ""}
	db := filepath.Join(t.TempDir(), "x.db")
	seedDB(t, db, "Be kind.")

	var called bool
	code, _, _ := runWith(t, env, func() {
		stdinIsTTY = func() bool { return true }
		stdoutIsTTY = func() bool { return true }
		selectMood = func(io.Reader, io.Writer, bool, int, int) (mood.Mood, bool, error) {
			called = true
			return mood.GuessWhat, true, nil
		}
	}, "--plain", "--offline", "--db", db)

	if code != 0 {
		t.Fatalf("exit = %d, want 0", code)
	}
	if called {
		t.Error("--plain started the mood selector")
	}
}

// Only both TTYs make the selector usable; a redirected side must not prompt.
func TestSelectorNeedsBothTTYs(t *testing.T) {
	env := map[string]string{"XDG_CONFIG_HOME": t.TempDir(), "WHATEVER_API_KEY": ""}
	db := filepath.Join(t.TempDir(), "x.db")
	seedDB(t, db, "Be kind.")

	code, stdout, _ := runWith(t, env, func() {
		stdinIsTTY = func() bool { return true } // stdout stays false
	}, "--offline", "--db", db)

	if code != 0 {
		t.Fatalf("exit = %d, want 0", code)
	}
	if !strings.Contains(stdout, "Be kind.") {
		t.Errorf("missing quote: %q", stdout)
	}
}

func TestSelectorQuitPrintsNothingAndExitsZero(t *testing.T) {
	env := map[string]string{"XDG_CONFIG_HOME": t.TempDir(), "WHATEVER_API_KEY": ""}
	db := filepath.Join(t.TempDir(), "x.db")
	seedDB(t, db, "Be kind.")

	var called bool
	code, stdout, stderr := runWith(t, env, func() {
		stdinIsTTY = func() bool { return true }
		stdoutIsTTY = func() bool { return true }
		selectMood = func(io.Reader, io.Writer, bool, int, int) (mood.Mood, bool, error) {
			called = true
			return mood.Mood{}, false, nil // Esc / Ctrl+C
		}
	}, "--offline", "--db", db)

	if !called {
		t.Fatal("selector was not started on a TTY")
	}
	if code != 0 {
		t.Errorf("quit exit = %d, want 0", code)
	}
	if stdout != "" || stderr != "" {
		t.Errorf("quit printed: stdout %q stderr %q", stdout, stderr)
	}
}

func TestSelectorErrorFallsBackToDefaultMood(t *testing.T) {
	env := map[string]string{"XDG_CONFIG_HOME": t.TempDir(), "WHATEVER_API_KEY": ""}
	db := filepath.Join(t.TempDir(), "x.db")
	seedDB(t, db, "Be kind.")

	code, stdout, stderr := runWith(t, env, func() {
		stdinIsTTY = func() bool { return true }
		stdoutIsTTY = func() bool { return true }
		selectMood = func(io.Reader, io.Writer, bool, int, int) (mood.Mood, bool, error) {
			return mood.Mood{}, false, errors.New("boom")
		}
	}, "--offline", "--db", db)

	if code != 0 {
		t.Fatalf("exit = %d, want 0", code)
	}
	if !strings.Contains(stdout, "Be kind.") {
		t.Errorf("selector failure blocked the quote: %q", stdout)
	}
	if !strings.Contains(stderr, "mood selector") {
		t.Errorf("selector error not reported: %q", stderr)
	}
}

type recordingProvider struct{ asked []string }

func (p *recordingProvider) Fetch(_ context.Context, category string) (domain.Quote, error) {
	p.asked = append(p.asked, category)
	return domain.Quote{Content: "Fresh from the network", Author: "Net"}, nil
}

// The chosen mood's pool is what the service asks the provider for.
func TestSelectedMoodPoolReachesProvider(t *testing.T) {
	env := map[string]string{"XDG_CONFIG_HOME": t.TempDir(), "WHATEVER_API_KEY": "sk-test"}
	db := filepath.Join(t.TempDir(), "x.db")

	rec := &recordingProvider{}
	code, stdout, stderr := runWith(t, env, func() {
		stdinIsTTY = func() bool { return true }
		stdoutIsTTY = func() bool { return true }
		selectMood = func(io.Reader, io.Writer, bool, int, int) (mood.Mood, bool, error) {
			return mood.ThankGod, true, nil
		}
		newProvider = func(string, string) service.Provider { return rec }
	}, "--db", db)

	if code != 0 {
		t.Fatalf("exit = %d, stderr = %q", code, stderr)
	}
	if len(rec.asked) != 1 {
		t.Fatalf("provider asked %d times: %v", len(rec.asked), rec.asked)
	}
	if !slices.Contains(mood.ThankGod.Categories, rec.asked[0]) {
		t.Errorf("asked for %q, outside the thank_god pool", rec.asked[0])
	}
	if !strings.Contains(stdout, "Fresh from the network") {
		t.Errorf("quote not rendered: %q", stdout)
	}
}

// --mood preset skips the selector even on a TTY and drives the provider pool.
func TestMoodFlagSkipsSelectorAndReachesProvider(t *testing.T) {
	env := map[string]string{"XDG_CONFIG_HOME": t.TempDir(), "WHATEVER_API_KEY": "sk-test"}
	db := filepath.Join(t.TempDir(), "x.db")

	rec := &recordingProvider{}
	var selectorCalled bool
	code, stdout, stderr := runWith(t, env, func() {
		stdinIsTTY = func() bool { return true }
		stdoutIsTTY = func() bool { return true }
		selectMood = func(io.Reader, io.Writer, bool, int, int) (mood.Mood, bool, error) {
			selectorCalled = true
			return mood.Fuck, true, nil
		}
		newProvider = func(string, string) service.Provider { return rec }
	}, "--mood", "thank_god", "--db", db)

	if code != 0 {
		t.Fatalf("exit = %d, stderr = %q", code, stderr)
	}
	if selectorCalled {
		t.Error("--mood started the mood selector")
	}
	if len(rec.asked) != 1 {
		t.Fatalf("provider asked %d times: %v", len(rec.asked), rec.asked)
	}
	if !slices.Contains(mood.ThankGod.Categories, rec.asked[0]) {
		t.Errorf("asked for %q, outside the thank_god pool", rec.asked[0])
	}
	if !strings.Contains(stdout, "Fresh from the network") {
		t.Errorf("quote not rendered: %q", stdout)
	}
}

// --mood composes with the scripted --plain --offline path.
func TestMoodFlagWithPlainOfflineUsesPreset(t *testing.T) {
	env := map[string]string{"XDG_CONFIG_HOME": t.TempDir(), "WHATEVER_API_KEY": ""}
	db := filepath.Join(t.TempDir(), "x.db")
	seedDB(t, db, "Be kind.")

	var selectorCalled bool
	code, stdout, stderr := runWith(t, env, func() {
		stdinIsTTY = func() bool { return true }
		stdoutIsTTY = func() bool { return true }
		selectMood = func(io.Reader, io.Writer, bool, int, int) (mood.Mood, bool, error) {
			selectorCalled = true
			return mood.Mood{}, false, nil
		}
	}, "--mood", "thank_god", "--plain", "--offline", "--db", db)

	if code != 0 {
		t.Fatalf("exit = %d, stderr = %q", code, stderr)
	}
	if selectorCalled {
		t.Error("--mood started the mood selector")
	}
	if !strings.Contains(stdout, "Be kind.") {
		t.Errorf("quote not rendered: %q", stdout)
	}
}

// An unknown --mood fails fast: no selector, no provider, no cache DB.
func TestMoodFlagRejectsUnknownBeforeAnything(t *testing.T) {
	env := map[string]string{"XDG_CONFIG_HOME": t.TempDir(), "WHATEVER_API_KEY": "sk-test"}
	db := filepath.Join(t.TempDir(), "x.db")

	rec := &recordingProvider{}
	var selectorCalled, providerCalled bool
	code, stdout, stderr := runWith(t, env, func() {
		stdinIsTTY = func() bool { return true }
		stdoutIsTTY = func() bool { return true }
		selectMood = func(io.Reader, io.Writer, bool, int, int) (mood.Mood, bool, error) {
			selectorCalled = true
			return mood.ThankGod, true, nil
		}
		newProvider = func(string, string) service.Provider {
			providerCalled = true
			return rec
		}
	}, "--mood", "bogus", "--db", db)

	if code != 2 {
		t.Fatalf("exit = %d, want 2 (stderr %q)", code, stderr)
	}
	if stdout != "" {
		t.Errorf("stdout = %q, want empty", stdout)
	}
	if !strings.Contains(stderr, "unsupported mood") || !strings.Contains(stderr, `available: fuck, thank_god, guess_what`) {
		t.Errorf("stderr missing actionable list: %q", stderr)
	}
	if selectorCalled {
		t.Error("selector ran for an invalid mood")
	}
	if providerCalled || len(rec.asked) != 0 {
		t.Errorf("provider invoked for an invalid mood: called=%v asked=%v", providerCalled, rec.asked)
	}
	if _, err := os.Stat(db); !os.IsNotExist(err) {
		t.Errorf("cache DB touched for an invalid mood: stat err = %v", err)
	}
}
