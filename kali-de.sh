#!/usr/bin/env bash
# KaliDE — Kali-inspired desktop customization for Linux.
# Maintainer-tested: Fedora KDE Plasma 6; Debian 13 GNOME 48. Other combinations require --experimental.
set -Eeuo pipefail
IFS=$'\n\t'

# Keep this internal id stable: existing installs store rollback snapshots and caches under it.
APP="kali-de"
BRAND="KaliDE"
VERSION="1.1.6"
HOME_DIR="${HOME:?HOME is not set}"
STATE_ROOT="${XDG_STATE_HOME:-$HOME_DIR/.local/state}/$APP"
BACKUP_DIR="$STATE_ROOT/backup"
CACHE_ROOT="${XDG_CACHE_HOME:-$HOME_DIR/.cache}/$APP/sources"
DATA_HOME="${XDG_DATA_HOME:-$HOME_DIR/.local/share}"
if [[ "$DATA_HOME" != "$HOME_DIR/"* ]]; then
  printf '[KaliDE] ERROR: XDG_DATA_HOME must be inside your home directory for safe rollback.\n' >&2
  exit 1
fi
DATA_REL="${DATA_HOME#"$HOME_DIR/"}"

KALI_THEMES_URL="https://gitlab.com/kalilinux/packages/kali-themes.git"
KALI_WALLPAPERS_URL="https://gitlab.com/kalilinux/packages/kali-wallpapers.git"
KALI_DEFAULTS_URL="https://gitlab.com/kalilinux/packages/kali-defaults.git"
KALI_ADW_GTK3_URL="https://gitlab.com/kalilinux/packages/adw-gtk3-kali.git"
FLAT_REMIX_URL="https://github.com/daniruiz/flat-remix.git"

KALI_LOOK_ID="org.kali.kalidark.desktop"
BREEZE_DARK_ID="org.kde.breezedark.desktop"
BREEZE_LIGHT_ID="org.kde.breeze.desktop"
DASH_TO_DOCK_UUID="dash-to-dock@micxgx.gmail.com"
DASH_TO_DOCK_SCHEMA="org.gnome.shell.extensions.dash-to-dock"

# Runtime platform data. Fedora KDE Plasma 6 and Debian 13 GNOME 48 are tested.
# Other distributions/desktop combinations require the explicit --experimental flag.
OS_ID="unknown"
OS_LIKE=""
OS_PRETTY_NAME="unknown Linux"
OS_VERSION_ID=""
PACKAGE_MANAGER=""
PRIVILEGE_CMD=""
DESKTOP_KIND="unknown"
EXPERIMENTAL=0
APT_UPDATED=0

log()  { printf '\033[1;34m[KaliDE]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[KaliDE]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[KaliDE]\033[0m WARNING: %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[KaliDE]\033[0m ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<USAGE
KaliDE $VERSION — Kali-inspired desktop customization for Linux

Maintainer-tested combinations:
  Fedora Linux + KDE Plasma 6
  Debian GNU/Linux 13 (Trixie) + GNOME 48

Experimental (not yet validated by the maintainer):
  Fedora GNOME and other Linux distributions / desktop combinations.
  Package managers detected: DNF, APT, Pacman, Zypper and APK.

Usage:
  ./kali-de.sh install [options]
  ./kali-de.sh restore [--original]
  ./kali-de.sh status
  ./kali-de.sh help

Install options:
  --experimental       Allow target OS/desktop combinations not listed as maintainer-tested.
  --with-zsh           Install Zsh + available plugins, Kali's .zshrc and the two-line prompt.
  --set-default-shell  Also make Zsh the login shell (requires --with-zsh).
  --no-apply           Copy assets but do not apply desktop appearance settings.
  --no-wallpapers      Skip the Kali wallpapers repository and image copy.

Restore:
  restore              Restore pre-install appearance settings and KaliDE-managed assets.
  restore --original   Also restore saved desktop configuration files exactly.

Notes:
  * Fedora KDE Plasma 6 and Debian 13 GNOME 48 are maintainer-tested. Other target combinations are experimental.
  * Kali Linux itself is intentionally not a target; Kali repositories are used only as upstream asset sources.
  * Theme assets are installed in the current user's home directory; no Kali repositories are added to the host.
  * KDE gets Plasma/Global Theme and Konsole integration. GNOME gets GTK/icon and optional Shell theme integration.
  * Other desktops receive GTK/icon/wallpaper assets only; desktop-specific layout is not changed.
  * GNOME installs and enables Dash to Dock where a distribution package is available, then applies a translucent dock style.
  * GNOME Console uses Fira Code at 10 pt when its custom-font settings are available; its native transparency is enabled separately.
  * Konsole uses Fira Code at 10 pt in the KaliDE profile; the font package is installed from the target distribution's repository where mapped.
  * The script does not reset or rearrange KDE panels/docks.
  * Wallpapers are copied to ~/Pictures/Kali; choose one manually. Normal restore keeps this archive.
  * Panel Colorizer is optional and documented in docs/PANEL-COLORIZER.md.
  * Root gets a red prompt in /root/.zshrc (backed up and restored); root's login shell is not changed.
USAGE
}

detect_desktop_kind() {
  local current
  current="${XDG_CURRENT_DESKTOP:-} ${XDG_SESSION_DESKTOP:-} ${DESKTOP_SESSION:-}"
  current="${current,,}"

  if [[ -n "${KDE_FULL_SESSION:-}" || "$current" == *kde* || "$current" == *plasma* ]]; then
    DESKTOP_KIND="kde"
  elif [[ "$current" == *gnome* ]]; then
    DESKTOP_KIND="gnome"
  elif [[ "$current" == *xfce* ]]; then
    DESKTOP_KIND="xfce"
  elif [[ "$current" == *cinnamon* ]]; then
    DESKTOP_KIND="cinnamon"
  elif [[ "$current" == *mate* ]]; then
    DESKTOP_KIND="mate"
  elif [[ "$current" == *lxqt* ]]; then
    DESKTOP_KIND="lxqt"
  else
    DESKTOP_KIND="gtk"
  fi
}

detect_package_manager() {
  if command -v dnf >/dev/null 2>&1; then PACKAGE_MANAGER="dnf"
  elif command -v apt-get >/dev/null 2>&1; then PACKAGE_MANAGER="apt-get"
  elif command -v pacman >/dev/null 2>&1; then PACKAGE_MANAGER="pacman"
  elif command -v zypper >/dev/null 2>&1; then PACKAGE_MANAGER="zypper"
  elif command -v apk >/dev/null 2>&1; then PACKAGE_MANAGER="apk"
  else PACKAGE_MANAGER=""
  fi

  if command -v sudo >/dev/null 2>&1; then PRIVILEGE_CMD="sudo"
  elif command -v doas >/dev/null 2>&1; then PRIVILEGE_CMD="doas"
  else PRIVILEGE_CMD=""
  fi
}

run_privileged() {
  [[ -n "$PRIVILEGE_CMD" ]] || die "Neither sudo nor doas is available for this privileged operation."
  "$PRIVILEGE_CMD" "$@"
}

load_os_release() {
  [[ -r /etc/os-release ]] || die "Cannot identify the operating system (/etc/os-release is missing)."
  # shellcheck disable=SC1091
  . /etc/os-release
  OS_ID="${ID:-unknown}"
  OS_LIKE="${ID_LIKE:-}"
  OS_PRETTY_NAME="${PRETTY_NAME:-$OS_ID}"
  OS_VERSION_ID="${VERSION_ID:-}"
}

reject_upstream_os() {
  # Kali is the source of the assets, not a target for KaliDE customization.
  # Keep this guard unconditional, including when --experimental is supplied.
  if [[ "${OS_ID,,}" == "kali" ]]; then
    die "Kali Linux is an upstream asset source, not a KaliDE target. Install KaliDE on Fedora, Debian, Ubuntu, Arch, openSUSE or another supported non-Kali Linux distribution."
  fi
}

install_packages() {
  (($#)) || return 0
  [[ -n "$PRIVILEGE_CMD" ]] || die "sudo or doas is required to install system packages."
  case "$PACKAGE_MANAGER" in
    dnf)
      run_privileged dnf install -y "$@"
      ;;
    apt-get)
      if ((APT_UPDATED == 0)); then
        run_privileged apt-get update
        APT_UPDATED=1
      fi
      run_privileged apt-get install -y "$@"
      ;;
    pacman)
      # Do not run -Sy alone: Arch-based systems should not be partially upgraded.
      # Use the already-synchronised local package database; users can update the
      # full system separately with their normal maintenance workflow.
      run_privileged pacman -S --needed --noconfirm "$@"
      ;;
    zypper)
      run_privileged zypper --non-interactive install -y "$@"
      ;;
    apk)
      run_privileged apk add "$@"
      ;;
    *)
      die "No supported package manager was detected. Install these packages manually: $*"
      ;;
  esac
}

# Fira Code is installed from the target distribution's own package repository.
# The mappings below are the upstream project's documented package names, with
# openSUSE's package name taken from SUSE Package Hub.
fira_code_package_for_os() {
  case "${OS_ID,,}" in
    debian|ubuntu|linuxmint|pop) printf '%s\n' fonts-firacode ;;
    fedora) printf '%s\n' fira-code-fonts ;;
    arch|manjaro|endeavouros) printf '%s\n' ttf-fira-code ;;
    opensuse*|opensuse-tumbleweed|opensuse-leap) printf '%s\n' fira-code-fonts ;;
    *) return 1 ;;
  esac
}

fira_code_font_available() {
  command -v fc-match >/dev/null 2>&1 || return 1
  fc-match -f '%{family}\n' 'Fira Code' 2>/dev/null | grep -Fxq 'Fira Code'
}

install_fira_code_font() {
  local package
  if [[ "${NO_APPLY:-0}" == "1" ]]; then
    log "Skipping Fira Code package installation (--no-apply)."
    return 0
  fi
  if fira_code_font_available; then
    log 'Fira Code is already installed.'
    return 0
  fi

  package="$(fira_code_package_for_os)" || {
    warn "No verified Fira Code package mapping for '$OS_ID'; install Fira Code manually to use the requested terminal font."
    return 0
  }
  if [[ -z "$PACKAGE_MANAGER" || -z "$PRIVILEGE_CMD" ]]; then
    warn "Fira Code is not installed and package installation is unavailable; install '$package' manually."
    return 0
  fi

  log "Installing Fira Code font package '$package'..."
  if ! install_packages "$package"; then
    warn "Could not install '$package'; terminal settings will still request Fira Code and may use a fallback font until it is installed."
    return 0
  fi
  command -v fc-cache >/dev/null 2>&1 && fc-cache -f >/dev/null 2>&1 || true
  if fira_code_font_available; then
    ok 'Installed Fira Code; terminals will use Fira Code at 10 pt.'
  else
    warn "Package '$package' was installed, but Fontconfig cannot yet resolve 'Fira Code'. Restart the session or check the package installation."
  fi
}

is_tested_platform() {
  case "$OS_ID:$DESKTOP_KIND" in
    fedora:kde)
      return 0
      ;;
    debian:gnome)
      [[ "${OS_VERSION_ID%%.*}" == "13" ]]
      return
      ;;
    *)
      return 1
      ;;
  esac
}

require_user_session() {
  [[ "${EUID:-$(id -u)}" -ne 0 ]] || die "Do not run this script as root. Run it as your desktop user."
  [[ "$(uname -s)" == "Linux" ]] || die "KaliDE currently supports Linux systems only."
  load_os_release
  reject_upstream_os
  detect_package_manager
  detect_desktop_kind

  if is_tested_platform; then
    if [[ "$OS_ID" == "debian" ]]; then
      log "Detected maintainer-tested combination: Debian 13 GNOME 48."
    else
      log "Detected maintainer-tested combination: $OS_PRETTY_NAME / KDE Plasma."
    fi
  else
    if ((EXPERIMENTAL == 0)); then
      die "Detected $OS_PRETTY_NAME / $DESKTOP_KIND. Tested combinations: Fedora KDE Plasma 6 and Debian 13 GNOME 48. Re-run with --experimental to continue at your own risk."
    fi
    warn "UNTESTED PLATFORM: $OS_PRETTY_NAME / $DESKTOP_KIND. Tested combinations: Fedora KDE Plasma 6 and Debian 13 GNOME 48."
  fi

  if [[ -z "$PACKAGE_MANAGER" ]]; then
    warn "No supported package manager detected. Theme installation can continue if git is installed; optional package installation will not work."
  fi
  if [[ -z "$PRIVILEGE_CMD" ]]; then
    warn "Neither sudo nor doas was detected. KaliDE can still copy user-level theme assets, but cannot install packages or manage root's Zsh config."
  fi
}

ensure_tools() {
  local missing=()
  command -v git >/dev/null 2>&1 || missing+=(git)
  if ((${#missing[@]})); then
    [[ -n "$PACKAGE_MANAGER" ]] || die "Missing ${missing[*]} and no supported package manager is available. Install them manually."
    log "Installing required tools: ${missing[*]}"
    install_packages "${missing[@]}"
  fi
}

manifest_has() {
  local category="$1" rel="$2"
  [[ -f "$BACKUP_DIR/manifest.tsv" ]] && awk -F '\t' -v c="$category" -v p="$rel" '$2==c && $3==p {found=1} END {exit !found}' "$BACKUP_DIR/manifest.tsv"
}

backup_path() {
  local rel="$1" category="$2" target="$HOME_DIR/$1" backup_target="$BACKUP_DIR/original/$1" state
  mkdir -p "$BACKUP_DIR/original"
  touch "$BACKUP_DIR/manifest.tsv"
  if manifest_has "$category" "$rel"; then return 0; fi
  if [[ -e "$target" || -L "$target" ]]; then
    mkdir -p "$(dirname "$backup_target")"
    cp -a -- "$target" "$backup_target"
    state="present"
  else
    state="absent"
  fi
  printf '%s\t%s\t%s\n' "$state" "$category" "$rel" >> "$BACKUP_DIR/manifest.tsv"
}

start_backup() {
  if [[ ! -f "$BACKUP_DIR/created" ]]; then
    mkdir -p "$BACKUP_DIR"
    : > "$BACKUP_DIR/manifest.tsv"
    # Settings that a Plasma look-and-feel application can update.
    local rel
    for rel in \
      .config/kdeglobals \
      .config/plasmarc \
      .config/kwinrc \
      .config/ksplashrc \
      .config/kscreenlockerrc \
      .config/kcminputrc \
      .config/plasma-org.kde.plasma.desktop-appletsrc; do
      backup_path "$rel" settings
    done
    # User shell config is restored by the normal rollback.
    backup_path .zshrc shell
    if command -v getent >/dev/null 2>&1; then
      getent passwd "$(id -un)" | awk -F: '{print $7}' > "$BACKUP_DIR/original-login-shell.txt" || true
    fi
    date -Is > "$BACKUP_DIR/created"
    ok "Created rollback snapshot: $BACKUP_DIR"
  else
    log "Keeping the original rollback snapshot from $(cat "$BACKUP_DIR/created")."
  fi
}

clone_or_update() {
  local url="$1" destination="$2"
  mkdir -p "$(dirname "$destination")"
  if [[ -d "$destination/.git" ]]; then
    log "Updating $(basename "$destination") from its configured upstream branch..."
    git -C "$destination" pull --ff-only || warn "Could not fast-forward $(basename "$destination"); using its existing checkout."
  else
    rm -rf -- "$destination"
    log "Cloning $(basename "$destination") from the repository's default branch..."
    # Do not hard-code a branch name: Kali package projects use their own
    # default branch names, and those names can change independently.
    git clone --depth 1 "$url" "$destination"
  fi
}

clone_wallpapers_sparse() {
  local url="$1" destination="$2" promisor latest_year
  mkdir -p "$(dirname "$destination")"

  if [[ -d "$destination/.git" ]]; then
    promisor="$(git -C "$destination" config --bool remote.origin.promisor 2>/dev/null || printf 'false')"
    if [[ "$promisor" != "true" ]]; then
      # Earlier development builds downloaded the complete wallpaper repository (hundreds of MiB).
      # Replace that cache with a blobless sparse clone; this path is only under ~/.cache.
      warn "Replacing the previous full wallpaper checkout with a filtered sparse clone."
      rm -rf -- "$destination"
    else
      log "Updating the sparse Kali wallpapers checkout..."
      git -C "$destination" pull --ff-only || warn "Could not update wallpapers; using the existing checkout."
    fi
  fi

  if [[ ! -d "$destination/.git" ]]; then
    rm -rf -- "$destination"
    log "Cloning only Git metadata for Kali wallpapers (partial clone)..."
    git clone --depth 1 --filter=blob:none --sparse "$url" "$destination" || \
      die "Could not create a filtered sparse clone of kali-wallpapers. Update Git or check GitLab connectivity; refusing to silently download the entire wallpaper archive."
  fi

  latest_year="$(git -C "$destination" ls-tree -d --name-only HEAD | grep -E '^20[0-9]{2}$' | sort -V | tail -n 1 || true)"
  [[ -n "$latest_year" ]] || die "Could not detect a year directory in kali-wallpapers."
  git -C "$destination" sparse-checkout init --cone >/dev/null
  git -C "$destination" sparse-checkout set "$latest_year"
  WALLPAPER_YEAR="$latest_year"
  log "Selected wallpaper release: $WALLPAPER_YEAR (sparse checkout)."
}

copy_dir_managed() {
  local source="$1" rel_target="$2" category="${3:-assets}" target link removed=0
  [[ -d "$source" ]] || return 0
  backup_path "$rel_target" "$category"
  target="$HOME_DIR/$rel_target"
  mkdir -p "$(dirname "$target")"
  rm -rf -- "$target"
  mkdir -p "$target"

  # Preserve the upstream tree's symlinks instead of dereferencing them. This
  # avoids cp -L failures on dangling/cyclic aliases and keeps valid relative
  # links working when their targets are included in the copied tree.
  cp -a -- "$source/." "$target/"
  while IFS= read -r -d '' link; do
    if [[ ! -e "$link" ]]; then
      rm -f -- "$link"
      removed=$((removed + 1))
    fi
  done < <(find "$target" -type l -print0)

  ok "Installed $rel_target"
  if ((removed > 0)); then
    warn "Skipped $removed broken or cyclic symlinks while copying $rel_target."
  fi
}

copy_flat_remix_theme() {
  local source="$1" rel_target="$2" target link removed=0
  [[ -d "$source" ]] || die "Flat-Remix-Blue-Dark was not found in the Flat Remix checkout."
  [[ -f "$source/index.theme" ]] || die "Flat-Remix-Blue-Dark has no index.theme; refusing to install an incomplete icon theme."

  backup_path "$rel_target" assets
  target="$HOME_DIR/$rel_target"
  mkdir -p "$(dirname "$target")"
  rm -rf -- "$target"
  mkdir -p "$target"

  # Preserve links rather than dereferencing them. The upstream icon set contains
  # a few broken/cyclic aliases; dereferencing them with cp -aL makes cp fail.
  cp -a -- "$source/." "$target/"

  # Keep valid relative aliases; remove only dangling/cyclic links that cannot
  # resolve in the installed theme directory. Missing icons fall back normally.
  while IFS= read -r -d '' link; do
    if [[ ! -e "$link" ]]; then
      rm -f -- "$link"
      removed=$((removed + 1))
    fi
  done < <(find "$target" -type l -print0)

  ok "Installed $rel_target (symlinks preserved safely)."
  if ((removed > 0)); then
    warn "Skipped $removed broken or cyclic Flat Remix icon links; the rest of the theme was installed."
  fi
}

copy_file_managed() {
  local source="$1" rel_target="$2"
  [[ -e "$source" || -L "$source" ]] || return 0
  backup_path "$rel_target" assets
  local target="$HOME_DIR/$rel_target"
  mkdir -p "$(dirname "$target")"
  rm -f -- "$target"
  # Dereference repository symlinks; this avoids broken relative links outside the checkout.
  cp -L -- "$source" "$target"
  ok "Installed $rel_target"
}

install_plasma_assets() {
  local themes="$1" source name

  for source in "$themes"/share/plasma/desktoptheme/kali "$themes"/share/plasma/desktoptheme/kali-purple; do
    [[ -d "$source" ]] && copy_dir_managed "$source" "$DATA_REL/plasma/desktoptheme/$(basename "$source")"
  done

  if [[ -d "$themes/share/plasma/look-and-feel" ]]; then
    while IFS= read -r -d '' source; do
      name="$(basename "$source")"
      [[ "$name" == org.kali.* ]] && copy_dir_managed "$source" "$DATA_REL/plasma/look-and-feel/$name"
    done < <(find -L "$themes/share/plasma/look-and-feel" -mindepth 1 -maxdepth 1 -type d -print0)
  fi

  if [[ -d "$themes/share/color-schemes" ]]; then
    while IFS= read -r -d '' source; do
      name="$(basename "$source")"
      [[ "$name" == Kali*.colors ]] && copy_file_managed "$source" "$DATA_REL/color-schemes/$name"
    done < <(find -L "$themes/share/color-schemes" -maxdepth 1 -type f -name 'Kali*.colors' -print0)
  fi

  if [[ -d "$themes/share/aurorae/themes" ]]; then
    while IFS= read -r -d '' source; do
      name="$(basename "$source")"
      copy_dir_managed "$source" "$DATA_REL/aurorae/themes/$name"
    done < <(find "$themes/share/aurorae/themes" -mindepth 1 -maxdepth 1 -type d -print0)
  else
    log "No Aurorae theme directory in this Kali source revision; keeping Breeze window decorations."
  fi

  install_konsole_assets "$themes"
}

install_gtk_theme_assets() {
  local themes="$1" source name
  [[ -d "$themes/share/themes" ]] || { warn "Kali GTK/GNOME theme directory was not found in kali-themes."; return 0; }

  # Copy all Kali-prefixed theme roots (including GNOME Shell CSS subtrees such
  # as Kali/gnome-shell when the current upstream checkout provides them).
  while IFS= read -r -d '' source; do
    name="$(basename "$source")"
    copy_dir_managed "$source" "$DATA_REL/themes/$name"
  done < <(find -L "$themes/share/themes" -mindepth 1 -maxdepth 1 -type d -name 'Kali*' -print0)
}

install_kali_assets() {
  local themes="$CACHE_ROOT/kali-themes" icons="$CACHE_ROOT/flat-remix" wallpapers="$CACHE_ROOT/kali-wallpapers"
  clone_or_update "$KALI_THEMES_URL" "$themes"
  clone_or_update "$FLAT_REMIX_URL" "$icons"
  if ((INSTALL_WALLPAPERS)); then
    clone_wallpapers_sparse "$KALI_WALLPAPERS_URL" "$wallpapers"
  fi

  # Shared assets: usable by GNOME, KDE and GTK-based sessions.
  install_gtk_theme_assets "$themes"
  copy_flat_remix_theme "$icons/Flat-Remix-Blue-Dark" "$DATA_REL/icons/Flat-Remix-Blue-Dark"

  if ((INSTALL_WALLPAPERS)); then
    if [[ -d "$wallpapers/$WALLPAPER_YEAR/backgrounds" ]]; then
      copy_dir_managed "$wallpapers/$WALLPAPER_YEAR/backgrounds" "Pictures/Kali/$WALLPAPER_YEAR" wallpaper
    else
      warn "No backgrounds directory found for Kali wallpapers $WALLPAPER_YEAR."
    fi
  else
    log "Skipping Kali wallpapers (--no-wallpapers)."
  fi

  case "$DESKTOP_KIND" in
    kde)
      install_fira_code_font
      install_plasma_assets "$themes"
      ;;
    gnome)
      install_fira_code_font
      install_adw_gtk3_kali_assets
      install_gnome_dash_to_dock
      log "GNOME detected: installed Kali GTK, Adw GTK3, icon and Dash to Dock assets; GNOME settings will be applied separately."
      ;;
    *)
      warn "Desktop '$DESKTOP_KIND' is in experimental GTK-only mode: copied assets are available for manual selection; panel/dock and shell settings are not changed."
      ;;
  esac
}

install_gnome_dash_to_dock() {
  local package="" extension_list="" extension_dir="/usr/share/gnome-shell/extensions/$DASH_TO_DOCK_UUID"
  local user_extension_dir="$DATA_HOME/gnome-shell/extensions/$DASH_TO_DOCK_UUID"

  if [[ "${NO_APPLY:-0}" == "1" ]]; then
    log "Skipping Dash to Dock installation/configuration (--no-apply)."
    return 0
  fi

  case "${OS_ID,,}" in
    debian|ubuntu|linuxmint|pop)
      package="gnome-shell-extension-dashtodock"
      ;;
    fedora)
      package="gnome-shell-extension-dash-to-dock"
      ;;
    arch|manjaro|endeavouros)
      package="gnome-shell-extension-dash-to-dock"
      ;;
    opensuse*|opensuse-tumbleweed|opensuse-leap)
      package="gnome-shell-extension-dash-to-dock"
      ;;
    *)
      warn "No known Dash to Dock package name for '$OS_ID'; install the extension manually from GNOME Extensions."
      return 0
      ;;
  esac

  # Do not rely exclusively on `gnome-extensions list`: newly installed
  # system-wide extensions may not appear in the running shell until it reloads.
  if [[ ! -f "$extension_dir/metadata.json" && ! -f "$user_extension_dir/metadata.json" ]]; then
    if [[ -z "$PRIVILEGE_CMD" ]]; then
      warn "Dash to Dock is not installed and neither sudo nor doas is available. Install '$package' manually."
      return 0
    fi
    log "Installing Dash to Dock package '$package'..."
    if ! install_packages "$package"; then
      warn "Could not install '$package'. GNOME theme assets are still installed; Dash to Dock can be installed manually."
      return 0
    fi
  fi

  if [[ ! -f "$extension_dir/metadata.json" && ! -f "$user_extension_dir/metadata.json" ]]; then
    # Some packaging/session combinations expose the extension via gnome-extensions
    # before the conventional directory check; use that as an additional signal.
    if command -v gnome-extensions >/dev/null 2>&1; then
      extension_list="$(gnome-extensions list 2>/dev/null || true)"
    fi
    if ! grep -Fxq "$DASH_TO_DOCK_UUID" <<< "$extension_list"; then
      warn "Dash to Dock package was requested, but its metadata was not found. Check whether '$package' installed successfully, then log out and back in."
      return 0
    fi
  fi

  backup_gsettings_key org.gnome.shell enabled-extensions
  if command -v gnome-extensions >/dev/null 2>&1; then
    if gnome-extensions enable "$DASH_TO_DOCK_UUID"; then
      ok "Dash to Dock is enabled (or was already enabled)."
    else
      warn "GNOME Shell did not enable Dash to Dock in the current session. The settings below will still be prepared; log out and back in, then run: gnome-extensions enable $DASH_TO_DOCK_UUID"
    fi
  else
    warn "gnome-extensions CLI is unavailable; Dash to Dock is installed but must be enabled from the Extensions app."
  fi

  # Configure the schema even if the shell needs a session restart before the
  # extension becomes active. This also avoids silently leaving Debian's default 0.8.
  if gsettings_key_available "$DASH_TO_DOCK_SCHEMA" background-opacity; then
    set_gsettings_managed "$DASH_TO_DOCK_SCHEMA" dock-position "'BOTTOM'"
    set_gsettings_managed "$DASH_TO_DOCK_SCHEMA" transparency-mode "'FIXED'"
    set_gsettings_managed "$DASH_TO_DOCK_SCHEMA" background-opacity "0.72"
    set_gsettings_managed "$DASH_TO_DOCK_SCHEMA" custom-background-color "true"
    set_gsettings_managed "$DASH_TO_DOCK_SCHEMA" background-color "'#151923'"
    ok "Configured Dash to Dock with a fixed, translucent Kali-style background (72% opacity)."
  else
    warn "Dash to Dock's GSettings schema is not available yet; log out and back in after package installation, then rerun KaliDE."
  fi
}

ensure_adw_build_tools() {
  local missing=()
  command -v meson >/dev/null 2>&1 || missing+=(meson)
  command -v sassc >/dev/null 2>&1 || missing+=(sassc)
  command -v ninja >/dev/null 2>&1 || missing+=(ninja)
  ((${#missing[@]} == 0)) && return 0

  if [[ -z "$PACKAGE_MANAGER" || -z "$PRIVILEGE_CMD" ]]; then
    warn "Adw GTK3 needs Meson, sassc and Ninja to compile its CSS. Install them manually; retaining the Kali GTK fallback."
    return 1
  fi

  log "Installing Adw GTK3 build tools: ${missing[*]}"
  case "$PACKAGE_MANAGER" in
    dnf|apt-get) install_packages meson sassc ninja-build || return 1 ;;
    pacman|zypper|apk) install_packages meson sassc ninja || return 1 ;;
    *) warn "No package mapping for Adw GTK3 build tools; retaining the Kali GTK fallback."; return 1 ;;
  esac

  command -v meson >/dev/null 2>&1 &&
    command -v sassc >/dev/null 2>&1 &&
    command -v ninja >/dev/null 2>&1
}

create_adw_blue_variants() {
  local name rel target version
  for name in adw-gtk3-blue adw-gtk3-blue-dark; do
    rel="$DATA_REL/themes/$name"
    backup_path "$rel" assets
    target="$HOME_DIR/$rel"
    rm -rf -- "$target"
    mkdir -p "$target"
    cat > "$target/index.theme" <<THEME
[Desktop Entry]
Type=X-GNOME-Metatheme
Name=$name
Comment=Kali blue accent variant of Adw GTK3
THEME
    for version in 3 4; do
      [[ -d "$DATA_HOME/themes/adw-gtk3/gtk-$version.0" ]] || continue
      mkdir -p "$target/gtk-$version.0"
      if [[ "$name" == "adw-gtk3-blue" ]]; then
        cat > "$target/gtk-$version.0/gtk.css" <<CSS
@import "../../adw-gtk3/gtk-$version.0/gtk.css";
@define-color accent_bg_color #2777ff;
CSS
        if [[ -f "$DATA_HOME/themes/adw-gtk3-dark/gtk-$version.0/gtk.css" ]]; then
          cat > "$target/gtk-$version.0/gtk-dark.css" <<CSS
@import "../../adw-gtk3-dark/gtk-$version.0/gtk.css";
@define-color accent_bg_color #2777ff;
CSS
        fi
      else
        cat > "$target/gtk-$version.0/gtk.css" <<CSS
@import "../../adw-gtk3-dark/gtk-$version.0/gtk.css";
@define-color accent_bg_color #2777ff;
CSS
        cp -f "$target/gtk-$version.0/gtk.css" "$target/gtk-$version.0/gtk-dark.css"
      fi
    done
    ok "Installed $name"
  done
}

install_adw_gtk3_kali_assets() {
  local repo="$CACHE_ROOT/adw-gtk3-kali" build_dir stage_dir theme_root name
  clone_or_update "$KALI_ADW_GTK3_URL" "$repo"

  # The upstream theme is SCSS source, not a directly installable theme tree.
  # Kali's Debian package builds it with Meson + sassc; mirror that process into
  # a temporary DESTDIR so the generated gtk.css and libadwaita.css are present.
  git -C "$repo" submodule update --init --depth 1 --recursive || \
    warn "Could not initialise the adw-gtk3-kali source submodule; checking staged theme files."

  if [[ -d "$repo/gtk/src/adw-gtk3" && -d "$repo/gtk/src/adw-gtk3-dark" && -f "$repo/meson.build" ]]; then
    if ! ensure_adw_build_tools; then
      warn "Skipping Adw GTK3 compilation. Kali GTK themes and icons remain available."
      return 0
    fi

    build_dir="$(mktemp -d "$CACHE_ROOT/adw-build.XXXXXX")"
    stage_dir="$(mktemp -d "$CACHE_ROOT/adw-stage.XXXXXX")"
    if ! meson setup "$build_dir" "$repo" --prefix=/usr; then
      warn "Meson could not configure Kali's Adw GTK3 source; retaining the Kali GTK fallback."
      rm -rf -- "$build_dir" "$stage_dir"
      return 0
    fi
    if ! DESTDIR="$stage_dir" meson install -C "$build_dir"; then
      warn "Meson could not compile/install Kali's Adw GTK3 source; retaining the Kali GTK fallback."
      rm -rf -- "$build_dir" "$stage_dir"
      return 0
    fi

    theme_root="$stage_dir/usr/share/themes"
    for name in adw-gtk3 adw-gtk3-dark; do
      if [[ -f "$theme_root/$name/gtk-3.0/libadwaita.css" && \
            -f "$theme_root/$name/gtk-3.0/gtk.css" && \
            -f "$theme_root/$name/gtk-3.0/gtk-dark.css" ]]; then
        copy_dir_managed "$theme_root/$name" "$DATA_REL/themes/$name"
      else
        warn "Compiled Adw GTK3 theme '$name' is incomplete (missing generated CSS); it will not be selected."
        rm -rf -- "$build_dir" "$stage_dir"
        return 0
      fi
    done

    rm -rf -- "$build_dir" "$stage_dir"
    create_adw_blue_variants
    ok "Built Kali Adw GTK3 themes with Meson/sassc; generated CSS and libadwaita assets are present."
    return 0
  fi

  # Accept prebuilt package-staged assets only when the generated CSS is complete.
  for theme_root in "$repo/debian/adw-gtk3-kali/usr/share/themes" "$repo/usr/share/themes"; do
    [[ -d "$theme_root" ]] || continue
    if [[ -f "$theme_root/adw-gtk3-dark/gtk-3.0/libadwaita.css" && \
          -f "$theme_root/adw-gtk3/gtk-3.0/libadwaita.css" ]]; then
      for name in adw-gtk3 adw-gtk3-dark; do
        copy_dir_managed "$theme_root/$name" "$DATA_REL/themes/$name"
      done
      create_adw_blue_variants
      return 0
    fi
  done

  warn "Could not build or locate complete Adw GTK3 theme assets. Using the Kali GTK theme fallback instead."
}

# Back up individual GNOME settings as GVariant text encoded in base64. This is
# deliberately limited to keys KaliDE changes, not a full dconf dump.
gsettings_key_available() {
  local schema="$1" key="$2"
  command -v gsettings >/dev/null 2>&1 || return 1
  gsettings list-schemas 2>/dev/null | grep -Fxq "$schema" || return 1
  gsettings list-keys "$schema" 2>/dev/null | grep -Fxq "$key" || return 1
  [[ "$(gsettings writable "$schema" "$key" 2>/dev/null || echo false)" == "true" ]]
}

backup_gsettings_key() {
  local schema="$1" key="$2" value encoded
  gsettings_key_available "$schema" "$key" || return 0
  mkdir -p "$BACKUP_DIR"
  touch "$BACKUP_DIR/gnome-settings.tsv"
  if awk -F '\t' -v s="$schema" -v k="$key" '$1==s && $2==k {found=1} END {exit !found}' "$BACKUP_DIR/gnome-settings.tsv"; then
    return 0
  fi
  value="$(gsettings get "$schema" "$key")" || return 0
  encoded="$(printf '%s' "$value" | base64 | tr -d '\n')"
  printf '%s\t%s\t%s\n' "$schema" "$key" "$encoded" >> "$BACKUP_DIR/gnome-settings.tsv"
}

set_gsettings_managed() {
  local schema="$1" key="$2" value="$3"
  gsettings_key_available "$schema" "$key" || { warn "GNOME setting $schema/$key is unavailable or not writable."; return 0; }
  backup_gsettings_key "$schema" "$key"
  if gsettings set "$schema" "$key" "$value"; then
    ok "Applied GNOME setting $schema/$key."
  else
    warn "Could not set GNOME setting $schema/$key."
  fi
}

configure_gnome_terminal_transparency() {
  local package="" installed=0

  # GNOME Terminal and GNOME Console (KGX) are different applications. Debian's
  # stock GNOME Terminal does not expose KGX's boolean transparency key. Install
  # GNOME Console on supported GNOME targets so KaliDE has a terminal with the
  # native transparency switch, while leaving the user's existing terminal intact.
  if ! gsettings_key_available org.gnome.Console transparency; then
    case "${OS_ID,,}" in
      debian|ubuntu|linuxmint|pop|fedora|arch|manjaro|endeavouros|opensuse*|opensuse-tumbleweed|opensuse-leap)
        package="gnome-console"
        ;;
      *)
        warn "GNOME Console is not installed and no package mapping is known for '$OS_ID'; transparency cannot be configured automatically."
        return 0
        ;;
    esac

    if [[ -n "$PRIVILEGE_CMD" ]]; then
      log "Installing GNOME Console (KGX) to provide native terminal transparency..."
      if install_packages "$package"; then
        installed=1
      else
        warn "Could not install GNOME Console. Existing GNOME Terminal is unchanged and does not expose KGX's transparency setting."
      fi
    else
      warn "GNOME Console (KGX) is not installed; install '$package' to use the native transparency setting."
    fi
  fi

  if gsettings_key_available org.gnome.Console transparency; then
    set_gsettings_managed org.gnome.Console transparency "true"
    if ((installed)); then
      ok "Installed GNOME Console (KGX) and enabled its native transparency. Launch it with: kgx"
    else
      ok "Enabled GNOME Console (KGX) native transparency. Launch it with: kgx"
    fi
  else
    warn "The org.gnome.Console transparency setting is still unavailable. On Debian, verify that package 'gnome-console' is installed; GNOME Terminal does not use this schema."
  fi
}

configure_gnome_terminal_font() {
  if ! gsettings_key_available org.gnome.Console use-system-font || \
     ! gsettings_key_available org.gnome.Console custom-font; then
    warn "GNOME Console's custom-font settings are unavailable; set its font to Fira Code 10 manually if desired."
    return 0
  fi

  # KGX has its own font preferences; do not change the desktop-wide monospace font.
  set_gsettings_managed org.gnome.Console use-system-font 'false'
  set_gsettings_managed org.gnome.Console custom-font "'Fira Code 10'"
  ok 'Configured GNOME Console to use Fira Code (10 pt).'
}

ensure_gnome_extension_enabled() {
  local uuid="$1" current extension variant found=0
  local -a extensions=()

  gsettings_key_available org.gnome.shell enabled-extensions || {
    warn "GNOME enabled-extensions setting is unavailable; '$uuid' cannot be queued for activation."
    return 1
  }

  backup_gsettings_key org.gnome.shell enabled-extensions
  current="$(gsettings get org.gnome.shell enabled-extensions 2>/dev/null || printf '[]')"
  while IFS= read -r extension; do
    [[ -n "$extension" ]] && extensions+=("$extension")
  done < <(printf '%s\n' "$current" | awk -F "'" '{ for (i=2; i<=NF; i+=2) if ($i != "") print $i }')

  for extension in "${extensions[@]}"; do
    [[ "$extension" == "$uuid" ]] && found=1
  done
  if ((found == 0)); then
    extensions+=("$uuid")
  fi

  variant="["
  for extension in "${extensions[@]}"; do
    # GNOME extension UUIDs use this safe character set; do not emit arbitrary
    # shell/GVariant text from an existing setting.
    [[ "$extension" =~ ^[A-Za-z0-9._@+-]+$ ]] || continue
    variant+="'$extension', "
  done
  variant="${variant%, }]"
  [[ "$variant" == "[]" ]] && variant="['$uuid']"

  if gsettings set org.gnome.shell enabled-extensions "$variant"; then
    ok "Queued GNOME extension '$uuid' in enabled-extensions (existing extensions preserved)."
  else
    warn "Could not add '$uuid' to GNOME's enabled-extensions setting."
    return 1
  fi

  if command -v gnome-extensions >/dev/null 2>&1; then
    if gnome-extensions enable "$uuid" >/dev/null 2>&1; then
      ok "Enabled GNOME extension '$uuid' in the current session."
    else
      log "GNOME Shell has not refreshed its extension registry yet; '$uuid' is queued and will be enabled automatically at the next login."
    fi
  else
    log "gnome-extensions CLI is unavailable; '$uuid' is queued for automatic activation at the next GNOME login."
  fi
}

install_gnome_user_theme_extension() {
  local package="" uuid="user-theme@gnome-shell-extensions.gcampax.github.com"

  # Debian Trixie and Fedora ship this extension as a dedicated subpackage.
  # If its schema is already present, skip installation. apply_gnome_theme()
  # persists the UUID and attempts activation after selecting the shell theme.
  if ! gsettings_key_available org.gnome.shell.extensions.user-theme name; then
    case "$OS_ID:$PACKAGE_MANAGER" in
      debian:apt-get|fedora:dnf) package="gnome-shell-extension-user-theme" ;;
      *)
        warn "GNOME User Themes extension is missing. Install the distribution's user-theme GNOME Shell extension manually."
        return 1
        ;;
    esac

    if [[ -z "$PRIVILEGE_CMD" ]]; then
      warn "Cannot install GNOME User Themes without sudo/doas; the GNOME Shell theme remains unapplied."
      return 1
    fi

    log "Installing GNOME User Themes extension ($package)..."
    install_packages "$package" || {
      warn "Could not install GNOME User Themes ($package); GTK styling remains available."
      return 1
    }
  fi

  gsettings_key_available org.gnome.shell.extensions.user-theme name
}

apply_gnome_theme() {
  local gtk_theme="" shell_css="" shell_root="" shell_theme="" user_theme_uuid="user-theme@gnome-shell-extensions.gcampax.github.com"

  command -v gsettings >/dev/null 2>&1 || { warn "gsettings is unavailable; GNOME assets are installed but not applied."; return 0; }

  # Current Kali GNOME uses Kali's blue Adw GTK3 variant. Retain the older
  # Kali-Dark/Kali themes as fallbacks for source revisions without Adw assets.
  if [[ -d "$DATA_HOME/themes/adw-gtk3-blue-dark" ]]; then
    gtk_theme="adw-gtk3-blue-dark"
  elif [[ -d "$DATA_HOME/themes/Kali-Dark" ]]; then
    gtk_theme="Kali-Dark"
  elif [[ -d "$DATA_HOME/themes/Kali" ]]; then
    gtk_theme="Kali"
  fi

  if [[ -n "$gtk_theme" ]]; then
    set_gsettings_managed org.gnome.desktop.interface gtk-theme "'$gtk_theme'"
  else
    warn "No obvious Kali GTK theme directory was installed; choose a theme manually in GNOME Tweaks."
  fi

  if [[ -d "$DATA_HOME/icons/Flat-Remix-Blue-Dark" ]]; then
    set_gsettings_managed org.gnome.desktop.interface icon-theme "'Flat-Remix-Blue-Dark'"
  fi
  set_gsettings_managed org.gnome.desktop.interface color-scheme "'prefer-dark'"

  # Kali's GNOME Shell theme is shipped as a gnome-shell/ subtree under a theme
  # root in some kali-themes revisions. Do not invent a name if no CSS is found.
  # Prefer a dark Kali Shell theme when the desktop has been set to prefer-dark.
  for shell_theme in Kali-Dark Kali; do
    if [[ -f "$DATA_HOME/themes/$shell_theme/gnome-shell/gnome-shell.css" ]]; then
      shell_css="$DATA_HOME/themes/$shell_theme/gnome-shell/gnome-shell.css"
      break
    fi
  done
  if [[ -z "$shell_css" ]]; then
    shell_css="$(find "$DATA_HOME/themes" -type f -path '*/gnome-shell/gnome-shell.css' -print -quit 2>/dev/null || true)"
  fi
  if [[ -n "$shell_css" ]]; then
    shell_root="$(dirname "$(dirname "$shell_css")")"
    shell_theme="$(basename "$shell_root")"
    if ! gsettings_key_available org.gnome.shell.extensions.user-theme name; then
      install_gnome_user_theme_extension || true
    fi
    if gsettings_key_available org.gnome.shell.extensions.user-theme name; then
      set_gsettings_managed org.gnome.shell.extensions.user-theme name "'$shell_theme'"
      # Persist the UUID and try immediate activation. If GNOME Shell has not
      # indexed a just-installed system extension yet, the UUID remains enabled
      # in GSettings and will activate automatically at the next login.
      ensure_gnome_extension_enabled "$user_theme_uuid" || true
    else
      # A just-installed package may not have registered its schema yet; still
      # queue it if the extension files exist so GNOME can load it next login.
      if [[ -f "/usr/share/gnome-shell/extensions/$user_theme_uuid/metadata.json" ||             -f "$DATA_HOME/gnome-shell/extensions/$user_theme_uuid/metadata.json" ]]; then
        ensure_gnome_extension_enabled "$user_theme_uuid" || true
      fi
      warn "Kali Shell CSS was found ('$shell_theme'), but GNOME User Themes schema is still unavailable. GTK styling is still applied."
    fi
  else
    warn "No gnome-shell/gnome-shell.css was found in the current Kali theme checkout; GNOME Shell will keep its current shell theme."
  fi

  configure_gnome_terminal_transparency
  configure_gnome_terminal_font
  log "GNOME theme settings applied where supported. Dash to Dock and GNOME Console integration were attempted."
}

restore_gsettings() {
  local schema key encoded value
  [[ -f "$BACKUP_DIR/gnome-settings.tsv" ]] || return 0
  command -v gsettings >/dev/null 2>&1 || { warn "gsettings unavailable; cannot automatically restore GNOME settings. Backup retained in $BACKUP_DIR/gnome-settings.tsv."; return 0; }
  while IFS=$'\t' read -r schema key encoded; do
    [[ -n "$schema" && -n "$key" && -n "$encoded" ]] || continue
    value="$(printf '%s' "$encoded" | base64 -d 2>/dev/null || true)"
    [[ -n "$value" ]] || continue
    if gsettings_key_available "$schema" "$key"; then
      gsettings set "$schema" "$key" "$value" || warn "Could not restore GNOME setting $schema/$key."
    fi
  done < "$BACKUP_DIR/gnome-settings.tsv"
  ok "Restored the original GNOME appearance settings."
}

install_konsole_assets() {
  local themes="$1" source scheme_source="" scheme_name="Kali-DE" profile="$DATA_HOME/konsole/Kali-DE.profile" installed_scheme
  mkdir -p "$DATA_HOME/konsole"

  # Find a Kali color scheme even when the repository stores it through symlinks.
  for search_dir in "$themes/share/konsole" "$themes/share/qtermwidget6"; do
    [[ -d "$search_dir" ]] || continue
    while IFS= read -r -d '' source; do
      case "$(basename "$source")" in
        *[Kk]ali*[Dd]ark*.colorscheme|*[Kk]ali*.colorscheme)
          scheme_source="$source"
          break
          ;;
      esac
    done < <(find -L "$search_dir" -type f -name '*.colorscheme' -print0 2>/dev/null | sort -z)
    [[ -n "$scheme_source" ]] && break
  done

  if [[ -n "$scheme_source" ]]; then
    scheme_name="$(basename "$scheme_source" .colorscheme)"
    copy_file_managed "$scheme_source" "$DATA_REL/konsole/$(basename "$scheme_source")"
  else
    # Fallback scheme in Konsole's native .colorscheme format.
    scheme_name="Kali-DE"
    backup_path "$DATA_REL/konsole/${scheme_name}.colorscheme" assets
    cat > "$DATA_HOME/konsole/${scheme_name}.colorscheme" <<'SCHEME'
[Background]
Color=24,27,36
[BackgroundIntense]
Color=24,27,36
[Foreground]
Color=220,224,232
[ForegroundIntense]
Color=255,255,255
[Color0]
Color=40,44,55
[Color0Intense]
Color=92,99,112
[Color1]
Color=220,75,75
[Color1Intense]
Color=255,105,105
[Color2]
Color=120,190,130
[Color2Intense]
Color=150,220,155
[Color3]
Color=225,185,95
[Color3Intense]
Color=245,205,115
[Color4]
Color=75,145,220
[Color4Intense]
Color=105,175,250
[Color5]
Color=175,125,220
[Color5Intense]
Color=195,150,245
[Color6]
Color=80,190,200
[Color6Intense]
Color=110,215,225
[Color7]
Color=195,200,210
[Color7Intense]
Color=235,238,245
[General]
Description=Kali DE (community fallback)
Opacity=0.95
SCHEME
    ok "Created fallback Konsole color scheme $scheme_name."
  fi

  # Konsole's Opacity uses 1.0 for fully opaque and 0.0 for fully transparent.
  # Keep the installed user copy at 5% transparency (95% opacity), even if upstream changes its default.
  installed_scheme="$DATA_HOME/konsole/${scheme_name}.colorscheme"
  if [[ -f "$installed_scheme" ]]; then
    if grep -q '^Opacity=' "$installed_scheme"; then
      sed -i -E 's/^Opacity=.*/Opacity=0.95/' "$installed_scheme"
    elif grep -q '^\[General\]$' "$installed_scheme"; then
      sed -i '/^\[General\]$/a Opacity=0.95' "$installed_scheme"
    else
      printf '\n[General]\nOpacity=0.95\n' >> "$installed_scheme"
    fi
    ok "Set Konsole background to 5% transparent (Opacity=0.95)."
  fi

  backup_path "$DATA_REL/konsole/Kali-DE.profile" assets
  backup_path ".config/konsolerc" assets
  cat > "$profile" <<PROFILE
[Appearance]
ColorScheme=$scheme_name
Font=Fira Code,10,-1,5,50,0,0,0,0,0
[General]
Name=Kali DE
Parent=FALLBACK/
PROFILE

  if command -v kwriteconfig6 >/dev/null 2>&1; then
    kwriteconfig6 --file konsolerc --group 'Desktop Entry' --key DefaultProfile Kali-DE.profile
  elif command -v kwriteconfig5 >/dev/null 2>&1; then
    kwriteconfig5 --file konsolerc --group 'Desktop Entry' --key DefaultProfile Kali-DE.profile
  else
    warn "kwriteconfig was not found; Konsole profile was installed but not selected automatically."
  fi
  ok "Installed a Kali DE Konsole profile with Fira Code at 10 pt. Open a new Konsole window to check it."
}

apply_kali_theme() {
  if [[ "${NO_APPLY:-0}" == "1" ]]; then
    log "Skipping desktop appearance application (--no-apply)."
    return 0
  fi

  case "$DESKTOP_KIND" in
    kde)
      command -v kbuildsycoca6 >/dev/null 2>&1 && kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
      if command -v plasma-apply-lookandfeel >/dev/null 2>&1; then
        if plasma-apply-lookandfeel --list 2>/dev/null | grep -Fq "$KALI_LOOK_ID"; then
          # Do not pass --resetLayout: keep the user's panel/widget arrangement.
          if plasma-apply-lookandfeel --apply "$KALI_LOOK_ID"; then
            ok "Applied Kali Dark Global Theme (panel layout was not reset)."
          else
            warn "Plasma could not apply the Kali Global Theme automatically. Select it manually in System Settings."
          fi
        else
          warn "Kali Global Theme was not listed by Plasma. Select '$KALI_LOOK_ID' manually in System Settings."
        fi
      else
        warn "plasma-apply-lookandfeel is unavailable. Select Kali Dark in System Settings."
      fi
      ;;
    gnome)
      apply_gnome_theme
      ;;
    *)
      warn "No automatic theme application is implemented for '$DESKTOP_KIND'. GTK themes and icons are installed for manual selection."
      ;;
  esac
}

write_kalide_prompt_config() {
  local target="$1" role="$2" tmp
  tmp="$(mktemp)"
  if [[ -f "$target" ]]; then
    # Remove an older KaliDE block before adding the current one (idempotent).
    awk '
      /^# >>> KaliDE two-line prompt >>>$/ { skip=1; next }
      /^# <<< KaliDE two-line prompt <<<$/{ skip=0; next }
      !skip { print }
    ' "$target" > "$tmp"
  fi

  case "$role" in
    user)
      cat >> "$tmp" <<'ZSH'

# >>> KaliDE two-line prompt >>>
# Prefer Kali's upstream configure_prompt() (㉿ for users, 💀 for root).
# Force the official two-line mode even if TERM detection disabled colors.
if [[ -o interactive ]]; then
  PROMPT_ALTERNATIVE=twoline
  NEWLINE_BEFORE_PROMPT=yes
  if (( $+functions[configure_prompt] )); then
    color_prompt=yes
    configure_prompt
  elif (( EUID == 0 )); then
    PROMPT=$'%F{blue}┌──(%B%F{red}%n💀%m%b%F{blue})-[%B%F{reset}%~%b%F{blue}]\n└─%B%F{red}#%b%F{reset} '
    RPROMPT=''
  else
    PROMPT=$'%F{green}┌──(%B%F{blue}%n㉿%m%b%F{green})-[%B%F{reset}%~%b%F{green}]\n└─%B%F{blue}$%b%F{reset} '
    RPROMPT=''
  fi
fi
# <<< KaliDE two-line prompt <<<
ZSH
      ;;
    root)
      cat >> "$tmp" <<'ZSH'

# >>> KaliDE two-line prompt >>>
# Root-only fallback matching Kali's red username and skull marker.
if [[ -o interactive ]]; then
  PROMPT_ALTERNATIVE=twoline
  NEWLINE_BEFORE_PROMPT=yes
  PROMPT=$'%F{blue}┌──(%B%F{red}%n💀%m%b%F{blue})-[%B%F{reset}%~%b%F{blue}]\n└─%B%F{red}#%b%F{reset} '
  RPROMPT=''
fi
# <<< KaliDE two-line prompt <<<
ZSH
      ;;
    *)
      rm -f -- "$tmp"
      die "Unknown KaliDE prompt role: $role"
      ;;
  esac

  cat "$tmp" > "$target"
  rm -f -- "$tmp"
}

backup_root_zshrc() {
  local root_zshrc_state="$BACKUP_DIR/root-zshrc.state" root_zshrc="/root/.zshrc" metadata
  [[ -f "$root_zshrc_state" ]] && return 0
  [[ -n "$PRIVILEGE_CMD" ]] || { warn "sudo/doas is unavailable; skipping the optional root Zsh prompt."; return 0; }

  # Do not replace a root dotfile symlink: it may be managed by a separate dotfiles tool.
  if run_privileged test -L "$root_zshrc"; then
    warn "Root ~/.zshrc is a symlink; leaving it untouched. The red root prompt will not be installed automatically."
    printf 'skipped-symlink\n' > "$root_zshrc_state"
    return 0
  fi

  if run_privileged test -f "$root_zshrc"; then
    run_privileged cat "$root_zshrc" > "$BACKUP_DIR/root-zshrc.original"
    metadata="$(run_privileged stat -c '%a:%u:%g' "$root_zshrc")"
    printf '%s\n' "$metadata" > "$BACKUP_DIR/root-zshrc.metadata"
    chmod 600 "$BACKUP_DIR/root-zshrc.original" "$BACKUP_DIR/root-zshrc.metadata"
    printf 'present\n' > "$root_zshrc_state"
  else
    printf 'absent\n' > "$root_zshrc_state"
  fi
  chmod 600 "$root_zshrc_state"
}

install_root_zsh_prompt() {
  local tmp
  backup_root_zshrc
  [[ -n "$PRIVILEGE_CMD" ]] || return 0
  [[ -f "$BACKUP_DIR/root-zshrc.state" ]] || return 0
  [[ "$(cat "$BACKUP_DIR/root-zshrc.state")" == "skipped-symlink" ]] && return 0

  tmp="$(mktemp)"
  if run_privileged test -f /root/.zshrc; then
    run_privileged cat /root/.zshrc > "$tmp"
  fi
  write_kalide_prompt_config "$tmp" root
  run_privileged install -o root -g root -m 600 "$tmp" /root/.zshrc
  rm -f -- "$tmp"
  ok "Installed the red two-line Zsh prompt for root in /root/.zshrc."
  log "To open a root Zsh with this prompt, run: sudo -i zsh (or doas -s zsh where configured)."
}

restore_root_zshrc() {
  local state_file="$BACKUP_DIR/root-zshrc.state" state metadata mode owner group
  [[ -f "$state_file" ]] || return 0
  [[ -n "$PRIVILEGE_CMD" ]] || { warn "sudo/doas is unavailable; root .zshrc backup remains in $BACKUP_DIR and was not restored."; return 0; }
  state="$(cat "$state_file")"
  case "$state" in
    present)
      [[ -f "$BACKUP_DIR/root-zshrc.original" ]] || { warn "Root Zsh backup is missing; leaving /root/.zshrc unchanged."; return 0; }
      metadata="$(cat "$BACKUP_DIR/root-zshrc.metadata" 2>/dev/null || printf '600:0:0')"
      IFS=: read -r mode owner group <<< "$metadata"
      run_privileged install -o "$owner" -g "$group" -m "$mode" "$BACKUP_DIR/root-zshrc.original" /root/.zshrc
      ok "Restored the original /root/.zshrc."
      ;;
    absent)
      run_privileged rm -f /root/.zshrc
      ok "Removed the root .zshrc created by KaliDE."
      ;;
    skipped-symlink)
      log "Root .zshrc was a symlink and was not changed; nothing to restore."
      ;;
    *)
      warn "Unknown root Zsh backup state '$state'; leaving /root/.zshrc unchanged."
      ;;
  esac
}

install_zsh() {
  local defaults="$CACHE_ROOT/kali-defaults" zshrc_source="" zsh_bin
  [[ -n "$PACKAGE_MANAGER" && -n "$PRIVILEGE_CMD" ]] || detect_package_manager
  if ! command -v zsh >/dev/null 2>&1; then
    [[ -n "$PACKAGE_MANAGER" ]] || die "Zsh is not installed and no supported package manager was detected. Install Zsh manually, then rerun the --with-zsh step."
    install_packages zsh
  fi
  if [[ -n "$PACKAGE_MANAGER" && -n "$PRIVILEGE_CMD" ]]; then
    if ! install_packages zsh-syntax-highlighting; then
      warn "zsh-syntax-highlighting package is unavailable on this distribution; skipping it."
    fi
    if ! install_packages zsh-autosuggestions; then
      warn "zsh-autosuggestions package is unavailable on this distribution; skipping it."
    fi
  else
    warn "No package manager or privilege helper is available; assuming optional Zsh plugins are installed manually."
  fi

  clone_or_update "$KALI_DEFAULTS_URL" "$defaults"
  zshrc_source="$(find -L "$defaults" -type f -name '.zshrc' -print -quit)"
  [[ -n "$zshrc_source" ]] || die "Could not find the upstream Kali .zshrc in kali-defaults."
  backup_path .zshrc shell
  cp -f -- "$zshrc_source" "$HOME_DIR/.zshrc"

  # Plugin file locations differ between distributions. Source the first
  # installed candidate for each plugin; syntax-highlighting remains last.
  if ! grep -q 'KaliDE cross-distro Zsh plugin integration' "$HOME_DIR/.zshrc"; then
    cat >> "$HOME_DIR/.zshrc" <<'ZSH'

# KaliDE cross-distro Zsh plugin integration
for _kalide_plugin in \
  /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh \
  /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh \
  /usr/share/zsh/site-contrib/zsh-autosuggestions.zsh; do
  if [[ -r "$_kalide_plugin" ]]; then source "$_kalide_plugin"; break; fi
done
for _kalide_plugin in \
  /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh \
  /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh \
  /usr/share/zsh/site-contrib/zsh-syntax-highlighting.zsh; do
  if [[ -r "$_kalide_plugin" ]]; then source "$_kalide_plugin"; break; fi
done
unset _kalide_plugin
ZSH
  fi

  write_kalide_prompt_config "$HOME_DIR/.zshrc" user
  install_root_zsh_prompt
  ok "Installed Kali's upstream Zsh configuration and KaliDE's two-line colored prompt."

  if [[ "${SET_DEFAULT_SHELL:-0}" == "1" ]]; then
    zsh_bin="$(command -v zsh)"
    if command -v chsh >/dev/null 2>&1; then
      chsh -s "$zsh_bin"
    elif command -v usermod >/dev/null 2>&1; then
      run_privileged usermod --shell "$zsh_bin" "$(id -un)"
    else
      die "Neither chsh nor usermod is available; cannot change the login shell."
    fi
    ok "Login shell changed to $zsh_bin. Log out and back in to activate it."
  else
    log "Default login shell was not changed. Start Zsh with: zsh"
  fi
}

install_command() {
  local with_zsh=0
  SET_DEFAULT_SHELL=0
  NO_APPLY=0
  INSTALL_WALLPAPERS=1
  EXPERIMENTAL=0
  while (($#)); do
    case "$1" in
      --experimental) EXPERIMENTAL=1 ;;
      --with-zsh) with_zsh=1 ;;
      --set-default-shell) SET_DEFAULT_SHELL=1 ;;
      --no-apply) NO_APPLY=1 ;;
      --no-wallpapers) INSTALL_WALLPAPERS=0 ;;
      -h|--help) usage; return 0 ;;
      *) die "Unknown install option: $1" ;;
    esac
    shift
  done
  [[ "$SET_DEFAULT_SHELL" == "0" || "$with_zsh" == "1" ]] || die "--set-default-shell requires --with-zsh."

  require_user_session
  ensure_tools
  start_backup
  install_kali_assets
  apply_kali_theme

  if ((with_zsh)); then
    install_zsh
  else
    log "Zsh was not changed. Use: ./kali-de.sh install --with-zsh"
  fi

  cat <<SUMMARY

$(printf '\033[1;32m[KaliDE]\033[0m') Installation step finished.

Platform: $OS_PRETTY_NAME / $DESKTOP_KIND
$(if ! is_tested_platform; then printf 'WARNING: this platform is experimental and has not been validated by the maintainer.\n'; fi)
Next:
  1. Log out and back in if GTK/GNOME theme settings do not refresh.
  2. Choose a wallpaper from ~/Pictures/Kali/ manually.
  3. On GNOME, launch GNOME Console with `kgx` to use its native transparency; log out and back in if Dash to Dock was installed during this session.
  4. On GNOME, a newly installed Shell extension is queued for automatic activation at next login; no manual enable command is needed.
  5. For Plasma panel translucency, see docs/PANEL-COLORIZER.md.
  6. To restore the original appearance: ./kali-de.sh restore
  7. To restore the saved config files: ./kali-de.sh restore --original
SUMMARY
}

read_manifest_restore() {
  local filter="$1" state category rel target backup_target
  [[ -f "$BACKUP_DIR/manifest.tsv" ]] || return 0
  while IFS=$'\t' read -r state category rel; do
    [[ -n "$rel" ]] || continue
    case "$rel" in
      /*|..|../*|*/../*|*/..) warn "Skipping unsafe rollback path in manifest: $rel"; continue ;;
    esac
    [[ "$filter" == "all" || "$category" == "$filter" ]] || continue
    target="$HOME_DIR/$rel"
    backup_target="$BACKUP_DIR/original/$rel"
    rm -rf -- "$target"
    if [[ "$state" == "present" && ( -e "$backup_target" || -L "$backup_target" ) ]]; then
      mkdir -p "$(dirname "$target")"
      cp -a -- "$backup_target" "$target"
    fi
  done < "$BACKUP_DIR/manifest.tsv"
}

restore_login_shell() {
  local old_shell current_shell
  [[ -s "$BACKUP_DIR/original-login-shell.txt" ]] || return 0
  old_shell="$(head -n1 "$BACKUP_DIR/original-login-shell.txt")"
  [[ -n "$old_shell" ]] || return 0
  current_shell="$(getent passwd "$(id -un)" | awk -F: '{print $7}' 2>/dev/null || true)"
  if [[ "$current_shell" == *zsh ]]; then
    if command -v chsh >/dev/null 2>&1; then
      chsh -s "$old_shell" || warn "Could not restore the previous login shell automatically. Run: chsh -s '$old_shell'"
    else
      warn "chsh is unavailable. Restore your login shell manually to: $old_shell"
    fi
  fi
}

apply_breeze_dark() {
  if command -v plasma-apply-lookandfeel >/dev/null 2>&1; then
    local available
    available="$(plasma-apply-lookandfeel --list 2>/dev/null || true)"
    if grep -Fq "$BREEZE_DARK_ID" <<< "$available"; then
      if plasma-apply-lookandfeel --apply "$BREEZE_DARK_ID"; then
        ok "Applied Breeze Dark."
      else
        warn "Plasma failed to apply Breeze Dark. Select it manually in System Settings."
      fi
    elif grep -Fq "$BREEZE_LIGHT_ID" <<< "$available"; then
      warn "Breeze Dark was not listed; applying standard Breeze instead."
      if ! plasma-apply-lookandfeel --apply "$BREEZE_LIGHT_ID"; then
        warn "Plasma failed to apply standard Breeze. Select a Breeze theme manually."
      fi
    else
      warn "Could not find Breeze Global Theme. Select Breeze Dark manually in System Settings."
    fi
  else
    warn "plasma-apply-lookandfeel was not found; select Breeze Dark manually."
  fi
}

finish_restore() {
  local archive="$STATE_ROOT/backup-$(date +%Y%m%d-%H%M%S)"
  if [[ -d "$BACKUP_DIR" ]]; then
    mkdir -p "$STATE_ROOT"
    mv "$BACKUP_DIR" "$archive"
    log "Rollback snapshot archived at: $archive"
  fi
}

restore_command() {
  local original=0
  while (($#)); do
    case "$1" in
      --original) original=1 ;;
      -h|--help) usage; return 0 ;;
      *) die "Unknown restore option: $1" ;;
    esac
    shift
  done
  [[ -d "$BACKUP_DIR" ]] || die "No KaliDE backup found. Nothing to restore."

  detect_package_manager
  detect_desktop_kind
  if ((original)); then
    log "Restoring all saved settings and managed files from the pre-install snapshot..."
    read_manifest_restore all
    restore_gsettings
    restore_root_zshrc
    restore_login_shell
    ok "Original pre-install files restored."
  else
    log "Restoring the pre-install desktop appearance and rolling back KaliDE-managed assets..."
    case "$DESKTOP_KIND" in
      kde) apply_breeze_dark ;;
      gnome) restore_gsettings ;;
      *) restore_gsettings; log "No desktop-specific theme reset is implemented for '$DESKTOP_KIND'." ;;
    esac
    read_manifest_restore assets
    read_manifest_restore shell
    restore_root_zshrc
    restore_login_shell
    ok "KaliDE assets rolled back. Desktop panel/dock layout was not reset."
  fi
  command -v kbuildsycoca6 >/dev/null 2>&1 && kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
  finish_restore
  log "A logout/login may be needed for desktop components to refresh."
}

status_command() {
  printf 'KaliDE version: %s\n' "$VERSION"
  printf 'Operating system: %s\n' "${PRETTY_NAME:-$(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-unknown}")}"
  printf 'Desktop session: %s\n' "${DESKTOP_KIND:-$(detect_desktop_kind; echo "$DESKTOP_KIND")}"
  printf 'Backup available: '
  [[ -d "$BACKUP_DIR" ]] && echo yes || echo no
  printf 'Kali Plasma theme: '
  if command -v kreadconfig6 >/dev/null 2>&1; then
    kreadconfig6 --file plasmarc --group Theme --key name --default '(not detected)' 2>/dev/null || true
  else
    echo not-applicable-or-unavailable
  fi
  printf 'Kali GTK themes: '
  [[ -d "$DATA_HOME/themes/Kali-Dark" || -d "$DATA_HOME/themes/Kali" ]] && echo installed || echo not-found
  printf 'Flat Remix icons: '
  [[ -d "$DATA_HOME/icons/Flat-Remix-Blue-Dark" ]] && echo installed || echo not-found
  printf 'Kali wallpapers: '
  [[ -d "$HOME_DIR/Pictures/Kali" ]] && echo copied-to-~/Pictures/Kali || echo not-found
  printf 'Kali Zsh config marker: '
  grep -q 'KaliDE two-line prompt' "$HOME_DIR/.zshrc" 2>/dev/null && echo installed || echo not-detected
  printf 'GNOME appearance snapshot: '
  [[ -s "$BACKUP_DIR/gnome-settings.tsv" ]] && echo saved || echo not-applicable
  printf 'Root Zsh prompt: '
  if [[ -f "$BACKUP_DIR/root-zshrc.state" ]]; then
    case "$(cat "$BACKUP_DIR/root-zshrc.state")" in present|absent) echo installed ;; skipped-symlink) echo skipped-symlink ;; *) echo unknown ;; esac
  else
    echo not-managed
  fi
}

main() {
  local action="${1:-help}"
  shift || true
  case "$action" in
    install) install_command "$@" ;;
    restore|uninstall) restore_command "$@" ;;
    status) status_command ;;
    help|-h|--help) usage ;;
    --version|-v) echo "$BRAND $VERSION" ;;
    *) usage >&2; die "Unknown command: $action" ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
