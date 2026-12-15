# Dotfile AGENTS.md

## Rules

1. Anything that [link.sh](meta/scripts/link.sh) does must have a warning that
   [check.sh](meta/scripts/check.sh) will emit if `dots-link` has not been run to the best of your
   ability.
2. Dotfiles that are removed from this repo should be gracefully handled. When you do this, make
   sure you ask the user how they want to handle existing files: delete them, leave them alone, and
   so on.
3. Data loss is not acceptable; make sure you consider backups and logging where appropriate.
