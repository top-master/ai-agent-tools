#!/bin/sh
set -eu

skills_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
install_dir=${CODEX_SKILLS_DIR:-$HOME/.agents/skills}

mkdir -p "$install_dir"
for source in "$skills_dir"/*.md; do
    [ -f "$source" ] || continue
    name=$(awk '
        NR == 1 { if ($0 != "---") exit; next }
        $0 == "---" { exit }
        /^name: / { sub(/^name: +/, ""); print; exit }
    ' "$source")
    [ -n "$name" ] || continue
    case "$name" in
        *[!a-z0-9-]*|-*|*-) printf 'Invalid skill name: %s\n' "$name" >&2; exit 1 ;;
    esac
    target="$install_dir/$name/SKILL.md"
    mkdir -p "$(dirname -- "$target")"
    if [ -e "$target" ] && [ "$target" -ef "$source" ]; then
        printf 'Already installed: %s\n' "$name"
    elif [ -e "$target" ] || [ -L "$target" ]; then
        printf 'Skill already exists: %s\n' "$target" >&2
        exit 1
    else
        ln -s "$source" "$target"
        printf 'Installed: %s\n' "$name"
    fi
done
