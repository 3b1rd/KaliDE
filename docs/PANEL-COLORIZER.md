# Optional: panel translucency with Panel Colorizer

Kali's Plasma Style may not expose the same panel opacity controls as Breeze. `kali-de` does not patch the Kali theme or rewrite the Plasma panel layout. For a separate, reversible GUI control, use the third-party **Panel Colorizer** widget.

## Install on Fedora KDE

The widget's upstream README lists these Fedora runtime dependencies:

```bash
sudo dnf install spectacle python3 python3-dbus python3-gobject
```

Then:

1. Right-click the Plasma panel.
2. Choose **Enter Edit Mode** / **Add or Manage Widgets**.
3. Choose **Get New Widgets** / **Download New...**.
4. Search for **Panel Colorizer**, install it, and add it to the panel.
5. Open the widget's settings and look for the **Panel Background** section.
6. Adjust **Native panel background opacity**. A value around 80–90% is a reasonable starting point; tune it to taste.
7. Keep the widget visible only in panel edit mode if desired (the widget settings document this option).

Enable Plasma's **Blur** desktop effect if you want a frosted-glass appearance. The widget's own blur behind a custom background requires its optional C++ plugin; basic native panel background opacity does not.

## Important

- Panel Colorizer is a separate third-party project, not part of Kali Linux or kali-de.
- Adding a widget changes the panel's widget list, so this step is intentionally manual.
- Its upstream README recommends logging out and back in (or restarting the Plasma shell user unit) after installing/updating the widget.
- The upstream project documents how to disable/remove the widget and restore native panel appearance: [Panel Colorizer README](https://github.com/luisbocanegra/plasma-panel-colorizer#installation).
