#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bash -n "$ROOT/kali-de.sh"
test ! -e "$ROOT/README.ru.md"
grep -Fq 'Kali Linux itself is intentionally not a target platform' "$ROOT/README.md"
! grep -Fq 'Kali GNOME metapackage' "$ROOT/README.md"
"$ROOT/kali-de.sh" help >/dev/null
"$ROOT/kali-de.sh" --version | grep -Fxq 'KaliDE 1.1.6'
grep -Fq 'Debian 13 GNOME 48' "$ROOT/README.md"
grep -Fq 'enabled-extensions' "$ROOT/kali-de.sh"
grep -Fq 'git clone --depth 1 "$url" "$destination"' "$ROOT/kali-de.sh"
! grep -Fq 'git clone --depth 1 --branch "$branch"' "$ROOT/kali-de.sh"
grep -Fq 'copy_flat_remix_theme' "$ROOT/kali-de.sh"
grep -Fq 'package="gnome-console"' "$ROOT/kali-de.sh"
grep -Fq 'Installing GNOME Console (KGX)' "$ROOT/kali-de.sh"
grep -Fq 'gnome-extensions enable "$DASH_TO_DOCK_UUID"' "$ROOT/kali-de.sh"
grep -Fq 'git clone --depth 1 --filter=blob:none --sparse' "$ROOT/kali-de.sh"

# Platform matrix regression: Debian 13 GNOME is tested; other Debian versions
# and Fedora GNOME remain experimental.
ROOT="$ROOT" bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  OS_ID=debian OS_VERSION_ID=13 DESKTOP_KIND=gnome
  is_tested_platform
  OS_ID=debian OS_VERSION_ID=12 DESKTOP_KIND=gnome
  if is_tested_platform; then exit 1; fi
  OS_ID=fedora OS_VERSION_ID=43 DESKTOP_KIND=gnome
  if is_tested_platform; then exit 1; fi
  OS_ID=fedora OS_VERSION_ID=43 DESKTOP_KIND=kde
  is_tested_platform
  OS_ID=debian
  test "$(fira_code_package_for_os)" = fonts-firacode
  OS_ID=fedora
  test "$(fira_code_package_for_os)" = fira-code-fonts
  OS_ID=arch
  test "$(fira_code_package_for_os)" = ttf-fira-code
  OS_ID=opensuse-tumbleweed
  test "$(fira_code_package_for_os)" = fira-code-fonts
'

# Regression test: broken/cyclic upstream icon aliases must not abort the install.
TEST_HOME="$(mktemp -d)"
export TEST_HOME
trap 'rm -rf -- "$TEST_HOME"' EXIT

# Fira Code package installation is optional/fail-soft and verifies that
# Fontconfig can resolve the requested family after package installation.
FONT_HOME="$TEST_HOME/font-home"
FONT_BIN="$TEST_HOME/font-bin"
mkdir -p "$FONT_HOME" "$FONT_BIN"
cat > "$FONT_BIN/fc-match" <<'FCMATCH'
#!/usr/bin/env bash
set -euo pipefail
if [[ -f "$FAKE_FIRA_CODE_MARKER" ]]; then
  printf 'Fira Code\n'
else
  printf 'Noto Sans\n'
fi
FCMATCH
cat > "$FONT_BIN/fc-cache" <<'FCCACHE'
#!/usr/bin/env bash
exit 0
FCCACHE
chmod +x "$FONT_BIN/fc-match" "$FONT_BIN/fc-cache"
HOME="$FONT_HOME" ROOT="$ROOT" PATH="$FONT_BIN:$PATH" \
FAKE_FIRA_CODE_MARKER="$TEST_HOME/fira-code-installed" bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  OS_ID=debian
  PACKAGE_MANAGER=apt-get
  PRIVILEGE_CMD=mock
  install_packages() {
    test "$1" = fonts-firacode
    : > "$FAKE_FIRA_CODE_MARKER"
  }
  install_fira_code_font
  test -f "$FAKE_FIRA_CODE_MARKER"
  fira_code_font_available
'

HOME="$TEST_HOME" ROOT="$ROOT" bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  source_dir="$TEST_HOME/source"
  target_rel=".local/share/icons/Flat-Remix-Blue-Dark"
  mkdir -p "$source_dir/apps/scalable"
  printf "[Icon Theme]\nName=Fixture\n" > "$source_dir/index.theme"
  printf "<svg/>\n" > "$source_dir/apps/scalable/example.svg"
  ln -s example.svg "$source_dir/apps/scalable/valid-alias.svg"
  ln -s missing.svg "$source_dir/apps/scalable/broken-alias.svg"
  ln -s cycle-b.svg "$source_dir/apps/scalable/cycle-a.svg"
  ln -s cycle-a.svg "$source_dir/apps/scalable/cycle-b.svg"

  copy_flat_remix_theme "$source_dir" "$target_rel"
  target="$HOME/$target_rel"
  test -f "$target/index.theme"
  test -f "$target/apps/scalable/example.svg"
  test -L "$target/apps/scalable/valid-alias.svg"
  test -e "$target/apps/scalable/valid-alias.svg"
  test ! -L "$target/apps/scalable/broken-alias.svg"
  test ! -L "$target/apps/scalable/cycle-a.svg"
  test ! -L "$target/apps/scalable/cycle-b.svg"
'


# Regression test: the KaliDE two-line prompt is role-aware and idempotent.
PROMPT_HOME="$TEST_HOME/prompt-home"
mkdir -p "$PROMPT_HOME"
HOME="$PROMPT_HOME" ROOT="$ROOT" bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  prompt_file="$HOME/.zshrc"
  printf "# Existing upstream Kali config\n" > "$prompt_file"
  write_kalide_prompt_config "$prompt_file" user
  write_kalide_prompt_config "$prompt_file" user
  test "$(grep -c "^# >>> KaliDE two-line prompt >>>$" "$prompt_file")" -eq 1
  grep -Fq 'PROMPT_ALTERNATIVE=twoline' "$prompt_file"
  grep -Fq 'configure_prompt' "$prompt_file"
  grep -Fq '㉿%m' "$prompt_file"
  write_kalide_prompt_config "$prompt_file" root
  test "$(grep -c "^# >>> KaliDE two-line prompt >>>$" "$prompt_file")" -eq 1
  grep -Fq '%n💀%m' "$prompt_file"
  grep -Fq '%F{red}#%b' "$prompt_file"
  ! grep -Fq 'configure_prompt' "$prompt_file"
'

# Regression test: default-branch clone and latest-year sparse wallpapers checkout.
GIT_FIXTURE="$TEST_HOME/git-fixture"
GIT_WORK="$GIT_FIXTURE/work"
GIT_REMOTE="$GIT_FIXTURE/remote.git"
mkdir -p "$GIT_WORK/2024/backgrounds" "$GIT_WORK/2026/backgrounds"
git -C "$GIT_WORK" init -b main >/dev/null
git -C "$GIT_WORK" config user.name 'KaliDE test'
git -C "$GIT_WORK" config user.email 'kalide@example.invalid'
printf 'old\n' > "$GIT_WORK/2024/backgrounds/old.jpg"
printf 'new\n' > "$GIT_WORK/2026/backgrounds/new.jpg"
git -C "$GIT_WORK" add .
git -C "$GIT_WORK" commit -m fixture >/dev/null
git clone --bare "$GIT_WORK" "$GIT_REMOTE" >/dev/null 2>&1
git -C "$GIT_REMOTE" config uploadpack.allowFilter true
HOME="$TEST_HOME/git-home" ROOT="$ROOT" GIT_REMOTE="$GIT_REMOTE" bash -c '
  set -euo pipefail
  mkdir -p "$HOME"
  source "$ROOT/kali-de.sh"
  clone_or_update "file://$GIT_REMOTE" "$HOME/cache/default-branch"
  test -d "$HOME/cache/default-branch/.git"
  clone_wallpapers_sparse "file://$GIT_REMOTE" "$HOME/cache/wallpapers"
  test "$WALLPAPER_YEAR" = 2026
  test -f "$HOME/cache/wallpapers/2026/backgrounds/new.jpg"
  test ! -e "$HOME/cache/wallpapers/2024"
'
# Experimental desktop detection and GNOME settings backup/restore regression.
GNOME_HOME="$TEST_HOME/gnome-home"
FAKE_BIN="$TEST_HOME/fake-bin"
mkdir -p "$GNOME_HOME/.local/share/themes/adw-gtk3-blue-dark" \
         "$GNOME_HOME/.local/share/themes/Kali/gnome-shell" \
         "$GNOME_HOME/.local/share/themes/Kali-Light/gnome-shell" \
         "$GNOME_HOME/.local/share/themes/Kali-Dark/gnome-shell" \
         "$GNOME_HOME/.local/share/icons/Flat-Remix-Blue-Dark" \
         "$FAKE_BIN"
printf '/* fixture */\n' > "$GNOME_HOME/.local/share/themes/Kali/gnome-shell/gnome-shell.css"
printf '/* light fixture */\n' > "$GNOME_HOME/.local/share/themes/Kali-Light/gnome-shell/gnome-shell.css"
printf '/* dark fixture */\n' > "$GNOME_HOME/.local/share/themes/Kali-Dark/gnome-shell/gnome-shell.css"
cat > "$FAKE_BIN/gsettings" <<'GSETTINGS'
#!/usr/bin/env bash
set -euo pipefail
case "${1:-}" in
  list-schemas)
    printf '%s\n' org.gnome.desktop.interface org.gnome.shell org.gnome.shell.extensions.user-theme org.gnome.Console
    ;;
  list-keys)
    case "${2:-}" in
      org.gnome.desktop.interface) printf '%s\n' gtk-theme icon-theme color-scheme ;;
      org.gnome.shell) printf '%s\n' enabled-extensions ;;
      org.gnome.shell.extensions.user-theme) printf '%s\n' name ;;
      org.gnome.Console) printf '%s\n' transparency use-system-font custom-font ;;
    esac
    ;;
  writable) echo true ;;
  get)
    if [[ "${2:-}" == org.gnome.shell && "${3:-}" == enabled-extensions ]]; then echo "[]"; else echo "'Adwaita'"; fi
    ;;
  set) printf '%s\t%s\t%s\n' "$2" "$3" "$4" >> "$FAKE_GSETTINGS_LOG" ;;
  *) exit 2 ;;
esac
GSETTINGS
chmod +x "$FAKE_BIN/gsettings"
HOME="$GNOME_HOME" XDG_DATA_HOME="$GNOME_HOME/.local/share" \
XDG_STATE_HOME="$GNOME_HOME/.local/state" PATH="$FAKE_BIN:$PATH" \
ROOT="$ROOT" FAKE_GSETTINGS_LOG="$TEST_HOME/gsettings.log" bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  XDG_CURRENT_DESKTOP=GNOME
  detect_desktop_kind
  test "$DESKTOP_KIND" = gnome
  apply_gnome_theme
  test -s "$BACKUP_DIR/gnome-settings.tsv"
  grep -Fq "org.gnome.desktop.interface" "$FAKE_GSETTINGS_LOG"
  grep -Fq "adw-gtk3-blue-dark" "$FAKE_GSETTINGS_LOG"
  grep -Fq "org.gnome.shell.extensions.user-theme" "$FAKE_GSETTINGS_LOG"
  grep -Fq "org.gnome.shell.extensions.user-theme" "$FAKE_GSETTINGS_LOG"
  grep -Fq "Kali-Dark" "$FAKE_GSETTINGS_LOG"
  grep -Fq "user-theme@gnome-shell-extensions.gcampax.github.com" "$FAKE_GSETTINGS_LOG"
  grep -Fq "org.gnome.Console" "$FAKE_GSETTINGS_LOG"
  grep -Fq "transparency" "$FAKE_GSETTINGS_LOG"
  grep -Fq "true" "$FAKE_GSETTINGS_LOG"
  grep -Fq "use-system-font" "$FAKE_GSETTINGS_LOG"
  grep -Fq "false" "$FAKE_GSETTINGS_LOG"
  grep -Fq "custom-font" "$FAKE_GSETTINGS_LOG"
  grep -Fq "Fira Code 10" "$FAKE_GSETTINGS_LOG"
  restore_gsettings
  grep -Fq "org.gnome.desktop.interface" "$FAKE_GSETTINGS_LOG"
  grep -Fq "Adwaita" "$FAKE_GSETTINGS_LOG"
'



# GNOME Console regression: when KGX is missing on Debian, KaliDE installs the
# distro package and then enables the native transparency preference.
TERM_HOME="$TEST_HOME/term-home"
TERM_BIN="$TEST_HOME/term-bin"
mkdir -p "$TERM_HOME" "$TERM_BIN"
cat > "$TERM_BIN/gsettings" <<'GSETTINGS'
#!/usr/bin/env bash
set -euo pipefail
case "${1:-}" in
  list-schemas)
    printf '%s\n' org.gnome.desktop.interface org.gnome.shell
    [[ -f "$FAKE_KGX_MARKER" ]] && printf '%s\n' org.gnome.Console
    ;;
  list-keys)
    if [[ "${2:-}" == "org.gnome.Console" && -f "$FAKE_KGX_MARKER" ]]; then
      printf '%s\n' transparency use-system-font custom-font
    fi
    ;;
  writable) echo true ;;
  get) echo false ;;
  set) printf '%s\t%s\t%s\n' "$2" "$3" "$4" >> "$FAKE_KGX_SETTINGS_LOG" ;;
  *) exit 2 ;;
esac
GSETTINGS
chmod +x "$TERM_BIN/gsettings"
HOME="$TERM_HOME" XDG_DATA_HOME="$TERM_HOME/.local/share" \
XDG_STATE_HOME="$TERM_HOME/.local/state" PATH="$TERM_BIN:$PATH" \
ROOT="$ROOT" FAKE_KGX_MARKER="$TEST_HOME/kgx-installed" \
FAKE_KGX_SETTINGS_LOG="$TEST_HOME/kgx-settings.log" \
FAKE_KGX_PACKAGE_LOG="$TEST_HOME/kgx-package.log" bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  OS_ID=debian
  PRIVILEGE_CMD=mock
  install_packages() {
    printf "%s\\n" "$*" >> "$FAKE_KGX_PACKAGE_LOG"
    : > "$FAKE_KGX_MARKER"
  }
  configure_gnome_terminal_transparency
  configure_gnome_terminal_font
  grep -Fq "gnome-console" "$FAKE_KGX_PACKAGE_LOG"
  grep -Fq 'org.gnome.Console' "$FAKE_KGX_SETTINGS_LOG"
  grep -Fq 'transparency' "$FAKE_KGX_SETTINGS_LOG"
  grep -Fq 'true' "$FAKE_KGX_SETTINGS_LOG"
  grep -Fq "use-system-font" "$FAKE_KGX_SETTINGS_LOG"
  grep -Fq "false" "$FAKE_KGX_SETTINGS_LOG"
  grep -Fq "custom-font" "$FAKE_KGX_SETTINGS_LOG"
  grep -Fq "Fira Code 10" "$FAKE_KGX_SETTINGS_LOG"
'

# GNOME integration regression: install/enable Dash to Dock and set its
# translucent style while preserving the previous enabled-extension list.
DOCK_HOME="$TEST_HOME/dock-home"
DOCK_BIN="$TEST_HOME/dock-bin"
mkdir -p "$DOCK_HOME" "$DOCK_BIN"
cat > "$DOCK_BIN/gsettings" <<'GSETTINGS'
#!/usr/bin/env bash
set -euo pipefail
case "${1:-}" in
  list-schemas)
    printf '%s\n' org.gnome.shell org.gnome.shell.extensions.dash-to-dock
    ;;
  list-keys)
    case "${2:-}" in
      org.gnome.shell) printf '%s\n' enabled-extensions ;;
      org.gnome.shell.extensions.dash-to-dock)
        printf '%s\n' dock-position transparency-mode background-opacity custom-background-color background-color
        ;;
    esac
    ;;
  writable) echo true ;;
  get) echo "[]" ;;
  set) printf '%s\t%s\t%s\n' "$2" "$3" "$4" >> "$FAKE_GSETTINGS_LOG" ;;
  *) exit 2 ;;
esac
GSETTINGS
cat > "$DOCK_BIN/gnome-extensions" <<'EXTENSIONS'
#!/usr/bin/env bash
set -euo pipefail
case "${1:-}" in
  list)
    if [[ "${2:-}" == "--enabled" ]]; then exit 0; fi
    [[ -f "$FAKE_PACKAGE_MARKER" ]] && printf '%s\n' dash-to-dock@micxgx.gmail.com
    ;;
  enable)
    printf '%s\n' "$2" >> "$FAKE_EXTENSION_LOG"
    ;;
  *) exit 2 ;;
esac
EXTENSIONS
chmod +x "$DOCK_BIN/gsettings" "$DOCK_BIN/gnome-extensions"
HOME="$DOCK_HOME" XDG_DATA_HOME="$DOCK_HOME/.local/share" \
XDG_STATE_HOME="$DOCK_HOME/.local/state" PATH="$DOCK_BIN:$PATH" \
ROOT="$ROOT" FAKE_GSETTINGS_LOG="$TEST_HOME/dock-gsettings.log" \
FAKE_EXTENSION_LOG="$TEST_HOME/dock-extensions.log" \
FAKE_PACKAGE_MARKER="$TEST_HOME/dash-to-dock-package-installed" \
FAKE_PACKAGE_LOG="$TEST_HOME/dash-to-dock-package.log" bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  OS_ID=debian
  PRIVILEGE_CMD=mock
  install_packages() { printf "%s\n" "$*" >> "$FAKE_PACKAGE_LOG"; : > "$FAKE_PACKAGE_MARKER"; }
  install_gnome_dash_to_dock
  grep -Fq "gnome-shell-extension-dashtodock" "$FAKE_PACKAGE_LOG"
  grep -Fxq "dash-to-dock@micxgx.gmail.com" "$FAKE_EXTENSION_LOG"
  grep -Fq "transparency-mode" "$FAKE_GSETTINGS_LOG"
  grep -Fq "FIXED" "$FAKE_GSETTINGS_LOG"
  grep -Fq "background-opacity" "$FAKE_GSETTINGS_LOG"
  grep -Fq "0.72" "$FAKE_GSETTINGS_LOG"
  grep -Fq "enabled-extensions" "$BACKUP_DIR/gnome-settings.tsv"
  restore_gsettings
  grep -Fq "enabled-extensions" "$FAKE_GSETTINGS_LOG"
'

# Optional GNOME components must degrade gracefully without package privileges,
# and --no-apply must not install or enable Dash to Dock.
HOME="$TEST_HOME/no-priv-home" ROOT="$ROOT" bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  OS_ID=debian
  PRIVILEGE_CMD=""
  NO_APPLY=0
  install_gnome_dash_to_dock
  NO_APPLY=1
  install_gnome_dash_to_dock
'

# Konsole must keep the requested 5% transparency and use Fira Code at 10 pt.
KONSOLE_HOME="$TEST_HOME/konsole-home"
KONSOLE_THEMES="$TEST_HOME/konsole-themes"
mkdir -p "$KONSOLE_HOME" "$KONSOLE_THEMES/share/konsole"
cat > "$KONSOLE_THEMES/share/konsole/Kali-Dark.colorscheme" <<'SCHEME'
[Background]
Color=24,27,36
[Foreground]
Color=220,224,232
[General]
Description=Kali Dark
Opacity=0.95
SCHEME
HOME="$KONSOLE_HOME" XDG_DATA_HOME="$KONSOLE_HOME/.local/share" \
XDG_STATE_HOME="$KONSOLE_HOME/.local/state" ROOT="$ROOT" KONSOLE_THEMES="$KONSOLE_THEMES" \
bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  install_konsole_assets "$KONSOLE_THEMES"
  grep -Fxq "Opacity=0.95" "$HOME/.local/share/konsole/Kali-Dark.colorscheme"
  grep -Fxq "Font=Fira Code,10,-1,5,50,0,0,0,0,0" "$HOME/.local/share/konsole/Kali-DE.profile"
'

# Regression test: build Adw GTK3 from SCSS through Meson so generated CSS
# (especially libadwaita.css) exists before the blue Kali wrappers are selected.
ADW_HOME="$TEST_HOME/adw-home"
ADW_REPO="$ADW_HOME/.cache/kali-de/sources/adw-gtk3-kali"
ADW_BIN="$TEST_HOME/adw-bin"
mkdir -p "$ADW_REPO/gtk/src/adw-gtk3" "$ADW_REPO/gtk/src/adw-gtk3-dark" "$ADW_BIN"
printf "project('adw-gtk3')\n" > "$ADW_REPO/meson.build"
git -C "$ADW_REPO" init -q
cat > "$ADW_BIN/meson" <<'MESON'
#!/usr/bin/env bash
set -euo pipefail
case "${1:-}" in
  setup) mkdir -p "$2" ;;
  install)
    stage="${DESTDIR:?}"
    for theme in adw-gtk3 adw-gtk3-dark; do
      for version in 3 4; do
        dir="$stage/usr/share/themes/$theme/gtk-$version.0"
        mkdir -p "$dir"
        printf '/* generated gtk css */\n' > "$dir/gtk.css"
        printf '/* generated dark css */\n' > "$dir/gtk-dark.css"
        if [[ "$version" == 3 ]]; then
          printf '/* compiled libadwaita css */\n' > "$dir/libadwaita.css"
          printf '/* compiled tweaks css */\n' > "$dir/libadwaita-tweaks.css"
        fi
      done
      printf '[Desktop Entry]\nName=%s\n' "$theme" > "$stage/usr/share/themes/$theme/index.theme"
    done
    ;;
  *) exit 2 ;;
esac
MESON
for tool in sassc ninja; do printf '#!/bin/sh\nexit 0\n' > "$ADW_BIN/$tool"; chmod +x "$ADW_BIN/$tool"; done
chmod +x "$ADW_BIN/meson"
HOME="$ADW_HOME" XDG_DATA_HOME="$ADW_HOME/.local/share" \
XDG_STATE_HOME="$ADW_HOME/.local/state" ROOT="$ROOT" PATH="$ADW_BIN:$PATH" bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  clone_or_update() { :; }
  install_adw_gtk3_kali_assets
  test -f "$DATA_HOME/themes/adw-gtk3-dark/gtk-3.0/libadwaita.css"
  test -f "$DATA_HOME/themes/adw-gtk3-blue-dark/gtk-3.0/gtk.css"
  grep -Fq "../../adw-gtk3-dark/gtk-3.0/gtk.css" "$DATA_HOME/themes/adw-gtk3-blue-dark/gtk-3.0/gtk.css"
  grep -Fq "#2777ff" "$DATA_HOME/themes/adw-gtk3-blue-dark/gtk-4.0/gtk.css"
'

# Regression test: Debian installs and enables the packaged GNOME User Themes
# extension when the Kali Shell CSS exists but its GSettings schema is missing.
UT_HOME="$TEST_HOME/user-theme-home"
UT_BIN="$TEST_HOME/user-theme-bin"
mkdir -p "$UT_HOME" "$UT_BIN"
cat > "$UT_BIN/gsettings" <<'GSETTINGS'
#!/usr/bin/env bash
set -euo pipefail
case "${1:-}" in
  list-schemas)
    printf '%s\n' org.gnome.shell
    [[ -f "$FAKE_USER_THEME_MARKER" ]] && printf '%s\n' org.gnome.shell.extensions.user-theme
    ;;
  list-keys)
    case "${2:-}" in
      org.gnome.shell) printf '%s\n' enabled-extensions ;;
      org.gnome.shell.extensions.user-theme) [[ -f "$FAKE_USER_THEME_MARKER" ]] && printf '%s\n' name ;;
    esac
    ;;
  writable) echo true ;;
  get)
    if [[ "${2:-}" == org.gnome.shell && "${3:-}" == enabled-extensions ]]; then
      printf '%s\n' "${FAKE_ENABLED_EXTENSIONS:-['dash-to-dock@micxgx.gmail.com']}"
    else
      echo "[]"
    fi
    ;;
  set) printf '%s\t%s\t%s\n' "$2" "$3" "$4" >> "$FAKE_USER_THEME_SETTINGS_LOG" ;;
  *) exit 2 ;;
esac
GSETTINGS
cat > "$UT_BIN/gnome-extensions" <<'EXTENSIONS'
#!/usr/bin/env bash
set -euo pipefail
[[ "${1:-}" == enable ]] || exit 2
printf '%s\n' "$2" >> "$FAKE_USER_THEME_EXTENSION_LOG"
[[ "${FAKE_EXTENSION_ENABLE_FAIL:-0}" != 1 ]]
EXTENSIONS
chmod +x "$UT_BIN/gsettings" "$UT_BIN/gnome-extensions"
HOME="$UT_HOME" XDG_DATA_HOME="$UT_HOME/.local/share" XDG_STATE_HOME="$UT_HOME/.local/state" \
PATH="$UT_BIN:$PATH" ROOT="$ROOT" FAKE_USER_THEME_MARKER="$TEST_HOME/user-theme-installed" \
FAKE_USER_THEME_SETTINGS_LOG="$TEST_HOME/user-theme-settings.log" \
FAKE_USER_THEME_EXTENSION_LOG="$TEST_HOME/user-theme-extension.log" \
FAKE_ENABLED_EXTENSIONS="['dash-to-dock@micxgx.gmail.com']" \
FAKE_EXTENSION_ENABLE_FAIL=1 bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  OS_ID=debian
  PACKAGE_MANAGER=apt-get
  PRIVILEGE_CMD=mock
  install_packages() { test "$1" = gnome-shell-extension-user-theme; : > "$FAKE_USER_THEME_MARKER"; }
  install_gnome_user_theme_extension
  ensure_gnome_extension_enabled "user-theme@gnome-shell-extensions.gcampax.github.com"
  grep -Fxq "user-theme@gnome-shell-extensions.gcampax.github.com" "$FAKE_USER_THEME_EXTENSION_LOG"
  grep -Fq "dash-to-dock@micxgx.gmail.com" "$FAKE_USER_THEME_SETTINGS_LOG"
  grep -Fq "user-theme@gnome-shell-extensions.gcampax.github.com" "$FAKE_USER_THEME_SETTINGS_LOG"
  test -s "$BACKUP_DIR/gnome-settings.tsv"
'



# Regression test: generic GTK/theme directory copies preserve working links
# and skip dangling/cyclic links without failing the installation.
TREE_HOME="$TEST_HOME/tree-home"
mkdir -p "$TREE_HOME/source/nested" "$TREE_HOME/home"
printf 'asset\n' > "$TREE_HOME/source/nested/base.css"
ln -s nested/base.css "$TREE_HOME/source/valid.css"
ln -s absent.css "$TREE_HOME/source/broken.css"
ln -s cycle-b.css "$TREE_HOME/source/cycle-a.css"
ln -s cycle-a.css "$TREE_HOME/source/cycle-b.css"
HOME="$TREE_HOME/home" ROOT="$ROOT" SOURCE="$TREE_HOME/source" bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  copy_dir_managed "$SOURCE" .local/share/themes/Fixture
  target="$HOME/.local/share/themes/Fixture"
  test -f "$target/nested/base.css"
  test -L "$target/valid.css"
  test -e "$target/valid.css"
  test ! -L "$target/broken.css"
  test ! -L "$target/cycle-a.css"
  test ! -L "$target/cycle-b.css"
'

# Regression test: doas is recognised as a privilege helper on systems that
# do not use sudo by default (for example, some Alpine installations).
DOAS_BIN="$TEST_HOME/doas-bin"
mkdir -p "$DOAS_BIN"
printf '#!/bin/sh\nexit 0\n' > "$DOAS_BIN/doas"
chmod +x "$DOAS_BIN/doas"
PATH="$DOAS_BIN" ROOT="$ROOT" /bin/bash --noprofile --norc -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  detect_package_manager
  test "$PRIVILEGE_CMD" = doas
'

# Kali Linux is an upstream asset source, never an install target, even with --experimental.
if HOME="$TEST_HOME/kali-target-home" ROOT="$ROOT" bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  OS_ID=kali
  OS_PRETTY_NAME="Kali GNU/Linux"
  EXPERIMENTAL=1
  reject_upstream_os
' >"$TEST_HOME/kali-target.log" 2>&1; then
  echo "Kali target guard unexpectedly allowed installation" >&2
  exit 1
fi
grep -Fq 'Kali Linux is an upstream asset source, not a KaliDE target' "$TEST_HOME/kali-target.log"

printf 'KaliDE smoke tests passed\n'
