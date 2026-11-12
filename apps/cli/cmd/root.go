package cmd

import (
	"context"
	"errors"
	"fmt"
	"os"
	"time"

	"github.com/spf13/cobra"
	"golang.org/x/term"

	"github.com/m2code/whatever/apps/cli/internal/cache"
	"github.com/m2code/whatever/apps/cli/internal/config"
	"github.com/m2code/whatever/apps/cli/internal/provider"
	"github.com/m2code/whatever/apps/cli/internal/service"
	"github.com/m2code/whatever/apps/cli/internal/translation"
	"github.com/m2code/whatever/apps/cli/internal/ui"
)

// Version is the CLI version, also embedded in the User-Agent.
const Version = "0.1.0"

var (
	flagOffline   bool
	flagPlain     bool
	flagNoSpinner bool
	flagDB        string
	flagTimeout   time.Duration
)

var rootCmd = &cobra.Command{
	Use:           "whatever",
	Short:         "Life happens. Whatever.",
	Args:          cobra.NoArgs,
	SilenceUsage:  true,
	SilenceErrors: true,
	RunE:          runQuote,
}

func init() {
	f := rootCmd.Flags()
	f.BoolVar(&flagOffline, "offline", false, "skip the network and read only the cache")
	f.BoolVar(&flagPlain, "plain", false, "plain output, no color, ASCII punctuation")
	f.BoolVar(&flagNoSpinner, "no-spinner", false, "hide the loading spinner")
	f.StringVar(&flagDB, "db", "", "override the cache database path")
	f.DurationVar(&flagTimeout, "timeout", 8*time.Second, "network timeout")
}

// Execute runs the CLI and returns the process exit code.
func Execute() int {
	if err := rootCmd.Execute(); err != nil {
		var ee *exitError
		if errors.As(err, &ee) {
			return ee.code
		}
		fmt.Fprintln(os.Stderr, "whatever:", err)
		return 1
	}
	return 0
}

// exitError carries a code whose message was already printed.
type exitError struct{ code int }

func (e *exitError) Error() string { return fmt.Sprintf("exit %d", e.code) }

func runQuote(cmd *cobra.Command, _ []string) error {
	out := cmd.OutOrStdout()
	errw := cmd.ErrOrStderr()

	cfg, cfgErr := config.Load()
	if cfgErr != nil {
		fmt.Fprintln(errw, "whatever: config:", cfgErr)
	}

	dbPath := flagDB
	if dbPath == "" {
		p, err := config.DBPath()
		if err != nil {
			fmt.Fprintln(errw, "whatever: config:", err)
			return &exitError{code: 2}
		}
		dbPath = p
	}
	store, err := cache.Open(dbPath)
	if err != nil {
		fmt.Fprintln(errw, "whatever: cannot open cache:", err)
		return &exitError{code: 1}
	}
	defer store.Close()

	noKey := cfg.APIKey == ""
	if noKey {
		fmt.Fprintln(errw, "whatever: no API key. Run `whatever config set-key <KEY>` or set WHATEVER_API_KEY.")
	}

	// Translation is always wired so cached translations render without a key;
	// a missing key only skips the network request.
	svc := service.New(provider.New(cfg.APIKey, "whatever-cli/"+Version), store).
		WithTranslation(translation.New(), cfg.AzureKey, cfg.AzureRegion, cfg.TargetLanguage)

	ctx, cancel := context.WithTimeout(context.Background(), flagTimeout)
	defer cancel()

	// Only animate when the request will actually hit the network.
	stop := func() {}
	if !noKey && !flagOffline && spinnerAllowed() {
		stop = ui.StartSpinner(errw, "Finding the words you might need...")
	}
	res, err := svc.Next(ctx, flagOffline || noKey)
	stop()

	if err != nil {
		if res.ProviderErr != nil {
			fmt.Fprintln(errw, "whatever:", res.ProviderErr)
		}
		fmt.Fprintln(errw, "whatever: no cached quotes yet.")
		if noKey || cfgErr != nil {
			return &exitError{code: 2}
		}
		return &exitError{code: 1}
	}

	if res.ProviderErr != nil {
		fmt.Fprintln(errw, "whatever:", res.ProviderErr)
		fmt.Fprintln(errw, "whatever: showing a cached quote.")
	}

	if err := ui.Render(out, res.Quote, ui.Options{
		Color:       colorAllowed(),
		ASCII:       termIsDumb() || flagPlain,
		Width:       terminalWidth(),
		Translation: res.Translation,
	}); err != nil {
		fmt.Fprintln(errw, "whatever:", err)
		return &exitError{code: 1}
	}
	return nil
}

func termIsDumb() bool { return os.Getenv("TERM") == "dumb" }

func ansiAllowed() bool {
	return !termIsDumb() && os.Getenv("NO_COLOR") == ""
}

func colorAllowed() bool {
	return ansiAllowed() && !flagPlain && term.IsTerminal(int(os.Stdout.Fd()))
}

func spinnerAllowed() bool {
	return ansiAllowed() && !flagPlain && !flagNoSpinner && term.IsTerminal(int(os.Stderr.Fd()))
}

func terminalWidth() int {
	if w, _, err := term.GetSize(int(os.Stdout.Fd())); err == nil {
		return w
	}
	return 80
}
