fish_add_path --global --path ~/.kx/bin ~/.local/bin ~/.duckdb/cli/latest ~/.config/bin /opt/homebrew/opt/openjdk@17/bin
set -gx EDITOR (command -s nvim)
set -gx STARSHIP_CONFIG ~/.config/starship/starship.toml
set -gx KX_UPLOAD_TELEMETRY NO

test -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish
and source /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish
# opam's init.fish prepends its bin dir unconditionally; skip when already set up
# (tmux panes inherit OPAM_SWITCH_PREFIX) so re-sourcing doesn't grow PATH
if not set -q OPAM_SWITCH_PREFIX; and test -r ~/.opam/opam-init/init.fish
    source ~/.opam/opam-init/init.fish >/dev/null 2>&1
end

# Machine-local settings; not tracked in the dotfiles repo
test -r ~/.config/fish/local.fish
and source ~/.config/fish/local.fish

status is-interactive; or return

set -g fish_greeting
# Syntax colors from themes/Vague.theme, set as globals so they shadow fish_variables
fish_config theme choose Vague

# vi mode; fish draws the cursor itself (fish_vi_cursor): blinking block in
# insert, normal and visual mode; underscore while replacing one character
set -g fish_key_bindings fish_vi_key_bindings
set -g fish_cursor_default block blink
set -g fish_cursor_insert block blink
set -g fish_cursor_replace_one underscore blink
set -g fish_cursor_visual block blink

# Prompt, jumping, fuzzy finding (direnv is hooked by Homebrew's vendor_conf.d)
starship init fish | source
zoxide init fish | source
fzf --fish | source

# Abbreviations expand in place, so history keeps the real command. They only apply to
# typed command lines: functions and scripts call nvim/eza directly.
abbr -a vi nvim
abbr -a ls eza -laF --group-directories-first
abbr -a gsw 'git branch -la | fzf --height 20% --border | xargs -I {} git switch {}'
abbr -a gsvi 'nvim (git status --porcelain | cut -c 4- | fzf --height 20% --border)'
abbr -a gfp 'git push -u origin (git branch --show-current)'
abbr -a reload exec fish

# Ghostty shell integration in shells Ghostty doesn't spawn itself (tmux panes):
# titles, cwd reporting, prompt marks. It leaves the cursor to fish_vi_cursor.
if set -q GHOSTTY_RESOURCES_DIR
    source $GHOSTTY_RESOURCES_DIR/shell-integration/fish/vendor_conf.d/ghostty-shell-integration.fish
end
