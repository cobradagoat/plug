# Plug

Plug is an iOS 27 tweak suite that brings together every on-device tweak path in one app:

- **KAMUI** — class-7 MCM symlink sandbox escape, used by the escape write engine.
- **hotd0g** and **worse_query** — preference/MobileGestalt grants with automatic fallback.
- **AirLift** — on-device RPPairing + AirTraffic/ATAirlock path for FeatureFlags, certificate lists, and trust-store file access.
- **libmdc** — page-wise overwrite engine (chunked writes, read-back verification, rollback, backups).

## What you can customize

- **Liquid Glass / Solarium** — 30+ `.GlobalPreferences` and `com.apple.springboard` keys (disable Liquid Glass, remove borders, rim/specular cleanup, glass Dock/lock screen, refraction, tint, diffusion, bridge layers, debug overlays). Written through worse_query → hotd0g → escape fallback with cfprefsd flush, multi-round re-assert and read-back.
- **MobileGestalt** — built-in CacheExtra presets (Dynamic Island, Always-On Display, AOD vibrancy, boot chime, 80% charge limit, tap-to-wake, Stage Manager, Apple Pencil, Action Button, Collision SOS, disable parallax) plus **Custom Keys** for any CacheExtra key and value type.
- **SpringBoard** — legacy material recipe controls, SpringBoard preferences (low-power alerts, no lock after respring, numeric Wi-Fi/cellular signal) and **Custom Keys** for any key in `com.apple.springboard` or `.GlobalPreferences`.
- **Presets** — one-tap combos across SpringBoard, Gestalt, preferences and certificate lists (Minimal Home, Dynamic Island+, Always On, Quiet Phone, Full Unlock, Uncaged, Power User, Chime & Charge).
- **Certificate blacklists** — MobileIdentityData rejections/upps/cdhash plists with backup and AirLift/hotd0g/escape fallbacks.
- **Panic Restore** — one-tap emergency reset that restores system backups, original icon layout, passcode artwork and removes installed wallpapers, then resprings.

- **Unapply All Tweaks** — one button in Tools, Settings and Backup Center that restores every MDC backup, original icons/layout, keypad artwork, wallpapers, status bar overrides and system fonts, restores certificate lists, clears saved tweak toggles and resprings.- **Backup & Restore Center** — profile export/import, local snapshots and individual restore actions.
- **Status Bar** — single-tap Control Center, numeric RSSI, battery percentage, build number, frozen Clock second hand and seconds in clock.
- **Quality of life** — global search, pinned tools, respring prompt settings, language selection and share-sheet open-in for .aicon/.passthm/.tendies.
- **Community Passcode & Wallpapers** — live catalogues from cowabun.ga / Cowabunga Explore and Nugget-Wallpapers.
- **Passcode Theme** — import `.passthm` / ZIP archives with ten key images (0–9), preview them, apply to the TelephonyUI keypad caches with backup + verification, and restore originals.
- **Live Wallpapers** — import PosterBoard `.tendies` packs, apply them to the installed PosterBoard container, and remove individual or all installed wallpapers.
- **Community icons** — **Icon Themer → Import .aicon / icon theme** has **Imported** and **Community** tabs. Community fetches `https://jaycetheog081-ux.github.io/iconlibrary/themes.json` live; download any `.aicon` with **Get** into the Imported review list, then Apply. New themes uploaded to the iconlibrary repo appear in the Community tab without an app update. (Repo: `jaycetheog081-ux/iconlibrary`.)
- **Icon Themer (Facet-style WebClips)** — import `.aicon` archives (ZIP of `<bundleID>.png` icons) or individual PNGs named by bundle ID; crop/zoom any photo into a square icon; scan Home Screen apps from IconState.plist; create profile-less WebClips that launch the original app; auto-hide the original app in place and place the custom icon in its exact slot after respring; restore one/all and restore the original layout; export the current theme as `.aicon`.
- **AirLift tab** — on-device pairing, loopback VPN helper, one-tap FeatureFlags presets and raw FeatureFlags plist editor, canary, and respring.
- **Escape chain** — FaceTime, TCC, KAMUI, worse_query, hotd0g, AirLift; each route reports its exact status and never fakes success.
- **Diagnostics** — execution log, escape status and runtime support matrix.
- **Experimental AMFI diagnostics** — Escape sheet panel for CVE-2026-132369: read-only `csops` probe, KAMUI self-test, gated `CS_OPS_SET_STATUS` attempt on Plug only, launch-type SPI check, and strict readback so KAMUI escape alone never reports elevation. No kernel code and no SpringBoard/system-process injection.
- **Sideload** — built-in IPA signer/installer with two credential modes: import a `.p12` + `.mobileprovision` certificate, or sign in with an Apple ID (GSA SRP + 2FA, automatic device registration, development certificate, App ID and provisioning profile). Signing is done on-device with RorkSign; installation uses a local HTTPS `itms-services` server with a bundled Plug Local OTA CA trust profile. Secrets live in the Keychain and the Apple ID password is never persisted.
- **Multi** — LiveContainer-style multi-instance mode with a hard limit of **10 apps**.
- **Animations & Fonts** — system-wide animation speed (`UIAnimationDragCoefficient`, 0.25×–5× presets) plus SpringBoard animation switches (skip icon fly-in, disable snapshots/parallax, freeze Clock seconds). Import `.ttf`/`.otf`/`.ttc` fonts, preview them, try replacing `SFUI.ttf`/`SFUISoft.ttc` with automatic backup/restore and honest read-back errors on the sealed system volume, or install the font as a configuration profile for apps that support custom fonts.
- **Dylib Tweaks** — bundled arm64 Objective-C hook dylibs: **Neon Edge** (pulsing cyan/magenta window frame), **Glass Shell** (frosted nav/tab bars + diagonal sheen), **Springy** (spring UIKit animations) and **Avenir Type** (Avenir Next system font). Load them inside Plug or inject them into IPAs signed by Sideload/Multi with RorkSign dylib injection. Built from `Tweaks/*.m` by `scripts/build_tweaks.sh` in CI.
- **More tools from Facet & Samae** — **App Badges** (SQLite badge editor + clear all), **Call Recording Tones** (silence disclosure tones, backup/lock/restore), **CarPlay Wallpaper** (CPBitmap Dark/Light replacement with backups), **Restrictions** (UserSettings/CloudConfigurationDetails allow* switches + Lock Screen footnote), **Cleaner** (per-app/group/extension cache and Logs cleanup), **Change Resolution** (Displays.json presets + backup/restore/reset), **Video Wallpapers** (video → PosterBoard live wallpaper via VideoCAML), and **System Actions** (Screen Time neutralization, watchOS NanoRegistry pairing keys, OTA update blocking). Also added Samae/Facet System Extras: AirDrop Everyone timeout override, RTL/LTR layout, hidden TapToRadar/Wi-Fi Diagnostics icons, gestures, hardware buttons, Wi-Fi UI, and missing Camera keys.
 Each slot signs an imported IPA under a unique bundle ID and installs it natively so clones run side by side with separate data containers; slots can be signed, installed, shared, launched or deleted from one screen.

## UI

Native iOS grouped-list interface with a dark graphite/blue theme, dashboard quick actions, clean sections, system controls and a custom Plug app icon. No decorative gradients, no cartoon mascots, no animation slop.

## Build

```sh
brew install xcodegen
bash scripts/fetch_airlift.sh
xcodegen generate
xcodebuild -project Plug.xcodeproj -scheme Plug -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
```

CI builds an unsigned arm64 IPA on macOS, ad-hoc signs it with `Sources/Plug.entitlements` (`group.com.c0br4.plug`), publishes artifacts and creates a prerelease. Signing must preserve that app group for KAMUI.

## Requirements / notes

- arm64 iPhone on iOS 27 (tested target iOS 27.0; AirLift is live through iOS 27.2 beta 2).
- AirLift needs Developer Mode, Local Network permission, an on-device pairing file, Apple Books opened once, and LocalDevVPN/SideStore WireGuard tunnel (default host `10.7.0.1:49152`).
- System volume recipe writes are device/OS dependent; Plug logs exact failures and never claims success.
- Plug carries Xen0n/LENCE-licensed sandbox-escape research code; keep the repository private.

## Credits

KAMUI (神威, MIT); Xen0n / DopaminePlus (LENCE); hotd0g (Simon Münch / lostfnm) and WQFiles; worse_query (Taj C / forcequitOS); AirLift (0xjohnnydev) and AirliftFFI (iOSVNNews/M7C10, Mak5er/AirCard-iOS); Facet (huamidev) IconThemeStore/IconLayout/Hotd0gShim design (GPL-3.0); Facet/lara/Nugget/GoldenNugget/Samae for preference key research; RorkSign (Apache-2.0) for on-device IPA signing; attaswift/BigInt (MIT) for Apple ID SRP. See `THIRD_PARTY_NOTICES.md` and `LICENSE-AIRLIFT`.
