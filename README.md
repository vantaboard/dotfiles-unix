# dotfiles-unix

Personal dotfiles managed with [chezmoi](https://www.chezmoi.io/), targeting Ubuntu 24.04, Termux (Android), WSL (headless), and macOS (Homebrew).

## Fresh install

```bash
# Install chezmoi
sh -c "$(curl -fsSL https://get.chezmoi.io/lb)" -- -b ~/.local/bin

# Optional but recommended: gum powers the interactive setup wizard
# (the wizard will offer to install it if missing)
version=$(curl -fsSL https://api.github.com/repos/charmbracelet/gum/releases/latest \
  | sed -n 's/.*"tag_name": "v\([^"]*\)".*/\1/p' | head -1)
mkdir -p ~/.local/bin
tmpdir=$(mktemp -d)
curl -fsSL "https://github.com/charmbracelet/gum/releases/download/v${version}/gum_${version}_Linux_x86_64.tar.gz" \
  | tar -xz -C "$tmpdir" --wildcards '*/gum'
install -m 755 "$tmpdir"/gum_*/gum ~/.local/bin/gum
rm -rf "$tmpdir"

# Clone this repo, then run the setup wizard (configures chezmoi source automatically)
git clone git@github.com:vantaboard/dotfiles-unix.git /tmp/dotfiles-unix
/tmp/dotfiles-unix/scripts/dotfiles-setup --apply

# Or from an existing clone:
./scripts/dotfiles-setup --apply
```

`dotfiles-setup --apply` writes `sourceDir` / `workingTree` in `~/.config/chezmoi/chezmoi.toml` when needed, so you do not need a separate `chezmoi init` step for local development.

The wizard lets you choose feature categories (shell, desktop, dev, system), individual packages and zsh plugins, and whether to save a global profile, host-specific overrides, or both. Selections are written to gitignored `profile.yaml` files and drive conditional templates so disabled plugins never get sourced.

**Profile auto-selection:** When no `profile.yaml` exists, chezmoi picks a base profile from the environment: [profile.example.yaml](home/.chezmoidata/profile.example.yaml) on Linux, [profile.wsl.example.yaml](home/.chezmoidata/profile.wsl.example.yaml) on WSL, [profile.macos.example.yaml](home/.chezmoidata/profile.macos.example.yaml) on macOS, and [profile.termux.example.yaml](home/.chezmoidata/profile.termux.example.yaml) when `.chezmoi.os == "android"`. Explicit `profile.yaml`, `CHEZMOI_CI=1`, or `profile-host.yaml` overrides still take precedence (see [profile.tpl](home/.chezmoitemplates/profile.tpl)). On WSL and macOS, Wayland / GDM / Sway and other graphical-session features stay off even if a Linux `profile.yaml` is copied over. Machine-specific values belong in the gitignored profile, not in tracked files:

- `identity.git_email` / `identity.git_ssh_key` — used by `gctp` via `~/.env`
- `displays.devices` / `displays.layouts` — kanshi + sway output layout (empty → laptop panel only)
- `wake_usb` — extra USB devices to disarm as s2idle wake sources
- `input_devices.pointers` — libinput/Sway pointer accel by device name

Inspect the effective profile with:

```bash
chezmoi execute-template -f home/.chezmoitemplates/profile.tpl
```

### Wizard options

```bash
./scripts/dotfiles-setup              # interactive wizard (recommended or custom)
./scripts/dotfiles-setup --apply      # write profile + chezmoi apply
./scripts/dotfiles-setup --yes        # accept catalog defaults (non-interactive)
./scripts/dotfiles-setup --dry-run    # preview profile YAML
```

The interactive wizard offers **recommended** setup (catalog defaults, no checkbox drill-down) or **custom** setup to pick categories and features individually.

## Day-to-day usage

```bash
chezmoi apply          # Apply changes from source to home + run install scripts
chezmoi edit ~/.zshrc  # Edit a tracked file
chezmoi cd             # Open the source directory
chezmoi update         # Pull upstream and re-apply
./scripts/dotfiles-setup --apply  # Re-run wizard to change feature selections
```

## What gets installed automatically

| Step | Script | Action |
|------|--------|--------|
| Setup wizard | `scripts/dotfiles-setup` | Writes `profile.yaml` from [setup-catalog.yaml](home/.chezmoidata/setup-catalog.yaml) |
| Before dotfiles | `run_onchange_before_install-packages` | `apt install` (Linux) or `apt full-upgrade` + `apt install` (Android/Termux) or `brew install` (macOS); Linux also installs `apt_manual` packages marked `install`; Termux also installs `pkg_manual` packages marked `install`. WSL skips Wayland/GDM/graphical apt packages. |
| Dotfiles | chezmoi | Apply home config; fetch externals per profile |
| After dotfiles | `run_onchange_after_set-default-shell` | Termux: `chsh -s zsh` when zsh is enabled in profile |
| After dotfiles | `run_after_install-fzf` | Sync `~/.fzf/bin` with the git external (if fzf enabled) |
| After dotfiles | `run_onchange_after_install-tools` | mise (Termux `pkg` on Android, `mise.run` on Linux/macOS), fzf-tab (OMZ plugin), zsh-abbr (v6.3.3), trash-cli (git + venv), aichat + llm-functions (web_search / locate_binary / command_help / man_page) when `llama` enabled, vivid (`.deb` on Linux / `pkg` on Termux; Homebrew on macOS); Linux also rust/zoxide via cargo when mise enabled |
| After dotfiles | `run_after_install-cursor` | Cursor dev/Nightly AppImage resolved from Cursor's update API → `~/.local/opt/cursor-dev/Cursor.AppImage` with `cursor` in `~/.local/bin`; registers `cursor://` URL handler for MCP OAuth (when `cursor` enabled; Linux x64 only) |
| After dotfiles | `run_after_install-neovim` | Neovim [nightly tarball](https://github.com/neovim/neovim/releases/tag/nightly) resolved from GitHub Releases API → `~/.local/opt/nvim-linux-*` with `nvim` in `~/.local/bin` (when `neovim` enabled; Linux only) |
| After dotfiles | `run_after_install-godot` | Godot [latest stable](https://github.com/godotengine/godot/releases/latest) Linux zip from GitHub Releases → `~/.local/opt/godot` with `godot` in `~/.local/bin`; configures editor settings + `godotdev`/`godot-nvr` helpers for NeoVim (when `godot` enabled; Linux only) |
| After dotfiles | `run_after_install-freecad` | FreeCAD [latest stable](https://www.freecad.org/downloads.php) Linux AppImage from [GitHub Releases](https://github.com/FreeCAD/FreeCAD/releases) → `~/.local/opt/freecad` with `freecad` in `~/.local/bin`; installs [freecad-mcp](https://github.com/neka-nat/freecad-mcp) workbench + Cursor MCP (`uvx freecad-mcp`) with RPC auto-start (when `freecad` enabled; Linux only) |
| After dotfiles | `run_after_install-kicad` | KiCad 10 from [ppa:kicad/kicad-10.0-releases](https://launchpad.net/~kicad/+archive/ubuntu/kicad-10.0-releases); clones [KiCAD-MCP-Server](https://github.com/mixelpixx/KiCAD-MCP-Server) `stable` into `~/.local/opt/kicad-mcp` and registers `kicad` in `~/.cursor/mcp.json` (when `kicad` enabled; Ubuntu only) |
| After dotfiles | `run_onchange_after_install-tailscale` | [Tailscale](https://tailscale.com/docs/install/linux) via the official install script; enables `tailscaled` (when `tailscale` enabled; Linux only). Authenticate with `sudo tailscale up` |
| After dotfiles | `run_onchange_after_install-diff-so-fancy` | diff-so-fancy [v1.4.10 release](https://github.com/so-fancy/diff-so-fancy/releases) binary → `~/.local/bin` (when `diff_so_fancy` enabled) |
| After dotfiles | `run_onchange_after_install-yt-dlp` | [yt-dlp](https://github.com/yt-dlp/yt-dlp) latest release binary → `~/.local/bin` (when `yt_dlp` enabled; Termux falls back to pkg/pip) |
| After dotfiles | `run_onchange_after_install-doctl` | [doctl](https://github.com/digitalocean/doctl) latest release binary → `~/.local/bin` (when `doctl` enabled) |
| After dotfiles | `run_onchange_after_install-docker` | Docker Engine via [get.docker.com](https://get.docker.com) on Linux; [Docker Desktop](https://docs.docker.com/desktop/setup/install/mac-install/) Homebrew cask `docker-desktop` on macOS (when `docker` enabled) |
| After dotfiles | `run_onchange_after_install-dropbox` | Latest official [Dropbox .deb](https://linux.dropbox.com/packages/ubuntu/) + `libayatana-appindicator3-1` for tray icon; enables `dropbox.service` user unit for autostart (when `dropbox` enabled) |
| After dotfiles | `run_onchange_after_install-onlyoffice` | Official [ONLYOFFICE Desktop Editors .deb](https://www.onlyoffice.com/download-desktop) for amd64/arm64 (when `onlyoffice` enabled) |
| After dotfiles | `run_after_install-anki` | Latest official [Anki Linux .tar.zst](https://docs.ankiweb.net/platform/linux/installing.html) from [GitHub releases](https://github.com/ankitects/anki/releases) on every apply; upgrades when behind → `sudo ./install.sh` into `/usr/local` (when `anki` enabled) |
| After dotfiles | `run_onchange_after_install-sunshine` | Latest official [Sunshine .deb](https://github.com/LizardByte/Sunshine/releases) for Ubuntu/Debian; enables `sunshine.service` user unit for Moonlight streaming (when `sunshine` enabled) |
| After dotfiles | `run_onchange_after_deploy-system` | systemd, GRUB, SSH, udev (if enabled) |
| After dotfiles | `run_onchange_after_install-nvidia-drivers` | `ubuntu-drivers install` when `/lib/modules` changes on NVIDIA hosts (DKMS/modules for new kernels); reminds to reboot if `nvidia-smi` fails |
| After dotfiles | `run_after_pull-llm-models` | VRAM → high/medium/low GGUF downloads into `by-tier/<tier>/` with sticky NVIDIA tier across driver mismatches (when `llama` enabled) |
| After dotfiles | `run_onchange_after_enable-services` | `systemctl enable` for profile units |

Set `CHEZMOI_SKIP_SYSTEM_DEPLOY=1` to skip sudo system deploy (e.g. in containers).

### Tracking manually installed apt packages

After installing packages by hand, run [scripts/apt-manual-sync](scripts/apt-manual-sync) to discover new ones and record them in [apt-manual.yaml](home/.chezmoidata/apt-manual.yaml):

```bash
./scripts/apt-manual-sync scan      # add unseen manual packages as pending
./scripts/apt-manual-sync review    # mark each pending: install | ignore | keep pending
./scripts/apt-manual-sync list      # show tracked packages
./scripts/apt-manual-sync mark foo install
```

Entries are **append-only** (status changes, never deleted). Packages marked `install` are appended to chezmoi's `apt install` on apply. `ignore` keeps them tracked but out of automated install. Already-managed packages (`packages.yaml`, profiles) are skipped on scan.

On Termux, use [scripts/pkg-manual-sync](scripts/pkg-manual-sync) the same way — it writes [pkg-manual.yaml](home/.chezmoidata/pkg-manual.yaml) and `install` entries are appended on `chezmoi apply` (Android branch of `run_onchange_before_install-packages`).

## macOS

On macOS, chezmoi reports `.chezmoi.os == "darwin"`. The [macOS profile](home/.chezmoidata/profile.macos.example.yaml) is selected automatically. Packages install with Homebrew (`brew install`); the wizard records brew formula names (`fd`, not `fd-find`).

Wayland, GDM, Sway, and other graphical-session features default to off and are force-disabled in the effective profile. macOS desktop extras stay available: WezTerm (`brew install --cask wezterm`), [AeroSpace](https://nikitabobko.github.io/AeroSpace/guide) (`nikitabobko/tap/aerospace`; `aerospace-build-patched` rebuilds 0.21.3-Beta with [PR #2342](https://github.com/nikitabobko/AeroSpace/pull/2342) to avoid the `focus --window-id` floating-window crash [#1311](https://github.com/nikitabobko/AeroSpace/issues/1311); rollback with `brew reinstall --cask aerospace`), [SketchyBar](https://github.com/FelixKratz/SketchyBar) (Waybar stand-in; `FelixKratz/formulae`), Karabiner-Elements, and [LinearMouse](https://linearmouse.app/) (`brew install --cask linearmouse`; mouse scroll by 3 lines, pointer acceleration off for mouse and trackpad, trackpad scrolling left native). Configs live under `~/.config/{wezterm,aerospace,sketchybar,linearmouse}`. `run_after_macos-desktop-activate` runs on every apply: it upgrades Karabiner-Elements when the cask is outdated, reactivates the DriverKit virtual keyboard when it is not loaded, trusts `aerospace-codesign-certificate` when that certificate is in the login keychain, and launches AeroSpace when its server is down. It does not `brew upgrade` AeroSpace, so a patched build is left in place. Grant Accessibility (and Input Monitoring for Karabiner) when macOS prompts. The `chrome_personal` feature installs `~/Applications/Chrome Personal.app` and a `chrome-personal` CLI that open Google Chrome with `--profile-directory=Personal` (the macOS twin of the Linux `chromium-personal.desktop`), so a personal Google account can run beside the work profile; sign in on the first launch. The macOS profile enables Docker; `run_onchange_after_install-docker` installs Docker Desktop (`brew install --cask docker-desktop`) and links `docker` to `/usr/local/bin/docker`. Linux-only installers (Cursor AppImage, NVIDIA, llama-swap, SwayFX builds) are no-ops. Shell plugins that Oh My Zsh expects (`fzf-tab`, `zsh-abbr`) still install via `run_onchange_after_install-tools`.

```bash
# Homebrew (if this Mac does not already have it)
NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
eval "$(/opt/homebrew/bin/brew shellenv)"   # Apple Silicon
brew install chezmoi bash git

git clone git@github.com:vantaboard/dotfiles-unix.git ~/Code/dotfiles-unix
cd ~/Code/dotfiles-unix
./scripts/dotfiles-setup --apply
```

The setup wizard needs Bash 4+ (`brew install bash`). On a recommended or `--yes` run it leaves desktop/Wayland features off.

## WSL

WSL is detected from `WSL_DISTRO_NAME` / `WSL_INTEROP` or `microsoft` in `/proc/version`. The [WSL profile](home/.chezmoidata/profile.wsl.example.yaml) keeps CLI apt tools and turns off Sway, Wayland session helpers, GDM (`sway_session`), `wl-clipboard`, and display-session deploy. The wizard prints the same recommendation and defaults those features off.

### GlazeWM (Windows tiling WM)

Optional `glazewm` feature (WSL only; off by default). Enables an i3/Sway-like tiling window manager on the Windows host, built from [PR #1481](https://github.com/glzr-io/glazewm/pull/1481) (accordion + scratchpad + sticky) plus late [#1480](https://github.com/glzr-io/glazewm/pull/1480) accordion fixes.

```bash
# In home/.chezmoidata/profile.yaml (or profile-host.yaml):
#   features:
#     glazewm: true
chezmoi apply
glazewm-build-patched -Bootstrap   # once: Git, Rust nightly, MSVC + Win11 SDK
glazewm-build-patched              # later rebuilds
```

`-Bootstrap` installs MSVC and the Windows SDK only (no VC++ redistributables). A full VCTools workload with `--includeRecommended` can fail with a missing `vc_runtimeAdditional_x86.msi` when an older redistributable's Package Cache entry was cleaned up.

Chezmoi copies the config to `%USERPROFILE%\.glzr\glazewm\config.yaml` and the build script beside the patch under `%USERPROFILE%\.local\share\`. The binary installs to `%LOCALAPPDATA%\Programs\glazewm\` (no `ui_access`; elevated windows stay unmanaged). Rollback: delete that folder, or `winget install glzr-io.glazewm` for stock.

Modifier is `lwin` (Sway Mod4). Deploy runs `setup-win-keys.ps1` (one UAC prompt) to set `DisableLockWorkstation=1` and make that value user-writable, so **Win+L** is free for focus-right; lock with **Win+Ctrl+Shift+K** (same as Sway `$mod+Ctrl+Shift+k`). Other Win chords GlazeWM binds (`Win+E`, `Win+R`, `Win+S`, `Win+1`…`8`) are taken by the WM while it is running. To restore stock Win+L locking, set that DWORD to `0` or remove it.

Status bar is [Zebar](https://github.com/glzr-io/zebar) (Waybar/SketchyBar stand-in): deploy installs it if missing, writes `%USERPROFILE%\.glzr\zebar\` with the Hipster Green bottom bar, auto-hides the Windows taskbar, and GlazeWM starts/stops Zebar with the session. Outer bottom gap is `32px` for the 26px bar.

## Termux / Android

On Termux, chezmoi reports `.chezmoi.os == "android"`. The Termux profile in [profile.termux.example.yaml](home/.chezmoidata/profile.termux.example.yaml) is **selected automatically** — no manual copy to `profile.yaml` required. Dotfile templates and git externals apply from that profile's `features:`; desktop/system run-scripts are Linux-only and no-op on Android. Package install uses the curated list in [packages.yaml](home/.chezmoidata/packages.yaml) (`packages.termux.pkg`), not the profile `packages:` array.

```bash
# Bootstrap Termux (full-upgrade before adding packages — partial upgrades break curl/openssl)
pkg update && apt full-upgrade -y
pkg install chezmoi git zsh openssh

# Track manual pkg installs (same workflow as apt-manual-sync on Ubuntu)
./scripts/pkg-manual-sync scan
./scripts/pkg-manual-sync review
```

git clone git@github.com:vantaboard/dotfiles-unix.git ~/Code/dotfiles-unix
chezmoi init --source="$HOME/Code/dotfiles-unix" --working-tree="$HOME/Code/dotfiles-unix"
chezmoi apply   # full-upgrade, installs packages, sets default shell to zsh (restart Termux after)
```

Verify OS detection and effective profile:

```bash
chezmoi execute-template '{{ .chezmoi.os }}'   # expect: android
chezmoi execute-template -f home/.chezmoitemplates/profile.tpl | head
```

To customize on Termux, write `home/.chezmoidata/profile.yaml` or `profile-host.yaml` (same as on Linux). If you ran `dotfiles-setup` on Termux, its `profile.yaml` is **merged** with the Termux profile — desktop/system flags stay off; shell tools (mise, vivid, fzf-tab, zsh-abbr) install via `run_onchange_after_install-tools`. The setup wizard targets Linux (x86_64 gum binary); prefer editing the Termux profile or a host override instead.

**Caveats on Termux:**

- **Default shell:** `chezmoi apply` runs Termux `chsh -s zsh` when the zsh feature is enabled. **Restart the Termux app** (not just `exec zsh`) so new sessions pick up `~/.termux/shell`.
- **Package upgrades:** Termux is rolling-release; never run bare `pkg install` / `pkg upgrade` on a stale system. Always `apt full-upgrade` first (chezmoi does this before installing dotfile packages). Partial upgrades desync `openssl`, `libcurl`, and `libngtcp2` and break `curl`/`git`.
- **Git / HTTPS clones:** If HTTPS git still fails after a full upgrade, use SSH (default via `~/.gitconfig`) or `apt reinstall openssl libngtcp2 libcurl curl git`.
- **Externals / plugins:** fzf-tab and zsh-abbr install via `run_onchange_after_install-tools` (not chezmoi externals). fzf-tab must be the last OMZ plugin (see [Aloxaf/fzf-tab](https://github.com/Aloxaf/fzf-tab)); keep `omz_fzf` off when using fzf-tab. zsh-abbr v6+ needs the `zsh-job-queue` git submodule — if you see "problem finishing installing dependencies", run `chezmoi apply` (re-inits submodules) or `rm -rf ~/zsh-abbr && chezmoi apply`. User abbreviations are tracked at `~/.config/zsh-abbr/user-abbreviations` (chezmoi: `home/dot_config/zsh-abbr/user-abbreviations`). See [zsh-abbr#156](https://github.com/olets/zsh-abbr/issues/156).
- **fzf binary:** `run_after_install-fzf` is Linux-only. The git external `~/.fzf` is still fetched; rely on `pkg install fzf` (included in the Termux package list) rather than `~/.fzf/bin/fzf`.
- **Neovim / Telescope:** `telescope-fzf-native` must be **compiled** after install (`make` in the plugin dir). Termux needs `clang` and `make` (in the pkg list). The PackChanged hook runs `make` on install/update; if `libfzf.so` is still missing, run `make` in `~/.local/share/nvim/site/pack/core/opt/telescope-fzf-native`. Telescope falls back to the built-in sorter if the native library is absent.
- **Neovim / clipboard:** System clipboard uses `termux-clipboard-set` / `termux-clipboard-get` from the `termux-api` pkg (included in the Termux package list). Install the [Termux:API](https://github.com/termux/termux-api) Android app and grant it permission — without the app, `:checkhealth` will warn that no clipboard tool was found. Test with `termux-clipboard-set hi && termux-clipboard-get`. Shell bindings (`~/.bindings`) and `clip_copy` / `notify_user` in `~/.export` use the same API; notifications use `termux-toast` instead of `notify-send`.
- **trash-cli:** Installed via `run_onchange_after_install-tools` (git clone + Python venv; `trash-*` in `~/.local/bin`). On Termux, psutil is installed from the `python-psutil` pkg when available, otherwise built from source with Termux’s [Android patch](https://github.com/termux/termux-packages/blob/master/packages/python-psutil/android.patch). Some volume-scan commands may need `TRASH_VOLUMES=$PWD` — see [trash-cli#348](https://github.com/andreafrancia/trash-cli/issues/348).
- **Powerlevel10k:** Install a Nerd Font in the Termux app (e.g. `~/.termux/font.ttf` + `termux-reload-settings`) for prompt icons.
- **mise:** Termux only — `pkg install mise` ([termux-packages#29075](https://github.com/termux/termux-packages/pull/29075)). Do **not** use `curl https://mise.run` on Android (produces unrunnable glibc binaries). `install-tools` removes any broken `~/.local/bin/mise` and installs via pkg only. If `pkg install mise` fails, your mirror may lag — run `termux-change-repo` or wait for sync. Set `mise: false` in profile until pkg works. Linux uses `mise.run` as usual.
- **Local LLM (llama.cpp):** Linux installs `llama-server` + `llama-swap` via `run_onchange_after_install-llama.sh.tmpl` and downloads pinned Hugging Face GGUFs to `~/.local/share/llama.cpp/models/`. The OpenAI-compatible API listens on `http://127.0.0.1:9292` (`coder` for Minuet FIM completions, `chat` for Avante). Enable with `llama: true` in profile. Termux uses `pkg install llama-cpp` and a runit `llama-server` service on the same port (no llama-swap). Logs: `$PREFIX/var/log/sv/llama-server/current`. If `sv up llama-server` warns about `supervise/ok`, run `source $PREFIX/etc/profile.d/start-services.sh`, wait a few seconds, then `sv-enable llama-server && sv up llama-server` again. **Migrating from Ollama:** after `chezmoi apply`, disable the old service (`sudo systemctl disable --now ollama`) and remove `~/.ollama` manually if you want the disk back (~15GB).
- **aichat:** With `llama: true`, `run_onchange_after_install-tools` installs [aichat](https://github.com/sigoden/aichat) via `cargo install`, [argc](https://github.com/sigoden/argc) + [llm-functions](https://github.com/sigoden/llm-functions), and a `~/.local/bin/aichat` wrapper. Bare interactive `aichat` opens an fzf session picker (`+ New session` or resume); any args / pipes pass through to the real binary (`~/.cargo/bin/aichat`). Tools (no API keys): DuckDuckGo `web_search`, `locate_binary`, `command_help`, `man_page`. Config: `~/.config/aichat/config.yaml` → llama-swap (`model: llama-swap:chat`, also `coder`). Legacy Textual `prompt`/`~/prompt` is no longer installed; old history under `~/.local/share/prompt/` is left alone if present.
- **wl-clipboard / desktop / system:** Leave disabled in the Termux profile; no Wayland clipboard, systemd, or GRUB on Android.

## CI / E2E testing

```bash
docker build -f Dockerfile.test -t dotfiles-e2e .
docker run --rm dotfiles-e2e
```

CI uses the committed minimal profile in [profile-ci.yaml](home/.chezmoidata/profile-ci.yaml) for the Ubuntu Docker job, and [profile-ci-macos.yaml](home/.chezmoidata/profile-ci-macos.yaml) on `macos-latest`.

## System config and VPN

- [docs/system-audit.md](docs/system-audit.md) — what system config is tracked vs manual
- [docs/vpn-setup.md](docs/vpn-setup.md) — WireGuard/OpenVPN/Proton setup (never committed to this public repo)

## Repo layout

```
.chezmoiroot              → "home"
home/                     → chezmoi source state (dot_* files)
home/.chezmoidata/        → setup-catalog, profiles, apt-manual.yaml, pkg-manual.yaml
scripts/apt-manual-sync   → track manual apt installs for chezmoi (Ubuntu)
scripts/pkg-manual-sync   → track manual Termux pkg installs for chezmoi
scripts/dotfiles-setup    → interactive setup wizard
.github/workflows/        → CI
tests/                    → smoke tests and lint
docs/                     → system config audit
```
