# Plug design notes

## Rewire from KFD27

KFD27 exposed `libkfd27` (kernel read/write) and `libmdc` (sandbox file overwrite) behind four diagnostic tabs. Plug keeps the repository and its unchanged Xen0n/KAMUI modules but replaces the app layer with a Cowabunga/Cluckabunga-style tweak toolbox. Every tweak action is a thin caller of `libmdc`:

```text
HomeView / SpringboardToolsView
  ├─ SpringBoardTweak  → mdc_overwrite_file(path, "###", backup: true)
  │                      or mdc_restore_file(path) when unchecked
  └─ SpringboardPref   → mdc_set_plist_key(com.apple.springboard.plist, key, bool, backup: true)

GestaltView
  └─ GestaltTweak      → mdc_set_plist_key(com.apple.MobileGestalt.plist, "CacheExtra.<key>", value, backup: true)

BlacklistView
  └─ mdc_blacklist_clear() / mdc_blacklist_restore() / mdc_blacklist_status()

ExploreView
  └─ PlugPreset        → any combination of the above + mdc_respring()
```

## UI mapping to Cowabunga / Cluckabunga

| Cowabunga / Cluckabunga | Plug |
|---|---|
| `TabView`: Home, Tools, Explore | same three tabs |
| Home: version, Apply tweaks, Respring, saved toggles | same layout with quick SpringBoard toggles + prefs |
| Tools: grouped list of tool categories | SpringBoard Tools, MobileGestalt, Certificate Blacklists, Escape, Log, Respring |
| SpringBoard Tools: square cards + Apply | `LazyVGrid` cards with icon, title, hidden/visible state, checkmark |
| MobileGestalt presets | CacheExtra toggle list from the KAMUI preset table |
| Explore: theme cards | offline "Pig Presets" cards that run MDC tweak chains |
| Cowabunga/Cluckabunga BONK icon | pig + hammer + BONK starburst on grass |

The app uses native `List(.insetGrouped)` and `NavigationView(.stack)` with system light/dark colors, Cowabunga's full-width tinted buttons, and pink as the pig accent.

## MDC semantics used by tweaks

- **Fixed-size page overwrite** for material recipes and blacklist plists (after padding the blank XML to the original size).
- **No resize** in `mdc_overwrite_file`; global writes fall back to `mdc_write_file` only when the replacement is larger.
- **Backups** in `Documents/MDCBackups/<sha256(path)>.bak`; unchecking a SpringBoard tweak restores its backup.
- **Read-only inode fallback** replaces the target atomically in the same directory when the lease allows directory writes.
- **No synthetic success**: every tweak logs the real return value and the escape error when a write fails.

## SpringBoard target availability

The material recipe paths are the ones Cowabunga and Cluckabunga used on iOS 15/16. They live on the sealed system volume. An MDC lease on iOS 27 may not be able to write there; the `SB ... FAIL` line in the log is the authoritative result. MobileGestalt and `/var/mobile/Library/Preferences` writes are the paths most likely to stick on iOS 27.

### Hide Dock and the iOS 26 Liquid Glass dock

Reading the iOS 26.1 `SpringBoardHome` dump (`SBDockView.mm`): `initWithDockListView:forSnapshot:` allocates a `glassView`, calls `_applyGlass`, and adds the icon list inside it. `_applyGlass` calls `sbh_applyDockGlassWithGrouping:userInterfaceStyle:highlightsDisplayAngle:` or falls back to `systemGrayColor`. It does not load `CoreMaterial.framework/dockDark.materialrecipe` or `dockLight.materialrecipe` any more. The new classes are `SBHomeScreenMaterialView` and `SBHMultiplexingWrapperGlassBackgroundView`. lara's `SpringBoardView` reflects this by capping the default recipe tweaks at iOS 18.9 and Home Bar / App Switcher at 26.0.

So on iOS 26/27 the Hide Dock card is marked `Legacy`, the Home toggle is disabled, and `springboardTweaksSync` emits:

```text
SB Dock: UNSUPPORTED on iOS 27.x — iOS 27 draws the dock with Liquid Glass (SBHomeScreenMaterialView); dockDark/dockLight.materialrecipe are legacy (supported through iOS 18.9)
```

No file path exists that turns the new glass dock off through MDC; it needs a SpringBoard runtime call. The runtime route (from the iOS 26 hide-dock JS tweak) is:

```text
SBHIconManager.rootFolderController.rootFolderView.dockView.backgroundView.hidden = YES
SBHIconManager.floatingDockViewController.dockView.mainPlatterView.hidden = YES
SBFloatingDockPlatterView.shadowView.hidden = YES
```

That requires an injection/object-messaging primitive in SpringBoard, which MDC does not provide.

## Icon

`docs/plug-icon.svg` is rendered by `rsvg-convert` into every `AppIcon.appiconset` slot and the `PlugMark` imageset. Palette: grass `#65C84A → #2B7F2F`, pig `#FFD0DF → #EE7FA4`, starburst `#FFE66B` with `#F0443E` outline.
