# KaliDE

**Kali-inspired desktop customization for Linux.** KaliDE installs user-level Kali desktop assets without adding Kali/Debian package repositories or replacing the host distribution's packages.

> Unofficial community project. It is not affiliated with or endorsed by Offensive Security or the Kali Linux team.

**Maintainer:** [3b1rd](https://github.com/3b1rd)

**Version 1.1.1 — experimental GNOME and cross-distribution support.**

## Platform support

| Platform | Status | What KaliDE configures |
|---|---|---|
| Fedora + KDE Plasma 6 | **Tested baseline** | Plasma themes, Global Theme, colors, GTK themes, icons, wallpapers, Konsole and optional Zsh |
| Fedora + GNOME | **Experimental / untested** | Kali GTK themes, Kali Adw GTK3 blue-dark variant, icons, optional GNOME Shell theme via User Themes extension, wallpapers and optional Zsh |
| Debian / Ubuntu + KDE or GNOME | **Experimental / untested** | Same desktop-specific path where the required tools and schemas exist |
| Arch / Manjaro / EndeavourOS + KDE or GNOME | **Experimental / untested** | Same desktop-specific path where the required tools and schemas exist |
| openSUSE + KDE or GNOME | **Experimental / untested** | Same desktop-specific path where the required tools and schemas exist |
| Alpine and other Linux distributions | **Experimental / untested** | Supported only when KaliDE's required commands are already present and/or a supported package manager is detected |
| XFCE, Cinnamon, MATE, LXQt and other desktops | **Experimental / GTK-only** | Copies GTK themes, icons and wallpapers; desktop-specific panel, dock and shell settings remain manual |

Fedora KDE Plasma 6 is the only maintainer-tested combination. Use `--experimental` for every other target distribution or desktop session. Experimental means that KaliDE will attempt the relevant user-level setup; it does not mean that every desktop version or upstream asset combination has been validated.

**Kali Linux itself is intentionally not a target platform.** KaliDE is for bringing Kali's desktop appearance to other Linux distributions. It downloads selected theme assets from Kali's repositories; it does not install Kali or its desktop metapackages. For GNOME, KaliDE can additionally use the upstream `adw-gtk3-kali` theme source to generate the blue Adw GTK3 variants. GNOME Shell theming still requires the separate **User Themes** extension to be installed and enabled. [Kali Adw GTK3 source](https://gitlab.com/kalilinux/packages/adw-gtk3-kali) · [Kali themes](https://gitlab.com/kalilinux/packages/kali-themes)

## What it does

- Downloads theme assets from Kali's `kali-themes` repository and wallpapers from `kali-wallpapers`.
- Installs Plasma desktop themes, Kali Global Themes, color schemes and GTK themes on KDE sessions.
- Installs Kali GTK themes and the `Flat-Remix-Blue-Dark` icon theme for GNOME and other GTK desktops.
- On GNOME, optionally installs Kali's blue Adw GTK3 theme variant, applies GTK/icon/dark-mode GSettings where available, and selects Kali's GNOME Shell theme if its CSS and the User Themes schema are present.
- Uses a blobless sparse clone of `kali-wallpapers` and copies only the newest year's `backgrounds/` images to `~/Pictures/Kali/` (it does **not** change the current wallpaper automatically).
- Creates a Kali-oriented Konsole profile on KDE sessions and uses an upstream Kali Konsole color scheme when one is present. If not, it creates a dark community fallback scheme.
- Optionally installs the upstream Kali Zsh configuration, Zsh plugins where packaged, and KaliDE's two-line colored prompt: blue/green user styling with `㉿`, and red root styling with `💀` and `#`.
- Applies `org.kali.kalidark.desktop` on KDE using `plasma-apply-lookandfeel` **without** `--resetLayout`; the script does not intentionally rearrange panels or widgets.
- Saves a rollback snapshot before changing managed files and GNOME settings.

## Requirements

- Linux and a normal desktop user account (do not run this script as root).
- Git. KaliDE offers to install it if a supported package manager is detected.
- Internet access for the upstream Git repositories.
- For Zsh package installation: a supported package manager, `sudo` or `doas`, and availability of Zsh packages in the distribution's repositories.
- For GNOME settings: an active GNOME user session with `gsettings` and a working user D-Bus session.

Package managers detected for optional dependency installation: DNF, APT, Pacman, Zypper and APK. Package names and GNOME schema availability differ between distributions; on unsupported systems, install required tools manually. KaliDE does not add Kali repositories. Kali Linux itself is rejected as a target because it is the upstream source of the desktop assets.

The script installs theme files in the user's home directory. `sudo` or `doas` is used only for optional system package installation and for backing up/updating `/root/.zshrc` when `--with-zsh` is selected.

## Quick start

### Tested baseline: Fedora KDE Plasma 6

```bash
git clone https://github.com/3b1rd/KaliDE.git
cd KaliDE
chmod +x kali-de.sh
./kali-de.sh install
```

To include Kali's Zsh config, Zsh plugins and the two-line colored prompt:

```bash
./kali-de.sh install --with-zsh
```

To additionally change the login shell to Zsh (you will be asked for your account password by `chsh`):

```bash
./kali-de.sh install --with-zsh --set-default-shell
```

### Experimental: Fedora GNOME or another Linux distribution / desktop

Review the limitations above, then explicitly opt in:

```bash
./kali-de.sh install --experimental
```

With Zsh:

```bash
./kali-de.sh install --experimental --with-zsh
```

The script detects the current desktop session, package manager and privilege helper (`sudo` or `doas`). If it cannot identify a supported package manager, theme installation can still proceed when Git is already installed; optional Zsh dependency installation is skipped unless Zsh is already present.

### Other options

Copy assets but apply desktop appearance settings manually:

```bash
./kali-de.sh install --no-apply
```

Skip wallpapers completely:

```bash
./kali-de.sh install --no-wallpapers
```

After installation, log out and back in if GTK/GNOME settings do not refresh. Pick a wallpaper from `~/Pictures/Kali/` manually.

## Commands

| Command | Action |
|---|---|
| `./kali-de.sh install` | Install on the tested Fedora KDE baseline and apply Kali Dark. |
| `./kali-de.sh install --experimental` | Opt into untested distributions and non-KDE desktops. |
| `./kali-de.sh install --with-zsh` | Install Kali's `.zshrc`, available Zsh plugins and the two-line user/root prompt. |
| `./kali-de.sh install --experimental --with-zsh` | Same Zsh setup on an experimental platform. |
| `./kali-de.sh install --with-zsh --set-default-shell` | Also set Zsh as the current user's login shell. |
| `./kali-de.sh install --no-apply` | Install assets without changing the active desktop theme settings. |
| `./kali-de.sh install --no-wallpapers` | Skip the wallpaper repository and image copy. |
| `./kali-de.sh status` | Show installation, desktop and backup status. |
| `./kali-de.sh restore` | Restore the pre-install appearance settings and KaliDE-managed assets. |
| `./kali-de.sh restore --original` | Restore all backed-up config files and settings exactly as they were before install. |

## GNOME support (experimental)

On a detected GNOME session, KaliDE:

1. Copies the Kali GTK theme directories from `kali-themes`.
2. Clones Kali's `adw-gtk3-kali` source and, when its expected upstream source tree is present, installs the base Adw GTK3 themes and creates Kali's blue light/dark accent wrappers.
3. Copies `Flat-Remix-Blue-Dark` icons.
4. Uses `gsettings` to set the Kali Adw GTK3 dark theme (or a Kali GTK fallback), icon theme and dark color preference when those keys exist and are writable.
5. Searches the installed Kali theme directories for `gnome-shell/gnome-shell.css`. If found and `org.gnome.shell.extensions.user-theme` is available, it sets the User Themes extension's theme name.
6. Saves the original values of every GNOME GSettings key it changes and restores them on `restore`.

**Manual GNOME step:** install and enable GNOME's **User Themes** extension using the extension mechanism provided by your distribution. KaliDE does not enable or install GNOME Shell extensions automatically. If the extension is missing or incompatible with your GNOME Shell version, GTK theme and icon settings may still apply while the top bar, overview and shell controls keep the default theme.

GTK4 and libadwaita applications may ignore third-party GTK theme settings depending on their toolkit version and application implementation. GNOME Shell CSS compatibility also depends on the GNOME Shell version. This path is experimental and needs testing on each target GNOME release.

## Other Linux distributions and desktop environments

Kali Linux is intentionally excluded as an installation target: Kali is the upstream source for the appearance assets, not a system that KaliDE is meant to restyle. The installer refuses to run on Kali even when `--experimental` is supplied.

For other target distributions, the installer detects DNF, APT, Pacman, Zypper or APK for optional dependency installation and uses `sudo` or `doas` for privileged package operations. Package-manager support is not the same as a tested distribution matrix. KaliDE's assets are installed in user directories, so it avoids writing into `/usr/share` and does not change the distribution's package sources.

- KDE sessions use the Plasma/Konsole integration when the relevant KDE commands exist.
- GNOME sessions use the GSettings path above.
- Other sessions receive GTK theme, icon and wallpaper files for manual selection. KaliDE does not currently configure XFCE panels, Cinnamon applets, MATE panels, LXQt panels or other docks automatically.
- The root login shell is not changed. To open a root Zsh with the red prompt, run `sudo -i zsh` (or `doas -s zsh` where configured).

## Kali-style two-line Zsh prompt

When `--with-zsh` is selected, KaliDE installs the upstream Kali `.zshrc`, available Zsh plugins and a small prompt override:

```text
┌──(username㉿hostname)-[~/current/path]
└─$
```

- Normal user: Kali's blue/green styling, `㉿` marker and blue `$` prompt.
- Root: red username, `💀` marker and red `#` prompt.
- Username, hostname and current path are dynamic; no personal username is hard-coded.
- Plugin file paths are checked across common Linux distribution layouts.
- KaliDE adds the red prompt block to `/root/.zshrc` so `sudo -i zsh` opens with the root style. It does **not** change root's default login shell.
- Before changing root's `.zshrc`, KaliDE stores its contents and metadata in the rollback snapshot. A pre-existing symlink is left untouched.

## Rollback model

The first installation creates a snapshot under (the internal directory name remains stable for upgrade compatibility):

```text
~/.local/state/kali-de/backup/
```

The snapshot records whether each managed file/directory existed before installation and saves a copy when it did. Re-running `install` keeps the original snapshot instead of overwriting it.

- `restore` applies **Breeze Dark** on KDE, or restores the saved GNOME GSettings values on GNOME, then restores KaliDE-managed files, the previous user `.zshrc`, root `/root/.zshrc` and the login shell if Zsh was selected by this script. It does not reset desktop panel or dock layout. The copied wallpaper archive is kept so a currently selected Kali wallpaper does not become a missing file.
- `restore --original` restores the backed-up desktop configuration files and GNOME settings as well, so the appearance returns to the pre-install state. This is the most exact rollback, but it also reverts edits made to those backed-up files/settings after installing KaliDE.

After a successful restore, the snapshot is archived as `~/.local/state/kali-de/backup-YYYYMMDD-HHMMSS/`, and a later installation creates a fresh snapshot.

## Panel transparency

On KDE Plasma, the script deliberately does not edit `plasma-org.kde.plasma.desktop-appletsrc` to add widgets or rearrange panels. Panel opacity and background translucency vary between Plasma versions and Plasma Styles.

For an optional GUI-managed solution, see [docs/PANEL-COLORIZER.md](docs/PANEL-COLORIZER.md). Panel Colorizer is a separate third-party Plasma widget; you add it to your panel manually and tune its background opacity. Its blur-behind-custom-background feature requires its optional C++ plugin.

## Important limitations

- Fedora KDE Plasma 6 is the only tested platform. Fedora GNOME, Debian GNOME/KDE and other target distributions/desktops are explicitly experimental.
- Kali Linux is not a target platform and is rejected by the installer; its repositories are used only as upstream asset sources.
- Kali's current source tree does not necessarily ship an Aurorae window-decoration theme. If it is absent, the script leaves Breeze window decorations in place.
- Git checkouts use each repository's configured default branch; no branch name is hard-coded. The wallpaper repository is cloned with `--filter=blob:none --sparse`, then only the latest year directory is checked out. This requires Git and GitLab server support for partial clone filters.
- Flat Remix links are copied without dereferencing. Dangling or cyclic symlinks in the upstream tree are skipped; valid aliases are kept.
- Kali Global Theme and GNOME Shell theme application depend on the upstream assets and desktop version. The script does not install a complete Kali desktop environment or its full extension bundle.
- The script copies wallpapers but does not choose one automatically, preserving the user's current wallpaper and desktop layout.
- GTK theme availability and application support vary. Libadwaita applications may ignore GTK theme settings.
- The script does not install Kali tools, Kali repositories, or a Kali kernel. It changes desktop appearance only.

## Upstream projects

- [Kali `kali-themes`](https://gitlab.com/kalilinux/packages/kali-themes)
- [Kali `kali-wallpapers`](https://gitlab.com/kalilinux/packages/kali-wallpapers)
- [Kali `kali-defaults`](https://gitlab.com/kalilinux/packages/kali-defaults)
- [Kali `adw-gtk3-kali`](https://gitlab.com/kalilinux/packages/adw-gtk3-kali)
- [Flat Remix icons](https://github.com/daniruiz/flat-remix)
- [Panel Colorizer](https://github.com/luisbocanegra/plasma-panel-colorizer) (optional; separate project)

## License

The `kali-de.sh` script and documentation in this repository are copyright (c) 2026 3b1rd and released under the MIT License. Third-party theme, icon, wallpaper and widget assets remain under their respective upstream licenses; see each upstream project for details. This repository downloads those assets at install time and does not bundle them.
