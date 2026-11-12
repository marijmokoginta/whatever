// Package config resolves the CLI configuration paths and credentials
// (CONTRACTS §8). Secrets resolve env > OS keyring > file; non-secrets live in
// the 0600 TOML file with an env override.
package config

import (
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"strings"

	"github.com/pelletier/go-toml/v2"
	"github.com/zalando/go-keyring"

	"github.com/m2code/whatever/apps/cli/internal/translation"
)

const (
	service = "whatever"

	// CredAPINinjas and CredAzure are keyring users and file labels.
	CredAPINinjas = "api_ninjas"
	CredAzure     = "azure_translator"
)

// Backend is where an effective credential came from.
type Backend string

const (
	BackendEnv     Backend = "env"
	BackendKeyring Backend = "keyring"
	BackendFile    Backend = "file"
	BackendUnset   Backend = "unset"
)

// Config is the resolved configuration.
type Config struct {
	APIKey         string
	AzureKey       string
	AzureRegion    string
	TargetLanguage string
	Path           string

	APIKeyBackend   Backend
	AzureKeyBackend Backend
}

type file struct {
	APIKey              string `toml:"api_key,omitempty"`
	AzureKey            string `toml:"azure_key,omitempty"`
	AzureRegion         string `toml:"azure_region,omitempty"`
	TranslationLanguage string `toml:"translation_language,omitempty"`
}

// Path is $XDG_CONFIG_HOME/whatever/config.toml (default ~/.config/whatever/config.toml).
func Path() (string, error) {
	dir, err := xdgDir("XDG_CONFIG_HOME", ".config")
	if err != nil {
		return "", err
	}
	return filepath.Join(dir, "config.toml"), nil
}

// DBPath is $XDG_DATA_HOME/whatever/whatever.db (default ~/.local/share/whatever/whatever.db).
func DBPath() (string, error) {
	dir, err := xdgDir("XDG_DATA_HOME", ".local/share")
	if err != nil {
		return "", err
	}
	return filepath.Join(dir, "whatever.db"), nil
}

func xdgDir(env, fallback string) (string, error) {
	if d := os.Getenv(env); d != "" {
		return filepath.Join(d, "whatever"), nil
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(home, fallback, "whatever"), nil
}

// Load resolves configuration. A missing file is not an error.
func Load() (Config, error) {
	path, err := Path()
	if err != nil {
		return Config{}, err
	}
	cfg := Config{Path: path}

	f, err := readFile(path)
	if err != nil {
		return cfg, err
	}

	cfg.APIKey, cfg.APIKeyBackend = secret("WHATEVER_API_KEY", CredAPINinjas, f.APIKey)
	cfg.AzureKey, cfg.AzureKeyBackend = secret("WHATEVER_AZURE_KEY", CredAzure, f.AzureKey)

	cfg.AzureRegion = strings.TrimSpace(f.AzureRegion)
	if r := strings.TrimSpace(os.Getenv("WHATEVER_AZURE_REGION")); r != "" {
		cfg.AzureRegion = r
	}

	cfg.TargetLanguage = strings.TrimSpace(f.TranslationLanguage)
	if l := strings.TrimSpace(os.Getenv("WHATEVER_TRANSLATION_LANGUAGE")); l != "" {
		cfg.TargetLanguage = l
	}
	if !translation.Valid(cfg.TargetLanguage) {
		cfg.TargetLanguage = translation.Default
	}
	return cfg, nil
}

// secret resolves one key: env, then keyring, then the 0600 file.
func secret(envName, keyringUser, fileValue string) (string, Backend) {
	if v := strings.TrimSpace(os.Getenv(envName)); v != "" {
		return v, BackendEnv
	}
	if v, ok := keyringGet(keyringUser); ok {
		return v, BackendKeyring
	}
	if v := strings.TrimSpace(fileValue); v != "" {
		return v, BackendFile
	}
	return "", BackendUnset
}

func keyringDisabled() bool {
	return os.Getenv("WHATEVER_NO_KEYRING") == "1"
}

func keyringGet(user string) (string, bool) {
	if keyringDisabled() {
		return "", false
	}
	v, err := keyring.Get(service, user)
	if err != nil {
		return "", false // ErrNotFound or no session bus: fall through to the file.
	}
	v = strings.TrimSpace(v)
	return v, v != ""
}

func keyringSet(user, value string) bool {
	if keyringDisabled() {
		return false
	}
	return keyring.Set(service, user, value) == nil
}

// SetKey stores one credential, preferring the keyring and falling back to the
// 0600 file when it is unavailable. It returns the config path and the backend
// actually used. An empty value is rejected.
func SetKey(name, value string) (string, Backend, error) {
	value = strings.TrimSpace(value)
	if value == "" {
		return "", BackendUnset, errors.New("key is empty")
	}
	switch name {
	case CredAPINinjas, CredAzure:
	default:
		return "", BackendUnset, fmt.Errorf("unknown credential %q", name)
	}

	path, err := Path()
	if err != nil {
		return "", BackendUnset, err
	}
	f, err := readFile(path)
	if err != nil {
		return "", BackendUnset, err
	}

	if keyringSet(name, value) {
		// Drop any stale copy from disk so only one source holds the secret.
		switch name {
		case CredAPINinjas:
			f.APIKey = ""
		case CredAzure:
			f.AzureKey = ""
		}
		if err := writeFile(path, f); err != nil {
			return path, BackendKeyring, err
		}
		return path, BackendKeyring, nil
	}

	switch name {
	case CredAPINinjas:
		f.APIKey = value
	case CredAzure:
		f.AzureKey = value
	}
	if err := writeFile(path, f); err != nil {
		return path, BackendFile, err
	}
	return path, BackendFile, nil
}

// SetAzureRegion writes the non-secret region to the file. An empty string
// clears it (global resource).
func SetAzureRegion(region string) (string, error) {
	return updateFile(func(f *file) { f.AzureRegion = strings.TrimSpace(region) })
}

// SetLanguage writes the non-secret translation language, validating it first.
func SetLanguage(code string) (string, error) {
	code = strings.TrimSpace(code)
	if !translation.Valid(code) {
		return "", fmt.Errorf("unsupported language %q", code)
	}
	return updateFile(func(f *file) { f.TranslationLanguage = code })
}

func updateFile(mutate func(*file)) (string, error) {
	path, err := Path()
	if err != nil {
		return "", err
	}
	f, err := readFile(path)
	if err != nil {
		return "", err
	}
	mutate(&f)
	if err := writeFile(path, f); err != nil {
		return "", err
	}
	return path, nil
}

func readFile(path string) (file, error) {
	var f file
	data, err := os.ReadFile(path)
	if errors.Is(err, fs.ErrNotExist) {
		return f, nil
	}
	if err != nil {
		return f, err
	}
	if err := toml.Unmarshal(data, &f); err != nil {
		return f, fmt.Errorf("parse %s: %w", path, err)
	}
	return f, nil
}

func writeFile(path string, f file) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return err
	}
	data, err := toml.Marshal(f)
	if err != nil {
		return err
	}
	if err := os.WriteFile(path, data, 0o600); err != nil {
		return err
	}
	// WriteFile keeps an existing file's mode; enforce 0600 regardless.
	return os.Chmod(path, 0o600)
}
