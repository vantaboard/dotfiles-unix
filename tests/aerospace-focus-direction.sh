#!/usr/bin/env bash
# Mod+L must not query AeroSpace. A query adopts the previous key window.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
script="${root}/home/dot_local/bin/executable_aerospace-focus"
bash -n "$script"

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT
mock="${tmpdir}/bin"
mkdir -p "$mock"
cat >"${mock}/aerospace" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${AERO_LOG:?}"
if [[ "$1" == focus && "$*" == *"boundaries workspace"* ]]; then
  exit "${FOCUS_EXIT:-0}"
fi
exit 0
EOF
chmod +x "${mock}/aerospace"

export PATH="${mock}:/usr/bin:/bin"
export AEROSPACE_BAR_KEEP_PATH=1
export AERO_LOG="${tmpdir}/aero.log"

run() {
  local exit_code="$1"
  shift
  : >"$AERO_LOG"
  FOCUS_EXIT="$exit_code" bash "$script" "$@"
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

run 0 right
assert_eq "in-workspace right is one focus" "$(cat "$AERO_LOG")" \
  "focus --ignore-floating --boundaries workspace --boundaries-action fail right"

run 1 right
assert_eq "edge right continues to the next monitor" "$(cat "$AERO_LOG")" \
  $'focus --ignore-floating --boundaries workspace --boundaries-action fail right\nfocus --ignore-floating --boundaries all-monitors-outer-frame --boundaries-action stop right'

run 1 up
assert_eq "edge up does not leave the workspace" "$(cat "$AERO_LOG")" \
  "focus --ignore-floating --boundaries workspace --boundaries-action fail up"

if grep -q 'list-windows\|list-workspaces' "$AERO_LOG"; then
  printf 'FAIL queried aerospace\n%s\n' "$(cat "$AERO_LOG")" >&2
  exit 1
fi
printf 'OK aerospace focus direction\n'
