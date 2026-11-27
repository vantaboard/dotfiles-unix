#!/usr/bin/env bash
# macos-desktop-activate is idempotent: upgrade, trust, and launch only when
# the migrated Mac is missing that piece.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
script="${root}/home/dot_local/bin/executable_macos-desktop-activate"

bash -n "$script"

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

assert_file_eq() {
  local name="$1"
  local path="$2"
  local want="$3"
  local got=""
  [[ -f "$path" ]] && got="$(cat "$path")"
  assert_eq "$name" "$got" "$want"
}

setup() {
  tmp="$(mktemp -d)"
  bin="$tmp/bin"
  mkdir -p "$bin" "$tmp/apps/Karabiner-Elements.app" "$tmp/apps/AeroSpace.app" "$tmp/keychains"
  export HOME="$tmp/home"
  mkdir -p "$HOME/Library/Keychains"
  export KARABINER_APP="$tmp/apps/Karabiner-Elements.app"
  export KARABINER_MANAGER="$bin/karabiner-manager"
  export AEROSPACE_APP="$tmp/apps/AeroSpace.app"
  export BREW_CASK_CHECK_STAMP="$tmp/stamp"
  export PATH="$bin:$PATH"
  : >"$tmp/log"
}

write_brew() {
  local outdated="$1"
  cat >"$bin/brew" <<EOF
#!/bin/bash
printf '%s\n' "\$*" >> "$tmp/log"
case "\$1 \$2" in
  "list --cask") exit 0 ;;
  "update") exit 0 ;;
  "outdated --cask")
    printf '%s' "$outdated"
    exit 0
    ;;
  "upgrade --cask") exit 0 ;;
esac
exit 0
EOF
  chmod +x "$bin/brew"
}

write_security() {
  local has_cert="$1"
  cat >"$bin/security" <<EOF
#!/bin/bash
printf '%s\n' "\$*" >> "$tmp/log"
case "\$1" in
  find-identity)
    if [[ -f "$tmp/trusted" ]]; then
      echo '  1) ABC "aerospace-codesign-certificate"'
    fi
    exit 0
    ;;
  find-certificate)
    if [[ "$has_cert" == 1 ]]; then
      printf '%s\n' '-----BEGIN CERTIFICATE-----' 'MII' '-----END CERTIFICATE-----'
      exit 0
    fi
    exit 1
    ;;
  add-trusted-cert)
    touch "$tmp/trusted"
    exit 0
    ;;
esac
exit 0
EOF
  chmod +x "$bin/security"
}

write_cli() {
  local ready="$1"
  cat >"$bin/karabiner_cli" <<EOF
#!/bin/bash
if [[ "$ready" == 1 ]]; then
  printf '%s\n' '{"driver_connected": true, "virtual_hid_keyboard_ready": true}'
else
  printf '%s\n' '{"driver_connected": false}'
fi
EOF
  chmod +x "$bin/karabiner_cli"
  cat >"$bin/karabiner-manager" <<EOF
#!/bin/bash
printf 'manager %s\n' "\$*" >> "$tmp/log"
EOF
  chmod +x "$bin/karabiner-manager"
}

write_open() {
  cat >"$bin/open" <<EOF
#!/bin/bash
printf 'open %s\n' "\$*" >> "$tmp/log"
EOF
  chmod +x "$bin/open"
}

write_pgrep() {
  local running="$1"
  cat >"$bin/pgrep" <<EOF
#!/bin/bash
exit $running
EOF
  chmod +x "$bin/pgrep"
}

write_aerospace() {
  local rc="$1"
  cat >"$bin/aerospace" <<EOF
#!/bin/bash
exit $rc
EOF
  chmod +x "$bin/aerospace"
}

log_has() {
  local name="$1"
  local needle="$2"
  if ! grep -q "$needle" "$tmp/log"; then
    printf 'FAIL %s\n log missing: %s\n%s\n' "$name" "$needle" "$(cat "$tmp/log")" >&2
    exit 1
  fi
  printf 'OK %s\n' "$name"
}

log_lacks() {
  local name="$1"
  local needle="$2"
  if grep -q "$needle" "$tmp/log"; then
    printf 'FAIL %s\n log unexpectedly has: %s\n%s\n' "$name" "$needle" "$(cat "$tmp/log")" >&2
    exit 1
  fi
  printf 'OK %s\n' "$name"
}

setup
write_brew "karabiner-elements"
write_cli 0
write_open
BASH_ENV= bash "$script" karabiner >/dev/null
log_has "outdated karabiner is upgraded" "upgrade --cask karabiner-elements"
log_has "driver activates when the keyboard is not ready" "manager forceActivate"
rm -rf "$tmp"

setup
write_brew ""
write_cli 1
touch "$BREW_CASK_CHECK_STAMP"
BASH_ENV= bash "$script" karabiner >/dev/null
log_lacks "current karabiner is not upgraded" "upgrade --cask"
log_lacks "ready driver is not reactivated" "manager forceActivate"
log_lacks "fresh brew check skips brew update" "^update$"
rm -rf "$tmp"

setup
write_security 1
BASH_ENV= bash "$script" aerospace-trust >/dev/null
log_has "migrated cert is trusted" "add-trusted-cert"
: >"$tmp/log"
BASH_ENV= bash "$script" aerospace-trust >/dev/null
log_lacks "trusted cert is left alone" "add-trusted-cert"
rm -rf "$tmp"

setup
write_security 0
BASH_ENV= bash "$script" aerospace-trust >/dev/null
log_lacks "missing cert is not trusted" "add-trusted-cert"
rm -rf "$tmp"

setup
write_security 1
write_pgrep 1
write_aerospace 1
write_open
BASH_ENV= bash "$script" aerospace >/dev/null
log_has "stopped AeroSpace is launched" "open -a AeroSpace"
rm -rf "$tmp"

setup
write_security 1
write_pgrep 0
write_aerospace 0
write_open
touch "$tmp/trusted"
BASH_ENV= bash "$script" aerospace >/dev/null
log_lacks "running AeroSpace is not focused again" "open -a AeroSpace"
rm -rf "$tmp"

printf 'OK macos desktop activate\n'
