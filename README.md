# KaliDE

**Kali-inspired KDE Plasma setup for Fedora.** This project installs user-level Kali desktop assets on Fedora KDE without adding Kali/Debian package repositories or replacing Fedora packages.

> Unofficial community project. It is not affiliated with or endorsed by Offensive Security or the Kali Linux team.

**Maintainer:** [3b1rd](https://github.com/3b1rd)

**Version 1.0.1 — first public feature update.**

## What it does

- Downloads official Kali theme assets from `kali-themes` and wallpapers from `kali-wallpapers`.
- Installs Plasma desktop themes, Kali Global Themes, color schemes and GTK themes into the current user's data directory.
- Installs the `Flat-Remix-Blue-Dark` icon theme.
- Uses a blobless sparse clone of `kali-wallpapers` and copies only the newest year's `backgrounds/` images to `~/Pictures/Kali/` (it does **not** change the current wallpaper automatically).
- Creates a Kali-oriented Konsole profile and uses an upstream Kali Konsole color scheme when one is present. If not, it creates a dark community fallback scheme.
- Optionally installs the upstream Kali Zsh configuration, Fedora's packaged Zsh plugins and KaliDE's two-line colored prompt. It forces Kali's native two-line prompt: blue/green user styling with ㉿, and red root styling with 💀 and #.
- Applies `org.kali.kalidark.desktop` using `plasma-apply-lookandfeel` **without** `--resetLayout`; the script does not intentionally rearrange panels or widgets.
- Saves a rollback snapshot before changing managed files.

## Requirements

- Fedora Linux with KDE Plasma 6.
- A normal desktop user account (do not run as root).
- `git` and `curl` (the script offers to install them through DNF if missing).
- Internet access for the upstream Git repositories.

The script installs theme files in the user's home directory. `sudo` is used for optional Fedora package installation and for backing up/updating `/root/.zshrc` when `--with-zsh` is selected.

## Quick start

```bash
git clone https://github.com/3b1rd/KaliDE.git
cd KaliDE
chmod +x kali-de.sh
./kali-de.sh install
```

To include Kali's Zsh config, Fedora Zsh plugins and the two-line colored prompt (Kali-style ㉿/blue-green for the normal user, 💀/red for root):

```bash
./kali-de.sh install --with-zsh
```

To additionally change the login shell to Zsh (you will be asked for your account password by `chsh`):

```bash
./kali-de.sh install --with-zsh --set-default-shell
```

To copy the assets but apply the Global Theme yourself in System Settings:

```bash
./kali-de.sh install --no-apply
```

To skip wallpapers completely:

```bash
./kali-de.sh install --no-wallpapers
```

After installation, log out and back in if Plasma does not refresh every component. Pick a wallpaper from `~/Pictures/Kali/` manually.

## Commands

| Command | Action |
|---|---|
| `./kali-de.sh install` | Download and install assets, then apply Kali Dark. |
| `./kali-de.sh install --with-zsh` | Install Kali's `.zshrc`, Fedora's Zsh plugins and the two-line user/root prompt. |
| `./kali-de.sh install --with-zsh --set-default-shell` | Also set Zsh as the current user's login shell. |
| `./kali-de.sh install --no-apply` | Install assets without changing the active Global Theme. |
| `./kali-de.sh install --no-wallpapers` | Skip the wallpaper repository and image copy. |
| `./kali-de.sh status` | Show a basic installation status. |
| `./kali-de.sh restore` | Apply Breeze Dark and roll back KaliDE-managed assets and shell config. |
| `./kali-de.sh restore --original` | Restore backed-up config files exactly as they were before the first install. |

## Kali-style two-line Zsh prompt

When `--with-zsh` is selected, KaliDE installs the upstream Kali `.zshrc`, Fedora-packaged Zsh plugins and a small prompt override at the end of the user configuration:

```text
┌──(username㉿hostname)-[~/current/path]
└─$
```

- Normal user: Kali's blue/green styling, `㉿` marker and blue `$` prompt.
- Root: red username, `💀` marker and red `#` prompt.
- The username, hostname and current path are dynamic; no personal username is hard-coded. KaliDE calls the upstream `configure_prompt()` when available and forces `PROMPT_ALTERNATIVE=twoline`.
- KaliDE also adds the red prompt block to `/root/.zshrc` so `sudo -i zsh` opens with the root style. It does **not** change root's default login shell.
- Before changing root's `.zshrc`, KaliDE stores its contents and metadata in the rollback snapshot. A pre-existing symlink is left untouched.

## Rollback model

The first installation creates a snapshot under (the internal directory name remains stable for upgrade compatibility):

```text
~/.local/state/kali-de/backup/
```

The snapshot records whether each managed file/directory existed before installation and saves a copy when it did. Re-running `install` keeps the original snapshot instead of overwriting it.

- `restore` applies **Breeze Dark** (`org.kde.breezedark.desktop`, when available), restores the original contents of files/directories managed by KaliDE, and restores the previous user `.zshrc`, root `/root/.zshrc` and login shell if Zsh was selected by this script. Root's `.zshrc` is backed up before the red prompt is added; a pre-existing symlink is left untouched. It does not reset the Plasma panel layout. The copied wallpaper archive in `~/Pictures/Kali/` is kept so a currently selected Kali wallpaper does not become a missing file.
- `restore --original` restores the backed-up KDE configuration files as well, so the desktop configuration returns to the pre-install state. This is the most exact rollback, but it also reverts edits made to those backed-up KDE config files after installing KaliDE.

After a successful restore, the snapshot is archived as `~/.local/state/kali-de/backup-YYYYMMDD-HHMMSS/`, and a later installation creates a fresh snapshot.

## Panel transparency

The script deliberately does not edit `plasma-org.kde.plasma.desktop-appletsrc` to add widgets or rearrange panels. Panel opacity and background translucency vary between Plasma versions and Plasma Styles.

For an optional GUI-managed solution, see [docs/PANEL-COLORIZER.md](docs/PANEL-COLORIZER.md). Panel Colorizer is a separate third-party Plasma widget; you add it to your panel manually and tune its background opacity. Its blur-behind-custom-background feature requires its optional C++ plugin.

## Important limitations

- Kali's current source tree does not necessarily ship an Aurorae window-decoration theme. If it is absent, the script leaves Breeze window decorations in place.
- Git checkouts use each repository's configured default branch; no branch name is hard-coded. The wallpaper repository is cloned with `--filter=blob:none --sparse`, then only the latest year directory is checked out. This requires a Git version and GitLab server that support partial clone filters.
- Flat Remix links are copied without dereferencing. Dangling or cyclic symlinks in the upstream tree are skipped; valid aliases are kept.
- The Kali Global Theme can apply only the components that are actually packaged and supported by the installed Plasma version.
- The script copies wallpapers but does not choose one automatically, preserving the user's current desktop and panel configuration. After choosing a Kali wallpaper manually, select another wallpaper yourself if you later want a non-Kali background; the normal `restore` command intentionally keeps the wallpaper archive.
- GTK theme availability and application support vary. If GTK apps do not switch automatically, select `Kali-Dark` in the GTK Application Style section of System Settings.
- The root login shell is not changed. To open a root Zsh with the red prompt, run `sudo -i zsh`.
- This project does not install Kali tools, Kali repositories, or a Kali kernel. It changes desktop appearance only.

## Upstream projects

- [Kali `kali-themes`](https://gitlab.com/kalilinux/packages/kali-themes)
- [Kali `kali-wallpapers`](https://gitlab.com/kalilinux/packages/kali-wallpapers)
- [Kali `kali-defaults`](https://gitlab.com/kalilinux/packages/kali-defaults)
- [Flat Remix icons](https://github.com/daniruiz/flat-remix)
- [Panel Colorizer](https://github.com/luisbocanegra/plasma-panel-colorizer) (optional; separate project)

## License

The `kali-de.sh` script and documentation in this repository are copyright (c) 2026 3b1rd and released under the MIT License. Third-party theme, icon, wallpaper and widget assets remain under their respective upstream licenses; see each upstream project for details. This repository downloads those assets at install time and does not bundle them.
