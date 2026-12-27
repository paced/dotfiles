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

Entries in `.dotconfig.yaml` may be Git URLs or absolute local directory paths. Local paths are
linked directly and are never cloned or fetched, which is useful for read-only repositories
materialised on the host (for example, private dotfiles mounted into a sandbox container).

This is also how you'd install agents/skills, as I recommend keeping them separate.

These scripts run after the generic scripts in a loop. Failures "higher up" will end the script
early. Note that repos should be separated by _profile_, and rarely by machine.

## Getting started

Install manually:

- [Prezto](https://github.com/sorin-ionescu/prezto)
- [Proto (by Moonrepo)](https://moonrepo.dev/proto)
- (macOS only) [Homebrew](https://brew.sh/)

Set up your SSH keys properly, including your SSH config for git.

> If you are planning to have multiple GitHub accounts on the same box, you need to have a new SSH
> key for each of your accounts. You will likely want to follow some rules to keep things
> consistent:
>
> 1. Don't allow github.com as a raw SSH host. This either means cloning repos that you do not own
>    needs to default to one of your other accounts or you need to clone with HTTPS. To make this
>    easier for your SSH agent, you should define a base account.
> 2. Use `gh-<short-account-slug>` as the host instead of `github.com`.
> 3. Set up different `.gitconfig`s in each of your projects subdirectories.
>
> I recommend doing this manually and not tracking it in this dotfiles system, even as a bespoke
> dotfiles repo; the chance of needing to change this or getting it wrong doesn't outweigh the
> modest benefit you might get.

Then run:

```sh
# if you're not me or if you're not using a multi-user account (not a devbox in my case):
git clone git@github.com:paced/dotfiles.git /tmp/dotfiles
# if you are using a multi-user account:
git clone gh-paced:paced/dotfiles.git /tmp/dotfiles
# next, if you're not me:
DOTFILES_REPO=<your-dots> bash '/tmp/dotfiles/meta/scripts/clone.sh'
# otherwise:
bash '/tmp/dotfiles/meta/scripts/clone.sh'
cd ~/.dotfiles
cp .dotconfig.example.yaml .dotconfig.yaml
```

Edit `~/.dotfiles/.dotconfig.yaml` as-needed then run `./meta/scripts/link.sh`. Remember that you
can make changes and re-link later at a small cost of deleting some `*.bak.*` files.

If you use Ghostty over SSH, run for every remote server in your configuration:

```sh
infocmp -x xterm-ghostty | ssh YOUR-SERVER -- tic -x -
```

Any SSH keys or configs need to be handled manually since it's not secure to store them in VCS.

### Debian-specific

If you're on Debian `trixie` and are a server, you should install the backports to ensure you have
an OpenSSH server that accepts post-quantum SSH keys:

```sh
echo "deb http://deb.debian.org/debian trixie-backports main" | \
    sudo tee /etc/apt/sources.list.d/backports.list
sudo apt update
sudo apt install -ty trixie-backports openssh-server openssh-client
```

### Docker?

If you need it, install Docker manually yourself.

## Subsequent Runs

```sh
upgrade
```
