"""Reject every catching call in owned runtime Lua and XML, string lookups included, and bound the per-item turn."""
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]
BANNED = {
    "pcall", "xpcall", "securecall", "securecallfunction", "SecureCall",
    "MSUF_SafeCall", "MSUF_FastCall", "InvokeBoundary", "InvokeLabeledBoundary",
    "ProfileIO_RunProtected", "MSUF_ProfileIO_RunProtected", "CallIf",
    "SafeFrameCall", "TryCodecCall", "CallAnchorMethod",
    # coroutine.resume/wrap capture errors exactly like pcall does.
    "coroutine",
    # A swapped error handler or a compiled string can absorb a raise the same way.
    "seterrorhandler", "loadstring",
    # Retired catching wrappers and decode helpers: the names do not come back.
    "RunHostAPIStep", "RunLabeledStep", "RunUnitFrameApply", "RunModuleStep", "RunIntegrationCall",
    "TryDecodeFactoryPayload", "MSUF_Defaults_TryDecodeCompactString",
}
# The client's per-item turn, by token: the only owned files that may name it, and each of them must.
CORE, OPTIONS = "MidnightSimpleUnitFrames/", "MidnightSimpleUnitFrames_Options/Shell/Menu2/"
SECURE_RANGE_FILES = {CORE + name for name in (
    "Kernel/MSUF_Boundary.lua", "Kernel/MSUF_EventBus.lua", "Kernel/MSUF_Scheduler.lua",
)}
RUN_EACH_FILES = SECURE_RANGE_FILES | {CORE + name for name in (
    "Auras3/MSUF_Auras3_IconSkins_Host.lua",
    "Castbars/MSUF_InterruptReady.lua",
    "Integrations/MSUF_Integration_ThirdPartyAnchors.lua",
    "Kernel/MSUF_Lifecycle.lua",
    "Kernel/MSUF_Modules.lua",
    "Libs/MSUFUnitFrames/MSUF_UF_Core.lua",
    "Libs/MSUFUnitFrames/MSUF_UF_Runtime.lua",
    "Runtime/MSUF_HostAPI.lua",
    "Runtime/MSUF_NameplateSettings.lua",
    "Shell/EditMode/MSUF_EditMode_Blizzard.lua",
    "Shell/EditMode/MSUF_EditMode_DragDriver.lua",
    "Shell/EditMode/MSUF_EditMode_PublicAPI.lua",
    "Shell/EditMode/MSUF_EditMode_State.lua",
    "Shell/EditMode/MSUF_EditMode_Undo.lua",
    "State/MSUF_HistoryProviders.lua",
    "State/MSUF_ProfileWorkbench.lua",
    "UnitFrames/Engine/Elements/MSUF_UF_Elements_Bridges.lua",
    "UnitFrames/Engine/Group/MSUF_UF_Group_Adapter.lua",
    "UnitFrames/Engine/MSUF_UF_Factory.lua",
)} | {OPTIONS + name for name in (
    "MSUF_Menu2_UnitEditorReset.lua", "MSUF_Menu2_Widgets_PageBuilder.lua", "Public/MSUF_Menu2_Profiles.lua",
)}
LISTED = {"secureexecuterange": SECURE_RANGE_FILES, "RunEach": RUN_EACH_FILES}
# Folders under Libs/: MSUF's own code is judged like any other file; third-party
# code is listed and never judged; any other folder fails until it is named here.
OWNED_LIBS = {"MSUFUnitFrames"}
THIRD_PARTY = {"CallbackHandler-1.0", "LibSharedMedia-3.0", "LibStub", "WagoAnalyticsShim"}
NAME = re.compile(r"[A-Za-z_][A-Za-z_0-9]*")
LONG = re.compile(r"\[(=*)\[")
NUMBER = re.compile(r"\d{1,3}")


def tokens(source):
    """Ignore comments; retain names and literal keys, so aliases cannot evade the gate."""
    i = 0
    while i < len(source):
        comment = source.startswith("--", i)
        start = i + 2 if comment else i
        long = LONG.match(source, start)
        if long:
            body = long.end()
            close = "]" + long[1] + "]"
            end = source.find(close, body)
            if end < 0:
                raise ValueError("unterminated long string/comment")
            if not comment:
                yield source[body:end], i
            i = end + len(close)
        elif comment:
            end = source.find("\n", start)
            i = len(source) if end < 0 else end + 1
        elif source[i] in "\"'":
            quote, begin = source[i], i
            i += 1
            value = []
            while i < len(source) and source[i] != quote:
                if source[i] == "\\":
                    i += 1
                    number = NUMBER.match(source, i)
                    if number:
                        value.append(chr(int(number[0])))
                        i += len(number[0])
                        continue
                value.append(source[i])
                i += 1
            yield "".join(value), begin
            i += 1
        elif source[i].isalpha() or source[i] == "_":
            match = NAME.match(source, i)
            if match:
                yield match[0], i
                i += len(match[0])
            else:
                i += 1
        else:
            i += 1


def versionable(addons):
    """The files git versions below the addon folders: tracked plus untracked
    files no ignore rule excludes. A folder walk would also read ignored local
    leftovers and make a local run disagree with CI."""
    listed = subprocess.run(
        ["git", "-C", str(ROOT), "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", *addons],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if listed.returncode != 0:
        raise SystemExit("git ls-files failed: " + listed.stderr.decode("utf-8", "replace").strip())
    return sorted({name for name in listed.stdout.decode("utf-8").split("\0") if name})


def lua_files():
    # XML <Script> bodies and On* handlers are Lua too.
    for relative in versionable(("MidnightSimpleUnitFrames", "MidnightSimpleUnitFrames_Options")):
        path = ROOT / relative
        if path.suffix.lower() not in (".lua", ".xml") or not path.is_file():
            continue
        if any(part in {"tools", "tests", "scripts"} for part in Path(relative).parts):
            continue
        yield relative, path


def lib_folder(relative):
    """The folder a file sits in below Libs/: "" directly in Libs/, None outside it."""
    parts = relative.split("/")
    if "Libs" not in parts:
        return None
    index = parts.index("Libs")
    return parts[index + 1] if index + 2 < len(parts) else ""


def main():
    failures, notes, owned, excluded = [], [], 0, {}
    used = {token: set() for token in LISTED}
    for relative, path in lua_files():
        folder = lib_folder(relative)
        if folder is not None and folder not in OWNED_LIBS and folder not in THIRD_PARTY:
            failures.append(f"{relative}: not in a known folder under Libs/ (name the folder as owned or third party)")
            continue
        foreign = folder in THIRD_PARTY
        if not foreign:
            owned += 1
        source = path.read_text(encoding="utf-8-sig")
        hits = {}
        for token, offset in tokens(source):
            if token in BANNED or token in LISTED:
                hits.setdefault(token, set()).add(source.count("\n", 0, offset) + 1)
        for token, lines in sorted(hits.items()):
            lines = sorted(lines)
            where = ",".join(str(line) for line in lines)
            if foreign:
                notes.append(f"{relative}:{where} {token} (third party, excluded)")
                excluded[folder] = excluded.get(folder, 0) + len(lines)
            elif token in BANNED:
                failures.extend(f"{relative}:{line}: {token}" for line in lines)
            elif relative in LISTED[token]:
                used[token].add(relative)
            else:
                failures.append(f"{relative}:{where}: {token} outside its file list")
    for token, files in LISTED.items():
        for relative in sorted(files - used[token]):
            failures.append(f"{relative}: listed for {token} but does not name it")
    for note in notes:
        print(note)
    if failures:
        raise SystemExit("Forbidden runtime call boundary:\n" + "\n".join(failures))
    third_party = ", ".join(f"{folder} ({count})" for folder, count in sorted(excluded.items())) or "none"
    print(f"PASS direct error paths: {owned} owned Lua/XML files; zero pcall/xpcall/catch aliases; "
          f"secureexecuterange in {len(SECURE_RANGE_FILES)} files, RunEach in {len(RUN_EACH_FILES)} files; "
          f"third party excluded: {third_party}")


if __name__ == "__main__":
    main()
