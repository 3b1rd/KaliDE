#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bash -n "$ROOT/kali-de.sh"
test ! -e "$ROOT/README.ru.md"
grep -Fq 'Kali Linux itself is intentionally not a target platform' "$ROOT/README.md"
! grep -Fq 'Kali GNOME metapackage' "$ROOT/README.md"
"$ROOT/kali-de.sh" help >/dev/null
"$ROOT/kali-de.sh" --version | grep -q '^KaliDE '
grep -Fq 'git clone --depth 1 "$url" "$destination"' "$ROOT/kali-de.sh"
! grep -Fq 'git clone --depth 1 --branch "$branch"' "$ROOT/kali-de.sh"
grep -Fq 'copy_flat_remix_theme' "$ROOT/kali-de.sh"
grep -Fq 'git clone --depth 1 --filter=blob:none --sparse' "$ROOT/kali-de.sh"

# Regression test: broken/cyclic upstream icon aliases must not abort the install.
TEST_HOME="$(mktemp -d)"
export TEST_HOME
trap 'rm -rf -- "$TEST_HOME"' EXIT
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
         "$GNOME_HOME/.local/share/icons/Flat-Remix-Blue-Dark" \
         "$FAKE_BIN"
printf '/* fixture */\n' > "$GNOME_HOME/.local/share/themes/Kali/gnome-shell/gnome-shell.css"
cat > "$FAKE_BIN/gsettings" <<'GSETTINGS'
#!/usr/bin/env bash
set -euo pipefail
case "${1:-}" in
  list-schemas)
    printf '%s\n' org.gnome.desktop.interface org.gnome.shell.extensions.user-theme
    ;;
  list-keys)
    case "${2:-}" in
      org.gnome.desktop.interface) printf '%s\n' gtk-theme icon-theme color-scheme ;;
      org.gnome.shell.extensions.user-theme) printf '%s\n' name ;;
    esac
    ;;
  writable) echo true ;;
  get) echo "'Adwaita'" ;;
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
  restore_gsettings
  grep -Fq "org.gnome.desktop.interface" "$FAKE_GSETTINGS_LOG"
  grep -Fq "Adwaita" "$FAKE_GSETTINGS_LOG"
'

# Build the Kali Adw GTK wrappers from fixture sources using the same relative
# imports as the Kali package rules.
ADW_HOME="$TEST_HOME/adw-home"
mkdir -p "$ADW_HOME/.cache/kali-de/sources/adw-gtk3-kali/gtk/src/adw-gtk3/gtk-3.0" \
         "$ADW_HOME/.cache/kali-de/sources/adw-gtk3-kali/gtk/src/adw-gtk3/gtk-4.0" \
         "$ADW_HOME/.cache/kali-de/sources/adw-gtk3-kali/gtk/src/adw-gtk3-dark/gtk-3.0" \
         "$ADW_HOME/.cache/kali-de/sources/adw-gtk3-kali/gtk/src/adw-gtk3-dark/gtk-4.0"
printf '/* light base */\n' > "$ADW_HOME/.cache/kali-de/sources/adw-gtk3-kali/gtk/src/adw-gtk3/gtk-3.0/gtk.css"
printf '/* light base */\n' > "$ADW_HOME/.cache/kali-de/sources/adw-gtk3-kali/gtk/src/adw-gtk3/gtk-4.0/gtk.css"
printf '/* dark base */\n' > "$ADW_HOME/.cache/kali-de/sources/adw-gtk3-kali/gtk/src/adw-gtk3-dark/gtk-3.0/gtk.css"
printf '/* dark base */\n' > "$ADW_HOME/.cache/kali-de/sources/adw-gtk3-kali/gtk/src/adw-gtk3-dark/gtk-4.0/gtk.css"
git -C "$ADW_HOME/.cache/kali-de/sources/adw-gtk3-kali" init -q
HOME="$ADW_HOME" XDG_DATA_HOME="$ADW_HOME/.local/share" \
XDG_STATE_HOME="$ADW_HOME/.local/state" ROOT="$ROOT" bash -c '
  set -euo pipefail
  source "$ROOT/kali-de.sh"
  clone_or_update() { :; }
  install_adw_gtk3_kali_assets
  test -f "$DATA_HOME/themes/adw-gtk3-blue-dark/gtk-3.0/gtk.css"
  grep -Fq "../../adw-gtk3-dark/gtk-3.0/gtk.css" "$DATA_HOME/themes/adw-gtk3-blue-dark/gtk-3.0/gtk.css"
  grep -Fq "#2777ff" "$DATA_HOME/themes/adw-gtk3-blue-dark/gtk-4.0/gtk.css"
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
