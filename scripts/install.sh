#!/usr/bin/env bash
# Install the skill for the selected CLIs. Existing files are never replaced.
# The optional "Reviewed with tandem-review" line is not asked here: the agent
# asks on first use (see SKILL.md).
set -euo pipefail
SKILL_DIR=$(cd "$(dirname "$0")/.." && pwd -P)

# choose <label> <default>: 0 = yes, 1 = no. End of input cancels.
choose() {
    local label="$1" default="$2" answer
    printf '%s [%s]: ' "$label" "$default" >&2
    if ! IFS= read -r answer; then
        echo 'Installation cancelled.' >&2; exit 1
    fi
    answer=${answer:-$default}
    case "$answer" in y|Y|yes|YES) return 0 ;; n|N|no|NO) return 1 ;;
        *) echo 'Please answer y or n.' >&2; choose "$label" "$default" ;;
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
status=0
[ "$claude" = no ] || install_link "$HOME/.claude/skills" || status=1
[ "$codex" = no ] || install_link "$HOME/.agents/skills" || status=1
exit "$status"
