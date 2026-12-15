# Dotfiles

Personal dotfiles shared between all my boxes (including work) with config for divergences

## Introduction

### Why?

Not tracking dotfiles means:

- Configurations can drift and you don't get `git` history when you make changes, and;
- Preferences that may apply for all machines would need to be edited manually.

Automatic is better than manual.

### How does it work?

The main artifact other than my configurations are the `meta/scripts` scripts. All I need to
remember to do in order to use them is to link them after cloning.

These scripts also allow you to define other repos that are less generic (e.g., separating work
from personal use) in a `.gitignored` configuration file to customise your installation while
still using the same scripts on your `PATH`. Those work by copying the entire contents of that
repo to `meta/bespoke` (`.gitignored` and not linked) then running the executable script in the
new repo's `meta/scripts/` directory with the same names: `check.sh`, `clone.sh`, `link.sh`, and
`upgrade.sh`.

These scripts run after the generic scripts in a loop. Failures "higher up" will end the script
early. Note that repos should be separated by _profile_, and rarely by machine.

## Getting Started

### Requirements: Common

Install manually:

- [Prezto](https://github.com/sorin-ionescu/prezto)
- [Proto (by Moonrepo)](https://moonrepo.dev/proto)
- (macOS only) [Homebrew](https://brew.sh/)

Then run:

```sh
git clone github.com/paced/dotfiles /tmp/dotfiles
sh /tmp/dotfiles/meta/scripts/clone.sh
./meta/scripts/link.sh
```

If you use Ghostty over SSH, run for every remote server in your configuration:

```sh
infocmp -x xterm-ghostty | ssh YOUR-SERVER -- tic -x -
```

### Subsequent Runs

Run this every now and again (requires interactive by design):

```sh
upgrade
```
