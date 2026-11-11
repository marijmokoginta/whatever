package cmd

import (
	"fmt"

	"github.com/spf13/cobra"

	"github.com/m2code/whatever/apps/cli/internal/config"
)

var configCmd = &cobra.Command{
	Use:   "config",
	Short: "Manage CLI configuration",
}

var setKeyCmd = &cobra.Command{
	Use:   "set-key <KEY>",
	Short: "Save the API Ninjas key to config.toml (0600)",
	Args:  cobra.ExactArgs(1),
	RunE: func(cmd *cobra.Command, args []string) error {
		path, err := config.SetKey(args[0])
		if err != nil {
			fmt.Fprintln(cmd.ErrOrStderr(), "whatever:", err)
			return &exitError{code: 2}
		}
		fmt.Fprintln(cmd.OutOrStdout(), "API key saved to", path)
		return nil
	},
}

var showCmd = &cobra.Command{
	Use:   "show",
	Short: "Show the config path and whether a key is set",
	Args:  cobra.NoArgs,
	RunE: func(cmd *cobra.Command, _ []string) error {
		cfg, err := config.Load()
		if err != nil {
			fmt.Fprintln(cmd.ErrOrStderr(), "whatever:", err)
			return &exitError{code: 2}
		}
		out := cmd.OutOrStdout()
		fmt.Fprintln(out, "config:", cfg.Path)
		if cfg.APIKey != "" {
			fmt.Fprintln(out, "api key: set")
		} else {
			fmt.Fprintln(out, "api key: not set")
		}
		return nil
	},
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
	configCmd.AddCommand(setKeyCmd, showCmd)
	rootCmd.AddCommand(configCmd, versionCmd)
}
