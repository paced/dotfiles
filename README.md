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
still using the same scripts on your `PATH`.

This is also how you'd install agents/skills, as I recommend keeping them separate.

These scripts run after the generic scripts in a loop. Failures "higher up" will end the script
early. Note that repos should be separated by _profile_, and rarely by machine.

## Getting Started

Install manually:

- [Prezto](https://github.com/sorin-ionescu/prezto)
- [Proto (by Moonrepo)](https://moonrepo.dev/proto)
- (macOS only) [Homebrew](https://brew.sh/)

Then run (omitting if you're me/`paced` or replacing `DOTFILES_REPO` as needed):

```sh
git clone github.com/paced/dotfiles /tmp/dotfiles
DOTFILES_REPO=https://github.com/paced/dotfiles.git sh /tmp/dotfiles/meta/scripts/clone.sh
```

Copy `~/.dotfiles/.dotconfig.example.yaml` to `~/.dotfiles/.dotconfig.yaml`, modify it as-needed,
then run `./meta/scripts/link.sh`.

If you use Ghostty over SSH, run for every remote server in your configuration:

```sh
infocmp -x xterm-ghostty | ssh YOUR-SERVER -- tic -x -
```

Any SSH keys or configs need to be handled manually since it's not secure to store them in VCS.

### Subsequent Runs

```sh
upgrade
```
