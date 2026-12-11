#!/usr/bin/env bash
# Visibility rules for the SketchyBar workspace strip. A workspace switch
# must update the cache without asking AeroSpace.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
plugin="${root}/home/dot_config/sketchybar/plugins/executable_aerospace.sh"
watch="${root}/home/dot_local/bin/executable_aerospace-workspace-watch"

bash -n "$plugin"
bash -n "$watch"
bash -n "${root}/home/dot_local/bin/executable_aerospace-bar-refresh"
bash -n "${root}/home/dot_config/sketchybar/plugins/executable_aerospace-keepalive.sh"
bash -n "${root}/home/dot_local/bin/executable_aerospace-focus"

apply() {
  local focus="$1"
  shift
  printf '%s\n' "$@" | bash "$plugin" apply-focus "$focus"
}

assert_eq() {
  local name="$1"
  local got="$2"
  local want="$3"
  if [[ "$got" != "$want" ]]; then
    printf 'FAIL %s\n got: %s\nwant: %s\n' "$name" "$got" "$want" >&2
    exit 1
  fi
  printf 'OK %s\n' "$name"
}

# Focus moves to workspace 2 on monitor 1. Workspace 5 was the visible one
# there and stays listed because it has windows. Workspace 1 is on the other
# monitor and stays visible. Empty workspace 3 stays hidden.
got="$(apply 2 \
  '1|2|1|1' \
  '2|1|1|0' \
  '5|1|1|1' \
  '3|1|0|0')"
assert_eq "cross-monitor focus" "$got" $'1|2|1|1\n2|1|1|1\n5|1|1|0\n3|1|0|0'

# Focusing an empty workspace shows it and hides the empty one it replaced
# only when that one is not occupied. 5 remains, unfocused, because it has windows.
got="$(apply 3 \
  '1|2|1|1' \
  '2|1|1|1' \
  '5|1|1|0' \
  '3|1|0|0')"
assert_eq "focus empty" "$got" $'1|2|1|1\n2|1|1|0\n5|1|1|0\n3|1|0|1'

got="$(apply 2 \
  '1|2|1|1' \
  '2|1|1|0' \
  '5|1|1|0' \
  '3|1|0|1')"
assert_eq "leave empty" "$got" $'1|2|1|1\n2|1|1|1\n5|1|1|0\n3|1|0|0'

# Other monitor keeps its own visible workspace; a hidden occupied neighbor stays hidden.
got="$(apply 2 \
  '1|2|1|1' \
  '4|2|1|0' \
  '2|1|1|1')"
assert_eq "other monitor unchanged" "$got" $'1|2|1|1\n4|2|1|0\n2|1|1|1'

set +e
printf '6||0|0\n' | bash "$plugin" apply-focus 6 >/dev/null
status=$?
set -e
if [[ "$status" != 2 ]]; then
  printf 'FAIL unknown display: exit %s, want 2\n' "$status" >&2
  exit 1
fi
printf 'OK unknown display\n'

# The watcher reads ordered subscribe events. A hop does not call aerospace.
# A window-detected event marks that workspace occupied from the cache.
tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT
mock="${tmpdir}/bin"
mkdir -p "$mock" "${tmpdir}/cache/aerospace-bar"
cat >"${mock}/sketchybar" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${BAR_LOG:?}"
EOF
cat >"${mock}/aerospace-focus" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${FOCUS_LOG:?}"
EOF
cat >"${mock}/aerospace" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${AERO_LOG:?}"
if [[ "$1" == subscribe ]]; then
  printf '%s\n' '{"_event":"focused-workspace-changed","prevWorkspace":"5","workspace":"2"}'
  printf '%s\n' '{"_event":"focused-workspace-changed","prevWorkspace":"2","workspace":"1"}'
  printf '%s\n' '{"_event":"window-detected","appBundleId":"com.obsproject.obs-studio","appName":"OBS","windowId":1,"workspace":"6"}'
  exit 0
fi
if [[ "$1" == list-workspaces ]]; then
  if [[ "$*" == *--empty* ]]; then
    printf '%s\n' '1|2|false' '2|1|true' '5|1|false'
  else
    printf '%s\n' '1|2|false' '2|1|true' '6|1|false'
  fi
  exit 0
fi
exit 1
EOF
chmod +x "${mock}/sketchybar" "${mock}/aerospace-focus" "${mock}/aerospace"
printf '1|2|1|1\n2|1|1|1\n5|1|1|0\n' >"${tmpdir}/cache/aerospace-bar/placement"

export XDG_CACHE_HOME="${tmpdir}/cache"
export BAR_LOG="${tmpdir}/bar.log"
export FOCUS_LOG="${tmpdir}/focus.log"
export AERO_LOG="${tmpdir}/aero.log"
export PATH="${mock}:/usr/bin:/bin"
export AEROSPACE_BAR_KEEP_PATH=1
export AEROSPACE_BAR_PLUGIN="$plugin"
export AEROSPACE_FOCUS_CMD="${mock}/aerospace-focus"
export AEROSPACE_WATCH_ONCE=1
export HOME="${HOME:-/tmp}"

: >"$BAR_LOG"
: >"$FOCUS_LOG"
: >"$AERO_LOG"
bash "$watch" --foreground

list_calls="$(grep -c 'list-workspaces' "$AERO_LOG" || true)"
subscribe_calls="$(grep -c '^subscribe ' "$AERO_LOG" || true)"
if [[ "$list_calls" != 2 || "$subscribe_calls" != 1 ]]; then
  printf 'FAIL aerospace calls\n%s\n' "$(cat "$AERO_LOG")" >&2
  exit 1
fi
printf 'OK subscribe once\n'
if ! grep -q 'space\.1' "$BAR_LOG" || ! grep -q 'space\.2' "$BAR_LOG"; then
  printf 'FAIL bar was not painted\n%s\n' "$(cat "$BAR_LOG")" >&2
  exit 1
fi
printf 'OK bar painted from events\n'
assert_eq "a hop does not query focus" "$(cat "$FOCUS_LOG")" ""
assert_eq "wanted is the last event" "$(cat "${tmpdir}/cache/aerospace-bar/wanted")" "1"
assert_eq "window on 6 is occupied" "$(awk -F'|' '$1==6 { print $3 }' "${tmpdir}/cache/aerospace-bar/placement")" "1"
last_six="$(grep 'space\.6' "$BAR_LOG" | tail -1)"
case "$last_six" in
  *drawing=on*) printf 'OK workspace 6 drawn\n' ;;
  *)
    printf 'FAIL workspace 6 was not drawn\n%s\n' "$last_six" >&2
    exit 1
    ;;
esac

# Already-occupied is a no-op, and it must not call aerospace.
aero_before="$(wc -l <"$AERO_LOG" | tr -d ' ')"
SENDER=aerospace_window_detected WORKSPACE=5 bash "$plugin"
aero_after="$(wc -l <"$AERO_LOG" | tr -d ' ')"
assert_eq "occupied workspace does not query" "$aero_after" "$aero_before"

# Routine tick right after a hop does not query aerospace.
touch "${tmpdir}/cache/aerospace-bar/wanted"
aero_before="$(wc -l <"$AERO_LOG" | tr -d ' ')"
SENDER=routine bash "$plugin"
aero_after="$(wc -l <"$AERO_LOG" | tr -d ' ')"
assert_eq "routine skips right after hop" "$aero_after" "$aero_before"

# Routine tick when idle refreshes and drops an empty non-visible workspace.
printf '1|2|1|1\n2|1|1|1\n3|1|1|0\n5|1|1|0\n' >"${tmpdir}/cache/aerospace-bar/placement"
touch -t 202001010000 "${tmpdir}/cache/aerospace-bar/wanted"
SENDER=routine bash "$plugin"
assert_eq "routine drops empty workspace 3" "$(awk -F'|' '$1==3 { print $3 }' "${tmpdir}/cache/aerospace-bar/placement")" "0"

printf 'OK aerospace bar focus\n'
