# Claude Instructions for this repo

## Repository overview

Arch Linux dotfiles managed with [dotbot](https://github.com/anishathalye/dotbot), layered on top of dotfiles-base.

- Expects dotfiles-base cloned next to it at `../base` (override with `DOTFILES_BASE`); `./install` clones it if missing
- One subfolder per machine with a matching `<machine>.yaml` at the repo root:
  - `archbook/` + `archbook.yaml`
  - `imacarch-pro/` + `imacarch-pro.yaml`
- `./install <machine>` installs base, then that machine
- To add a new machine: create a `<name>/` folder and a `<name>.yaml`; the install script picks it up automatically
- Machine scripts find the repo with `${0:A:h:h:h}` (the archlinux repo root)

## Commits

- Never add `Co-Authored-By` or any Claude attribution lines to commit messages.

## Conventions

- No emojis in code unless explicitly requested
- No explanatory comments unless asked
- Follow existing patterns; keep changes minimal and focused
- `dotbot/` is a git submodule (vendored tool); never modify its contents
- Dotbot yaml: 2-space indentation; shell script paths are relative to the repo root (e.g. `archbook/1.Scripts/foo.zsh`)
