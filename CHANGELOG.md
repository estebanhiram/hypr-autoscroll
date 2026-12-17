# Changelog

## Unreleased

### Added

- **Directional cursor.** While scrolling, the cursor now points in the scroll
  direction, as on Windows, and returns to the four-way shape inside the dead
  zone. It follows your cursor size and monitor scale. Set
  `direction_cursor = false` to keep the four-way shape. Needs Hyprland 0.56 or
  newer.

## 0.5.0 — 2026-12-04

### Fixed

- **Works with Hyprland 0.57 (Omarchy 4.6).** Hyprland 0.57 changed the plugin
  API, so the plugin no longer built and Omarchy reported errors after
  updating. It now builds and loads on 0.57 and still supports 0.55 and 0.56.
  To pick up the fix, run `hyprpm update && hyprpm reload`, or run the Omarchy
  setup again.

### Added

- **Rebuild prompt at login.** `omarchy update` does not rebuild hyprpm
  plugins, so a Hyprland update leaves autoscroll unloaded. At login, the setup
  now checks that the plugin actually loaded. If it did not, a notification
  says why; click it (or **Rebuild now**) to open a terminal that runs
  `hyprpm update && hyprpm reload` and asks for your password. If hyprpm is
  missing, it installs it first. Run the setup again to get this check on an
  existing install.

### Changed

- Hypr Autoscroll notifications now show the same mouse icon as the bar
  widget, in your theme's colors.
- The legacy `hypr-autoscroll:toggle` and `hypr-autoscroll:middle-mode`
  dispatchers are unavailable on Hyprland 0.57 and newer, which removed plugin
  dispatchers. Use `hyprctl hypr-autoscroll toggle` or the Lua functions
  instead; Omarchy setups already do.
