#!/usr/bin/env bash
# SketchyBar workspace strip for AeroSpace.
#
# A workspace change passes FOCUSED_WORKSPACE and does not call aerospace.
# Every aerospace CLI call lays out every workspace, so querying here made
# Mod+number stack layouts. Placement is cached. A full query runs at bar
# startup and when a window or workspace moves (aerospace_bar_refresh).
# A new window marks its workspace occupied from the subscribe event. That
# does not call aerospace. Routine ticks refresh occupancy when idle so a
# workspace whose last window closed is dropped.
#
# Cache lines: workspace|display|occupied|visible
# display is the NSScreen index AeroSpace reports, which matches SketchyBar.

set -uo pipefail

# GUI apps often have /usr/local/bin and not Homebrew. Tests set
# AEROSPACE_BAR_KEEP_PATH so a mock earlier in PATH still wins.
if [[ -z "${AEROSPACE_BAR_KEEP_PATH:-}" ]]; then
  export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
fi

# Keep this directory in sync with aerospace-workspace-changed.
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/aerospace-bar"
CACHE="$CACHE_DIR/placement"
WANTED="$CACHE_DIR/wanted"
LOCK="$CACHE_DIR/lock"

FG_DIM=0xff666666
FG_FOCUS=0xffeeeeee
BG_FOCUS=0xff083905

apply_focus() {
  local focus="$1"
  local cache="$2"
  awk -v FOCUS="$focus" '
    BEGIN { FS = OFS = "|" }
    NF < 1 || $1 == "" { next }
    {
      ws = $1
      if (!(ws in seen)) order[++n] = ws
      seen[ws] = 1
      disp_of[ws] = $2
      occ_of[ws] = ($3 == "1" ? 1 : 0)
      vis_of[ws] = ($4 == "1" ? 1 : 0)
    }
    END {
      if (FOCUS == "" || !(FOCUS in disp_of) || disp_of[FOCUS] == "") exit 2
      fdisp = disp_of[FOCUS]
      for (i = 1; i <= n; i++) {
        ws = order[i]
        vis = vis_of[ws]
        if (disp_of[ws] == fdisp) vis = 0
        if (ws == FOCUS) vis = 1
        print ws, disp_of[ws], occ_of[ws], vis
      }
    }
  ' <<<"$cache"
}

write_atomic() {
  local dest="$1"
  local body="$2"
  local tmp="${dest}.$$"
  printf '%s' "$body" >"$tmp"
  [[ "$body" == *$'\n' ]] || printf '\n' >>"$tmp"
  mv -f "$tmp" "$dest"
}

lock() {
  local i now mtime
  mkdir -p "$CACHE_DIR"
  for i in {1..50}; do
    if mkdir "$LOCK" 2>/dev/null; then
      return 0
    fi
    now=$(date +%s)
    mtime=$(stat -c %Y "$LOCK" 2>/dev/null || stat -f %m "$LOCK" 2>/dev/null || echo "$now")
    if ((now - mtime > 2)); then
      rmdir "$LOCK" 2>/dev/null || true
    fi
    sleep 0.02
  done
  return 1
}

unlock() {
  rmdir "$LOCK" 2>/dev/null || true
}

render_cache() {
  local focus="$1"
  local cache="$2"
  local -a args=()
  local -a seen=()
  local sid disp occ vis i

  while IFS='|' read -r sid disp occ vis; do
    [[ "$sid" =~ ^[1-9]$ ]] || continue
    seen[$sid]=1
    if [[ ("$occ" == 1 || "$vis" == 1) && "$disp" =~ ^[0-9]+$ ]]; then
      if [[ "$sid" == "$focus" ]]; then
        args+=(
          --set "space.${sid}"
          drawing=on
          display="$disp"
          background.drawing=on
          background.color="$BG_FOCUS"
          label.color="$FG_FOCUS"
          label.highlight_color="$FG_FOCUS"
          label.padding_left=6
          label.padding_right=6
        )
      else
        args+=(
          --set "space.${sid}"
          drawing=on
          display="$disp"
          background.drawing=off
          label.color="$FG_DIM"
          label.highlight_color="$FG_DIM"
          label.padding_left=6
          label.padding_right=6
        )
      fi
    else
      args+=(
        --set "space.${sid}"
        drawing=off
        background.drawing=off
        label.padding_left=0
        label.padding_right=0
      )
    fi
  done <<<"$cache"

  for i in 1 2 3 4 5 6 7 8 9; do
    [[ -n "${seen[$i]:-}" ]] && continue
    args+=(
      --set "space.${i}"
      drawing=off
      background.drawing=off
      label.padding_left=0
      label.padding_right=0
    )
  done

  [[ ${#args[@]} -gt 0 ]] || return 0
  sketchybar "${args[@]}"
}

# Merge a fresh query with displays already learned for hidden workspaces.
remember_displays() {
  local fresh="$1"
  [[ -f "$CACHE" ]] || {
    printf '%s' "$fresh"
    return 0
  }
  awk -F'|' '
    NR == FNR {
      if ($2 != "") old[$1] = $2
      next
    }
    {
      if ($2 == "" && old[$1] != "") $2 = old[$1]
      print $1 "|" $2 "|" $3 "|" $4
    }
  ' "$CACHE" - <<<"$fresh"
}

query_cache() {
  local occupied visible merged
  occupied="$(aerospace list-workspaces --monitor all --empty no \
    --format '%{workspace}|%{monitor-appkit-nsscreen-screens-id}|%{workspace-is-focused}')" || return 1
  visible="$(aerospace list-workspaces --monitor all --visible \
    --format '%{workspace}|%{monitor-appkit-nsscreen-screens-id}|%{workspace-is-focused}')" || return 1
  merged="$(
    printf '%s\n' "$occupied" | awk 'NF { print $0 "|o" }'
    printf '%s\n' "$visible" | awk 'NF { print $0 "|v" }'
  )"
  queried_focus="$(awk -F'|' '$3 == "true" { print $1; exit }' <<<"$merged")"
  queried_cache="$(
    printf '%s\n' "$merged" | awk -F'|' '
      BEGIN { FS = OFS = "|" }
      NF < 4 || $1 == "" { next }
      $1 !~ /^[1-9]$/ { next }
      {
        if ($2 ~ /^[0-9]+$/) display[$1] = $2
        if ($4 == "o") occupied[$1] = 1
        if ($4 == "v") visible[$1] = 1
      }
      END {
        for (s = 1; s <= 9; s++) {
          disp = (s in display ? display[s] : "")
          occ = (occupied[s] ? 1 : 0)
          vis = (visible[s] ? 1 : 0)
          print s, disp, occ, vis
        }
      }
    '
  )"
}

full_refresh() {
  local cache focus want adjusted status
  query_cache || return 0
  cache="$(remember_displays "$queried_cache")"
  focus="$queried_focus"
  lock || return 0
  want="$(cat "$WANTED" 2>/dev/null || true)"
  if [[ -n "$want" && -n "$focus" && "$want" != "$focus" ]]; then
    adjusted="$(apply_focus "$want" "$cache")"
    status=$?
    if ((status == 0)); then
      cache="$adjusted"
      focus="$want"
    fi
  fi
  write_atomic "$CACHE" "$cache"
  render_cache "$focus" "$cache"
  unlock
}

fast_path() {
  local focus="$1"
  local cache new status want
  # Read inside the lock. A snapshot from before it clobbered occupancy that
  # a window event had just recorded, so the workspace vanished again.
  lock || return 0
  if [[ ! -s "$CACHE" ]]; then
    unlock
    full_refresh
    return 0
  fi
  cache="$(cat "$CACHE")"
  new="$(apply_focus "$focus" "$cache")"
  status=$?
  if ((status != 0)); then
    unlock
    full_refresh
    return 0
  fi
  want="$(cat "$WANTED" 2>/dev/null || true)"
  if [[ -n "$want" && "$want" != "$focus" ]]; then
    unlock
    return 0
  fi
  write_atomic "$CACHE" "$new"
  render_cache "$focus" "$new"
  unlock
}

# Window appeared on a workspace. Occupancy only, so a hop cannot clobber it
# and this does not ask aerospace. Unknown display falls back to one query.
mark_occupied() {
  local ws="$1"
  local cache new status focus
  [[ "$ws" =~ ^[1-9]$ ]] || return 0
  lock || return 0
  if [[ ! -s "$CACHE" ]]; then
    unlock
    full_refresh
    return 0
  fi
  cache="$(cat "$CACHE")"
  new="$(awk -v WS="$ws" '
    BEGIN { FS = OFS = "|" }
    NF < 1 || $1 == "" { next }
    {
      if ($1 == WS) {
        found = 1
        if ($2 !~ /^[0-9]+$/) missing = 1
        else if ($3 != "1") { $3 = 1; changed = 1 }
      }
      print
    }
    END {
      if (!found || missing) exit 2
      if (!changed) exit 3
    }
  ' <<<"$cache")"
  status=$?
  if ((status == 3)); then
    unlock
    return 0
  fi
  if ((status != 0)); then
    unlock
    full_refresh
    return 0
  fi
  focus="$(cat "$WANTED" 2>/dev/null || true)"
  if [[ -z "$focus" ]]; then
    focus="$(awk -F'|' '$4 == 1 { print $1; exit }' <<<"$new")"
  fi
  write_atomic "$CACHE" "$new"
  render_cache "$focus" "$new"
  unlock
}

main() {
  if [[ "${1:-}" == apply-focus ]]; then
    local out status
    out="$(apply_focus "${2:?}" "$(cat)")"
    status=$?
    if ((status == 0)); then
      printf '%s\n' "$out"
    fi
    exit "$status"
  fi

  case "${SENDER:-}" in
    aerospace_workspace_change)
      if [[ -n "${FOCUSED_WORKSPACE:-}" ]]; then
        fast_path "$FOCUSED_WORKSPACE"
        exit 0
      fi
      ;;
    aerospace_window_detected)
      mark_occupied "${WORKSPACE:-}"
      exit 0
      ;;
    routine)
      # Skip right after a workspace hop so a poll cannot bounce it.
      if [[ -f "$WANTED" ]]; then
        local now mtime
        now=$(date +%s)
        mtime=$(stat -c %Y "$WANTED" 2>/dev/null || stat -f %m "$WANTED" 2>/dev/null || echo 0)
        if ((now - mtime < 2)); then
          exit 0
        fi
      fi
      ;;
  esac
  full_refresh
}

main "$@"
