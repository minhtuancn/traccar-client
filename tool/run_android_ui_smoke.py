"""Offline UI smoke on the fresh disposable hosted emulator only.

No enrollment, location request, tracking start or production interaction.
Only sanitized screenshots from the disposable offline test app are exported.
Raw UI trees and unredacted screenshots remain transient.
"""
import argparse
import io
import os
import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path

PACKAGE = "org.traccar.client"
SERIAL = "emulator-5554"
CONTROLLER = {"com.android.permissioncontroller", "com.google.android.permissioncontroller"}


def labels(node):
    return set(filter(None, (node.get("text"), node.get("content-desc"))))


def find_label(root, label, packages):
    for node in root.iter("node"):
        if node.get("package") in packages and label in labels(node):
            return node
    return None


def bounds(node):
    match = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds", ""))
    if not match:
        raise ValueError("UI bounds missing")
    x1, y1, x2, y2 = map(int, match.groups())
    if x2 <= x1 or y2 <= y1:
        raise ValueError("UI element not visible")
    return x1, y1, x2, y2


def center(node):
    x1, y1, x2, y2 = bounds(node)
    return (x1 + x2) // 2, (y1 + y2) // 2


def redaction_regions(root):
    # Fresh offline installs generate an eight-digit synthetic device ID.
    # Mask any entire visible app node containing that identifier, even if
    # Flutter combines its text and label. No real fleet data enters this test.
    candidates = [bounds(node) for node in root.iter("node")
                  if node.get("package") == PACKAGE
                  and any(re.search(r"(?<![0-9])[0-9]{8}(?![0-9])", value)
                          for value in labels(node))]
    # Prefer smaller matching descendant regions when Flutter supplies them.
    # Keep broad bounds when no narrower matching node exists.
    return [r for r in candidates if not any(
        q != r and r[0] <= q[0] and r[1] <= q[1] and
        r[2] >= q[2] and r[3] >= q[3] for q in candidates)]


def run(*, signed=False):
    if os.environ.get("GITHUB_ACTIONS") != "true" or os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
        raise RuntimeError("Hosted emulator only")
    adb = Path(os.environ["ANDROID_HOME"]) / "platform-tools/adb"
    out = Path(os.environ["RUNNER_TEMP"]) / "zalgps-journal"
    if signed:
        out = out / "signed-apk"
    out.mkdir(parents=True, exist_ok=True)
    def command(*args, timeout=20):
        return subprocess.run([str(adb), *args], check=True, capture_output=True,
                              text=True, timeout=timeout).stdout.strip()

    def device(*args, timeout=20):
        return command("-s", SERIAL, *args, timeout=timeout)

    def log(message):
        print(message, flush=True)
        with (out / "ui-smoke.txt").open("a") as f:
            f.write(message + "\n")

    devices = [line.split()[0] for line in command("devices").splitlines()[1:] if line.strip()]
    if devices != [SERIAL] or device("shell", "getprop", "ro.kernel.qemu") != "1":
        raise RuntimeError("Not the isolated emulator")
    device("shell", "cmd", "connectivity", "airplane-mode", "enable")
    device("shell", "svc", "wifi", "disable")
    device("shell", "svc", "data", "disable")
    if device("shell", "settings", "get", "global", "airplane_mode_on") != "1":
        raise RuntimeError("Airplane mode not enabled")
    if device("shell", "settings", "get", "global", "wifi_on") != "0":
        raise RuntimeError("Wi-Fi not disabled")
    log("offline_emulator=true")
    device("shell", "cmd", "uimode", "night", "no")
    device("shell", "input", "keyevent", "82")
    # Explicitly deny notifications on this disposable API 35 install so an
    # asynchronous permission prompt cannot intercept the navigation tap.
    # No location permissions are granted and no location action is tapped.
    permission = "android.permission.POST_NOTIFICATIONS"
    device("shell", "pm", "revoke", PACKAGE, permission)
    device("shell", "pm", "set-permission-flags", PACKAGE, permission, "user-set", "user-fixed")
    device("shell", "am", "start", "-W", "-n", PACKAGE + "/.MainActivity", timeout=45)

    def tree():
        # Remove stale XML first. Do not upload trees or raw device output.
        path = "/sdcard/zalgps-ui-smoke.xml"
        device("shell", "rm", "-f", path)
        device("shell", "uiautomator", "dump", path, timeout=15)
        return ET.fromstring(device("shell", "cat", path))

    def capture(root, filename, expected_dark=None):
        from PIL import Image, ImageDraw
        # Capture bytes in memory; never write a raw screenshot.
        raw = subprocess.run([str(adb), "-s", SERIAL, "exec-out", "screencap", "-p"],
                             check=True, capture_output=True, timeout=20).stdout
        with Image.open(io.BytesIO(raw)) as screenshot:
            frame = screenshot.convert("RGB")
        if expected_dark is not None:
            # Verify actual rendered palette, not just an OS setting value.
            histogram = frame.convert("L").histogram()
            pixels = frame.width * frame.height
            dark_fraction = sum(histogram[:110]) / pixels
            light_fraction = sum(histogram[175:]) / pixels
            if expected_dark and dark_fraction < 0.55:
                return False
            if not expected_dark and light_fraction < 0.55:
                return False
        draw = ImageDraw.Draw(frame)
        for x1, y1, x2, y2 in redaction_regions(root):
            draw.rectangle((max(0,x1-6), max(0,y1-6),
                            min(frame.width-1,x2+6), min(frame.height-1,y2+6)),
                           fill=(45,45,45))
        target = out / "ui-screenshots"
        target.mkdir(exist_ok=True)
        frame.save(target / filename, format="PNG")
        log("screenshot=" + filename)
        return True

    def tap(node):
        x, y = center(node)
        device("shell", "input", "tap", str(x), str(y))

    def dismiss_permission(root):
        deny = next((node for label in ("Don't allow", "Don’t allow")
                     if (node := find_label(root, label, CONTROLLER)) is not None), None)
        if deny is None:
            return False
        tap(deny)
        log("permission_prompt_denied=true")
        time.sleep(2)
        return True

    def wait_for_status_button():
        deadline = time.monotonic() + 100
        while time.monotonic() < deadline:
            try:
                root = tree()
            except (subprocess.SubprocessError, ET.ParseError):
                continue
            if dismiss_permission(root):
                continue
            if find_label(root, "ZalGps could not start. Close and reopen the app. Settings and queued positions have not been cleared.", {PACKAGE}) is not None:
                raise RuntimeError("Application reported startup failure")
            home = find_label(root, "Register ZalGps device", {PACKAGE})
            button = find_label(root, "Show status", {PACKAGE})
            if (home is not None or button is not None) and not (out / "ui-screenshots/01-home.png").exists():
                capture(root, "01-home.png")
            if button is not None:
                capture(root, "02-tracking.png")
                # Capture may overlap an asynchronous UI transition. Never tap
                # stale coordinates; let the caller reacquire the live node.
                return
            # Scroll only if the application's home registration card is present.
            if find_label(root, "Register ZalGps device", {PACKAGE}) is not None:
                scroll = next((n for n in root.iter("node")
                               if n.get("package") == PACKAGE and n.get("scrollable") == "true"), None)
                if scroll is not None:
                    x, y = center(scroll)
                    device("shell", "input", "swipe", str(x), str(y+120), str(x), str(y-180), "400")
            time.sleep(2)
        raise RuntimeError("Home status button not observed")

    wait_for_status_button()
    log("home_status_button_observed=true")
    deadline = time.monotonic() + 100
    attempts = 0
    seen_status = False
    last_flags = None
    while time.monotonic() < deadline:
        try:
            root = tree()
        except (subprocess.SubprocessError, ET.ParseError):
            continue
        if dismiss_permission(root):
            continue
        visible = "\n".join(value for node in root.iter("node") if node.get("package") == PACKAGE
                            for value in labels(node))
        title = "Local configuration journal" in visible
        comparison = "Local settings / SDK comparison" in visible
        absent = "No journal created" in visible
        matched = "All nine configured values matched at last check" in visible
        different = "Configured values differ" in visible
        unknown = "Not verified" in visible
        flags = (title, comparison, absent, matched, different, unknown)
        if flags != last_flags:
            log("status_observations=" + ",".join(str(int(x)) for x in flags))
            last_flags = flags
        if title or comparison:
            seen_status = True
            if not (out / "ui-screenshots/03-status-observed.png").exists():
                capture(root, "03-status-observed.png")
        if title and comparison and absent and matched:
            capture(root, "03-status.png")
            log("journal_absent_observed=true")
            log("nine_configured_values_match_observed=true")
            break
        # Retry only the exact visible Home button, never arbitrary coordinates.
        button = find_label(root, "Show status", {PACKAGE})
        if not seen_status and button is not None and attempts < 4:
            attempts += 1
            tap(button)
            log("status_navigation_attempt=" + str(attempts))
            time.sleep(3)
            continue
        time.sleep(2)
    else:
        raise RuntimeError("Expected fresh-install diagnostics not observed")

    # Check the new read-only dashboard without touching Start, SOS or enrollment.
    device("shell", "input", "keyevent", "4")
    deadline = time.monotonic() + 90
    attempts = 0
    while time.monotonic() < deadline:
        try:
            root = tree()
        except (subprocess.SubprocessError, ET.ParseError):
            continue
        if dismiss_permission(root):
            continue
        visible = "\n".join(value for node in root.iter("node")
                            if node.get("package") == PACKAGE for value in labels(node))
        if all(label in visible for label in ("Device diagnostics",
                "Server transport", "Validated internet", "Observed at", "HTTPS")):
            if not capture(root, "04-dashboard.png", expected_dark=False):
                time.sleep(2)
                continue
            log("dashboard_observed=true")
            log("light_palette_observed=true")
            break
        button = find_label(root, "Device diagnostics", {PACKAGE})
        if button is not None and "Server transport" not in visible and attempts < 4:
            tap(button)
            attempts += 1
            time.sleep(3)
            continue
        time.sleep(2)
    else:
        raise RuntimeError("Expected dashboard observations/light palette not visible")

    # Exercise the fresh-install system-following theme on the isolated,
    # offline emulator. No setting, permission, GPS or server action in app.
    device("shell", "cmd", "uimode", "night", "yes")
    try:
        deadline = time.monotonic() + 60
        attempts = 0
        while time.monotonic() < deadline:
            try:
                root = tree()
            except (subprocess.SubprocessError, ET.ParseError):
                continue
            visible = "\n".join(value for node in root.iter("node")
                                if node.get("package") == PACKAGE for value in labels(node))
            if all(label in visible for label in ("Device diagnostics",
                    "Server transport", "Validated internet", "Observed at", "HTTPS")):
                if capture(root, "05-dashboard-dark.png", expected_dark=True):
                    log("dark_palette_observed=true")
                    break
            else:
                button = find_label(root, "Device diagnostics", {PACKAGE})
                if button is not None and attempts < 4:
                    tap(button)
                    attempts += 1
            time.sleep(2)
        else:
            raise RuntimeError("Expected dashboard dark palette not visible")
    finally:
        device("shell", "cmd", "uimode", "night", "no")
    # Only exercise new appearance persistence on the development debug
    # build; signed historical APK acceptance remains unchanged.
    if not signed:
        def home():
            deadline = time.monotonic() + 40
            while time.monotonic() < deadline:
                try:
                    root = tree()
                except (subprocess.SubprocessError, ET.ParseError):
                    continue
                if dismiss_permission(root):
                    continue
                button = find_label(root, "Appearance", {PACKAGE})
                if button is not None:
                    return root, button
                time.sleep(1)
            raise RuntimeError("Home appearance control not observed")

        def choose(label):
            _, button = home()
            tap(button)
            deadline = time.monotonic() + 20
            while time.monotonic() < deadline:
                try:
                    node = find_label(tree(), label, {PACKAGE})
                except (subprocess.SubprocessError, ET.ParseError):
                    continue
                if node is not None:
                    tap(node)
                    time.sleep(2)
                    return
                time.sleep(1)
            raise RuntimeError("Appearance option not observed")

        def palette(filename, dark):
            deadline = time.monotonic() + 30
            while time.monotonic() < deadline:
                root, _ = home()
                if capture(root, filename, expected_dark=dark):
                    return
                time.sleep(1)
            raise RuntimeError("Expected manual appearance palette not observed")

        def restart():
            device("shell", "am", "force-stop", PACKAGE)
            device("shell", "am", "start", "-W", "-n", PACKAGE + "/.MainActivity", timeout=45)

        device("shell", "input", "keyevent", "4")
        try:
            # Force opposite OS palette, choose explicit app mode, then
            # relaunch without clearing preferences or touching tracking.
            device("shell", "cmd", "uimode", "night", "no")
            choose("Dark")
            palette("06-manual-dark.png", True)
            restart()
            palette("07-manual-dark-restart.png", True)
            log("manual_dark_restart=PASS")
            device("shell", "cmd", "uimode", "night", "yes")
            choose("Light")
            palette("08-manual-light.png", False)
            restart()
            palette("09-manual-light-restart.png", False)
            log("manual_light_restart=PASS")
            choose("System default")
            palette("10-system-dark-restored.png", True)
            device("shell", "cmd", "uimode", "night", "no")
            palette("11-system-light-restored.png", False)
            log("system_follow_restored=PASS")
        finally:
            device("shell", "cmd", "uimode", "night", "no")
    log("ui_smoke=PASS")


if __name__ == "__main__":
    try:
        parser = argparse.ArgumentParser()
        parser.add_argument("--signed", action="store_true",
                            help="Separate evidence for a fresh signed APK install")
        run(signed=parser.parse_args().signed)
    except Exception as error:
        # Do not emit raw adb exception output or personal data.
        print("UI smoke FAILED: " + (str(error) if isinstance(error, RuntimeError) else type(error).__name__))
        raise SystemExit(1)
