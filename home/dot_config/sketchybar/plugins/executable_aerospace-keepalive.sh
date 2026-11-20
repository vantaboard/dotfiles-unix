#!/usr/bin/env bash
# Restart the workspace subscriber if it has died. Checking the pid does not
# call aerospace. A bar reload used to kill the subscriber and leave the
# green workspace highlight where it was.
set -uo pipefail

CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/aerospace-bar"
pid="$(cat "$CACHE_DIR/watch.lock/pid" 2>/dev/null || true)"
if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
  command="$(ps -p "$pid" -o command= 2>/dev/null || true)"
  if [[ "$command" == *aerospace-workspace-watch* ]]; then
    exit 0
  fi
fi

exec "${HOME}/.local/bin/aerospace-workspace-watch"
