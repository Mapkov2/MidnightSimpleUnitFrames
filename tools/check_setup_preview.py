"""Verify the installer and fitting room from current sources, without a WoW client.

Run python -B tools/check_setup_preview.py from Core 8 with MSUF-Suite next
to it. Requires Lua 5.1 and Python with cbor2. --refresh updates only the
generated preview catalog. An out-of-date factory profile is reported separately.
"""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
SUITE = ROOT.parent / "MSUF-Suite"


def compare_retail(addons, client="Retail"):
    """Compare Lua source, ignoring packaging differences in line endings."""
    menu = ROOT / "MidnightSimpleUnitFrames_Options/Shell/Menu2"
    files = [menu / f"MSUF_Menu2_{name}.lua" for name in ("Dashboard", "FirstLoad", "SetupPreview", "SetupModuleData")]
    files += [ROOT / "MidnightSimpleUnitFrames_Options/State/MSUF_SetupFramePresets.lua",
              ROOT / "MidnightSimpleUnitFrames/State/Defaults/MSUF_Defaults_FactoryData.lua",
              ROOT / "MidnightSimpleUnitFrames/State/Defaults/MSUF_Defaults_ForeverFactory.lua",
              ROOT / "MidnightSimpleUnitFrames/Integrations/MSUF_Integration_ThirdPartyAnchors.lua",
              ROOT / "MidnightSimpleUnitFrames/Runtime/MSUF_HostAPI.lua", ROOT / "MidnightSimpleUnitFrames/State/MSUF_FirstLoad.lua"]
    if (addons / "MSUF_Suite").is_dir():
        files += [SUITE / "MSUF_Suite/Core" / f"{name}.lua" for name in (
            "HostBridgeMenu", "Installer", "InstallerAppearance", "InstallerProfiles", "InstallerPreview", "InstallerPreviewModel",
            "InstallerModules", "Presets", "NameplateStyle", "API", "IndicatorLayout", "InstallerLayout")]
        files.append(SUITE / "MSUF_Suite/MSUF_Suite_Mainline.toc")
        files += [SUITE / "MSUF_Suite_QualityOfLife" / name for name in (
            "Skyriding.lua", "Navigation/FlightTimer.lua", "Loot/LootToastFilter.lua", "BattleRes.lua")]
        files.append(SUITE / "MSUF_Suite_Chat/Preview.lua")
        files += [SUITE / "MSUF_Suite_Presets" / name for name in (
            "MSUF_Suite_Presets_Mainline.toc", "SampleScenes.lua", "PanelPreview.lua", "ModulePreview.lua")]
        files += [SUITE / "MSUF_Suite_Options/Pages/Minimap" / name for name in (
            "MinimapPreview.lua", "MinimapPreviewExtras.lua", "MinimapPreviewPaint.lua")]
        files += [SUITE / "MSUF_Suite_Options/Pages/DataTexts/DataTextsPreview.lua",
                  SUITE / "MSUF_Suite_QualityOfLife/Loot/LootRolls.lua"]
    mismatches = []
    for source in files:
        relative = source.relative_to(SUITE if SUITE in source.parents else ROOT)
        installed = addons / relative
        if not installed.is_file() or source.read_text(encoding="utf-8-sig") != installed.read_text(encoding="utf-8-sig"):
            mismatches.append(str(relative))
    if mismatches:
        raise SystemExit(f"Missing or different in {client}:\n" + "\n".join(mismatches))
    print(f"{client} setup files match ({len(files)})")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--refresh", action="store_true", help="Regenerate display samples before checking them")
    parser.add_argument("--retail", type=Path, metavar="ADDONS", help="Also compare installed setup files, read only")
    parser.add_argument("--forever", type=Path, metavar="ADDONS", help="Compare installed Forever setup files, read only")
    args = parser.parse_args()
    lua = os.environ.get("MSUF_LUA51") or shutil.which("lua")
    if not lua or not (SUITE / "tools/tests/suite_installer_harness.lua").is_file():
        parser.error("Expected Lua 5.1 and the adjacent MSUF-Suite checkout")
    env = dict(os.environ, MSUF_SUITE_TEST_HOST=str(ROOT), MSUF_LUA51=lua)

    def run(*command):
        print("+", *command, flush=True)
        result = subprocess.run(command, cwd=ROOT, env=env)
        if result.returncode:
            raise SystemExit(result.returncode)

    run(lua, "-e", 'assert(_VERSION == "Lua 5.1", "Expected Lua 5.1")')
    run(lua, "tools/tests/integration_anchor_failure_smoke.lua", ".")
    run(sys.executable, "-B", "tools/generate_setup_frame_presets.py")
    generator = (sys.executable, "-B", "tools/generate_setup_module_preview.py")
    if args.refresh:
        run(*generator, "--write")
    else:
        run(*generator)
    run(*generator, "--verify")
    for flavor in ("Mainline", "Forever", "Vanilla", "TBC", "Mists"):
        run(lua, "tools/tests/menu_first_setup_return_smoke.lua", ".", flavor)
        run(lua, "tools/tests/setup_frame_presets_smoke.lua", ".", flavor)
    run(lua, "../MSUF-Suite/tools/tests/suite_installer_first_login_contract.lua", "../MSUF-Suite")

    if args.retail:
        compare_retail(args.retail)
    if args.forever:
        compare_retail(args.forever, "Forever")
    print("Setup preview checks passed offline. Native appearance still requires a client check.")


if __name__ == "__main__":
    main()
