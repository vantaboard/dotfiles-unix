#!/usr/bin/env bash
# Shift+L at the right edge moves the window onto the monitor to the right.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
script="${root}/home/dot_local/bin/executable_aerospace-move"
bash -n "$script"

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT
mock="${tmpdir}/bin"
mkdir -p "$mock"
cat >"${mock}/aerospace" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${AERO_LOG:?}"
if [[ "$*" == *"boundaries workspace"* ]]; then
  if [[ -n "${MOVE_ERR:-}" ]]; then
    printf '%s\n' "$MOVE_ERR" >&2
    exit 1
  fi
  exit "${MOVE_EXIT:-0}"
fi
exit 0
EOF
chmod +x "${mock}/aerospace"

export PATH="${mock}:/usr/bin:/bin"
export AEROSPACE_BAR_KEEP_PATH=1
export AERO_LOG="${tmpdir}/aero.log"
export HOME="${tmpdir}"

run() {
  local exit_code="$1"
  local expect_status="$2"
  shift 2
  : >"$AERO_LOG"
  set +e
  MOVE_EXIT="$exit_code" MOVE_ERR="${MOVE_ERR:-}" bash "$script" "$@"
  local status=$?
  set -e
  if [[ "$status" != "$expect_status" ]]; then
    printf 'FAIL exit status\n got: %s\nwant: %s\n' "$status" "$expect_status" >&2
    exit 1
  fi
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

MOVE_ERR= run 0 0 right
assert_eq "in-workspace right stays inside" "$(cat "$AERO_LOG")" \
  "move --boundaries workspace --boundaries-action fail right"

MOVE_ERR= run 1 0 right
assert_eq "right edge moves to the monitor on the right" "$(cat "$AERO_LOG")" \
  $'move --boundaries workspace --boundaries-action fail right\nmove --boundaries all-monitors-outer-frame --boundaries-action stop right'

MOVE_ERR= run 1 0 left
assert_eq "left edge moves to the monitor on the left" "$(cat "$AERO_LOG")" \
  $'move --boundaries workspace --boundaries-action fail left\nmove --boundaries all-monitors-outer-frame --boundaries-action stop left'

MOVE_ERR= run 1 1 up
assert_eq "vertical edge does not change monitors" "$(cat "$AERO_LOG")" \
  "move --boundaries workspace --boundaries-action fail up"

MOVE_ERR="moving floating windows isn't yet supported" run 1 1 right
assert_eq "floating window is not sent to another monitor" "$(cat "$AERO_LOG")" \
  "move --boundaries workspace --boundaries-action fail right"

printf 'OK aerospace move edge\n'
