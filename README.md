<div align="center">

# @home

My dotfiles and workstation setup managed with [mise](https://mise.jdx.dev/dotfiles.html).

</div>

## New Mac

Install Apple's command line tools with `xcode-select --install`, then download, review, and run the setup script.

```sh
curl -fsSLo /tmp/home-setup.sh https://raw.githubusercontent.com/matoous/home/main/setup.sh
bash /tmp/home-setup.sh
```

The script installs standalone `mise` if needed, clones the public repo over HTTPS, and runs bootstrap. Bootstrap installs native packages and desktop apps, links dotfiles, installs development tools, and updates Fish plugins. GitHub sign-in, SSH keys, and device preferences can be configured separately.

With mise 2026.10.23 or newer installed, run:

```sh
mkdir -p "$HOME/code/github.com/matoous"
mise bootstrap --from https://github.com/matoous/home.git \
  --from-dir "$HOME/code/github.com/matoous/home"
```

The path above is the default. Pass a different directory as the first argument to `setup.sh`, or set `--from-dir` when calling mise directly. Mise resolves dotfile sources relative to the checkout.

### Fish login shell

```sh
fish_path="$(mise bootstrap packages where brew:fish)/bin/fish"
grep -Fxq "$fish_path" /etc/shells || echo "$fish_path" | sudo tee -a /etc/shells
chsh -s "$fish_path"
```

Open a new terminal to start Fish.

## Maintenance

Run Git commands from your checkout. Mise only links tracked files from its directory mappings, so stage new dotfile sources before applying them.

| Command | What it does |
| --- | --- |
| `mise -C "$HOME" dot apply --dry-run` | Preview changes to managed files. |
| `mise -C "$HOME" dot apply` | Apply the dotfiles and Codex preferences. |
| `mise -C "$HOME" install --locked` | Install developer tools at their locked versions. |
| `mise -C "$HOME" bootstrap packages apply` | Install missing native packages and apps. |
| `mise -C "$HOME" bootstrap packages upgrade` | Update installed native packages and apps. |
| `mise upgrade --global` | Upgrade global developer tools and refresh their lockfile. |
| `mise -C "$HOME" bootstrap --dry-run` | Preview the full setup. |

Commit tool changes with the corresponding `mise.lock` and generated `.mise/locks/` files. For an optional tool environment, select `embedded` or `beam`.

```sh
mise -E embedded -C "$HOME" bootstrap --only packages,tools
mise -E beam -C "$HOME" bootstrap --only tools
mise -E embedded,beam lock --global --platform macos-arm64 --bump
```

## Local configuration

- Mise reads `~/.config/mise/config.local.toml` alongside the shared config. Use it for local environment variables, additional dotfile links, or device-specific bootstrap settings.
- Git reads the optional `~/.config/gitconfig.local`. Configure your identity, signing key, and any URL rewrites there.
- Mise merges portable defaults from `dotfiles/codex/config.toml`, plugin preferences from `dotfiles/codex/plugins.toml`, and the private work overlay when configured. Run `mise run codex:config` to reapply those settings to the writable `~/.codex/config.toml` (mode `0600`). Edit tracked values in their source files. Keep account credentials, project trust, and machine-local settings out of Git.
- Mitos runtime links for source builds belong in the local config directory. pgcli credentials and history stay local as well.

Run `mise run codex:setup` to link shared skills, install missing plugins, apply their preferences, and set up Rex for Codex when the Rex CLI is on PATH. On a new machine, use `codex login` and sign into any connected services you use.

The shared skills live in [skills/](skills/). Bootstrap and `mise run skills` link each directory directly under `~/.agents/skills/`. Edit the repository copies and invoke skills by name, such as `$swarm`. The [conventional-commit skill](skills/conventional-commit/) is a locally maintained copy from [GitHub Awesome Copilot](https://github.com/github/awesome-copilot).

Bootstrap also runs `mise run rex:setup`, which installs the skill and hooks using the Rex CLI. If you install Rex later, run that task once. The Rex Community MCP is configured in the shared Codex defaults and has its own sign-in.

The Rex config provides `rex do dev`, `rex do ask`, `rex do diff`, `rex do test`, and `rex do run`. Mitos also uses the Rex `ask` action for `:ask` in a Rex terminal. After editing either config, reload it with `rex config reload` or Mitos's `:config-reload`.

**Open Codex Session…** (`rex do open_codex_session`) lists saved sessions for the current pane’s directory in Rex’s command palette. Filter the list or choose **Search messages…** to search their transcripts. Selecting a result opens and focuses a Codex tab.

With Rex Server 1.0 or newer, use **Open Project…** to open a directory from zoxide in the Dev layout. **Open Worktree…** lists the Git worktrees for the current and recent repositories. Both reuse the Dev session for the selected directory when it is open.

**Toggle Scratch Terminal** hides or restores a floating Fish shell for the current Rex session. **Open Output in Mitos** opens the focused pane’s scrollback as an unsaved buffer.

**Run…** looks from the pane’s directory up to the Git root for npm scripts, named targets in the main Makefile, Just recipes, and runnable files in those directories and their `bin/` and `scripts/` folders. **Run Tests…** filters the list to test commands. Both let you enter a Fish command and keep the output in a split.

To set up Rex themes, run **Import Warm Burnout Dark** or **Import Warm Burnout Light** from the command palette. Both actions use the Ghostty palettes linked by mise.
