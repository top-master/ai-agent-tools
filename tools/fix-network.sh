#!/usr/bin/env bash
#
# Lets git keep using the access token (PAT) written into a remote's URL, such as
# `https://<token>@github.com/<owner>/<repo>`, after git drops it on a "redirect".
#
# Newer libcurl reports the URL it fetched without its user part, and git takes
# that difference for a redirect ("warning: redirecting to ..."): it moves on to
# the URL without the token, hence a push's next request gets a 401 and git asks
# for a password. This script is a git credential helper that answers that
# question with the credentials of the current repository's remote whose URL
# names the same host (and path, when git sends one); the token thus stays only
# in the remote's URL.
#
# Usage: see fix-network.md beside this script.

set -u

SCRIPT_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
HELPER_VALUE="!'$SCRIPT_PATH' --git-credential"

usage() {
    sed -n '/^## Usage/,/^## /p' "${SCRIPT_PATH%.sh}.md" 2>/dev/null | sed '$d'
}

# Decodes the `%XX` escapes of a URL part.
url_decode() {
    local text="${1//+/%2B}"
    printf '%b' "${text//%/\\x}"
}

# Drops a trailing `.git` and `/` from a repository path, hence `owner/repo`,
# `owner/repo/` and `owner/repo.git` compare equal.
normalize_path() {
    local path="${1#/}"
    path="${path%/}"
    printf '%s' "${path%.git}"
}

# Answers git's `get` request on stdin with the first matching remote's
# credentials; prints nothing when no remote URL carries any.
credential_get() {
    local key value protocol="" host="" path="" username=""
    while IFS='=' read -r key value; do
        [ -z "$key" ] && break
        case "$key" in
            protocol) protocol="$value" ;;
            host) host="$value" ;;
            path) path="$value" ;;
            username) username="$value" ;;
        esac
    done
    [ -n "$protocol" ] && [ -n "$host" ] || return 0

    local fallback_user="" fallback_pass="" found=""
    local name url
    while read -r name url; do
        # Matches `<protocol>://<user info>@<host>[/<path>]`.
        [[ "$url" =~ ^([a-zA-Z][a-zA-Z0-9+.-]*)://([^@/]+)@([^/]+)(/.*)?$ ]] || continue
        [ "${BASH_REMATCH[1]}" = "$protocol" ] || continue
        [ "${BASH_REMATCH[3]}" = "$host" ] || continue
        local userinfo="${BASH_REMATCH[2]}" url_path="${BASH_REMATCH[4]:-}"
        local user="${userinfo%%:*}" pass=""
        if [ "$user" != "$userinfo" ]; then
            pass="${userinfo#*:}"
        fi
        user="$(url_decode "$user")"
        pass="$(url_decode "$pass")"
        if [ -n "$username" ] && [ "$username" != "$user" ]; then
            continue
        fi
        if [ -n "$path" ] && [ "$(normalize_path "$url_path")" = "$(normalize_path "$path")" ]; then
            fallback_user="$user"
            fallback_pass="$pass"
            found=1
            break
        fi
        if [ -z "$found" ] && [ -z "$fallback_user" ]; then
            fallback_user="$user"
            fallback_pass="$pass"
        fi
    done < <(git config --get-regexp '^remote\..*\.(push)?url$' 2>/dev/null)

    [ -n "$fallback_user" ] || return 0
    # A token alone as the user part (`https://<token>@host`) logs in with an
    # empty password, the same way the URL itself does.
    printf 'username=%s\npassword=%s\n' "$fallback_user" "$fallback_pass"
}

# Tells whether the global git config already lists this helper.
is_installed() {
    git config --global --get-all credential.helper 2>/dev/null | grep -qxF "$HELPER_VALUE"
}

install_helper() {
    if is_installed; then
        echo "fix-network: the credential helper is already installed."
        return 0
    fi
    git config --global --add credential.helper "$HELPER_VALUE"
    echo "fix-network: installed the credential helper ($HELPER_VALUE)."
}

uninstall_helper() {
    if ! is_installed; then
        echo "fix-network: the credential helper is not installed."
        return 0
    fi
    git config --global --fixed-value --unset-all credential.helper "$HELPER_VALUE"
    echo "fix-network: removed the credential helper."
}

# Reports, for the current repository, whether git gets the token of each
# remote whose URL carries one, without printing any secret.
check_helper() {
    local name url count=0
    is_installed && echo "installed: yes" || echo "installed: no"
    while read -r name url; do
        [[ "$url" =~ ^(https?)://([^@/]+)@([^/]+)(/.*)?$ ]] || continue
        count=$((count + 1))
        local protocol="${BASH_REMATCH[1]}" host="${BASH_REMATCH[3]}" path="${BASH_REMATCH[4]#/}"
        local answer
        answer="$(printf 'protocol=%s\nhost=%s\npath=%s\n\n' "$protocol" "$host" "$path" \
            | GIT_TERMINAL_PROMPT=0 git credential fill 2>/dev/null)"
        if printf '%s\n' "$answer" | grep -q '^username=.\+'; then
            echo "${name%.url}: git gets a user for $protocol://$host/$path"
        else
            echo "${name%.url}: git gets NO user for $protocol://$host/$path"
        fi
    done < <(git config --get-regexp '^remote\..*\.url$' 2>/dev/null)
    [ "$count" -gt 0 ] || echo "no remote URL here carries credentials"
}

case "${1:-}" in
    ""|--install) install_helper ;;
    --uninstall) uninstall_helper ;;
    --check) check_helper ;;
    --git-credential)
        # Git passes the operation: `get`, `store`, or `erase`; only `get`
        # answers, since the token lives in the remote's URL.
        if [ "${2:-}" = get ]; then
            credential_get
        else
            cat > /dev/null
        fi
        ;;
    -h|--help) usage ;;
    *) echo "fix-network: unknown option: $1" >&2; usage >&2; exit 2 ;;
esac
