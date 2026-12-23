#!/usr/bin/env python3
"""Repository invariants that do not need an iOS SDK."""
import hashlib
import pathlib
import subprocess
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCES = ROOT / "Sources"


class UpstreamCopyTests(unittest.TestCase):
    def test_copied_sources_match_manifest(self):
        manifest = ROOT / "UPSTREAM.sha256"
        self.assertTrue(manifest.is_file())
        entries = 0
        for raw in manifest.read_text().splitlines():
            raw = raw.strip()
            if not raw:
                continue
            expected, name = raw.split(None, 1)
            target = SOURCES / name.strip()
            self.assertTrue(target.is_file(), name)
            actual = hashlib.sha256(target.read_bytes()).hexdigest()
            self.assertEqual(actual, expected, f"copied file changed: {name}")
            entries += 1
        self.assertEqual(entries, 26)

    def test_verify_script_passes(self):
        result = subprocess.run(
            [sys.executable, str(ROOT / "tools" / "verify_upstream.py")],
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


class ExploitSurfaceTests(unittest.TestCase):
    def test_kfd_api_is_declared(self):
        header = (SOURCES / "kfd27.h").read_text()
        for symbol in ("kopen", "kread", "kwrite", "kclose",
                       "KFD27_ENTRY_AVE", "KFD27_KREAD_ISURFACE",
                       "KFD27_KWRITE_VMCOPY", "kfd27_kread64",
                       "kfd27_kwrite64", "kfd27_last_error"):
            self.assertIn(symbol, header)

    def test_kfd_selftest_gate_is_present(self):
        impl = (SOURCES / "kfd27.m").read_text()
        self.assertIn("0xFEEDFACF", impl)
        self.assertIn("0xFEEDFACE", impl)
        self.assertIn("kfd27_selftest_kread", impl)
        self.assertIn("ave_kwrite64", impl)

    def test_mdc_api_is_declared_and_implemented(self):
        header = (SOURCES / "mdc_primitive.h").read_text()
        impl = (SOURCES / "mdc_primitive.m").read_text()
        for symbol in ("mdc_open", "mdc_read_file", "mdc_write_file",
                       "mdc_pull_file", "mdc_push_file", "mdc_patch_file",
                       "mdc_backup_file", "mdc_restore_file",
                       "mdc_overwrite_fd", "mdc_overwrite_file",
                       "mdc_overwrite_range", "mdc_last_overwrite",
                       "mdc_blacklist_status", "mdc_blacklist_clear",
                       "mdc_blacklist_restore",
                       "MDC_OVERWRITE_CHUNK_SIZE", "MDC_OVERWRITE_CHUNK_RETRIES",
                       "mdc_set_plist_key", "mdc_run_facetime", "mdc_run_tcc",
                       "mdc_run_kamui"):
            self.assertIn(symbol, header)
            self.assertIn(symbol, impl)

    def test_mdc_uses_copied_races_and_kamui(self):
        impl = (SOURCES / "mdc_primitive.m").read_text()
        self.assertIn("facetime_escape_trigger()", impl)
        self.assertIn("tcc_race_escape_trigger()", impl)
        self.assertIn("BQEscape(", impl)
        self.assertIn("BQEndEscape(", impl)

    def test_mdc_has_page_overwrite_and_fd_shape(self):
        header = (SOURCES / "mdc_primitive.h").read_text()
        impl = (SOURCES / "mdc_primitive.m").read_text()
        self.assertIn("mdc_overwrite_fd(int fd, off_t file_offset, const void *data, size_t length)", header)
        self.assertIn("F_GETPATH", impl)
        self.assertIn("0x4000", header.lower())
        self.assertIn("MDC_OVERWRITE_CHUNK_SIZE", impl)
        self.assertIn("MDC_OVERWRITE_CHUNK_RETRIES", impl)
        self.assertIn("pwrite", impl)
        self.assertIn("pread", impl)
        self.assertIn("rollback", impl.lower())

    def test_blacklist_preset_targets_mobile_identity(self):
        impl = (SOURCES / "mdc_primitive.m").read_text()
        for name in ("Rejections.plist", "AuthListBannedUpps.plist",
                     "AuthListBannedCdHashes.plist", "/private/var/db/MobileIdentityData"):
            self.assertIn(name, impl)
        self.assertIn("mdc_blacklist_clear", impl)
        self.assertIn("blank plist", impl.lower())

    def test_bridging_header_exposes_mdc(self):
        header = (SOURCES / "Plug-Bridging-Header.h").read_text()
        self.assertIn("mdc_primitive.h", header)

    def test_entitlement_needed_by_class7(self):
        ent = (SOURCES / "Plug.entitlements").read_text()
        self.assertIn("com.apple.security.application-groups", ent)
        self.assertIn("group.com.c0br4.plug", ent)

    def test_app_files_present(self):
        for name in ("PlugApp.swift", "ContentView.swift", "OinkModel.swift",
                     "OinkTheme.swift", "HomeView.swift", "ToolsView.swift",
                     "SpringboardToolsView.swift", "GestaltView.swift",
                     "BlacklistView.swift", "ExploreView.swift", "EscapeSheet.swift",
                     "LogSheet.swift", "AirliftTabView.swift", "Info.plist",
                     "LiquidGlassView.swift", "KernelPocsView.swift", "KernelModel.swift"):
            self.assertTrue((SOURCES / name).is_file(), name)
        for name in ("AirliftClient.swift", "PairingController.swift", "NetworkStatus.swift",
                     "FlagLiftModel.swift", "FlagsView.swift", "PairingView.swift",
                     "FlagDocument.swift", "BackupStore.swift", "LogCenter.swift",
                     "GrappaHelper.m"):
            self.assertTrue((SOURCES / "Airlift" / name).is_file(), name)
        for name in ("FLWorseQuery.h", "FLWorseQuery.m", "WQHotdog.h", "WQHotdog.m",
                     "WQAccess.h", "WQAccessSafety.h", "WQLocalization.h",
                     "WQLocalization.m", "WQSupport.m", "SolariumManager.swift"):
            self.assertTrue((SOURCES / "System" / name).is_file(), name)

    def test_more_escapes_and_presets_are_wired(self):
        bridging = (SOURCES / "Plug-Bridging-Header.h").read_text()
        for header in ("kfd27.h", "System/FLWorseQuery.h", "System/WQHotdog.h"):
            self.assertIn(header, bridging)

        model = (SOURCES / "OinkModel.swift").read_text()
        for symbol in ("fl_worse_query_grant", "wq_hotdog_token",
                       "wq_hotdog_status", "writeGestaltDirect",
                       "worse_query", "hotd0g"):
            self.assertIn(symbol, model)

        flags_model = (SOURCES / "Airlift" / "FlagLiftModel.swift").read_text()
        for symbol in ("FeatureFlagPreset", "static let presets", "func applyPreset",
                       "Disable Liquid Glass flags", "Siri AI FeatureFlags",
                       "Settings.plist", "Global.plist"):
            self.assertIn(symbol, flags_model)

        tab = (SOURCES / "AirliftTabView.swift").read_text()
        self.assertIn("One-Tap FeatureFlags", tab)
        self.assertIn("flagsModel.applyPreset", tab)

        liquid = (SOURCES / "LiquidGlassView.swift").read_text()
        for symbol in ("SolariumManager", "worse_query", "hotd0g", "setCarrierFolder",
                       "isPrimaryEnabled", "applyPending", "mdcFallbackActive",
                       "readPreferences()"):
            self.assertIn(symbol, liquid)

        solarium = (SOURCES / "System" / "SolariumManager.swift").read_text()
        for symbol in ("mdc_read_file", "mdc_write_file", "mdc_status().active",
                       "mdcFallbackRoots", "isMDCFallback"):
            self.assertIn(symbol, solarium)
        self.assertGreaterEqual(solarium.count("ToggleSpec("), 47)

        tools = (SOURCES / "ToolsView.swift").read_text()
        self.assertIn("LiquidGlassView", tools)
        self.assertIn("KernelPocsView", tools)

        kernel = (SOURCES / "KernelPocsView.swift").read_text()
        for symbol in ("kopen", "KReadKind", "KWriteKind", "Kernel PoCs",
                       "Sandbox escapes / PoCs", "worse_query", "hotd0g", "AirLift"):
            self.assertIn(symbol, kernel)

    def test_airlift_pairing_vpn_and_legacy_flags_are_wired(self):
        tab = (SOURCES / "AirliftTabView.swift").read_text()
        for symbol in ("LegacyFlagsView", "AirliftPairingView", "LocalDevVPN",
                       "SideStore VPN", "flagsModel.vpnUp", "flagsModel.runCanary",
                       "On-Device Pairing", "Legacy Toggles"):
            self.assertIn(symbol, tab)

        bridging = (SOURCES / "Plug-Bridging-Header.h").read_text()
        self.assertIn("airlift.h", bridging)
        self.assertIn("mdc_primitive.h", bridging)

        info = (SOURCES / "Info.plist").read_text()
        for key in ("NSLocalNetworkUsageDescription", "NSBonjourServices",
                    "_remotepairing-pairable-host._tcp", "_plugprobe._tcp",
                    "UIBackgroundModes", "localdevvpn", "stosvpn"):
            self.assertIn(key, info)

        project = (ROOT / "project.yml").read_text()
        for flag in ("-lairlift_ffi", "AirliftFFI/ios-arm64", "Info.plist"):
            self.assertIn(flag, project)

        fetch = (ROOT / "scripts" / "fetch_airlift.sh").read_text()
        self.assertIn("libairlift_ffi.a", fetch)
        self.assertIn("de592e4e9abbcc66ec8ea4d8221f90bc24565774", fetch)

        model = (SOURCES / "Airlift" / "FlagLiftModel.swift").read_text()
        self.assertIn("/var/preferences/FeatureFlags", model)
        self.assertIn("Settings.plist", model)
        self.assertIn("Global.plist", model)
        self.assertIn("writeDirectory", model)
        self.assertIn("readFile", model)

    def test_tweaks_are_wired_through_mdc(self):
        model = (SOURCES / "OinkModel.swift").read_text()
        for symbol in ("mdc_open", "mdc_overwrite_file", "mdc_set_plist_key",
                       "mdc_restore_file", "mdc_blacklist_clear", "mdc_respring",
                       "MobileGestalt.plist", "com.apple.springboard.plist",
                       "YlEtTtHlNesRBMal1CqRaA", "QHxt+hGLaBPbQJbXiUJX3w",
                       "37NVydb//GP/GrhuTN+exg", "SBHideLowPowerAlerts",
                       "CoreMaterial.framework/dockDark.materialrecipe",
                       "isSupportedOnThisOS", "SBHomeScreenMaterialView",
                       "UNSUPPORTED"):
            self.assertIn(symbol, model)

    def test_plug_branding(self):
        project = (ROOT / "project.yml").read_text()
        self.assertIn("name: Plug", project)
        self.assertIn("PRODUCT_NAME: Plug", project)
        self.assertIn("Plug-Bridging-Header.h", project)
        self.assertIn("com.c0br4.plug", project)
        self.assertTrue((SOURCES / "Assets.xcassets/AppIcon.appiconset/Icon-1024.png").stat().st_size > 50000)
        self.assertTrue((SOURCES / "Assets.xcassets/OinkMark.imageset/OinkMark.png").is_file())
        self.assertTrue((ROOT / "docs" / "plug-icon.svg").is_file())


if __name__ == "__main__":
    unittest.main()
