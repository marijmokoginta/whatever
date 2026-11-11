package cmd

import (
	"bytes"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// run executes the CLI in-process with isolated config and output buffers.
func run(t *testing.T, env map[string]string, args ...string) (code int, stdout, stderr string) {
	t.Helper()

	for k, v := range env {
		t.Setenv(k, v)
	}
	flagOffline, flagPlain, flagNoSpinner = false, false, false
	flagDB, flagTimeout = "", 8*time.Second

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
