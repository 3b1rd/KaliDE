#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bash -n "$ROOT/kali-de.sh"
test ! -e "$ROOT/README.ru.md"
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
printf 'KaliDE smoke tests passed\n'
