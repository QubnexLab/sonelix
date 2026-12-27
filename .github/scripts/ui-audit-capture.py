#!/usr/bin/env python3
"""Best-effort emulator UI capture for the Sonelix visual audit.

This script intentionally does not change app source. It drives the already
built debug APK through adb/uiautomator, saves real screenshots and hierarchy
dumps, and records what could and could not be reached. Flutter exposes its
labels through accessibility content-desc rather than TextView text, so most
lookups use content-desc. Every step is wrapped so one unavailable screen does
not hide the rest of the audit.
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


def adb_best_effort(*args: str) -> subprocess.CompletedProcess[str]:
    return adb(*args, check=False)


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


def suppress_system_dialogs() -> None:
    # The emulator launcher can show an ANR dialog over the app while the
    # engine warms up. These settings keep system dialogs out of captures.
    adb_best_effort("shell", "settings", "put", "global", "hide_error_dialogs", "1")
    adb_best_effort("shell", "settings", "put", "secure", "anr_show_background", "0")


def install_and_launch() -> None:
    apks = sorted(Path("debug").rglob("*.apk"))
    if not apks:
        raise RuntimeError("no debug APK found under debug/")
    log(f"installing {apks[0]}")
    adb("install", "-r", str(apks[0]))
    suppress_system_dialogs()
    launch_app()
    time.sleep(30)
    ensure_app_foreground()


def launch_app() -> None:
    adb_best_effort("shell", "monkey", "-p", PACKAGE, "-c", "android.intent.category.LAUNCHER", "1")
    result = adb_best_effort("shell", "am", "start", "-W", "-n", f"{PACKAGE}/.MainActivity")
    if result.returncode != 0:
        log(f"am start failed, relying on monkey: {result.stderr.strip()}")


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
    by: str = "desc",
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
    by: str = "desc",
    contains: bool = True,
    timeout: float = 10.0,
    max_y: int | None = None,
) -> bool:
    deadline = time.time() + timeout
    while time.time() < deadline:
        dismiss_system_dialog_if_present()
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
    dismiss_system_dialog_if_present()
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


def dismiss_system_dialog_if_present() -> None:
    try:
        xml_text = dump_hierarchy()
    except RuntimeError:
        return
    if "isn't responding" not in xml_text:
        return
    for label in ("Wait", "Close app"):
        point = find_node(label, by="text", contains=False)
        if point is not None:
            if label == "Wait":
                tap_point(*point)
                time.sleep(1.0)
                return


def ensure_app_foreground() -> None:
    dismiss_system_dialog_if_present()
    try:
        xml_text = dump_hierarchy()
    except RuntimeError:
        xml_text = ""
    if PACKAGE in xml_text and ("Sonelix" in xml_text or "Feel every beat" in xml_text or "Home" in xml_text):
        return
    log("app not detected in foreground; relaunching")
    launch_app()
    time.sleep(20)
    dismiss_system_dialog_if_present()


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


def bottom_nav(index: int, label: str, width: int, height: int) -> None:
    if tap(label, by="desc", contains=True, timeout=6):
        time.sleep(1.0)
        return
    # Flutter labels nav destinations as "Search\nTab 2 of 4"; if content-desc
    # lookup fails, use the deterministic four-column bottom bar geometry.
    x = int(width * (index + 0.5) / 4)
    y = height - 165
    tap_point(x, y)


def open_settings(width: int, height: int) -> None:
    last_error = "settings sheet did not open"
    for attempt in range(2):
        # Library reliably exposes a Settings action; Explore does not.
        bottom_nav(2, "Library", width, height)
        time.sleep(0.8)
        if tap("Settings", by="desc", contains=True, timeout=6):
            time.sleep(1.8)
        else:
            tap_point(width - 70, 110)
            time.sleep(1.8)
        try:
            xml_text = dump_hierarchy()
        except RuntimeError as error:
            last_error = f"settings did not open: {error}"
            close_overlay()
            continue
        if "Backup and restore" in xml_text or "Appearance" in xml_text or "General" in xml_text:
            return
        last_error = "settings sheet did not open"
        close_overlay()
    raise RuntimeError(last_error)


def close_overlay() -> None:
    adb("shell", "input", "keyevent", "4")
    time.sleep(1.2)
    dismiss_system_dialog_if_present()


def scroll_settings(width: int, height: int, *, up: bool, times: int = 2) -> None:
    for _ in range(times):
        if up:
            swipe(width // 2, int(height * 0.30), width // 2, int(height * 0.82))
        else:
            swipe(width // 2, int(height * 0.82), width // 2, int(height * 0.30))


def capture_theme_variants(width: int, height: int) -> None:
    open_settings(width, height)
    scroll_settings(width, height, up=True, times=3)
    captured = False
    if tap("Light", by="desc", contains=False, timeout=5):
        capture("theme-light")
        captured = True
    if tap("Dark", by="desc", contains=False, timeout=5):
        capture("theme-dark")
        captured = True
    if tap("AMOLED black (dark mode)", by="desc", contains=True, timeout=5):
        capture("theme-amoled")
        captured = True
    scroll_settings(width, height, up=False, times=1)
    if tap("Accent color #6A5AE0", by="desc", contains=True, timeout=5):
        capture("theme-accent")
        captured = True
    if not captured:
        raise RuntimeError("no theme controls were reachable in settings")
    close_overlay()


def capture_playback_attempt(width: int, height: int) -> None:
    bottom_nav(1, "Search", width, height)
    capture("search-empty")
    point = None
    try:
        point = find_node("Songs, artists, albums, and playlists", by="desc", contains=True)
    except RuntimeError:
        point = None
    if point is None:
        point = find_node("EditText", by="class", contains=True)
    if point is None:
        point = (width // 2, int(height * 0.18))
    tap_point(*point)
    adb("shell", "input", "text", "daft%spunk")
    adb("shell", "input", "keyevent", "66")
    time.sleep(12)
    capture("search-results")

    result_point = None
    xml_text = dump_hierarchy()
    excluded = {"See all", "Settings", "Home", "Search", "Library", "Explore", "Tab", "Clear search", "Songs", "Videos", "Albums", "Artists", "Playlists"}
    for attrs, bounds in parse_nodes(xml_text):
        desc = attrs.get("content-desc", "").strip()
        if not desc or attrs.get("clickable") != "true" or "\n" not in desc:
            continue
        if any(token in desc for token in excluded):
            continue
        x1, y1, x2, y2 = bounds
        if y1 < height - 260 and y2 > 300:
            result_point = ((x1 + x2) // 2, (y1 + y2) // 2)
            break
    if result_point is None:
        raise RuntimeError("no clickable search result found")
    tap_point(*result_point)
    time.sleep(22)

    try:
        post_xml = dump_hierarchy()
        if "Playback failed" in post_xml or "Could not play" in post_xml:
            capture("playback-error")
            raise RuntimeError("playback reported an error after tapping a result")
    except RuntimeError:
        raise
    except Exception:
        pass

    play_point = None
    for label in ("Pause", "Play"):
        try:
            play_point = find_node(label, by="desc", contains=True)
        except RuntimeError:
            play_point = None
        if play_point is not None:
            break
    if play_point is None:
        raise RuntimeError("mini player did not appear after tapping a result")

    def player_open() -> bool:
        try:
            xml = dump_hierarchy()
        except RuntimeError:
            return False
        return "Player layout" in xml or "Queue" in xml

    # Prefer tapping the exposed mini-player body; otherwise tap its artwork.
    # A swipe is only a last resort because it can scroll the search list.
    mini_body = None
    try:
        for attrs, bounds in parse_nodes(dump_hierarchy()):
            desc = attrs.get("content-desc", "")
            x1, y1, x2, y2 = bounds
            if attrs.get("clickable") == "true" and "\n" in desc and y1 >= 1860 and y2 <= 2145:
                mini_body = ((x1 + x2) // 2, (y1 + y2) // 2)
                break
    except RuntimeError:
        mini_body = None
    attempts = []
    try:
        open_point = find_node("Open now playing", by="desc", contains=True)
    except RuntimeError:
        open_point = None
    if open_point is not None:
        attempts.append(open_point)
    if mini_body is not None:
        attempts.append(mini_body)
    attempts.append((130, max(220, play_point[1] - 30)))
    attempts.append((width // 2, max(220, play_point[1] - 70)))
    for point in attempts:
        tap_point(*point)
        time.sleep(3)
        if player_open():
            break
    if not player_open():
        drag_x = width // 3
        drag_y = max(220, play_point[1] - 40)
        swipe(drag_x, drag_y, drag_x, drag_y - 360, 120)
        time.sleep(3)
    capture("now-playing")
    if not player_open():
        raise RuntimeError("Now Playing did not open from the mini player")

    if tap("Lyrics", by="desc", contains=True, timeout=6):
        time.sleep(1.5)
        capture("lyrics")
        # Toggle the expanded lyrics body back off without leaving the screen.
        tap("Lyrics", by="desc", contains=True, timeout=3)
    if tap("Queue", by="desc", contains=True, timeout=6):
        time.sleep(1.5)
        capture("queue")
        close_overlay()


def capture_library_screens(width: int, height: int) -> None:
    bottom_nav(2, "Library", width, height)
    capture("library-guest")
    for label, name in (("Favorites", "favorites"), ("Playlists", "playlists"), ("History", "history")):
        if tap(label, by="desc", contains=True, timeout=6):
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
        scroll_settings(width, height, up=False, times=2),
        tap("Backup and restore", by="desc", contains=True, timeout=6),
        capture("backup-restore"),
        close_overlay(),
    ))
    step("connected-accounts-google", lambda: (
        open_settings(width, height),
        scroll_settings(width, height, up=False, times=2),
        tap("Connected accounts", by="desc", contains=True, timeout=6),
        capture("connected-accounts-google"),
        close_overlay(),
    ))
    step("themes", lambda: capture_theme_variants(width, height))
    step("library-subscreens", lambda: capture_library_screens(width, height))
    step("playback-now-playing-lyrics-queue", lambda: capture_playback_attempt(width, height))
    step("updater", lambda: (
        open_settings(width, height),
        scroll_settings(width, height, up=False, times=4),
        capture("settings-updater"),
        tap("Check for updates", by="desc", contains=True, timeout=6),
        time.sleep(7),
        capture("updater-result"),
        close_overlay(),
    ))

    try:
        logcat = adb("shell", "logcat", "-d", "-t", "500").stdout
        SCREENSHOTS.joinpath("logcat-tail.txt").write_text(logcat, encoding="utf-8")
    except Exception:  # noqa: BLE001
        pass

    MANIFEST.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    failed = [entry for entry in manifest if entry.get("status") != "ok"]
    log(f"manifest: {len(manifest) - len(failed)} ok, {len(failed)} failed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())