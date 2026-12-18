#!/usr/bin/env bash
# KaliDE — Kali-inspired look for Fedora KDE Plasma.
# User-local installation; no Kali/Debian packages are installed.
set -Eeuo pipefail
IFS=$'\n\t'

# Keep this internal id stable: existing installs store rollback snapshots and caches under it.
APP="kali-de"
BRAND="KaliDE"
VERSION="1.0.1"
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
FLAT_REMIX_URL="https://github.com/daniruiz/flat-remix.git"

KALI_LOOK_ID="org.kali.kalidark.desktop"
BREEZE_DARK_ID="org.kde.breezedark.desktop"
BREEZE_LIGHT_ID="org.kde.breeze.desktop"

log()  { printf '\033[1;34m[KaliDE]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[KaliDE]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[KaliDE]\033[0m WARNING: %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[KaliDE]\033[0m ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<USAGE
KaliDE $VERSION — Kali-inspired desktop setup for Fedora KDE Plasma

Usage:
  ./kali-de.sh install [options]
  ./kali-de.sh restore [--original]
  ./kali-de.sh status
  ./kali-de.sh help

Install options:
  --with-zsh           Install Zsh + Fedora plugins, Kali's .zshrc and a two-line user/root prompt.
  --set-default-shell  Also make Zsh the login shell (requires --with-zsh).
  --no-apply           Copy assets but do not apply the Kali Global Theme.
  --no-wallpapers      Skip the Kali wallpapers repository and image copy.

Restore:
  restore              Apply Breeze Dark and roll back KaliDE-managed assets.
  restore --original   Restore backed-up config files exactly as they were before install.

Notes:
  * The script does not use sudo for theme installation.
  * It does not reset or rearrange your Plasma panels.
  * Wallpaper files are copied to ~/Pictures/Kali; choose one manually. Normal restore keeps this wallpaper archive.
  * Panel Colorizer is optional and is documented in docs/PANEL-COLORIZER.md.
  * Root gets a red prompt in /root/.zshrc (backed up and restored); root's login shell is not changed.
USAGE
}

require_user_session() {
  [[ "${EUID:-$(id -u)}" -ne 0 ]] || die "Do not run this script as root. Run it as your desktop user."
  [[ -r /etc/os-release ]] || die "Cannot identify the operating system."
  # shellcheck disable=SC1091
  . /etc/os-release
  [[ "${ID:-}" == "fedora" || " ${ID_LIKE:-} " == *" fedora "* ]] || \
    die "This project currently targets Fedora. Detected: ${PRETTY_NAME:-unknown}."
  if [[ "${XDG_CURRENT_DESKTOP:-} ${DESKTOP_SESSION:-}" != *KDE* && -z "${KDE_FULL_SESSION:-}" ]]; then
    warn "A KDE session was not detected. Continue only from Fedora KDE Plasma."
  fi
  command -v dnf >/dev/null 2>&1 || warn "dnf was not found; optional package installation may not work."
}

ensure_tools() {
  local missing=()
  command -v git >/dev/null 2>&1 || missing+=(git)
  if ((${#missing[@]})); then
    command -v sudo >/dev/null 2>&1 || die "Missing ${missing[*]} and sudo is unavailable. Install them and retry."
    log "Installing required download tools: ${missing[*]}"
    sudo dnf install -y "${missing[@]}"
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
  local source="$1" rel_target="$2" category="${3:-assets}"
  [[ -d "$source" ]] || return 0
  backup_path "$rel_target" "$category"
  local target="$HOME_DIR/$rel_target"
  mkdir -p "$(dirname "$target")"
  rm -rf -- "$target"
  mkdir -p "$target"
  cp -aL -- "$source/." "$target/"
  ok "Installed $rel_target"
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

install_kali_assets() {
  local themes="$CACHE_ROOT/kali-themes" icons="$CACHE_ROOT/flat-remix" wallpapers="$CACHE_ROOT/kali-wallpapers"
  clone_or_update "$KALI_THEMES_URL" "$themes"
  clone_or_update "$FLAT_REMIX_URL" "$icons"
  if ((INSTALL_WALLPAPERS)); then
    clone_wallpapers_sparse "$KALI_WALLPAPERS_URL" "$wallpapers"
  fi

  # Plasma desktop themes (including Kali Purple, if present).
  local source name
  for source in "$themes"/share/plasma/desktoptheme/kali "$themes"/share/plasma/desktoptheme/kali-purple; do
    [[ -d "$source" ]] && copy_dir_managed "$source" "$DATA_REL/plasma/desktoptheme/$(basename "$source")"
  done

  # Kali Global Themes (Dark/Light and Purple variants).
  if [[ -d "$themes/share/plasma/look-and-feel" ]]; then
    while IFS= read -r -d '' source; do
      name="$(basename "$source")"
      [[ "$name" == org.kali.* ]] && copy_dir_managed "$source" "$DATA_REL/plasma/look-and-feel/$name"
    done < <(find -L "$themes/share/plasma/look-and-feel" -mindepth 1 -maxdepth 1 -type d -print0)
  fi

  # Color schemes.
  if [[ -d "$themes/share/color-schemes" ]]; then
    while IFS= read -r -d '' source; do
      name="$(basename "$source")"
      [[ "$name" == Kali*.colors ]] && copy_file_managed "$source" "$DATA_REL/color-schemes/$name"
    done < <(find -L "$themes/share/color-schemes" -maxdepth 1 -type f -name 'Kali*.colors' -print0)
  fi

  # GTK themes.
  if [[ -d "$themes/share/themes" ]]; then
    while IFS= read -r -d '' source; do
      name="$(basename "$source")"
      [[ "$name" == Kali-* ]] && copy_dir_managed "$source" "$DATA_REL/themes/$name"
    done < <(find -L "$themes/share/themes" -mindepth 1 -maxdepth 1 -type d -name 'Kali-*' -print0)
  fi

  # Some versions may include Aurorae decorations; current Kali sources may not.
  if [[ -d "$themes/share/aurorae/themes" ]]; then
    while IFS= read -r -d '' source; do
      name="$(basename "$source")"
      copy_dir_managed "$source" "$DATA_REL/aurorae/themes/$name"
    done < <(find "$themes/share/aurorae/themes" -mindepth 1 -maxdepth 1 -type d -print0)
  else
    log "No Aurorae theme directory in this Kali source revision; keeping Breeze window decorations."
  fi

  # Flat-Remix icon set. Do not dereference upstream symlinks recursively.
  copy_flat_remix_theme "$icons/Flat-Remix-Blue-Dark" "$DATA_REL/icons/Flat-Remix-Blue-Dark"

  # Copy only the newest year's actual background images; do not copy all
  # historical releases or KDE metadata/symlink trees. Never change wallpaper.
  if ((INSTALL_WALLPAPERS)); then
    if [[ -d "$wallpapers/$WALLPAPER_YEAR/backgrounds" ]]; then
      copy_dir_managed "$wallpapers/$WALLPAPER_YEAR/backgrounds" "Pictures/Kali/$WALLPAPER_YEAR" wallpaper
    else
      warn "No backgrounds directory found for Kali wallpapers $WALLPAPER_YEAR."
    fi
  else
    log "Skipping Kali wallpapers (--no-wallpapers)."
  fi

  install_konsole_assets "$themes"
}

install_konsole_assets() {
  local themes="$1" source scheme_source="" scheme_name="Kali-DE" profile="$DATA_HOME/konsole/Kali-DE.profile"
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
Opacity=1
SCHEME
    ok "Created fallback Konsole color scheme $scheme_name."
  fi

  backup_path "$DATA_REL/konsole/Kali-DE.profile" assets
  backup_path ".config/konsolerc" assets
  cat > "$profile" <<PROFILE
[Appearance]
ColorScheme=$scheme_name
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
  ok "Installed a Kali DE Konsole profile. Open a new Konsole window to check it."
}

apply_kali_theme() {
  if [[ "${NO_APPLY:-0}" == "1" ]]; then
    log "Skipping Global Theme application (--no-apply)."
    return 0
  fi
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

  # Do not replace a root dotfile symlink: it may be managed by a separate dotfiles tool.
  if sudo test -L "$root_zshrc"; then
    warn "Root ~/.zshrc is a symlink; leaving it untouched. The red root prompt will not be installed automatically."
    printf 'skipped-symlink\n' > "$root_zshrc_state"
    return 0
  fi

  if sudo test -f "$root_zshrc"; then
    sudo cat "$root_zshrc" > "$BACKUP_DIR/root-zshrc.original"
    metadata="$(sudo stat -c '%a:%u:%g' "$root_zshrc")"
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
  [[ "$(cat "$BACKUP_DIR/root-zshrc.state")" == "skipped-symlink" ]] && return 0

  tmp="$(mktemp)"
  if sudo test -f /root/.zshrc; then
    sudo cat /root/.zshrc > "$tmp"
  fi
  write_kalide_prompt_config "$tmp" root
  sudo install -o root -g root -m 600 "$tmp" /root/.zshrc
  rm -f -- "$tmp"
  ok "Installed the red two-line Zsh prompt for root in /root/.zshrc."
  log "To open a root Zsh with this prompt, run: sudo -i zsh"
}

restore_root_zshrc() {
  local state_file="$BACKUP_DIR/root-zshrc.state" state metadata mode owner group
  [[ -f "$state_file" ]] || return 0
  state="$(cat "$state_file")"
  case "$state" in
    present)
      [[ -f "$BACKUP_DIR/root-zshrc.original" ]] || { warn "Root Zsh backup is missing; leaving /root/.zshrc unchanged."; return 0; }
      metadata="$(cat "$BACKUP_DIR/root-zshrc.metadata" 2>/dev/null || printf '600:0:0')"
      IFS=: read -r mode owner group <<< "$metadata"
      sudo install -o "$owner" -g "$group" -m "$mode" "$BACKUP_DIR/root-zshrc.original" /root/.zshrc
      ok "Restored the original /root/.zshrc."
      ;;
    absent)
      sudo rm -f /root/.zshrc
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
  local defaults="$CACHE_ROOT/kali-defaults" zshrc_source=""
  command -v sudo >/dev/null 2>&1 || die "sudo is required to install Fedora's Zsh packages."
  sudo dnf install -y zsh zsh-syntax-highlighting zsh-autosuggestions util-linux-user
  clone_or_update "$KALI_DEFAULTS_URL" "$defaults"
  zshrc_source="$(find -L "$defaults" -type f -name '.zshrc' -print -quit)"
  [[ -n "$zshrc_source" ]] || die "Could not find the upstream Kali .zshrc in kali-defaults."
  backup_path .zshrc shell
  cp -f -- "$zshrc_source" "$HOME_DIR/.zshrc"

  # Fedora package paths; source after the upstream config only when absent.
  if ! grep -q 'zsh-autosuggestions.zsh' "$HOME_DIR/.zshrc"; then
    cat >> "$HOME_DIR/.zshrc" <<'ZSH'

# KaliDE: Fedora-packaged Zsh plugin integration
[[ -r /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]] && source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
ZSH
  fi
  if ! grep -q 'zsh-syntax-highlighting.zsh' "$HOME_DIR/.zshrc"; then
    cat >> "$HOME_DIR/.zshrc" <<'ZSH'
[[ -r /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]] && source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
ZSH
  fi

  # Always set our deterministic two-line prompt after upstream Kali config.
  write_kalide_prompt_config "$HOME_DIR/.zshrc" user
  install_root_zsh_prompt
  ok "Installed Kali's upstream Zsh configuration and KaliDE's two-line colored prompt."

  if [[ "${SET_DEFAULT_SHELL:-0}" == "1" ]]; then
    local zsh_bin
    zsh_bin="$(command -v zsh)"
    chsh -s "$zsh_bin"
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
  while (($#)); do
    case "$1" in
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

Next:
  1. Log out and back in (or restart Plasma) if some theme parts do not refresh.
  2. Choose a wallpaper from ~/Pictures/Kali/.
  3. For panel translucency, see docs/PANEL-COLORIZER.md.
  4. To return to Breeze Dark: ./kali-de.sh restore
  5. To restore the saved pre-install config files: ./kali-de.sh restore --original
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

  if ((original)); then
    log "Restoring all saved settings and managed files from the pre-install snapshot..."
    read_manifest_restore all
    restore_root_zshrc
    restore_login_shell
    ok "Original pre-install files restored. No Global Theme was forced."
  else
    log "Applying Breeze Dark and rolling back KaliDE-managed assets..."
    apply_breeze_dark
    read_manifest_restore assets
    read_manifest_restore shell
    restore_root_zshrc
    restore_login_shell
    ok "KaliDE assets rolled back. Plasma panel layout was not reset."
  fi
  command -v kbuildsycoca6 >/dev/null 2>&1 && kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
  finish_restore
  log "A logout/login may be needed for all Plasma components to refresh."
}

status_command() {
  printf 'KaliDE version: %s\n' "$VERSION"
  printf 'Backup available: '
  [[ -d "$BACKUP_DIR" ]] && echo yes || echo no
  printf 'Kali desktop theme: '
  if command -v kreadconfig6 >/dev/null 2>&1; then
    kreadconfig6 --file plasmarc --group Theme --key name --default '(not detected)' 2>/dev/null || true
  else
    echo '(kreadconfig6 unavailable)'
  fi
  printf 'Kali Konsole profile: '
  [[ -f "$DATA_HOME/konsole/Kali-DE.profile" ]] && echo installed || echo not-found
  printf 'Flat Remix icons: '
  [[ -d "$DATA_HOME/icons/Flat-Remix-Blue-Dark" ]] && echo installed || echo not-found
  printf 'Kali wallpapers: '
  [[ -d "$HOME_DIR/Pictures/Kali" ]] && echo copied-to-~/Pictures/Kali || echo not-found
  printf 'Kali Zsh config marker: '
  grep -q 'KaliDE two-line prompt' "$HOME_DIR/.zshrc" 2>/dev/null && echo installed || echo not-detected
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
