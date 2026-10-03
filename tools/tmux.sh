#!/bin/bash
# /root/AGENT-tools/tools/tmux.sh — the single home for this machine's tmux glue.
# dev.sh and load.sh each used to carry their own copy of the mouse /
# footer / scroll-key setup and the attach logic; they call this
# launcher instead now, so the setup exists in one place.
#
# Everything runs against the dev user's tmux server: started as root
# it re-runs itself as dev first (--pty so attaching gets a proper
# controlling terminal; util-linux su >= 2.28). The file is group
# agentshare so the dev user can run it directly.
#
# Params:
#   --prefs             ensure the shared tmux preferences: append the
#                       missing pieces to ~/.tmux.conf (mouse handling,
#                       the Ctrl+b shortcut footer, the scrollback keys
#                       — Shift+PageUp/PageDown by the page, Shift+Up/
#                       Down by the line — and the Ctrl+b c/C keys that
#                       open a new window right after the current one)
#                       and push them onto any already-running server.
#   --launch [name]     ensure session <name> (default claude) exists,
#                       open a shell window in it (a just-created
#                       session's first window counts), apply the
#                       prefs, then attach.
#   --type <cmd>        with --launch: leave <cmd> pre-typed, not run,
#                       in that window — Enter launches it, editing it
#                       first is fine. Alone, with --target: pre-type
#                       <cmd> into that existing pane.
#   --target <pane>     the pane a standalone --type types into.
#   --attach <name>     apply the prefs, then attach to session <name>
#                       (must exist already).
#   --dir <dir>         working directory for what --launch creates
#                       (default ~/projects).
#
# Attaching is nesting-safe everywhere: inside tmux the current client
# hops over (switch-client) instead of nesting one client in another,
# where the outer client would swallow every Ctrl+b.

set -u

if [ "$(id -u)" -eq 0 ]; then
  exec su --pty - dev -c "$(printf '%q ' "$0" "$@")"
fi

# The shared preferences, idempotent on disk and live. On disk each
# block is appended once, guarded by a marker string it itself
# contains. Live, set-option and bind-key simply overwrite; errors
# only mean no server is running yet, which is fine — the conf covers
# every future server (even a bare `tmux` typed by hand). Without the
# mouse handling, MobaXterm wheel scrolling types garbage escape
# sequences into panes.
apply_prefs() {
  local footer='#[align=centre]#{?client_prefix,#[fg=black bg=yellow bold] Ctrl+b ARMED — now press:  d=detach  w=windows  s=sessions  c=new  n/p=next/prev  [=scroll  ]=paste  ?=all keys ,#[fg=white bg=black dim] Ctrl+b then:  d=detach  w=windows  s=sessions  c=new  n/p=next/prev  [=scroll(q=quit)  ]=paste  ?=all keys │ wheel=scroll │ Shift+drag=copy to Windows }'
  if ! grep -qs 'set -g mouse on' ~/.tmux.conf; then
    {
      echo 'set -g mouse on'
      echo 'set -g status-left-length 25'
      echo 'set -g status 2'
      echo "set -g status-format[1] \"$footer\""
    } >> ~/.tmux.conf
  fi
  # Shift+PageUp must open the scrollback by itself. The terminal
  # sends it as its own key (S-PPage), and with no binding for it
  # tmux just forwards it to the pane program — which is why the
  # keyboard only scrolled after a wheel scroll had already opened
  # copy-mode. The root-table binding opens copy-mode one page up
  # (-e closes it again when scrolled back to the bottom); the
  # copy-mode pair keeps the shifted keys paging once inside.
  if ! grep -qs 'S-PPage' ~/.tmux.conf; then
    {
      echo 'bind-key -n S-PPage copy-mode -eu'
      echo 'bind-key -T copy-mode S-PPage send-keys -X page-up'
      echo 'bind-key -T copy-mode S-NPage send-keys -X page-down'
    } >> ~/.tmux.conf
  fi
  # MobaXterm/PuTTY flatten Shift+PageUp to a plain PageUp (the Shift
  # never reaches tmux), so the S-PPage binding above never fires there
  # and plain PageUp is deliberately left for the pane program. On that
  # family Alt+PageUp/PageDown come through distinctly instead (tmux
  # sees them as M-PPage/M-NPage), so they are the scroll keys that
  # work without stealing plain PageUp from apps. The root-table
  # binding opens copy-mode one page up (-e closes it again at the
  # bottom); the copy-mode pair keeps Alt paging once inside.
  if ! grep -qs 'M-PPage' ~/.tmux.conf; then
    {
      echo 'bind-key -n M-PPage copy-mode -eu'
      echo 'bind-key -T copy-mode M-PPage send-keys -X page-up'
      echo 'bind-key -T copy-mode M-NPage send-keys -X page-down'
    } >> ~/.tmux.conf
  fi
  # An older tmux.sh also bound plain PageUp (guarded by alternate_on)
  # so MobaXterm's shift-less PageUp would scroll too. That stole the
  # key from normal-screen pane programs and is no longer wanted — only
  # the shifted keys scroll now. Strip any such line an old run left in
  # the conf, and only rewrite the file when one is actually there.
  if grep -qs 'bind-key -n PPage if-shell' ~/.tmux.conf; then
    sed -i '/bind-key -n PPage if-shell/d' ~/.tmux.conf
  fi
  # Shift+Up and Shift+Down scroll the history one line at a time:
  # Shift+Up opens copy-mode scrolled up a line (-e closes it again
  # at the bottom); inside copy-mode both shifted arrows keep
  # line-scrolling. Plain Up/Down stay with the pane program — apps
  # need their arrow keys.
  if ! grep -qs 'S-Up' ~/.tmux.conf; then
    {
      echo 'bind-key -n S-Up "copy-mode -e; send-keys -X scroll-up"'
      echo 'bind-key -T copy-mode S-Up send-keys -X scroll-up'
      echo 'bind-key -T copy-mode S-Down send-keys -X scroll-down'
    } >> ~/.tmux.conf
  fi
  # After Ctrl+b, c and C open a new window right after the current one
  # (new-window -a) rather than at the lowest free index, so it lands
  # next to the window you were just on instead of at the far end of the
  # list. tmux's own window picker (Ctrl+b w, choose-tree) has a fixed
  # built-in keymap and cannot take custom keys, so these live in the
  # prefix table: c opens the new window and switches to it, C opens it
  # but leaves you where you are (-d). This deliberately overrides
  # tmux's stock c (a plain new-window at the lowest free index).
  if ! grep -qs 'bind-key c new-window -a' ~/.tmux.conf; then
    {
      echo 'bind-key c new-window -a'
      echo 'bind-key C new-window -a -d'
    } >> ~/.tmux.conf
  fi
  tmux set-option -g mouse on 2>/dev/null
  tmux set-option -g status 2 2>/dev/null
  tmux set-option -s 'terminal-features[9]' 'xterm*:256:RGB' 2>/dev/null
  tmux set-option -g 'status-format[1]' "$footer" 2>/dev/null
  tmux bind-key -n S-PPage copy-mode -eu 2>/dev/null
  tmux bind-key -T copy-mode S-PPage send-keys -X page-up 2>/dev/null
  tmux bind-key -T copy-mode S-NPage send-keys -X page-down 2>/dev/null
  tmux bind-key -n M-PPage copy-mode -eu 2>/dev/null
  tmux bind-key -T copy-mode M-PPage send-keys -X page-up 2>/dev/null
  tmux bind-key -T copy-mode M-NPage send-keys -X page-down 2>/dev/null
  # Drop the old plain-PageUp binding from any already-running server,
  # so this fix takes hold on the current session too, not just future
  # ones — an unbind on an unbound key is a harmless no-op.
  tmux unbind-key -n PPage 2>/dev/null
  tmux bind-key -n S-Up 'copy-mode -e; send-keys -X scroll-up' 2>/dev/null
  tmux bind-key -T copy-mode S-Up send-keys -X scroll-up 2>/dev/null
  tmux bind-key -T copy-mode S-Down send-keys -X scroll-down 2>/dev/null
  tmux bind-key c new-window -a 2>/dev/null
  tmux bind-key C new-window -a -d 2>/dev/null
  return 0
}

attach() {
  if [ -n "${TMUX:-}" ]; then
    exec tmux switch-client -t "$1"
  fi
  exec tmux attach -t "$1"
}

mode= session= cmd= target= dir=$HOME/projects
while [ $# -gt 0 ]; do
  case $1 in
    --prefs) mode=${mode:-prefs} ;;
    --launch)
      mode=launch
      # The session name is optional; only a following word that is
      # not itself a param counts as the name.
      case ${2:-} in ''|--*) ;; *) session=$2; shift ;; esac ;;
    --attach) mode=attach; session=${2:?tmux.sh: --attach needs a session name}; shift ;;
    --type) cmd=${2:?tmux.sh: --type needs a command}; shift ;;
    --target) target=${2:?tmux.sh: --target needs a pane}; shift ;;
    --dir) dir=${2:?tmux.sh: --dir needs a directory}; shift ;;
    *) echo "tmux.sh: unknown param $1 (the header of $0 lists them)" >&2; exit 2 ;;
  esac
  shift
done

case $mode in
  prefs)
    apply_prefs
    ;;
  attach)
    apply_prefs
    attach "$session"
    ;;
  launch)
    session=${session:-claude}
    apply_prefs  # conf side first, so a server born below starts right
    if tmux has-session -t "$session" 2>/dev/null; then
      # "$session":  (trailing colon) = next free window index; a bare
      # session name can resolve to the current window and fail with
      # "index N in use".
      tmux new-window -t "$session": -c "$dir"
    else
      # A fresh session's first window is already the shell window.
      tmux new-session -d -s "$session" -c "$dir"
    fi
    apply_prefs  # the server certainly exists now; apply live
    if [ -n "$cmd" ]; then
      sleep 0.5  # let the window's shell come up so the text is visible
      tmux send-keys -t "$session": -l "$cmd"
    fi
    attach "$session"
    ;;
  '')
    if [ -n "$cmd" ] && [ -n "$target" ]; then
      tmux send-keys -t "$target" -l "$cmd"
    else
      echo "tmux.sh: nothing to do (the header of $0 lists the params)" >&2
      exit 2
    fi
    ;;
esac
