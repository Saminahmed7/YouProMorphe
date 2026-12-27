#!/usr/bin/env python3
"""
YouPro + YouMorphe automated updater and IPA repackager.

Subcommands:
  check          Check upstream YouPro AltStore/SideStore JSON feed for updates.
  repackage      Inspect an upstream YouPro IPA, strip raw YTABConfig (optional),
                 and inject the compiled YouMorphe .deb/.dylib via cyan.
  update-source  Update source.json (SideStore/AltStore v2) and state/last_upstream.json.
"""

from __future__ import annotations

import argparse
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path
from typing import Any

DEFAULT_UPSTREAM_SOURCE = (
    "https://api.github.com/repos/itzzace/ytkace/releases/latest"
)
DEFAULT_APP_BUNDLE_ID = "com.google.ios.youtube"
DEFAULT_ICON_URL = (
    "https://raw.githubusercontent.com/mrdrvt99/Altstore-Repository/main/assets/YouTube.png"
)
MAX_HISTORY_VERSIONS = 5


def read_morphe_version(control_path: Path) -> str:
    text = control_path.read_text(encoding="utf-8")
    m = re.search(r"^Version:\s*(.+)$", text, flags=re.MULTILINE)
    if not m:
        raise ValueError(f"Could not find Version: line in {control_path}")
    return m.group(1).strip()


def compute_bundle_build_version(upstream_version: str, morphe_version: str) -> str:
    """Create a strictly monotonic 4-part CFBundleVersion matching SideStore buildVersion.

    YTKACE releases encode into 20000 + major*10000 + minor*100 + patch
    (e.g. YouTube 21.51.1 + YTKACE 1.3.1 -> 21.51.1.30301, strictly above legacy YouPro 21.51.1.10801).
    """
    nums = [int(p) for p in re.findall(r"\d+", morphe_version)]
    major = nums[0] if len(nums) > 0 else 0
    minor = nums[1] if len(nums) > 1 else 0
    patch = nums[2] if len(nums) > 2 else 0
    encoded = 20000 + major * 10000 + minor * 100 + patch
    return f"{upstream_version}.{encoded}"


def fetch_json(url: str, timeout: int = 20) -> dict[str, Any]:
    req = urllib.request.Request(url, headers={"User-Agent": "YouMorphe-Updater/1.0"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def parse_version_tuple(v: str) -> tuple[int, ...]:
    nums = [int(p) for p in re.findall(r"\d+", v)]
    return tuple(nums) if nums else (0,)


def pick_upstream_version(
    feed: dict[str, Any], target_version: str | None, preferred_min_os: str
) -> dict[str, Any]:
    # Support official GitHub Releases JSON (e.g. itzzace/ytkace/releases/latest)
    if "assets" in feed and "tag_name" in feed:
        assets = feed.get("assets") or []
        prefer_ios16 = parse_version_tuple(preferred_min_os) < (17,)
        chosen = None
        for asset in assets:
            name = str(asset.get("name", ""))
            if not name.endswith(".ipa"):
                continue
            is_ios16 = "ios16" in name.lower()
            if prefer_ios16 == is_ios16:
                chosen = asset
                break
        if chosen is None:
            for asset in assets:
                if str(asset.get("name", "")).endswith(".ipa"):
                    chosen = asset
                    break
        if chosen is None:
            raise ValueError(f"No .ipa asset found in GitHub release {feed.get('tag_name')}")
        asset_name = str(chosen["name"])
        m_yt = re.search(r"YouTube_(?:iOS\d+_)?([0-9]+\.[0-9]+\.[0-9]+)\.ipa$", asset_name)
        yt_ver = m_yt.group(1) if m_yt else str(feed.get("tag_name", "")).lstrip("v")
        m_tk = re.search(r"YTKACE_([0-9]+(?:\.[0-9]+)*)_YouTube", asset_name)
        tweak_ver = m_tk.group(1) if m_tk else str(feed.get("tag_name", "")).lstrip("v")
        min_os = "16.0" if "ios16" in asset_name.lower() else "17.0"
        return {
            "version": yt_ver,
            "tweakVersion": tweak_ver,
            "date": str(feed.get("published_at", "")),
            "downloadURL": str(chosen["browser_download_url"]),
            "size": int(chosen.get("size", 0)),
            "minOSVersion": min_os,
            "localizedDescription": str(feed.get("body", "")),
            "appPermissions": {},
            "iconURL": DEFAULT_ICON_URL,
            "bundleIdentifier": DEFAULT_APP_BUNDLE_ID,
        }

    apps = feed.get("apps") or []
    if not apps:
        raise ValueError("Upstream feed contains no apps.")
    app = apps[0]
    versions = app.get("versions") or []
    if not versions:
        # Fall back to top-level fields if feed omits versions[]
        return {
            "version": app["version"],
            "date": app.get("versionDate", ""),
            "downloadURL": app["downloadURL"],
            "size": app.get("size", 0),
            "minOSVersion": preferred_min_os,
            "localizedDescription": app.get("localizedDescription", ""),
            "appPermissions": app.get("appPermissions", {}),
            "iconURL": app.get("iconURL", DEFAULT_ICON_URL),
            "bundleIdentifier": app.get("bundleIdentifier", DEFAULT_APP_BUNDLE_ID),
        }

    selected = None
    if target_version:
        for entry in versions:
            if entry.get("version") == target_version:
                selected = entry
                break
        if selected is None:
            available = ", ".join(str(e.get("version")) for e in versions)
            raise ValueError(
                f"Target version {target_version!r} not found. Available: {available}"
            )
    else:
        # Prefer latest entry compatible with preferred_min_os; otherwise newest overall.
        max_os = parse_version_tuple(preferred_min_os)
        compatible = [
            e
            for e in versions
            if parse_version_tuple(str(e.get("minOSVersion", preferred_min_os))) <= max_os
        ]
        pool = compatible if compatible else versions
        selected = max(
            pool,
            key=lambda e: (
                parse_version_tuple(str(e.get("version", "0"))),
                str(e.get("date", "")),
            ),
        )

    return {
        "version": selected["version"],
        "date": selected.get("date", ""),
        "downloadURL": selected["downloadURL"],
        "size": selected.get("size", 0),
        "minOSVersion": selected.get("minOSVersion", preferred_min_os),
        "localizedDescription": selected.get("localizedDescription", ""),
        "appPermissions": app.get("appPermissions", {}),
        "iconURL": app.get("iconURL", DEFAULT_ICON_URL),
        "bundleIdentifier": app.get("bundleIdentifier", DEFAULT_APP_BUNDLE_ID),
    }


def write_gh_outputs(values: dict[str, str]) -> None:
    gh_out = os.environ.get("GITHUB_OUTPUT")
    if gh_out:
        with open(gh_out, "a", encoding="utf-8") as fh:
            for k, v in values.items():
                if "\n" in v:
                    delim = "EOF_YOUMORPHE"
                    fh.write(f"{k}<<{delim}\n{v}\n{delim}\n")
                else:
                    fh.write(f"{k}={v}\n")


def cmd_check(args: argparse.Namespace) -> int:
    feed = fetch_json(args.upstream_url)
    picked = pick_upstream_version(feed, args.target_version or None, args.min_os)
    bridge_ver = read_morphe_version(Path(args.control))
    tweak_ver = str(picked.get("tweakVersion") or bridge_ver)

    state_path = Path(args.state)
    last_state: dict[str, Any] = {}
    if state_path.exists():
        last_state = json.loads(state_path.read_text(encoding="utf-8"))

    needs_update = args.force or (
        picked["version"] != last_state.get("upstreamVersion")
        or picked["date"] != last_state.get("upstreamVersionDate")
        or picked["downloadURL"] != last_state.get("upstreamDownloadURL")
        or tweak_ver != last_state.get("upstreamTweakVersion")
        or bridge_ver != last_state.get("morpheVersion")
    )

    yt_ver = picked["version"]
    release_tag = f"youpromorphe-{yt_ver}-ytkace-{tweak_ver}"
    output_filename = f"YouProMorphe_{yt_ver}_YTKACE_{tweak_ver}.ipa"

    outputs = {
        "needs_update": "true" if needs_update else "false",
        "upstream_version": yt_ver,
        "upstream_tweak_version": tweak_ver,
        "upstream_date": picked["date"],
        "upstream_url": picked["downloadURL"],
        "upstream_min_os": picked["minOSVersion"],
        "morphe_version": bridge_ver,
        "bundle_build_version": compute_bundle_build_version(yt_ver, tweak_ver),
        "release_tag": release_tag,
        "output_filename": output_filename,
        "upstream_source": args.upstream_url,
    }
    write_gh_outputs(outputs)
    print(json.dumps(outputs, indent=2))
    return 0


def find_app_dir(extract_root: Path) -> Path:
    payload = extract_root / "Payload"
    apps = list(payload.glob("*.app"))
    if not apps:
        raise FileNotFoundError(f"No .app bundle found under {payload}")
    return apps[0]


def get_main_executable(app_dir: Path) -> Path:
    info_plist = app_dir / "Info.plist"
    with open(info_plist, "rb") as fh:
        info = plistlib.load(fh)
    exe_name = info.get("CFBundleExecutable")
    if not exe_name:
        raise ValueError(f"CFBundleExecutable missing in {info_plist}")
    exe_path = app_dir / exe_name
    if not exe_path.exists():
        raise FileNotFoundError(f"Main executable not found: {exe_path}")
    return exe_path


def list_bundled_items(app_dir: Path) -> dict[str, list[str]]:
    dylibs: set[str] = set()
    bundles: set[str] = set()
    search_dirs = [app_dir, app_dir / "Frameworks"]
    for d in search_dirs:
        if not d.is_dir():
            continue
        for item in d.iterdir():
            if item.name.endswith(".dylib"):
                dylibs.add(item.name)
            elif item.name.endswith(".bundle"):
                bundles.add(item.name)
    return {
        "dylibs": sorted(dylibs, key=str.lower),
        "bundles": sorted(bundles, key=str.lower),
    }


def is_macho(path: Path) -> bool:
    if not path.is_file() or path.is_symlink():
        return False
    try:
        with open(path, "rb") as fh:
            magic = fh.read(4)
        return magic in {
            b"\xfe\xed\xfa\xce",
            b"\xce\xfa\xed\xfe",
            b"\xfe\xed\xfa\xcf",
            b"\xcf\xfa\xed\xfe",
            b"\xca\xfe\xba\xbe",
            b"\xbe\xba\xfe\xca",
        }
    except OSError:
        return False


def strip_dylib_load_commands(app_dir: Path, strip_names: set[str]) -> list[dict[str, str]]:
    """Remove LC_LOAD_DYLIB / weak / reexport commands referencing stripped dylibs via lief."""
    import lief  # type: ignore

    removed_cmds: list[dict[str, str]] = []
    targets: list[Path] = [get_main_executable(app_dir)]

    fw_dir = app_dir / "Frameworks"
    if fw_dir.is_dir():
        for p in fw_dir.rglob("*"):
            if p.is_file() and not p.is_symlink() and (
                p.name.endswith(".dylib") or p.parent.name.endswith(".framework")
            ):
                if p.name.lower() in {n.lower() for n in strip_names}:
                    continue
                if is_macho(p):
                    targets.append(p)

    lower_targets = {n.lower() for n in strip_names}
    for bin_path in targets:
        try:
            parsed = lief.MachO.parse(str(bin_path))
        except Exception:
            continue
        if parsed is None:
            continue

        # Support FatBinary (iterating slices) and single Binary
        slices = list(parsed) if hasattr(parsed, "__iter__") else [parsed]
        modified = False
        for binary in slices:
            cmds_to_remove = []
            for idx, cmd in enumerate(getattr(binary, "commands", [])):
                if isinstance(cmd, lief.MachO.DylibCommand):
                    lib_name = getattr(cmd, "name", "")
                    if Path(lib_name).name.lower() in lower_targets:
                        cmds_to_remove.append((idx, lib_name))
            for idx, lib_name in reversed(cmds_to_remove):
                binary.remove_command(idx)
                removed_cmds.append(
                    {"binary": str(bin_path.relative_to(app_dir)), "library": lib_name}
                )
                modified = True

        if modified:
            # Write in place via FatBinary.write or Binary.write
            tmp_out = bin_path.with_suffix(bin_path.suffix + ".ymtmp")
            parsed.write(str(tmp_out))
            shutil.copymode(bin_path, tmp_out)
            tmp_out.replace(bin_path)

    return removed_cmds


def extract_ipa(ipa_path: Path, dest_dir: Path) -> None:
    if shutil.which("unzip"):
        subprocess.run(["unzip", "-q", str(ipa_path), "-d", str(dest_dir)], check=True)
    else:
        import zipfile

        with zipfile.ZipFile(ipa_path, "r") as zf:
            zf.extractall(dest_dir)


def pack_ipa(src_dir: Path, out_ipa: Path) -> None:
    out_ipa.parent.mkdir(parents=True, exist_ok=True)
    if out_ipa.exists():
        out_ipa.unlink()
    if shutil.which("zip"):
        subprocess.run(
            ["zip", "-qry", str(out_ipa.resolve()), "Payload"],
            cwd=str(src_dir),
            check=True,
        )
    else:
        import zipfile

        with zipfile.ZipFile(out_ipa, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            payload_dir = src_dir / "Payload"
            for path in payload_dir.rglob("*"):
                if path.is_file():
                    zf.write(path, path.relative_to(src_dir))


def run_cyan_inject(
    input_ipa: Path,
    output_ipa: Path,
    tweak_paths: list[Path],
    fakesign: bool,
    remove_watch: bool,
    compression: int,
) -> None:
    cyan_bin = shutil.which("cyan")
    if not cyan_bin:
        raise RuntimeError(
            "cyan (pyzule-rw) is not installed or not on PATH. "
            "Install with: pip install --force-reinstall https://github.com/asdfzxcvbn/pyzule-rw/archive/main.zip"
        )
    cmd = [cyan_bin, "-i", str(input_ipa), "-o", str(output_ipa)]
    for tp in tweak_paths:
        cmd.extend(["-f", str(tp)])
    cmd.extend(["-c", str(compression)])
    if remove_watch:
        cmd.append("-w")
    if fakesign:
        cmd.append("-s")
    print("Running:", " ".join(cmd))
    subprocess.run(cmd, check=True)


def cmd_repackage(args: argparse.Namespace) -> int:
    input_ipa = Path(args.input).resolve()
    output_ipa = Path(args.output).resolve()
    tweak_paths = [Path(p).resolve() for p in args.tweak]

    for p in [input_ipa, *tweak_paths]:
        if not p.exists():
            raise FileNotFoundError(f"Missing required input file: {p}")

    strip_dylibs: set[str] = set()
    strip_bundles: set[str] = set()
    if args.strip_ytabconfig:
        strip_dylibs.add("YTABConfig.dylib")
        strip_bundles.add("YTABC.bundle")
    for name in args.strip_dylib or []:
        n = name.strip()
        if n:
            if not n.endswith(".dylib"):
                n = f"{n}.dylib"
            strip_dylibs.add(n)

    manifest: dict[str, Any] = {
        "inputIPA": input_ipa.name,
        "outputIPA": output_ipa.name,
        "injectedTweaks": [p.name for p in tweak_paths],
        "requestedStripDylibs": sorted(strip_dylibs),
        "liquidGlassDisabled": bool(args.disable_liquid_glass),
        "removedFiles": [],
        "removedLoadCommands": [],
        "before": {},
        "after": {},
    }

    with tempfile.TemporaryDirectory(prefix="youmorphe_") as tmp:
        tmp_path = Path(tmp)
        work_dir = tmp_path / "extracted"
        work_dir.mkdir()
        extract_ipa(input_ipa, work_dir)
        app_dir = find_app_dir(work_dir)

        info_plist = app_dir / "Info.plist"
        with open(info_plist, "rb") as fh:
            info = plistlib.load(fh)
        manifest["appVersion"] = info.get("CFBundleShortVersionString", "")
        manifest["appBuild"] = info.get("CFBundleVersion", "")
        manifest["bundleIdentifier"] = info.get("CFBundleIdentifier", "")
        manifest["before"] = list_bundled_items(app_dir)

        cleaned_ipa = input_ipa
        needs_repack = False

        if args.disable_liquid_glass:
            info["UIDesignRequiresCompatibility"] = True
            needs_repack = True

        if args.bundle_build_version:
            # Set BOTH CFBundleShortVersionString and CFBundleVersion to the 4-part
            # version (e.g. 21.51.1.10301). SideStore's InstalledApp.hasUpdate falls
            # back from SemVer to exact mismatch comparison on 4-part versions, so
            # every YouMorphe release lights up the native Update button automatically.
            # YouMorphe's YTVersionUtils hook strips the 4th segment inside YouTube.
            info["CFBundleShortVersionString"] = args.bundle_build_version
            info["CFBundleVersion"] = args.bundle_build_version
            needs_repack = True

        if needs_repack:
            with open(info_plist, "wb") as fh:
                plistlib.dump(info, fh)

        if strip_dylibs or strip_bundles:
            removed_cmds = strip_dylib_load_commands(app_dir, strip_dylibs)
            manifest["removedLoadCommands"] = removed_cmds

            lower_dylibs = {n.lower() for n in strip_dylibs}
            lower_bundles = {n.lower() for n in strip_bundles}
            for search_dir in [app_dir, app_dir / "Frameworks"]:
                if not search_dir.is_dir():
                    continue
                for item in list(search_dir.iterdir()):
                    if item.name.lower() in lower_dylibs or item.name.lower() in lower_bundles:
                        manifest["removedFiles"].append(str(item.relative_to(app_dir)))
                        if item.is_dir() and not item.is_symlink():
                            shutil.rmtree(item)
                        else:
                            item.unlink()
            needs_repack = True

        if needs_repack:
            cleaned_ipa = tmp_path / "cleaned.ipa"
            pack_ipa(work_dir, cleaned_ipa)

        run_cyan_inject(
            input_ipa=cleaned_ipa,
            output_ipa=output_ipa,
            tweak_paths=tweak_paths,
            fakesign=not args.no_fakesign,
            remove_watch=args.remove_watch,
            compression=args.compression,
        )

        # Inspect final output IPA for accurate release notes & exact Info.plist versions
        verify_dir = tmp_path / "verify"
        verify_dir.mkdir()
        extract_ipa(output_ipa, verify_dir)
        verify_app = find_app_dir(verify_dir)
        with open(verify_app / "Info.plist", "rb") as fh:
            final_info = plistlib.load(fh)
        manifest["appVersion"] = final_info.get("CFBundleShortVersionString", manifest["appVersion"])
        manifest["appBuild"] = final_info.get("CFBundleVersion", manifest["appBuild"])
        manifest["after"] = list_bundled_items(verify_app)
        manifest["outputSize"] = output_ipa.stat().st_size

    if args.manifest:
        Path(args.manifest).parent.mkdir(parents=True, exist_ok=True)
        Path(args.manifest).write_text(json.dumps(manifest, indent=2), encoding="utf-8")

    print(json.dumps(manifest, indent=2))
    return 0


def cmd_update_source(args: argparse.Namespace) -> int:
    feed = fetch_json(args.upstream_url)
    picked = pick_upstream_version(feed, args.upstream_version, args.min_os)
    source_path = Path(args.source)
    state_path = Path(args.state)
    ipa_path = Path(args.ipa)
    manifest = json.loads(Path(args.manifest).read_text(encoding="utf-8")) if args.manifest else {}

    size = ipa_path.stat().st_size if ipa_path.exists() else int(picked.get("size", 0))
    removed_list = [Path(p).name for p in manifest.get("removedFiles", [])]
    after_dylibs = manifest.get("after", {}).get("dylibs", [])

    tweak_ver = str(picked.get("tweakVersion") or "")
    label = f"YTKACE {tweak_ver}" if tweak_ver else "YTKACE"
    desc_lines = [
        f"YouTube {args.upstream_version} | {label} + YouMorphe Bridge {args.morphe_version}",
        "",
        "Switched base to open-source YTKACE (replaces stale closed-source YouPro 1.3.4):",
        "- Fixes Live stream playback (no YouPro Premium bug)",
        "- Fixes iPadOS channel header / Videos / Playlists tab overlaps",
        "- Native SponsorBlock (colored timeline markers, Skip button, Auto-skip, Undo, privacy hash-prefix, submit/vote, DeArrow)",
        "- Native Liquid Glass / classic flat bottom bar (YTKACE Settings -> Tab Bar -> Glass -> Off)",
        "- Native Ad blocking, Background playback, PiP, Downloads, Return YouTube Dislike, Shorts & Playables hiding",
        "- Polite YouMorphe auto-fullscreen guard (keeps videos inline on open; defers to YTKACE's Auto-Fullscreen setting)",
        "- Automatic SideStore Update button on every future YTKACE release",
    ]
    if after_dylibs:
        desc_lines.append(f"- Included dylibs: {', '.join(after_dylibs)}")
    localized_desc = "\n".join(desc_lines)

    if source_path.exists():
        source = json.loads(source_path.read_text(encoding="utf-8"))
    else:
        source = {
            "name": "YouPro Morphe",
            "identifier": "com.youmorphe.youpro",
            "apiVersion": "v2",
            "subtitle": "Auto-updated YouPro + Morphe-style Settings",
            "description": "Automatically follows upstream YouPro updates with Morphe-style settings.",
            "iconURL": picked.get("iconURL", DEFAULT_ICON_URL),
            "tintColor": "FF0000",
            "apps": [],
            "news": [],
        }

    existing_versions: list[dict[str, Any]] = []
    if source.get("apps"):
        existing_versions = source["apps"][0].get("versions", [])

    # Match CFBundleShortVersionString & CFBundleVersion inside the built IPA exactly
    # so SideStore validates cleanly AND triggers its native Update button every release.
    actual_short_version = str(manifest.get("appVersion") or args.upstream_version).strip()
    actual_build_version = str(manifest.get("appBuild") or "").strip()
    new_entry = {
        "version": actual_short_version,
        "date": args.release_date,
        "localizedDescription": localized_desc,
        "downloadURL": args.download_url,
        "size": size,
        "minOSVersion": picked.get("minOSVersion", args.min_os),
    }
    if actual_build_version:
        new_entry["buildVersion"] = actual_build_version

    # Replace same (version, buildVersion, downloadURL) if rebuilding, otherwise prepend and cap history.
    deduped = [
        v
        for v in existing_versions
        if not (
            v.get("version") == new_entry["version"]
            and v.get("buildVersion", "") == new_entry.get("buildVersion", "")
            and v.get("downloadURL") == new_entry["downloadURL"]
        )
    ]
    versions_list = [new_entry, *deduped][:MAX_HISTORY_VERSIONS]

    existing_perms: dict[str, Any] = {}
    if source.get("apps"):
        existing_perms = source["apps"][0].get("appPermissions", {})

    app_obj = {
        "name": "YouPro Morphe",
        "bundleIdentifier": picked.get("bundleIdentifier", DEFAULT_APP_BUNDLE_ID),
        "developerName": "itzzace (YTKACE) + YouMorphe",
        "subtitle": "Auto-updated YTKACE (SponsorBlock, AdBlock, classic bar, Live fix)",
        "category": "photo-video",
        "version": actual_short_version,
        "versionDate": args.release_date,
        "versionDescription": f"YouTube {args.upstream_version} / {label}",
        "downloadURL": args.download_url,
        "size": size,
        "localizedDescription": localized_desc,
        "iconURL": picked.get("iconURL", DEFAULT_ICON_URL),
        "tintColor": "FF0000",
        "screenshotURLs": [],
        "appPermissions": picked.get("appPermissions") or existing_perms,
        "versions": versions_list,
    }
    if actual_build_version:
        app_obj["buildVersion"] = actual_build_version
    source["apps"] = [app_obj]
    if args.source_url:
        source["sourceURL"] = args.source_url
    if args.website_url:
        source["website"] = args.website_url

    source_path.write_text(json.dumps(source, indent=2) + "\n", encoding="utf-8")

    state_obj = {
        "upstreamSource": args.upstream_url,
        "upstreamVersion": args.upstream_version,
        "upstreamTweakVersion": tweak_ver,
        "upstreamVersionDate": picked.get("date", ""),
        "upstreamDownloadURL": picked.get("downloadURL", ""),
        "morpheVersion": args.morphe_version,
        "lastReleaseTag": args.release_tag,
    }
    state_path.parent.mkdir(parents=True, exist_ok=True)
    state_path.write_text(json.dumps(state_obj, indent=2) + "\n", encoding="utf-8")
    print(f"Updated {source_path} and {state_path} for {args.release_tag}")
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="YouPro + YouMorphe updater & repackager")
    sub = parser.add_subparsers(dest="command", required=True)

    p_check = sub.add_parser("check", help="Check upstream YouPro feed for updates")
    p_check.add_argument("--upstream-url", default=DEFAULT_UPSTREAM_SOURCE)
    p_check.add_argument("--target-version", default="")
    p_check.add_argument("--min-os", default="17.0")
    p_check.add_argument("--control", default="tweak/control")
    p_check.add_argument("--state", default="state/last_upstream.json")
    p_check.add_argument("--force", action="store_true")
    p_check.set_defaults(func=cmd_check)

    p_rep = sub.add_parser("repackage", help="Strip unwanted tweaks and inject YouMorphe")
    p_rep.add_argument("--input", required=True, help="Input upstream YouPro .ipa")
    p_rep.add_argument("--tweak", action="append", required=True, help="Path to .deb/.dylib to inject")
    p_rep.add_argument("--output", required=True, help="Output .ipa path")
    p_rep.add_argument(
        "--strip-ytabconfig",
        action=argparse.BooleanOptionalAction,
        default=True,
        help="Remove YTABConfig.dylib, YTABC.bundle, and Mach-O load commands",
    )
    p_rep.add_argument(
        "--disable-liquid-glass",
        action=argparse.BooleanOptionalAction,
        default=True,
        help="Set UIDesignRequiresCompatibility=true in Info.plist to prevent iPadOS 26 Liquid Glass tab overlap/passthrough bugs",
    )
    p_rep.add_argument(
        "--bundle-build-version",
        default="",
        help="Optional CFBundleVersion written to Info.plist (matched to SideStore buildVersion)",
    )
    p_rep.add_argument("--strip-dylib", action="append", default=[], help="Additional .dylib to strip")
    p_rep.add_argument("--no-fakesign", action="store_true", help="Do not pass -s to cyan")
    p_rep.add_argument(
        "--remove-watch",
        action=argparse.BooleanOptionalAction,
        default=True,
        help="Remove companion Watch app extension via cyan -w",
    )
    p_rep.add_argument("--compression", type=int, default=6)
    p_rep.add_argument("--manifest", default="", help="Optional JSON manifest output path")
    p_rep.set_defaults(func=cmd_repackage)

    p_src = sub.add_parser("update-source", help="Update SideStore source.json and state file")
    p_src.add_argument("--upstream-url", default=DEFAULT_UPSTREAM_SOURCE)
    p_src.add_argument("--upstream-version", required=True)
    p_src.add_argument("--morphe-version", required=True)
    p_src.add_argument("--min-os", default="17.0")
    p_src.add_argument("--release-tag", required=True)
    p_src.add_argument("--release-date", required=True)
    p_src.add_argument("--download-url", required=True)
    p_src.add_argument("--ipa", required=True)
    p_src.add_argument("--manifest", default="")
    p_src.add_argument("--source", default="source.json")
    p_src.add_argument("--state", default="state/last_upstream.json")
    p_src.add_argument("--source-url", default="")
    p_src.add_argument("--website-url", default="")
    p_src.set_defaults(func=cmd_update_source)

    return parser


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
