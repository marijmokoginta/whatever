package cmd

import (
	"fmt"
	"strings"

	"github.com/spf13/cobra"

	"github.com/m2code/whatever/apps/cli/internal/config"
	"github.com/m2code/whatever/apps/cli/internal/translation"
)

var configCmd = &cobra.Command{
	Use:   "config",
	Short: "Manage CLI configuration",
}

var setKeyCmd = &cobra.Command{
	Use:   "set-key <KEY>",
	Short: "Save the API Ninjas key (keyring, else config.toml 0600)",
	Args:  cobra.ExactArgs(1),
	RunE: func(cmd *cobra.Command, args []string) error {
		return saveKey(cmd, config.CredAPINinjas, args[0], "API key")
	},
}

var setAzureKeyCmd = &cobra.Command{
	Use:   "set-azure-key <KEY>",
	Short: "Save the Azure Translator key (keyring, else config.toml 0600)",
	Args:  cobra.ExactArgs(1),
	RunE: func(cmd *cobra.Command, args []string) error {
		return saveKey(cmd, config.CredAzure, args[0], "Azure key")
	},
}

func saveKey(cmd *cobra.Command, name, value, label string) error {
	path, backend, err := config.SetKey(name, value)
	if err != nil {
		fmt.Fprintln(cmd.ErrOrStderr(), "whatever:", err)
		return &exitError{code: 2}
	}
	fmt.Fprintf(cmd.OutOrStdout(), "%s saved to %s (%s)\n", label, path, backend)
	return nil
}

var setAzureRegionCmd = &cobra.Command{
	Use:   "set-azure-region <REGION>",
	Short: "Save the Azure region (empty clears it)",
	Args:  cobra.ExactArgs(1),
	RunE: func(cmd *cobra.Command, args []string) error {
		path, err := config.SetAzureRegion(args[0])
		if err != nil {
			fmt.Fprintln(cmd.ErrOrStderr(), "whatever:", err)
			return &exitError{code: 2}
		}
		fmt.Fprintln(cmd.OutOrStdout(), "Azure region saved to", path)
		return nil
	},
}

var setLanguageCmd = &cobra.Command{
	Use:   "set-language <CODE>",
	Short: "Set the quote translation language",
	Args:  cobra.ExactArgs(1),
	RunE: func(cmd *cobra.Command, args []string) error {
		if !translation.Valid(args[0]) {
			fmt.Fprintf(cmd.ErrOrStderr(), "whatever: unsupported language %q\navailable: %s\n",
				args[0], strings.Join(translation.Codes(), ", "))
			return &exitError{code: 2}
		}
		path, err := config.SetLanguage(args[0])
		if err != nil {
			fmt.Fprintln(cmd.ErrOrStderr(), "whatever:", err)
			return &exitError{code: 2}
		}
		fmt.Fprintf(cmd.OutOrStdout(), "translation language set to %s (%s)\n", args[0], path)
		return nil
	},
}

var showCmd = &cobra.Command{
	Use:   "show",
	Short: "Show the config path, credential state, region and language",
	Args:  cobra.NoArgs,
	RunE: func(cmd *cobra.Command, _ []string) error {
		cfg, err := config.Load()
		if err != nil {
			fmt.Fprintln(cmd.ErrOrStderr(), "whatever:", err)
			return &exitError{code: 2}
		}
		out := cmd.OutOrStdout()
		fmt.Fprintln(out, "config:", cfg.Path)
		fmt.Fprintln(out, "api key:", credentialState(cfg.APIKey, cfg.APIKeyBackend))
		fmt.Fprintln(out, "azure key:", credentialState(cfg.AzureKey, cfg.AzureKeyBackend))

		region := cfg.AzureRegion
		if region == "" {
			region = "(global)"
		}
		fmt.Fprintln(out, "azure region:", region)
		fmt.Fprintln(out, "translation language:", cfg.TargetLanguage)
		return nil
	},
}

// credentialState reports set/unset plus the effective backend, never a value.
func credentialState(value string, backend config.Backend) string {
	if value == "" {
		return "not set"
	}
	return "set (" + string(backend) + ")"
}

var versionCmd = &cobra.Command{
	Use:   "version",
	Short: "Print the version",
	Args:  cobra.NoArgs,
	RunE: func(cmd *cobra.Command, _ []string) error {
		fmt.Fprintln(cmd.OutOrStdout(), "whatever", Version)
		return nil
	},
}

func init() {
	configCmd.AddCommand(setKeyCmd, setAzureKeyCmd, setAzureRegionCmd, setLanguageCmd, showCmd)
	rootCmd.AddCommand(configCmd, versionCmd)
}
