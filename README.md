# KaliDE

**Kali-inspired desktop customization for Linux.** KaliDE installs user-level Kali desktop assets without adding Kali/Debian package repositories or replacing the host distribution's packages.

> Unofficial community project. It is not affiliated with or endorsed by Offensive Security or the Kali Linux team.

**Maintainer:** [3b1rd](https://github.com/3b1rd)

**Version 1.1.6 — tested on Fedora KDE Plasma 6 and Debian 13 GNOME 48.**

## Platform support

| Platform | Status | What KaliDE configures |
|---|---|---|
| Fedora + KDE Plasma 6 | **Tested** | Plasma themes, Global Theme, colors, GTK themes, icons, wallpapers, Konsole with Fira Code 10 pt and optional Zsh |
| Debian 13 (Trixie) + GNOME 48 | **Tested** | Kali GTK/Adw GTK3 themes, icons, Dash to Dock, GNOME Console transparency and Fira Code 10 pt, GNOME User Themes / Kali-Dark Shell theme, wallpapers and optional Zsh |
| Fedora + GNOME | **Experimental / untested** | GNOME styling path is implemented, but this distribution/desktop combination has not been validated |
| Debian versions other than 13, or Debian + KDE | **Experimental / untested** | Desktop-specific path is implemented, but not validated on these combinations |
| Ubuntu and derivatives + KDE or GNOME | **Experimental / untested** | Same desktop-specific path where the required packages and schemas exist |
| Arch / Manjaro / EndeavourOS + KDE or GNOME | **Experimental / untested** | Same desktop-specific path where the required tools and schemas exist |
| openSUSE + KDE or GNOME | **Experimental / untested** | Same desktop-specific path where the required tools and schemas exist |
| Alpine and other Linux distributions | **Experimental / untested** | Supported only when KaliDE's required commands are already present and/or a supported package manager is detected |
| XFCE, Cinnamon, MATE, LXQt and other desktops | **Experimental / GTK-only** | Copies GTK themes, icons and wallpapers; desktop-specific panel, dock and shell settings remain manual |

Fedora KDE Plasma 6 and Debian 13 (Trixie) GNOME 48 are the maintainer-tested combinations. Use `--experimental` for every other target distribution/desktop combination. Experimental means that KaliDE will attempt the relevant user-level setup; it does not mean that every desktop version or upstream asset combination has been validated.

**Kali Linux itself is intentionally not a target platform.** KaliDE is for bringing Kali's desktop appearance to other Linux distributions. It downloads selected theme assets from Kali's repositories; it does not install Kali or its desktop metapackages. For GNOME, KaliDE builds the upstream `adw-gtk3-kali` Meson project with `sassc` and installs generated CSS plus the blue Adw GTK3 variants. This avoids copying uncompiled SCSS source files. GNOME Shell theming uses the distribution-packaged **User Themes** extension where a verified package mapping exists (Debian and Fedora); KaliDE installs and enables it when possible. [Kali Adw GTK3 source](https://gitlab.com/kalilinux/packages/adw-gtk3-kali) · [Kali themes](https://gitlab.com/kalilinux/packages/kali-themes)

## What it does

- Downloads theme assets from Kali's `kali-themes` repository and wallpapers from `kali-wallpapers`.
- Installs Plasma desktop themes, Kali Global Themes, color schemes and GTK themes on KDE sessions.
- Installs Kali GTK themes and the `Flat-Remix-Blue-Dark` icon theme for GNOME and other GTK desktops.
- On GNOME, optionally installs Kali's blue Adw GTK3 theme variant, applies GTK/icon/dark-mode GSettings where available, installs and enables Dash to Dock from the distribution's package repositories where a package mapping is known, and selects Kali's GNOME Shell theme if its CSS and the User Themes schema are present.
- Configures Dash to Dock with a fixed translucent dark background (72% background opacity) when its GSettings schema is available.
- Installs GNOME Console (KGX) on supported GNOME distributions when it is missing, enables its native transparency setting (`org.gnome.Console transparency=true`), and selects **Fira Code (10 pt)** through KGX's own `custom-font` / `use-system-font` settings. The existing GNOME Terminal is not removed or replaced; launch KGX with `kgx`.
- Installs the Fira Code font package from the distribution repository where a package mapping is known: Debian/Ubuntu derivatives (`fonts-firacode`), Fedora (`fira-code-fonts`), Arch derivatives (`ttf-fira-code`) and openSUSE (`fira-code-fonts`).
- Uses a blobless sparse clone of `kali-wallpapers` and copies only the newest year's `backgrounds/` images to `~/Pictures/Kali/` (it does **not** change the current wallpaper automatically).
- Creates a Kali-oriented Konsole profile on KDE sessions and uses an upstream Kali Konsole color scheme when one is present. If not, it creates a dark community fallback scheme. The profile uses **Fira Code (10 pt)** and keeps the configured 5% background transparency.
- Optionally installs the upstream Kali Zsh configuration, Zsh plugins where packaged, and KaliDE's two-line colored prompt: blue/green user styling with `㉿`, and red root styling with `💀` and `#`.
- Applies `org.kali.kalidark.desktop` on KDE using `plasma-apply-lookandfeel` **without** `--resetLayout`; the script does not intentionally rearrange panels or widgets.
- Saves a rollback snapshot before changing managed files and GNOME settings.

## Requirements

- Linux and a normal desktop user account (do not run this script as root).
- Git. KaliDE offers to install it if a supported package manager is detected.
- Internet access for the upstream Git repositories.
- For Zsh package installation: a supported package manager, `sudo` or `doas`, and availability of Zsh packages in the distribution's repositories.
- For GNOME settings: an active GNOME user session with `gsettings` and a working user D-Bus session. KaliDE builds the Adw GTK3 source with Meson, sassc and Ninja, installing these build tools from Debian or Fedora repositories if needed.
- Fira Code is installed from the distribution package repository where KaliDE has a known package mapping. On other distributions, install Fira Code manually; KaliDE will still request it in supported terminal profiles, and the terminal may use a fallback until the font is installed.

Package managers detected for optional dependency installation: DNF, APT, Pacman, Zypper and APK. Package names and GNOME schema availability differ between distributions; on unsupported systems, install required tools manually. KaliDE does not add Kali repositories. Kali Linux itself is rejected as a target because it is the upstream source of the desktop assets.

The script installs theme files in the user's home directory. `sudo` or `doas` is used only for optional system package installation and for backing up/updating `/root/.zshrc` when `--with-zsh` is selected.

## Quick start

### Fedora KDE Plasma 6 — tested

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

### Debian 13 (Trixie) + GNOME Shell 48 — tested

The Debian 13 GNOME path is tested and does not require `--experimental`:

```bash
./kali-de.sh install
./kali-de.sh install --with-zsh --set-default-shell
```

### Other distributions / desktop combinations — experimental

Review the limitations above, then explicitly opt in. For example, Fedora GNOME:

```bash
./kali-de.sh install --experimental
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
| `./kali-de.sh install` | Install on a maintainer-tested platform (Fedora KDE Plasma 6 or Debian 13 GNOME 48). |
| `./kali-de.sh install --experimental` | Opt into distribution/desktop combinations not listed as tested. |
| `./kali-de.sh install --with-zsh` | Install Kali's `.zshrc`, available Zsh plugins and the two-line user/root prompt. |
| `./kali-de.sh install --experimental --with-zsh` | Same Zsh setup on an experimental platform. |
| `./kali-de.sh install --with-zsh --set-default-shell` | Also set Zsh as the current user's login shell. |
| `./kali-de.sh install --no-apply` | Install assets without changing the active desktop theme settings. |
| `./kali-de.sh install --no-wallpapers` | Skip the wallpaper repository and image copy. |
| `./kali-de.sh status` | Show installation, desktop and backup status. |
| `./kali-de.sh restore` | Restore the pre-install appearance settings and KaliDE-managed assets. |
| `./kali-de.sh restore --original` | Restore all backed-up config files and settings exactly as they were before install. |

## GNOME support

On a detected GNOME session, KaliDE:

1. Copies the Kali GTK theme directories from `kali-themes`.
2. Copies `Flat-Remix-Blue-Dark` icons.
3. Clones Kali's `adw-gtk3-kali` source, builds it with Meson and sassc, and installs the compiled base themes. KaliDE verifies that generated `gtk.css`, `gtk-dark.css` and `libadwaita.css` exist before selecting the theme; it does not copy uncompiled SCSS as if it were a ready-to-use theme.
4. Creates Kali's blue light/dark Adw GTK3 accent wrappers and uses `gsettings` to set the dark theme (or a Kali GTK fallback), icon theme and dark color preference where supported.
5. Installs the distribution-packaged **Dash to Dock** extension when a package mapping is known, enables `dash-to-dock@micxgx.gmail.com`, places it at the bottom and applies a fixed dark background at 72% opacity. Debian/Ubuntu use `gnome-shell-extension-dashtodock`; Fedora uses `gnome-shell-extension-dash-to-dock`. Other distributions may need manual extension installation.
6. Enables GNOME Console's native transparency with `org.gnome.Console transparency=true` if that key exists in the installed KGX schema. This key is a boolean switch, not a percentage slider; it enables Console's built-in translucent background.
7. Sets GNOME Console's own `use-system-font=false` and `custom-font='Fira Code 10'` settings when the installed KGX schema exposes both keys. The desktop-wide monospace font is not changed.
8. Searches for a dark Kali `gnome-shell/gnome-shell.css` first. Where a verified package mapping exists, KaliDE installs the GNOME **User Themes** extension, selects `Kali-Dark`, adds the extension UUID to GNOME's persistent `enabled-extensions` list without removing other extensions, and attempts immediate activation.
9. If GNOME Shell has not discovered a newly installed system extension in the current session, it remains queued in `enabled-extensions` and activates automatically at the next login. No manual UUID command or rerun is required.
10. Saves the original values of every GNOME GSettings key it changes, including the enabled extension list and KGX font settings, and restores them on `restore`.

**Validated GNOME configuration:** Debian 13 (Trixie) with GNOME Shell 48 has been tested. On Debian, KaliDE installs `gnome-shell-extension-user-theme`, enables the `user-theme@gnome-shell-extensions.gcampax.github.com` extension, and applies the selected `Kali-Dark` shell CSS. Fedora GNOME and other GNOME versions/distributions remain experimental. If User Themes is unavailable or incompatible, GTK and icon styling plus Dash to Dock can still work while the top bar, overview and shell controls retain the default theme.

The Dash to Dock package is left installed after `restore`, but KaliDE restores the previous enabled-extension list and saved dock settings. Remove the package manually if you no longer want the extension installed.

GTK4 and libadwaita applications may ignore third-party GTK theme settings depending on their toolkit version and application implementation. GNOME Shell CSS compatibility also depends on the GNOME Shell version. The GNOME path is validated on Debian 13 GNOME 48; other GNOME releases and distributions still require testing.

## Other Linux distributions and desktop environments

Kali Linux is intentionally excluded as an installation target: Kali is the upstream source for the appearance assets, not a system that KaliDE is meant to restyle. The installer refuses to run on Kali even when `--experimental` is supplied.

For other target distributions, the installer detects DNF, APT, Pacman, Zypper or APK for optional dependency installation and uses `sudo` or `doas` for privileged package operations. Package-manager support is not the same as a tested distribution matrix. KaliDE's assets are installed in user directories, so it avoids writing into `/usr/share` and does not change the distribution's package sources.

- KDE sessions use the Plasma/Konsole integration when the relevant KDE commands exist.
- GNOME sessions use the GSettings path above, including the saved Dash to Dock state and GNOME Console (KGX) transparency.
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

- `restore` applies **Breeze Dark** on KDE, or restores the saved GNOME GSettings values on GNOME (including Dash to Dock enablement and settings), then restores KaliDE-managed files, the previous user `.zshrc`, root `/root/.zshrc` and the login shell if Zsh was selected by this script. It does not reset desktop panel or dock layout. The Dash to Dock package itself is left installed; the extension is returned to its previous enabled/disabled state. The copied wallpaper archive is kept so a currently selected Kali wallpaper does not become a missing file.
- `restore --original` restores the backed-up desktop configuration files and GNOME settings as well, so the appearance returns to the pre-install state. This is the most exact rollback, but it also reverts edits made to those backed-up files/settings after installing KaliDE.

After a successful restore, the snapshot is archived as `~/.local/state/kali-de/backup-YYYYMMDD-HHMMSS/`, and a later installation creates a fresh snapshot.

## Terminal transparency

- **GNOME Console (KGX):** when the installed schema exposes `org.gnome.Console transparency`, KaliDE backs up its previous boolean value and sets it to `true`. GNOME Console does not expose a numeric opacity percentage through this key; it enables its native transparent/translucent background. KaliDE installs the `gnome-console` package on supported GNOME distributions if the schema is missing. Launch the app with `kgx`; the regular GNOME Terminal is left untouched. Stock Debian GNOME Terminal does not provide the same native profile transparency setting, so KaliDE does not pretend that setting KGX's key configures GNOME Terminal.
- **Konsole:** KaliDE sets `Opacity=0.95` in the installed user color-scheme copy, which means 95% opaque (5% transparent). The color scheme remains user-local and is restored by KaliDE's rollback.

## Terminal font

- **Konsole:** the KaliDE profile sets `Font=Fira Code,10,...`, which selects Fira Code at 10 pt.
- **GNOME Console (KGX):** KaliDE disables the system-font option and sets `custom-font` to `Fira Code 10`. This is a per-terminal setting; it does not change the desktop-wide monospace font.
- **Font package:** KaliDE installs Fira Code from the distribution package repository when a package mapping is known. The installer verifies the font with Fontconfig where `fc-match` is available. If a package is unavailable or the distribution is not mapped, it warns instead of aborting the desktop installation. Install Fira Code manually in that case, then reopen the terminal.
- **Other desktop terminals:** XFCE Terminal, MATE Terminal, QTerminal and other GTK-only/unsupported terminal applications are not currently configured automatically.

## Panel transparency

On KDE Plasma, the script deliberately does not edit `plasma-org.kde.plasma.desktop-appletsrc` to add widgets or rearrange panels. Panel opacity and background translucency vary between Plasma versions and Plasma Styles.

For an optional GUI-managed solution, see [docs/PANEL-COLORIZER.md](docs/PANEL-COLORIZER.md). Panel Colorizer is a separate third-party Plasma widget; you add it to your panel manually and tune its background opacity. Its blur-behind-custom-background feature requires its optional C++ plugin.

## Important limitations

- Tested combinations: Fedora KDE Plasma 6 and Debian 13 (Trixie) GNOME 48. Fedora GNOME, other Debian versions/desktops and other target combinations remain experimental.
- Kali Linux is not a target platform and is rejected by the installer; its repositories are used only as upstream asset sources.
- Kali's current source tree does not necessarily ship an Aurorae window-decoration theme. If it is absent, the script leaves Breeze window decorations in place.
- Git checkouts use each repository's configured default branch; no branch name is hard-coded. The wallpaper repository is cloned with `--filter=blob:none --sparse`, then only the latest year directory is checked out. This requires Git and GitLab server support for partial clone filters.
- Flat Remix links are copied without dereferencing. Dangling or cyclic symlinks in the upstream tree are skipped; valid aliases are kept.
- Kali Global Theme and GNOME Shell theme application depend on the upstream assets and desktop version. The script does not install a complete Kali desktop environment or its full extension bundle. Dash to Dock package availability and extension compatibility vary by target distribution and GNOME version.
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
