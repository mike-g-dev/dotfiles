# tmux: assessment and roadmap

Brainstorm for `tmux/.config/tmux/tmux.conf` and `bin/.config/bin/ts`. Nothing here is applied yet; every snippet is a proposal.

> This file lives at the repo root on purpose: `stow */` only picks up directories, so a root-level file is never symlinked into `~`.

## Goals

| # | Goal | Source |
|---|------|--------|
| G1 | Sessions survive reboots (layouts, cwd, pane contents) | resurrect + continuum in the config today |
| G2 | One set of `C-h/j/k/l` keys moves between nvim splits and tmux panes | navigator block + nvim `nvim-tmux-navigation` |
| G3 | Prefix `C-Space`, splits keep the cwd, vi copy mode, transparent status bar | current config |
| G4 | Fuzzy create-or-switch to a project session | `ts` |
| G5 | Tell local and remote sessions apart at a glance | new |
| G6 | Open `ts` from a key instead of typing it | new |
| G7 | Use as few plugins as possible to cover G1–G6 | new |

## 1. What the config does today

Observed on this machine: tmux **3.4** (Homebrew has **3.8a**), client `xterm-ghostty`, 24 sessions, server running since Dec 3, continuum saving every 15 min to `~/.local/share/tmux/resurrect/`.

### Findings

| Sev | Finding | Evidence | Fix |
|-----|---------|----------|-----|
| High | **No truecolor.** Ghostty's client features are `bpaste,ccolour,clipboard,cstyle,focus,title` with no `RGB`. With `default-terminal screen-256color`, tmux downsamples nvim's `termguicolors` themes to 256 colors. | `tmux display -p '#{client_termfeatures}'` | `tmux-256color` + `terminal-features ...:RGB` (§5) |
| High | **500 ms Esc delay** in nvim. `escape-time` is still the 3.4 default. | `tmux show -sv escape-time` → `500` | `set -sg escape-time 10` |
| High | **Plugins won't install on a fresh clone.** The plugins are committed as gitlinks (mode `160000`), but the repo has no `.gitmodules`. `git submodule status` fails with *"no submodule mapping found"* (the alacritty themes have the same problem). | `git ls-files -s tmux/.config/tmux/plugins` | §4 |
| Med | **TPM lives in two places.** `run '~/.tmux/plugins/tpm/tpm'` loads a TPM that sits outside the repo (`~/.tmux/plugins/tpm`). TPM sees the XDG config and installs plugins into `~/.config/tmux/plugins`, so the repo's own `plugins/tpm` copy is never used. | `ls ~/.tmux/plugins` | Drop TPM (§4) |
| Med | **Navigator bindings defined twice.** The hand-written `is_vim` block is overwritten by `vim-tmux-navigator` at load time: the live `C-h` binding uses the plugin's regex (`l?n?vim`) and `C-\` exists only because of the plugin. | `tmux list-keys -T root` | Keep one (§4) |
| Med | **`C-Space` is bound twice.** It is the tmux prefix and also `next` in `nvim-tmux-navigation.lua`. nvim only sees it when you press the prefix twice (`send-prefix`), which then cycles nvim panes. | `nvim/.../nvim-tmux-navigation.lua` | Remove `next` from the nvim config |
| Med | `ts` bugs | §3.1 | §3.2 |
| Low | `tmux-themepack` is checked out but not used (commit `ec21c79` removed the theme). | `plugins/` | Delete the submodule |
| Low | `.gitignore` has a typo, `tmux/.config/tmuc/plugins/`, so it ignores nothing. | `.gitignore` | Fix or delete the line |
| Low | `history-limit 2000`, `base-index 0`, `detach-on-destroy on`: killing a session detaches you even though 23 others are running. | `tmux show -g` | §5 |
| Low | `set-clipboard external` blocks OSC 52 coming from *inside* panes, so `y` in a remote tmux or remote nvim never reaches the Mac clipboard. | `tmux show -gv set-clipboard` | `set -g set-clipboard on` |
| Info | continuum's autosave works by hooking `status-right` (`#(…continuum_save.sh)`). If `status-right` is set after the plugin loads, autosave stops without any warning. | `tmux show -gv status-right` | Set status options before loading the plugins |

## 2. G5: telling local and remote apart

### What can be confused

```mermaid
flowchart LR
  G[Ghostty] --> L[local tmux<br/>prefix C-Space]
  L --> P1[pane: zsh local]
  L --> P2[pane: ssh NS-GPU]
  P2 --> R[remote tmux<br/>default prefix C-b]
  R --> RP[remote panes]
```

There are three separate cases, and each needs its own signal:

1. **A local pane running plain `ssh`.** It looks like any other shell. Starship prints `user@host` locally as well, so the prompt doesn't help.
2. **Nested tmux** (remote tmux inside a local pane). You get two status bars, and it's unclear which one receives the prefix. `C-h/j/k/l` are always caught by the local tmux, because `is_vim` sees `ssh` rather than `nvim`.
3. **Picking a session.** `ts` and `choose-tree` list only local directories and sessions. Remote hosts don't appear.

### Options

| Layer | Technique | Cost | Covers |
|-------|-----------|------|--------|
| A. Session tag | `ts` (or sesh) opens remote sessions and sets a user option `@remote <host>`. `status-left` shows a red host badge whenever it is set. | ~5 lines | 3, partly 1 |
| B. Pane signal | Formats keyed on `#{pane_current_command}==ssh`: red active border, a marker in the window list, and an optional pane-border label with the host. | ~6 lines, native | 1 |
| C. Remote config | Remote tmux sources `remote.conf` when `$SSH_CONNECTION` is set: status bar at the other edge, a different color, `#h` shown. | One file shipped to each host | 2 |
| D. Nested key routing | (i) different remote prefix; (ii) double-tap the prefix (`bind C-Space send-prefix` already works); (iii) a samoshkin-style **F12 toggle** that turns the local tmux "off" so every key goes to the remote one. | 0–12 lines | 2 |
| E. Prompt | Starship `hostname.ssh_only = true` with a loud style. Only helps on hosts that run starship. | Config only | 1 |
| F. Terminal-native | iTerm2 `tmux -CC` control mode turns remote tmux windows into native tabs. iTerm2 is installed but isn't the daily terminal. | Change of workflow | 2 |

**Recommendation:** A + B + C + D(iii). All of it is native tmux, with no plugins.

### A. Session tag (local `tmux.conf`)

```tmux
# Red badge for sessions opened by `ts` on an SSH host
set -g status-left '#{?@remote,#[bg=red#,fg=black#,bold] ⇄ #{@remote} #[default] ,}#[fg=purple]#S '
```

`#,` escapes the commas inside `#{?…}`. The tag is set by `ts` (§3.2) or by a sesh `startup_command`, so the badge follows the session no matter what it is named.

### B. Pane signal (local `tmux.conf`)

```tmux
# Active border turns red on an ssh pane
set -g pane-active-border-style '#{?#{==:#{pane_current_command},ssh},fg=red,fg=green}'

# Window list marks windows whose active pane is ssh
setw -g window-status-format         ' #I:#W#{?#{==:#{pane_current_command},ssh}, ⇄,} '
setw -g window-status-current-format ' #I:#W#{?#{==:#{pane_current_command},ssh}, ⇄,} '

# Optional: label every pane. Costs one row per pane.
set -g pane-border-status top
set -g pane-border-format '#{?#{==:#{pane_current_command},ssh},#[fg=red#,bold] ⇄ #(~/.config/bin/tmux-ssh-host #{pane_tty}) ,#[fg=colour244] #{b:pane_current_path} }'
```

Don't rely on `pane_title` for the host. It defaults to the **local** hostname, and Ubuntu's stock bashrc only sets the title when TERM is `xterm*`, which isn't the case inside tmux. Read the destination from the process table instead:

```bash
#!/usr/bin/env bash
# bin/.config/bin/tmux-ssh-host <pane_tty>: print the ssh destination of the pane's foreground ssh.
ps -t "$1" -o stat=,args= | awk -v takes='BbcDEeFIiJLlmOoPpQRSWw' '
  $1 ~ /\+/ && $2 ~ /(^|\/)ssh$/ {
    for (i = 3; i <= NF; i++) {
      if ($i ~ /^-/) { if (index(takes, substr($i, length($i)))) i++; continue }
      print $i; exit
    }
  }'
```

`#()` results are cached and refreshed every `status-interval`, so the process-table lookup runs at most once per interval per pane. Untested sketch: `-o` option values that end in a flag letter (`-oFoo=bar`) could be skipped incorrectly.

### C. Remote config

Add this to the shared `tmux.conf` so the same file works on every host:

```tmux
if-shell '[ -n "$SSH_CONNECTION" ]' 'source-file ~/.config/tmux/remote.conf'
```

`tmux/.config/tmux/remote.conf`:

```tmux
set -g status-position top                 # local bar stays at the bottom: the two never merge visually
set -g status-style 'bg=colour52,fg=white' # dark red, deliberately not transparent
set -g status-left '#[bold] #h #[default]#S '
set -g status-right '%H:%M'
```

Getting it onto the hosts: clone the dotfiles and run `stow tmux`, or `scp` the two files. Both work for the three Azure hosts in `~/.ssh/config`.

### D(iii). Nested key routing: F12 "off" mode (local `tmux.conf`)

```tmux
bind -T root F12 \
  set prefix None \; \
  set key-table off \; \
  set status-style 'fg=colour240,bg=default' \; \
  if -F '#{pane_in_mode}' 'send-keys -X cancel' \; \
  refresh-client -S
bind -T off F12 \
  set -u prefix \; \
  set -u key-table \; \
  set -u status-style \; \
  refresh-client -S
```

The bare `set` changes only the current session, and `set -u` drops back to the globals. While local is off, the remote tmux receives `C-Space` and `C-h/j/k/l` directly, so with this in place the remote can use the same prefix. Add `#{?#{==:#{client_key_table},off},#[reverse] OFF #[default],}` to `status-right`, ahead of the continuum interpolation, so the state is visible. On a MacBook F12 may need `fn`; `prefix T` to enter and a bare key in the `off` table to leave also works.

The alternative is putting `ssh` in the `is_vim` regex, so `C-h/j/k/l` are always forwarded to ssh panes. The downside is that you then can't leave an ssh pane with `C-h`. Only worth it if the remote runs the same navigator setup.

### Persistence of remote sessions

```tmux
set -g @resurrect-processes 'ssh'
```

resurrect then restores panes that were running `ssh …` with their saved arguments. Combined with `ssh -t HOST 'tmux new -A -s main'`, a local reboot reconnects and re-attaches the remote tmux. The remote tmux is what keeps GPU jobs alive across disconnects; local resurrect only restores the connection.

## 3. G4/G6: `ts`

### 3.1 Problems in the current script

| Problem | Effect |
|---------|--------|
| `find ~ …` at depth 1 | The 61 top-level dirs in `~` (`Library`, `.cache`, …) bury the project roots |
| Unquoted `$selected` / `$TMUX` | Breaks on paths with spaces; `[ -z $selected ]` errors |
| `has-session -t $name` | Target lookup falls back to **prefix matching**, so `c` can match `c-rpc`. Use `-t "=$name"` |
| `basename` used as-is | tmux rewrites `.` and `:` in names to `_`, so for `foo.rs` the later lookups miss |
| Same basename under two roots | Both map to one session |
| Lists directories only | Running sessions restored by continuum and SSH hosts can't be picked (G5) |

### 3.2 Keeping `ts` (sketch)

No new dependencies: `fd` is not installed, and fzf is 0.48.1, which predates `--tmux` (0.53).

```bash
#!/usr/bin/env bash
# ts: pick a running session, a project dir, or an SSH host; create the session if needed.
set -euo pipefail
roots=("$HOME/oss" "$HOME/random" "$HOME/projects")

candidates() {
  tmux list-sessions -F '#{?@remote,remote,session}	#{session_name}' 2>/dev/null || true
  find "${roots[@]}" -mindepth 1 -maxdepth 1 -type d -not -name '.*' 2>/dev/null | sed 's/^/dir\t/'
  awk 'tolower($1)=="host" { for (i=2;i<=NF;i++) if ($i !~ /[*?!]/) print "host\t" $i }' ~/.ssh/config 2>/dev/null || true
}

pick=$(candidates | fzf --delimiter='\t' --tabstop=8 --prompt='ts> ') || exit 0
IFS=$'\t' read -r kind target <<<"$pick"

case $kind in
  session|remote) name=$target ;;
  dir)  name=$(basename "$target" | tr '.:' '__') ;;
  host) name=$(tr '.:' '__' <<<"$target") ;;
esac

if ! tmux has-session -t "=$name" 2>/dev/null; then
  case $kind in
    dir)  tmux new-session -d -s "$name" -c "$target" ;;
    host) tmux new-session -d -s "$name"
          tmux set-option -t "=$name" @remote "$target"
          tmux send-keys -t "=$name" "ssh -t $target 'tmux new -A -s main'" Enter ;;
  esac
fi

if [[ -n ${TMUX:-} ]]; then tmux switch-client -t "=$name"; else tmux attach -t "=$name"; fi
```

`ssh` is typed into a shell rather than run as the pane command, so a dropped connection leaves a local shell where you can reconnect instead of killing the session.

### 3.3 Key bindings

| Where | Binding | Notes |
|-------|---------|-------|
| Inside tmux | `bind f display-popup -E -w 60% -h 60% -T ' ts ' "$HOME/.config/bin/ts"` | Replaces the rarely used `find-window`. Popups work from 3.3 through 3.9; in 3.9 they become modal floating panes. |
| Inside tmux | `bind L run-shell 'tmux switch-client -l'` | Already the default; worth knowing with 24 sessions |
| zsh, outside tmux | widget below | `^F` is free in vi mode; fzf takes `^T`, `^R`, `Alt-C` |
| Ghostty `keybind = …=text:ts\r` | **Avoid** | Types into whatever has focus, including nvim |

```zsh
ts-widget() { zle push-input; BUFFER=ts; zle accept-line }
zle -N ts-widget
bindkey -M viins '^f' ts-widget
bindkey -M vicmd '^f' ts-widget
```

`~/.zshrc` is not tracked in this repo, so this snippet has no home in the dotfiles until a `zsh/` stow package exists.

### 3.4 Replacing `ts` with sesh

sesh ([joshmedeski/sesh](https://github.com/joshmedeski/sesh)) is a Go binary, not a tmux plugin, so it doesn't count against G7. It covers everything in §3.2 and more:

- running sessions + directories with frecency (v2.39 has a built-in store that imports zoxide history)
- `[[session]]` startup commands and `[[wildcard]]` patterns, e.g. `~/projects/*` → `nvim`
- [custom sources](https://github.com/joshmedeski/sesh/blob/main/docs/guide/custom-sources.md) (v2.37) with an official **SSH hosts** recipe (`startup_command = "ssh {}"`, `preview_command = "ssh -G {}"`) and per-source icons, which covers the picker side of G5
- `sesh last`, git-root naming, worktree sessions, a built-in picker (no fzf needed)

```tmux
bind f display-popup -E -w 60% -h 80% "sesh picker"
bind L run-shell "sesh last"
set -g detach-on-destroy off
```

Risk: it changes fast (v2.35 → v2.39 in December 2026), and v2.37 started rejecting configs with invalid `default_sources`. Pin the Homebrew version or accept breaking changes in the config.

Decision rule: if dirs + hosts + running sessions is all you need, keep the ~30-line `ts`. If you want per-project startup layouts or frecency, switch to sesh.

## 4. G7: minimal plugins

| Need | Today | Minimal | Plugins |
|------|-------|---------|---------|
| Plugin manager | TPM (copy outside the repo) + unused repo copy | **None.** Plugins are already vendored in the repo; `run-shell` them directly | 0 |
| G1 auto-save / auto-restore | resurrect + continuum | Keep both. continuum does the 15-min autosave and the restore on server start; doing that by hand means a launchd job or a `run-shell` loop | 2 |
| G2 nav | `vim-tmux-navigator` + dead duplicate block | Hand-written block only (add `C-\`) | 0 |
| Theme | themepack (unused) | Native `status-*` options; tmux 3.8 adds a `theme` option and theme colour names | 0 |
| G4/G6 | `ts` | `ts` or sesh (external binary) | 0 |
| G5 | none | Native formats + `remote.conf` | 0 |

**Result: 2 plugins, no manager.** The end of `tmux.conf` becomes:

```tmux
# vim-aware navigation (replaces christoomey/vim-tmux-navigator)
is_vim="ps -o state= -o comm= -t '#{pane_tty}' | grep -iqE '^[^TXZ ]+ +(\\S+\\/)?g?(view|l?n?vim?x?)(diff)?$'"
bind -n C-h  if-shell "$is_vim" 'send-keys C-h'  'select-pane -L'
bind -n C-j  if-shell "$is_vim" 'send-keys C-j'  'select-pane -D'
bind -n C-k  if-shell "$is_vim" 'send-keys C-k'  'select-pane -U'
bind -n C-l  if-shell "$is_vim" 'send-keys C-l'  'select-pane -R'
bind -n 'C-\' if-shell "$is_vim" 'send-keys C-\\' 'select-pane -l'

# persistence: status-right must be final before continuum loads
set -g @resurrect-capture-pane-contents 'on'
set -g @resurrect-processes 'ssh'
set -g @continuum-restore 'on'
run-shell ~/.config/tmux/plugins/tmux-resurrect/resurrect.tmux
run-shell ~/.config/tmux/plugins/tmux-continuum/continuum.tmux
```

Fixing the vendoring has to be a deliberate choice, because today's state works on this Mac and breaks everywhere else:

| Option | How | Trade-off |
|--------|-----|-----------|
| Real submodules | `git rm --cached` each gitlink, then `git submodule add <url> <path>`; clone with `--recursive` | Pinned and updatable; needs the clone flag |
| Plain vendored files | Remove the gitlinks and commit the files themselves | Zero bootstrap; updates are manual copies |
| Bootstrap on first run | `if "test ! -d ~/.config/tmux/plugins/tmux-resurrect" "run 'git clone …'"` | Needs network on first start; versions drift |

Either way: delete `tmux-themepack`, `tpm`, `vim-tmux-navigator` and `~/.tmux/`, and fix or drop the `.gitignore` line. The nvim side stays on `alexghergh/nvim-tmux-navigation`, minus `next = "<C-Space>"`.

## 5. Baseline settings (independent of the goals)

```tmux
set -g default-terminal "tmux-256color"                         # terminfo exists on this macOS and on modern Linux
set -as terminal-features ",xterm-ghostty:RGB,xterm-256color:RGB" # Ghostty + Alacritty (TERM=xterm-256color)
set -sg escape-time 10
set -g focus-events on                                          # nvim autoread / FocusGained
set -g history-limit 50000
set -g set-clipboard on                                         # forward OSC 52 from inner apps / remote tmux
set -g base-index 1
setw -g pane-base-index 1
set -g renumber-windows on
set -g detach-on-destroy off                                    # killing a session switches to another instead of detaching
bind m resize-pane -Z                                           # zoom doesn't need -r (repeat)
bind -T copy-mode-vi y send -X copy-selection-and-cancel        # optional: leave copy mode after yanking
```

Upgrading 3.4 → 3.8a: both versions use client protocol 8, so a 3.8 client still attaches to an old 3.4 server, but the server keeps running 3.4 until it is restarted. Save first (`prefix C-s`), `brew upgrade tmux`, `tmux kill-server`, start tmux again, and continuum restores. Tested on an isolated socket: under 3.8a a 3.4 resurrect save restores all sessions, windows, panes and split geometry; 3.8 saves layouts in its new JSON format, and those saves restore too. 3.8's built-in themes change the default colours. The config sets `status-fg` explicitly, but anything left at the defaults may look different; `set -g theme terminal` brings back the old palette. Changes that matter here:

- 3.6: pane scrollbars
- 3.7/3.8: scrollbar auto-hide, floating and modal panes, the `theme` option
- master (3.9, unreleased): popups become floating panes, copy mode can select command output via OSC 133, `side-status`

## 6. Open-source survey

### Session pickers and managers

| Project | Form | Strengths | Fit here |
|---------|------|-----------|----------|
| [sesh](https://github.com/joshmedeski/sesh) | Go CLI | Frecency, config sessions, custom sources (SSH/Tailscale/k8s recipes), `last`, worktrees, active development | Best match for G4+G5+G6; churn risk |
| [ThePrimeagen tmux-sessionizer](https://github.com/ThePrimeagen/.dotfiles) | bash | Where `ts` comes from | Already have it |
| [tms / jrmoulton tmux-sessionizer](https://github.com/jrmoulton/tmux-sessionizer) | Rust CLI (brew `tmux-sessionizer`) | Finds git repos recursively, worktrees as windows | If repos sit deeper than depth 1 |
| [tmux-sessionx](https://github.com/omerxx/tmux-sessionx) | TPM plugin | fzf popup with preview, rename/kill, zoxide | Adds a plugin, against G7 |
| [t-smart-tmux-session-manager](https://github.com/joshmedeski/t-smart-tmux-session-manager) | plugin | — | Replaced by sesh |
| [tmuxinator](https://github.com/tmuxinator/tmuxinator) / [tmuxp](https://github.com/tmux-python/tmuxp) / [smug](https://github.com/ivaaaan/smug) | Declarative YAML layouts | Reproducible window/pane layouts per project | Only if you want fixed layouts; sesh reads tmuxinator as a source |
| Built-in `choose-tree -Zs` (`prefix s`) | native | Zero dependencies, live preview; 3.9 adds `R` to rename | Fallback that already exists |

### Persistence

| Project | Notes |
|---------|-------|
| [tmux-resurrect](https://github.com/tmux-plugins/tmux-resurrect) | Save/restore layout, cwd, pane contents; restores the programs in `@resurrect-processes` (supports `ssh`, `~` matching, `->` overrides) |
| [tmux-continuum](https://github.com/tmux-plugins/tmux-continuum) | Autosave through a `status-right` hook, restore on server start |
| Declarative recreation (sesh/tmuxinator) | Reproducible, but loses scrollback and ad-hoc panes |

### vim ↔ tmux navigation

| Project | Notes |
|---------|-------|
| [christoomey/vim-tmux-navigator](https://github.com/christoomey/vim-tmux-navigator) | The canonical `is_vim` + `if-shell` approach; its tmux half is ~10 lines you can inline |
| [alexghergh/nvim-tmux-navigation](https://github.com/alexghergh/nvim-tmux-navigation) | Current nvim side; Lua, `disable_when_zoomed` |
| [smart-splits.nvim](https://github.com/smart-splits-nvim/smart-splits.nvim) | Adds resizing; uses an `@pane-is-vim` pane option instead of `ps`. v3 moved backends to separate plugins (`backend-tmux`) and broke older integrations, so expect migration work |

### Remote and nested sessions

| Project / technique | Notes |
|---------------------|-------|
| [samoshkin/tmux-config](https://github.com/samoshkin/tmux-config) ([gist](https://gist.github.com/samoshkin/05e65f7f1c9b55d3fc7690b59d678734)) | Origin of the F12 "off" key table; [write-up](https://www.freecodecamp.org/news/tmux-in-practice-local-and-nested-remote-tmux-sessions-4f7ba5db8795) |
| [prefix+T passthrough variant](https://wada-dev.com/en/blog/tmux-nested-passthrough-toggle) | Same idea with a toggle that's easier to reach than F12 |
| [soyuka/tmux-current-pane-hostname](https://github.com/soyuka/tmux-current-pane-hostname) | Plugin that shows the ssh host of the current pane; §2B's `tmux-ssh-host` is the same idea without a plugin. [INFERENCE] maintenance status not checked |
| iTerm2 `tmux -CC` | Remote tmux windows as native tabs/splits; the strongest terminal-native answer, but means moving off Ghostty |
| [mosh](https://mosh.org) / [Eternal Terminal](https://eternalterminal.dev) | Connections that survive roaming and sleep; ET can launch `tmux` on connect. Complements remote tmux, doesn't replace it |
| Ghostty `shell-integration-features = ssh-env,ssh-terminfo` ([docs](https://ghostty.org/docs/features/ssh)) | Fixes `xterm-ghostty` TERM on hosts that lack it, but only for ssh started **outside** tmux. Inside tmux, TERM is tmux's own |
| Starship `hostname` module (`ssh_only = true`) | Loud prompt marker; `~/.config/starship/starship.toml` currently shows `$username@$hostname` everywhere and is **not tracked** in this repo (`starship/` is empty) |

### Status / themes (optional, against G7)

[catppuccin/tmux](https://github.com/catppuccin/tmux), [tokyo-night-tmux](https://github.com/janoamaral/tokyo-night-tmux), [minimal-tmux-status](https://github.com/niksingh710/minimal-tmux-status). Commit `e82a5f9` moved to a hand-rolled minimal theme, and §2's conditional formats need hand-written status strings anyway, so none of these are recommended.

## 7. Suggested order

1. Baseline (§5) and the upgrade to 3.8a: biggest gain for the effort (truecolor, no Esc lag).
2. G7 (§4): drop TPM, navigator and themepack; fix the vendoring. After this, a fresh clone works.
3. G6 + G4: the hardened `ts` plus `bind f` popup and the zsh widget.
4. G5 A+B locally; check by ssh-ing to `NS-GPU` in one pane.
5. G5 C+D: `remote.conf` on the three hosts, F12 toggle.
6. Re-evaluate sesh once the `ts` feature list starts growing (frecency, per-project startup).

## Open questions

- Do the GPU hosts already run tmux (for long jobs), or do you just ssh in? This decides whether C/D matter or only A/B.
- Remote prefix: same `C-Space` with the F12 toggle, or a different one (`C-a`)?
- Vendor plugins as real submodules or as plain files?
- Track `~/.zshrc` and `starship.toml` in the repo, so the `^F` widget and the SSH prompt marker are version-controlled?
