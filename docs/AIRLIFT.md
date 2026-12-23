# AirLift — on-device pairing, VPN and Legacy Toggles

`Sources/AirliftTabView.swift` is the fourth tab. It restores the AirLift feature set that HotSlop 2.0 removed from FlagLift, namespaced for Plug.

## Support window

| Build | AirLift path |
|---|---|
| iOS 27.0 – 27.2 beta 2 | live (AirTraffic / ATAirlock) |
| iOS 27.2 beta 3 and later | fixed; `al_exploit_*` fails |

Open Apple Books once before using it so the `com.apple.atc` sync path exists. The device must have Developer Mode, Local Network permission, and background audio (used to stay alive while the pairing PIN is confirmed).

## Pairing

`PairingController` calls `al_pairing_run_host` off the main thread with `hostName = "Plug"`:

```text
al_pairing_run_host("0.0.0.0", 0, "Plug", "Mac17,7",
                    Documents/plug_pairing.plist, altIRK,
                    ready_cb, pin_cb, ctx, &result)
  → ready_cb: NetService publishes _remotepairing-pairable-host._tcp
  → pin_cb:   PIN shown in the app
  → user confirms in Settings → Privacy & Security → Developer Mode → Pair with Plug
  → pairing plist written, alt IRK saved in UserDefaults
```

`LocalNetworkAuthorization` triggers the permission prompt through `_plugprobe._tcp` (declared in `Info.plist` along with `_remotepairing-pairable-host._tcp`). A pairing file can also be imported from Files.

## VPN / tunnel

`NetworkStatus` enumerates IPv4 interfaces, detects `utun*`, `ipsec*`, `tap*` and `ppp*` as tunnel interfaces, and reports `VPN tunnel up/down` and `Wi-Fi up/down`. The RSD host defaults to `10.7.0.1` (port 49152); `127.0.0.1` is rejected by `remotepairingdeviced`. The AirLift tab has a VPN menu that opens:

- LocalDevVPN — `localdevvpn://`
- SideStore VPN — `stosvpn://`

Both schemes are declared in `LSApplicationQueriesSchemes`. `AirliftClient.configureHosts` sets the primary host and the additional local interface addresses (en0 first; tunnels and loopback excluded).

## Legacy Toggles (FeatureFlags)

`LegacyFlagsView` (in `Sources/Airlift/FlagsView.swift`) is the old FlagLift Flags editor:

- Remote directory: `/var/preferences/FeatureFlags`
- Candidate names: `Settings.plist` first, `Global.plist` fallback
- Read: `AirliftClient.readFile` → `al_exploit_read_file`
- Write: stage files in a temp directory → `AirliftClient.writeDirectory` → `al_exploit_write_dir`
- Edit: filter by domain/key, toggle `Bool` and `{"Enabled": bool}` entries, raw XML editor, add flag, import local plist, new empty plist
- Backups: `Documents/PlugBackups` (`<name>-original.plist` and timestamped pre-write copies)
- Canary: creates/reads/removes a random file in the FeatureFlags directory
- Respring: `al_device_respring` over the pairing tunnel

Read is a move-out / read-back / restore cycle and can fail on some builds (the target is moved to `/var/mobile/Media`, read, then restored). If both names fail, the intended workflow is write-first: `⋯ → New empty plist` or `Import local plist`, edit, then `Write`. A write is verified by read-back only when the read channel has already worked in the session; otherwise the UI reports that verification was skipped instead of claiming a verified write.

## Build wiring

- `scripts/fetch_airlift.sh` downloads `libairlift_ffi.a` and `airlift.h` from `iOSVNNews/M7C10@de592e4e` with SHA-256 checks into `vendor/AirliftFFI/ios-arm64`.
- `project.yml` adds the header/library search paths and links `-lairlift_ffi`, `-lc++`, `-lz`, `-liconv`, `-lresolv`, `-Wl,-export_dynamic`, `-Wl,-u,_ALGetGrappaToken`, plus Security, Network, AVFoundation and SystemConfiguration.
- `Plug-Bridging-Header.h` imports `airlift.h` next to `mdc_primitive.h`.
- `PlugApp.init()` installs `al_log_init`, forwarding Rust logs to `LogCenter` and the AirLift Log page.
- Deployment target is iOS 18.0: the carried AirLift views use `ContentUnavailableView` and the two-parameter `onChange`, and the pinned `libairlift_ffi.a` slices were built for iOS 18.0.
