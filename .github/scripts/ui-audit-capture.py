#!/usr/bin/env python3
"""Best-effort emulator UI capture for the Sonelix visual audit.

This script intentionally does not change app source. It drives the already
built debug APK through adb/uiautomator, saves real screenshots and hierarchy
dumps, and records what could and could not be reached. Every step is wrapped
so one unavailable screen does not hide the rest of the audit.
"""
from __future__ import annotations

import json
import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Callable, Iterable

PACKAGE = "dev.ytmrs.ytm_mobile.dev"
SCREENSHOTS = Path("screenshots")
HIERARCHY = SCREENSHOTS / "hierarchy"
MANIFEST = Path("ui-audit-manifest.json")
DUMP_PATH = "/sdcard/sonelix-ui-audit.xml"
LOCAL_DUMP = Path("/tmp/sonelix-ui-audit.xml")

manifest: list[dict[str, object]] = []


def log(message: str) -> None:
    print(message, flush=True)


def adb(*args: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["adb", *args],
        check=check,
        text=True,
        capture_output=True,
    )


def wait_for_boot() -> None:
    adb("wait-for-device")
    for _ in range(150):
        boot = adb("shell", "getprop", "sys.boot_completed").stdout.strip()
        if boot == "1":
            return
        time.sleep(2)
    raise RuntimeError("emulator did not finish booting")


def display_size() -> tuple[int, int]:
    output = adb("shell", "wm", "size").stdout
    match = re.search(r"Physical size:\s*(\d+)x(\d+)", output)
    if match is None:
        raise RuntimeError(f"could not read display size from: {output!r}")
    return int(match.group(1)), int(match.group(2))


def install_and_launch() -> None:
    apks = sorted(Path("debug").rglob("*.apk"))
    if not apks:
        raise RuntimeError("no debug APK found under debug/")
    log(f"installing {apks[0]}")
    adb("install", "-r", str(apks[0]))
    adb("shell", "monkey", "-p", PACKAGE, "-c", "android.intent.category.LAUNCHER", "1")
    time.sleep(28)


def dump_hierarchy() -> str:
    last_error = ""
    for _ in range(4):
        result = adb("shell", "uiautomator", "dump", DUMP_PATH, check=False)
        if result.returncode == 0:
            adb("pull", DUMP_PATH, str(LOCAL_DUMP), check=False)
            if LOCAL_DUMP.exists():
                text = LOCAL_DUMP.read_text(encoding="utf-8", errors="replace")
                if "<hierarchy" in text:
                    return text
        last_error = result.stderr.strip() or result.stdout.strip()
        time.sleep(2)
    raise RuntimeError(f"uiautomator dump failed: {last_error}")


def parse_nodes(xml_text: str) -> Iterable[tuple[dict[str, str], tuple[int, int, int, int]]]:
    root = ET.fromstring(xml_text)
    for node in root.iter("node"):
        bounds = node.attrib.get("bounds", "")
        match = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds)
        if match is None:
            continue
        yield node.attrib, tuple(int(value) for value in match.groups())


def attribute_name(by: str) -> str:
    if by == "text":
        return "text"
    if by == "desc":
        return "content-desc"
    if by == "resource":
        return "resource-id"
    if by == "class":
        return "class"
    raise ValueError(by)


def find_node(
    label: str,
    *,
    by: str = "text",
    contains: bool = True,
    clickable_preferred: bool = True,
    max_y: int | None = None,
) -> tuple[int, int] | None:
    xml_text = dump_hierarchy()
    candidates: list[tuple[int, tuple[int, int, int, int]]] = []
    attr = attribute_name(by)
    needle = label.lower()
    for attrs, bounds in parse_nodes(xml_text):
        value = attrs.get(attr, "")
        if not value:
            continue
        lowered = value.lower()
        if contains:
            matched = needle in lowered
        else:
            matched = lowered.strip() == needle
        if not matched:
            continue
        x1, y1, x2, y2 = bounds
        if max_y is not None and y1 > max_y:
            continue
        clickable = 0 if attrs.get("clickable") == "true" else 1
        candidates.append((clickable if clickable_preferred else 0, bounds))
    if not candidates:
        return None
    candidates.sort(key=lambda item: item[0])
    _, (x1, y1, x2, y2) = candidates[0]
    return (x1 + x2) // 2, (y1 + y2) // 2


def tap_point(x: int, y: int) -> None:
    adb("shell", "input", "tap", str(x), str(y))
    time.sleep(1.2)


def tap(
    label: str,
    *,
    by: str = "text",
    contains: bool = True,
    timeout: float = 10.0,
    max_y: int | None = None,
) -> bool:
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            point = find_node(label, by=by, contains=contains, max_y=max_y)
        except RuntimeError:
            point = None
        if point is not None:
            tap_point(*point)
            return True
        time.sleep(1.0)
    return False


def swipe(x1: int, y1: int, x2: int, y2: int, duration: int = 350) -> None:
    adb("shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration))
    time.sleep(1.2)


def capture(name: str, *, hierarchy: bool = True) -> None:
    SCREENSHOTS.mkdir(parents=True, exist_ok=True)
    HIERARCHY.mkdir(parents=True, exist_ok=True)
    png = SCREENSHOTS / f"{name}.png"
    with png.open("wb") as handle:
        subprocess.run(
            ["adb", "exec-out", "screencap", "-p"],
            stdout=handle,
            check=True,
        )
    if hierarchy:
        try:
            text = dump_hierarchy()
            (HIERARCHY / f"{name}.xml").write_text(text, encoding="utf-8")
        except RuntimeError as error:
            log(f"hierarchy capture failed for {name}: {error}")
    log(f"captured {png}")


def step(name: str, action: Callable[[], None]) -> None:
    entry: dict[str, object] = {"name": name}
    try:
        action()
        entry["status"] = "ok"
    except Exception as error:  # noqa: BLE001 - audit must continue after failures
        entry["status"] = "failed"
        entry["error"] = f"{type(error).__name__}: {error}"
        log(f"{name} failed: {entry['error']}")
    manifest.append(entry)
    MANIFEST.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    time.sleep(0.8)


def open_settings(width: int, height: int) -> None:
    if tap("Settings", by="desc", contains=True, timeout=5):
        time.sleep(1.5)
        return
    if tap("Settings", by="text", contains=True, timeout=3):
        time.sleep(1.5)
        return
    # Home header tune button and Library app bar settings button are both
    # near the top-right on a phone-sized emulator.
    tap_point(width - 56, 96)
    time.sleep(1.5)


def close_overlay() -> None:
    adb("shell", "input", "keyevent", "4")
    time.sleep(1.2)


def bottom_nav(index: int, label: str, width: int, height: int) -> None:
    if tap(label, contains=False, timeout=5):
        return
    x = int(width * (index + 0.5) / 4)
    y = height - 72
    tap_point(x, y)


def capture_theme_variants(width: int, height: int) -> None:
    open_settings(width, height)
    # Scroll toward appearance controls; the sheet is long and emulator screens
    # vary, so try a few positions before giving up.
    for _ in range(3):
        if tap("Light", contains=False, timeout=2) or tap("Dark", contains=False, timeout=2):
            break
        swipe(width // 2, int(height * 0.78), width // 2, int(height * 0.34))
    if tap("Light", contains=False, timeout=4):
        capture("theme-light")
    if tap("Dark", contains=False, timeout=4):
        capture("theme-dark")
    if tap("AMOLED black (dark mode)", contains=True, timeout=4):
        capture("theme-amoled")
    if tap("Accent color #6A5AE0", by="desc", contains=True, timeout=4):
        capture("theme-accent")
    close_overlay()


def capture_playback_attempt(width: int, height: int) -> None:
    # Try to reach a playable public result. If the network or engine cannot
    # provide one, the step is recorded as failed and later player screens are
    # not fabricated.
    bottom_nav(1, "Search", width, height)
    capture("search-empty")
    point = None
    try:
        point = find_node("EditText", by="class", contains=True)
    except RuntimeError:
        point = None
    if point is None:
        point = (width // 2, int(height * 0.18))
    tap_point(*point)
    adb("shell", "input", "text", "daft%spunk")
    adb("shell", "input", "keyevent", "66")
    time.sleep(9)
    capture("search-results")

    result_point = None
    xml_text = dump_hierarchy()
    for attrs, bounds in parse_nodes(xml_text):
        text = attrs.get("text", "").strip()
        if not text or text in {"Home", "Search", "Library", "Explore"}:
            continue
        if attrs.get("clickable") != "true":
            continue
        x1, y1, x2, y2 = bounds
        if y1 < height - 190:
            result_point = ((x1 + x2) // 2, (y1 + y2) // 2)
            break
    if result_point is None:
        raise RuntimeError("no clickable search result found")
    tap_point(*result_point)
    time.sleep(12)

    if not (tap("Pause", by="desc", contains=True, timeout=5) or
            tap("Play", by="desc", contains=True, timeout=3)):
        raise RuntimeError("mini player did not appear after tapping a result")
    # The mini player itself has no tooltip; tap its track title area above the
    # bottom navigation bar to open Now Playing.
    tap_point(width // 3, height - 170)
    time.sleep(3)
    capture("now-playing")

    if tap("Lyrics", by="desc", contains=True, timeout=5) or tap("Lyrics", contains=True, timeout=3):
        capture("lyrics")
        close_overlay()
    if tap("Queue", by="desc", contains=True, timeout=5) or tap("Queue", contains=True, timeout=3):
        capture("queue")
        close_overlay()


def capture_library_screens(width: int, height: int) -> None:
    bottom_nav(2, "Library", width, height)
    capture("library-guest")
    for label, name in (("Favorites", "favorites"), ("Playlists", "playlists"), ("History", "history")):
        if tap(label, by="desc", contains=True, timeout=5) or tap(label, contains=True, timeout=3):
            capture(name)
            close_overlay()


def main() -> int:
    SCREENSHOTS.mkdir(parents=True, exist_ok=True)
    HIERARCHY.mkdir(parents=True, exist_ok=True)
    wait_for_boot()
    install_and_launch()
    width, height = display_size()
    log(f"display {width}x{height}")

    step("home", lambda: capture("home"))
    step("search", lambda: (bottom_nav(1, "Search", width, height), capture("search-empty")))
    step("library", lambda: (bottom_nav(2, "Library", width, height), capture("library-guest")))
    step("explore", lambda: (bottom_nav(3, "Explore", width, height), capture("explore")))
    step("settings-sheet", lambda: (open_settings(width, height), capture("settings-sheet"), close_overlay()))
    step("backup-restore", lambda: (
        open_settings(width, height),
        tap("Backup and restore", contains=True, timeout=6),
        capture("backup-restore"),
        close_overlay(),
    ))
    step("connected-accounts-google", lambda: (
        open_settings(width, height),
        tap("Connected accounts", contains=True, timeout=6),
        capture("connected-accounts-google"),
        close_overlay(),
    ))
    step("themes", lambda: capture_theme_variants(width, height))
    step("library-subscreens", lambda: capture_library_screens(width, height))
    step("playback-now-playing-lyrics-queue", lambda: capture_playback_attempt(width, height))
    step("updater", lambda: (
        open_settings(width, height),
        swipe(width // 2, int(height * 0.78), width // 2, int(height * 0.30)),
        swipe(width // 2, int(height * 0.78), width // 2, int(height * 0.30)),
        capture("settings-updater"),
        tap("Check for updates", contains=True, timeout=5),
        time.sleep(6),
        capture("updater-result"),
        close_overlay(),
    ))

    # Final logcat snapshot for crash/animation context, without private data.
    try:
        logcat = adb("shell", "logcat", "-d", "-t", "400").stdout
        SCREENSHOTS.joinpath("logcat-tail.txt").write_text(logcat, encoding="utf-8")
    except Exception:  # noqa: BLE001
        pass

    MANIFEST.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    failed = [entry for entry in manifest if entry.get("status") != "ok"]
    log(f"manifest: {len(manifest) - len(failed)} ok, {len(failed)} failed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())