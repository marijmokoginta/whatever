package main

import (
	"os"

	"github.com/m2code/whatever/apps/cli/cmd"
)

func main() {
	os.Exit(cmd.Execute())
}
