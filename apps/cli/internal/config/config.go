// Package config resolves the CLI configuration paths and API key (CONTRACTS §8).
package config

import (
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"strings"

	"github.com/pelletier/go-toml/v2"
)

// Config is the resolved configuration. APIKey comes from env or file.
type Config struct {
	APIKey string
	Path   string
}

type file struct {
	APIKey string `toml:"api_key"`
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

// Load reads env first, then the TOML file. A missing file is not an error.
func Load() (Config, error) {
	path, err := Path()
	if err != nil {
		return Config{}, err
	}
	cfg := Config{Path: path}

	if key := strings.TrimSpace(os.Getenv("WHATEVER_API_KEY")); key != "" {
		cfg.APIKey = key
		return cfg, nil
	}

	data, err := os.ReadFile(path)
	if errors.Is(err, fs.ErrNotExist) {
		return cfg, nil
	}
	if err != nil {
		return cfg, err
	}
	var f file
	if err := toml.Unmarshal(data, &f); err != nil {
		return cfg, fmt.Errorf("parse %s: %w", path, err)
	}
	cfg.APIKey = strings.TrimSpace(f.APIKey)
	return cfg, nil
}

// SetKey writes the key to the config file with 0600 permissions.
func SetKey(key string) (string, error) {
	key = strings.TrimSpace(key)
	if key == "" {
		return "", errors.New("API key is empty")
	}
	path, err := Path()
	if err != nil {
		return "", err
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return "", err
	}
	data, err := toml.Marshal(file{APIKey: key})
	if err != nil {
		return "", err
	}
	if err := os.WriteFile(path, data, 0o600); err != nil {
		return "", err
	}
	// WriteFile keeps an existing file's mode; enforce 0600 regardless.
	if err := os.Chmod(path, 0o600); err != nil {
		return "", err
	}
	return path, nil
}
