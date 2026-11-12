package config

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// isolate points config at a temp dir, disables the OS keyring and clears every
// relevant env var. It returns the config file path.
func isolate(t *testing.T) string {
	t.Helper()
	dir := t.TempDir()
	t.Setenv("XDG_CONFIG_HOME", dir)
	t.Setenv("WHATEVER_NO_KEYRING", "1")
	for _, k := range []string{
		"WHATEVER_API_KEY", "WHATEVER_AZURE_KEY", "WHATEVER_AZURE_REGION",
		"WHATEVER_TRANSLATION_LANGUAGE",
	} {
		t.Setenv(k, "")
	}
	return filepath.Join(dir, "whatever", "config.toml")
}

func writeTOML(t *testing.T, path, body string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(body), 0o600); err != nil {
		t.Fatal(err)
	}
}

func TestLoadDefaults(t *testing.T) {
	isolate(t)
	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load: %v", err)
	}
	if cfg.TargetLanguage != "id" {
		t.Errorf("language = %q, want id", cfg.TargetLanguage)
	}
	if cfg.APIKey != "" || cfg.APIKeyBackend != BackendUnset {
		t.Errorf("api key unexpectedly set: %+v", cfg)
	}
}

func TestEnvPrecedenceOverFile(t *testing.T) {
	path := isolate(t)
	writeTOML(t, path, `
api_key = "file-ninjas"
azure_key = "file-azure"
azure_region = "westus"
translation_language = "ja"
`)
	t.Setenv("WHATEVER_API_KEY", "env-ninjas")
	t.Setenv("WHATEVER_AZURE_KEY", "env-azure")
	t.Setenv("WHATEVER_AZURE_REGION", "eastus")
	t.Setenv("WHATEVER_TRANSLATION_LANGUAGE", "de")

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load: %v", err)
	}
	if cfg.APIKey != "env-ninjas" || cfg.APIKeyBackend != BackendEnv {
		t.Errorf("api key = %q/%q", cfg.APIKey, cfg.APIKeyBackend)
	}
	if cfg.AzureKey != "env-azure" || cfg.AzureKeyBackend != BackendEnv {
		t.Errorf("azure key = %q/%q", cfg.AzureKey, cfg.AzureKeyBackend)
	}
	if cfg.AzureRegion != "eastus" || cfg.TargetLanguage != "de" {
		t.Errorf("region/language = %q/%q", cfg.AzureRegion, cfg.TargetLanguage)
	}
}

func TestFileFallbackIs0600(t *testing.T) {
	path := isolate(t)

	gotPath, backend, err := SetKey(CredAPINinjas, "  sk-file-secret  ")
	if err != nil {
		t.Fatalf("SetKey: %v", err)
	}
	if gotPath != path || backend != BackendFile {
		t.Errorf("path/backend = %q/%q", gotPath, backend)
	}
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	if info.Mode().Perm() != 0o600 {
		t.Errorf("mode = %o, want 600", info.Mode().Perm())
	}

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load: %v", err)
	}
	if cfg.APIKey != "sk-file-secret" || cfg.APIKeyBackend != BackendFile {
		t.Errorf("api key = %q/%q", cfg.APIKey, cfg.APIKeyBackend)
	}
}

func TestSetKeyPreservesNonSecrets(t *testing.T) {
	path := isolate(t)
	if _, err := SetAzureRegion("eastasia"); err != nil {
		t.Fatal(err)
	}
	if _, err := SetLanguage("ko"); err != nil {
		t.Fatal(err)
	}
	if _, _, err := SetKey(CredAzure, "azure-secret"); err != nil {
		t.Fatal(err)
	}

	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	body := string(data)
	if !strings.Contains(body, "eastasia") || !strings.Contains(body, "ko") {
		t.Errorf("non-secret fields lost: %q", body)
	}
	if !strings.Contains(body, "azure-secret") {
		t.Errorf("key not written to file fallback: %q", body)
	}
}

func TestSetKeyRejectsEmptyAndUnknown(t *testing.T) {
	isolate(t)
	if _, _, err := SetKey(CredAPINinjas, "   "); err == nil {
		t.Error("empty key accepted")
	}
	if _, _, err := SetKey("nope", "x"); err == nil {
		t.Error("unknown credential accepted")
	}
}

func TestInvalidStoredLanguageFallsBack(t *testing.T) {
	path := isolate(t)
	writeTOML(t, path, "translation_language = \"xx\"\n")

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load: %v", err)
	}
	if cfg.TargetLanguage != "id" {
		t.Errorf("language = %q, want id", cfg.TargetLanguage)
	}
}

func TestSetLanguageValidatesAndClearsRegion(t *testing.T) {
	path := isolate(t)
	if _, err := SetLanguage("xx"); err == nil {
		t.Fatal("unknown language accepted")
	}
	if _, err := SetLanguage("zh-Hans"); err != nil {
		t.Fatalf("SetLanguage: %v", err)
	}
	if _, err := SetAzureRegion("eastus"); err != nil {
		t.Fatal(err)
	}
	if _, err := SetAzureRegion(""); err != nil {
		t.Fatal(err)
	}

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load: %v", err)
	}
	if cfg.TargetLanguage != "zh-Hans" {
		t.Errorf("language = %q", cfg.TargetLanguage)
	}
	if cfg.AzureRegion != "" {
		t.Errorf("region = %q, want cleared", cfg.AzureRegion)
	}
	_ = path
}
