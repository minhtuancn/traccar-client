"""Offline UI smoke on the fresh disposable hosted emulator only.

No enrollment, location request, tracking start or production interaction.
No raw UI trees/screenshots are exported (they can contain installation IDs).
"""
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


def center(node):
    match = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds", ""))
    if not match:
        raise ValueError("UI bounds missing")
    x1, y1, x2, y2 = map(int, match.groups())
    if x2 <= x1 or y2 <= y1:
        raise ValueError("UI element not visible")
    return (x1 + x2) // 2, (y1 + y2) // 2


def run():
    if os.environ.get("GITHUB_ACTIONS") != "true" or os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
        raise RuntimeError("Hosted emulator only")
    adb = Path(os.environ["ANDROID_HOME"]) / "platform-tools/adb"
    out = Path(os.environ["RUNNER_TEMP"]) / "zalgps-journal"
    out.mkdir(exist_ok=True)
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
    device("shell", "input", "keyevent", "82")
    # No location permissions are granted and no location action is tapped.
    device("shell", "am", "start", "-W", "-n", PACKAGE + "/.MainActivity", timeout=45)

    def tree():
        # Remove stale XML first. Do not upload trees or raw device output.
        path = "/sdcard/zalgps-ui-smoke.xml"
        device("shell", "rm", "-f", path)
        device("shell", "uiautomator", "dump", path, timeout=15)
        return ET.fromstring(device("shell", "cat", path))

    def tap(node):
        x, y = center(node)
        device("shell", "input", "tap", str(x), str(y))

    def wait_for_status_button():
        deadline = time.monotonic() + 100
        while time.monotonic() < deadline:
            try:
                root = tree()
            except (subprocess.SubprocessError, ET.ParseError):
                continue
            # Deny notification prompt only; never grant location permission.
            deny = next((node for label in ("Don't allow", "Don’t allow")
                         if (node := find_label(root, label, CONTROLLER)) is not None), None)
            if deny is not None:
                tap(deny)
                continue
            if find_label(root, "ZalGps could not start. Close and reopen the app. Settings and queued positions have not been cleared.", {PACKAGE}) is not None:
                raise RuntimeError("Application reported startup failure")
            button = find_label(root, "Show status", {PACKAGE})
            if button is not None:
                return button
            # Scroll only if the application's home registration card is present.
            if find_label(root, "Register ZalGps device", {PACKAGE}) is not None:
                scroll = next((n for n in root.iter("node")
                               if n.get("package") == PACKAGE and n.get("scrollable") == "true"), None)
                if scroll is not None:
                    x, y = center(scroll)
                    device("shell", "input", "swipe", str(x), str(y+120), str(x), str(y-180), "400")
            time.sleep(2)
        raise RuntimeError("Home status button not observed")

    button = wait_for_status_button()
    log("home_status_button_observed=true")
    tap(button)
    deadline = time.monotonic() + 90
    while time.monotonic() < deadline:
        try:
            root = tree()
        except (subprocess.SubprocessError, ET.ParseError):
            continue
        # Flutter may combine title/subtitle into one semantics label.
        visible = "\n".join(value for node in root.iter("node") if node.get("package") == PACKAGE
                            for value in labels(node))
        if all(label in visible for label in ("Local configuration journal", "No journal created",
               "Local settings / SDK comparison", "All nine configured values matched at last check")):
            log("journal_absent_observed=true")
            log("nine_configured_values_match_observed=true")
            log("ui_smoke=PASS")
            return
        time.sleep(2)
    raise RuntimeError("Expected fresh-install diagnostics not observed")


if __name__ == "__main__":
    try:
        run()
    except Exception as error:
        # Do not emit raw adb exception output or personal data.
        print("UI smoke FAILED: " + (str(error) if isinstance(error, RuntimeError) else type(error).__name__))
        raise SystemExit(1)
