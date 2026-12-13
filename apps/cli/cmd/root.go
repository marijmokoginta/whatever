package cmd

import (
	"context"
	"errors"
	"fmt"
	"os"
	"strings"
	"time"

	"github.com/spf13/cobra"
	"golang.org/x/term"

	"github.com/m2code/whatever/apps/cli/internal/cache"
	"github.com/m2code/whatever/apps/cli/internal/config"
	"github.com/m2code/whatever/apps/cli/internal/mood"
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
	flagMood      string
)

// Terminal seams. cmd is the only place that decides TTY-ness; tests override
// these so they never read os.Stdin or start a real tea program.
var (
	stdinIsTTY  = func() bool { return term.IsTerminal(int(os.Stdin.Fd())) }
	stdoutIsTTY = func() bool { return term.IsTerminal(int(os.Stdout.Fd())) }
	stderrIsTTY = func() bool { return term.IsTerminal(int(os.Stderr.Fd())) }

	selectMood = mood.RunSelector

	newProvider = func(key, userAgent string) service.Provider {
		return provider.New(key, userAgent)
	}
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
	f.StringVar(&flagMood, "mood", "", "mood preset ("+strings.Join(mood.IDs(), ", ")+")")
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

	// The mood picker runs before anything is printed so a quit leaves a clean
	// screen, and only on a usable TTY: pipes never wait for input.
	inset := ui.Inset{}
	if layoutAllowed() {
		inset = ui.InsetFor(terminalWidth(), terminalHeight())
	}

	selected := mood.Default
	if id := strings.ToLower(strings.TrimSpace(flagMood)); id != "" {
		m, ok := mood.ByID(id)
		if !ok {
			fmt.Fprintf(errw, "whatever: unsupported mood %q\navailable: %s\n",
				id, strings.Join(mood.IDs(), ", "))
			return &exitError{code: 2}
		}
		selected = m
	} else if interactiveTTY() {
		m, ok, err := selectMood(os.Stdin, os.Stdout, colorAllowed(), inset.Top, inset.Left)
		switch {
		case err != nil:
			// A broken picker must not block the quote: warn and keep the default.
			fmt.Fprintln(errw, "whatever: mood selector:", err)
		case !ok:
			return nil
		default:
			selected = m
		}
	}
	theme := mood.ThemeFor(selected.ID)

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
	svc := service.New(newProvider(cfg.APIKey, "whatever-cli/"+Version), store).
		WithCategories(selected.Categories).
		WithTranslation(translation.New(), cfg.AzureKey, cfg.AzureRegion, cfg.TargetLanguage)

	ctx, cancel := context.WithTimeout(context.Background(), flagTimeout)
	defer cancel()

	// Only animate when the request will actually hit the network.
	stop := func() {}
	if !noKey && !flagOffline && spinnerAllowed() {
		stop = ui.StartLoading(errw, selected.LoadingCopy, theme.Accent)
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
		Inset:       inset,
		Theme:       theme,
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

// interactiveTTY is true only when the mood picker can run and be seen.
func interactiveTTY() bool {
	return !flagPlain && !termIsDumb() && stdinIsTTY() && stdoutIsTTY()
}

func colorAllowed() bool {
	return ansiAllowed() && !flagPlain && stdoutIsTTY()
}

// layoutAllowed turns the inset on only for a real terminal.
func layoutAllowed() bool {
	return !flagPlain && !termIsDumb() && stdoutIsTTY()
}

func spinnerAllowed() bool {
	return ansiAllowed() && !flagPlain && !flagNoSpinner && stderrIsTTY()
}

func terminalWidth() int {
	if w, _, err := term.GetSize(int(os.Stdout.Fd())); err == nil {
		return w
	}
	return 80
}

func terminalHeight() int {
	if _, h, err := term.GetSize(int(os.Stdout.Fd())); err == nil {
		return h
	}
	return 0
}
