#!/usr/bin/env bash
# Install the skill for the selected CLIs. Existing files are never replaced.
# Also asks once whether PR descriptions get a "Reviewed with tandem-review"
# line and records the answer in ~/.config/tandem-review/settings.
set -euo pipefail
SKILL_DIR=$(cd "$(dirname "$0")/.." && pwd -P)
SETTINGS="$HOME/.config/tandem-review/settings"

# choose <label> <default> [optional]: 0 = yes, 1 = no. On end of input it
# cancels the installation, or returns 2 when the question is optional.
choose() {
    local label="$1" default="$2" optional="${3:-}" answer
    printf '%s [%s]: ' "$label" "$default" >&2
    if ! IFS= read -r answer; then
        [ -z "$optional" ] || { echo >&2; return 2; }
        echo 'Installation cancelled.' >&2; exit 1
    fi
    answer=${answer:-$default}
    case "$answer" in y|Y|yes|YES) return 0 ;; n|N|no|NO) return 1 ;;
        *) echo 'Please answer y or n.' >&2; choose "$label" "$default" "$optional" ;;
    esac
}
install_link() {
    local dir="$1" link="$1/tandem-review"
    mkdir -p "$dir" || return 1
    # A link to this clone, or the clone itself (cloned into the skills folder).
    if [ "$(cd "$link" 2>/dev/null && pwd -P)" = "$SKILL_DIR" ]; then
        printf 'Already installed: %s\n' "$link"
    elif [ -e "$link" ] || [ -L "$link" ]; then
        printf 'Not replacing existing path: %s\n' "$link" >&2
        return 1
    else
        ln -s "$SKILL_DIR" "$link" || return 1
        printf 'Installed: %s\n' "$link"
    fi
}
claude=no codex=no
choose 'Install for Claude Code? (y/n)' y && claude=yes
# Cloned into ~/.agents/skills: Codex reads the clone itself, nothing to ask.
if [ "$(cd "$HOME/.agents/skills/tandem-review" 2>/dev/null && pwd -P)" = "$SKILL_DIR" ]; then
    codex=yes
else
    choose 'Install for Codex? (y/n)' y && codex=yes
fi
attribution=
if [ "$claude$codex" != nono ] && ! grep -qs '^attribution=' "$SETTINGS"; then
    # End of input leaves it unrecorded; the agent then asks on first use.
    if choose 'Add "Reviewed with tandem-review" (with a link) to PR descriptions of reviewed changes? (y/n)' n optional; then
        attribution=yes
    elif [ $? = 1 ]; then
        attribution=no
    fi
fi
status=0
[ "$claude" = no ] || install_link "$HOME/.claude/skills" || status=1
[ "$codex" = no ] || install_link "$HOME/.agents/skills" || status=1
if [ -n "$attribution" ]; then
    sep=
    [ ! -s "$SETTINGS" ] || [ -z "$(tail -c 1 "$SETTINGS")" ] || sep=$'\n'
    if mkdir -p "${SETTINGS%/*}" && printf '%sattribution=%s\n' "$sep" "$attribution" >> "$SETTINGS"; then
        printf 'Recorded attribution=%s in %s\n' "$attribution" "$SETTINGS"
    else
        status=1
    fi
fi
exit "$status"
