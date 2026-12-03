"""Immutable signed beta UI upgrade lab. Hosted disposable AVD only.

No real device/credentials, enrollment, GPS requests, or network operations.
The only in-app write is synthetic distance=57 on the fresh baseline install.
No uninstall, clear-data or filesystem injection between versions.
"""
import hashlib
import os
import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path

from run_android_ui_smoke import PACKAGE, SERIAL, CONTROLLER, labels, find_label, center
from verify_apk_signer import verify

CERT = "1779fcc58da759bb71b1b65995039fa1cab6205361d53095005565e8dc52367f"
PAIRS = (
    ("beta6", "zalgps-10.2.0-beta.6.apk", 70902202, 164,
     "331b9b5fdae9b93d40475e87e2007774f4e7245f8ed9edbfc94288e69121124e"),
    ("beta7", "zalgps-10.2.0-beta.7.apk", 71000682, 165,
     "b4019538a1308f2f303dd408a51bafc92aa3e45f03a7fd54ae5b3e330d16fef9"),
)


def validate_pair(pair):
    """Accept the original immutable pair or a separately pinned successor.
    The beta.7 baseline can never be replaced by caller-provided bytes.
    A future beta.8 pin must be reviewed in source after artifact acceptance;
    no environment/network discovery or mutable release lookup is allowed.
    """
    if pair == PAIRS:
        return
    if not isinstance(pair, tuple) or len(pair) != 2 or pair[0] != PAIRS[1]:
        raise ValueError("Unapproved upgrade baseline")
    candidate = pair[1]
    if not isinstance(candidate, tuple) or len(candidate) != 5:
        raise ValueError("Invalid candidate pin")
    folder, filename, size, code, digest = candidate
    if (folder != "beta8" or filename != "zalgps-10.2.0-beta.8.apk" or
            type(size) is not int or size <= 0 or type(code) is not int or code != 166 or
            not isinstance(digest, str) or not re.fullmatch(r"[0-9a-f]{64}", digest) or
            digest in {PAIRS[0][4], PAIRS[1][4], "0" * 64}):
        raise ValueError("Invalid candidate pin")


def row(root, title, pattern):
    """Return an unambiguous visible row and value; handle merged semantics."""
    parents = {child: parent for parent in root.iter() for child in parent}
    candidates = []
    for node in root.iter("node"):
        if node.get("package") != PACKAGE:
            continue
        lines = {line.strip() for value in labels(node) for line in value.splitlines()}
        if title not in lines:
            continue
        ancestor = node
        for _ in range(4):
            if ancestor is None or ancestor.get("package") != PACKAGE:
                break
            values = {
                line.strip()
                for child in ancestor.iter("node")
                for value in labels(child)
                for line in value.splitlines()
                if re.fullmatch(pattern, line.strip())
            }
            if len(values) == 1:
                candidates.append((ancestor, next(iter(values))))
                break
            if len(values) > 1:
                break
            ancestor = parents.get(ancestor)
    if not candidates or len({v for _, v in candidates}) != 1:
        return None
    return candidates[0]


def run(pair=PAIRS):
    validate_pair(pair)
    if os.environ.get("GITHUB_ACTIONS") != "true" or os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
        raise RuntimeError("Hosted emulator only")
    sdk = Path(os.environ["ANDROID_HOME"])
    temp = Path(os.environ["RUNNER_TEMP"])
    inputs = temp / "zalgps-upgrade-input"
    out = temp / "zalgps-upgrade-evidence"
    out.mkdir(parents=True, exist_ok=True)
    (out / "upgrade.txt").write_text("")
    adb = sdk / "platform-tools/adb"
    build_tools = sorted(sdk.glob("build-tools/*/apksigner"), key=lambda p: p.parent.name)
    if not build_tools:
        raise RuntimeError("apksigner unavailable")
    signer = build_tools[-1]
    aapt = signer.with_name("aapt")

    def cmd(*args, timeout=40):
        return subprocess.run([str(a) for a in args], check=True, capture_output=True,
                              text=True, timeout=timeout).stdout.strip()

    def device(*args, timeout=40):
        return cmd(adb, "-s", SERIAL, *args, timeout=timeout)

    def log(value):
        print(value, flush=True)
        with (out / "upgrade.txt").open("a") as f:
            f.write(value + "\n")

    def isolated():
        serials = [line.split()[0] for line in cmd(adb, "devices").splitlines()[1:] if line.strip()]
        if serials != [SERIAL] or device("shell", "getprop", "ro.kernel.qemu") != "1":
            raise RuntimeError("Not the disposable emulator")

    def offline():
        isolated()
        if device("shell", "settings", "get", "global", "airplane_mode_on") != "1" or device(
                "shell", "settings", "get", "global", "wifi_on") != "0":
            raise RuntimeError("Offline guard failed")

    isolated()
    device("shell", "cmd", "connectivity", "airplane-mode", "enable")
    device("shell", "svc", "wifi", "disable")
    device("shell", "svc", "data", "disable")
    offline()
    if "package:" + PACKAGE in device("shell", "pm", "list", "packages").splitlines():
        raise RuntimeError("Package unexpectedly installed before lab")
    log("fresh_offline_emulator=true")

    paths = []
    for folder, filename, size, code, digest in pair:
        path = inputs / folder / filename
        if path.stat().st_size != size or hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            raise RuntimeError("Pinned APK bytes mismatch")
        report = cmd(signer, "verify", "--verbose", "--print-certs", path)
        verify(report, CERT)
        badging = cmd(aapt, "dump", "badging", path)
        if not re.search(r"^package: name='org\.traccar\.client' versionCode='" + str(code) + r"'", badging, re.M):
            raise RuntimeError("Unexpected package or versionCode")
        log(folder + "_sha256_signer_version=PASS")
        paths.append(path)

    def package_observation(code):
        details = device("shell", "dumpsys", "package", PACKAGE)
        if not re.search(r"\bversionCode=" + str(code) + r"\b", details):
            raise RuntimeError("Installed versionCode mismatch")
        installed = re.findall(r"\bfirstInstallTime=([^\r\n]+)", details)
        if not installed:
            raise RuntimeError("First install time unavailable")
        return tuple(sorted(set(installed)))

    def tree():
        path = "/sdcard/zalgps-upgrade-ui.xml"
        device("shell", "rm", "-f", path)
        device("shell", "uiautomator", "dump", path, timeout=20)
        data = device("shell", "cat", path)
        device("shell", "rm", "-f", path)
        return ET.fromstring(data)

    def tap(node):
        offline()
        x, y = center(node)
        device("shell", "input", "tap", str(x), str(y))

    def wait_for(predicate, *, scroll=False):
        deadline = time.monotonic() + 80
        while time.monotonic() < deadline:
            try:
                root = tree()
            except (ET.ParseError, subprocess.SubprocessError):
                continue
            deny = next((n for label in ("Don't allow", "Don’t allow")
                         if (n := find_label(root, label, CONTROLLER)) is not None), None)
            if deny is not None:
                tap(deny)
                time.sleep(1)
                continue
            value = predicate(root)
            if value is not None:
                return value
            if scroll:
                scroller = next((n for n in root.iter("node") if n.get("package") == PACKAGE
                                 and n.get("scrollable") == "true"), None)
                if scroller is not None:
                    x, y = center(scroller)
                    offline()
                    device("shell", "input", "swipe", str(x), str(y+120), str(x), str(y-220), "450")
            time.sleep(2)
        raise RuntimeError("Expected UI observation not found")

    def launch():
        offline()
        device("shell", "input", "keyevent", "82")
        device("shell", "am", "start", "-W", "-n", PACKAGE + "/.MainActivity", timeout=60)

    def settings():
        button = wait_for(lambda r: find_label(r, "Change settings", {PACKAGE}), scroll=True)
        tap(button)
        return wait_for(lambda r: r if row(r, "Device identifier", r"[0-9]{8}") else None)

    def config(root):
        patterns = (
            ("Device identifier", r"[0-9]{8}"),
            ("Server URL", r"https://gps\.go7s\.net/"),
            ("Location accuracy", r"High|Highest|Medium|Low"),
            ("Distance (meters)", r"[0-9]+"),
            ("Stationary heartbeat (seconds)", r"[0-9]+"),
        )
        values = []
        for title, pattern in patterns:
            observed = row(root, title, pattern)
            if observed is None:
                raise RuntimeError("Required settings row unavailable")
            values.append(observed[1])
        return tuple(values)

    offline()
    if device("install", paths[0], timeout=90).splitlines()[-1:] != ["Success"]:
        raise RuntimeError("Baseline install failed")
    first_install = package_observation(pair[0][3])
    device("shell", "pm", "revoke", PACKAGE, "android.permission.POST_NOTIFICATIONS")
    device("shell", "pm", "set-permission-flags", PACKAGE,
           "android.permission.POST_NOTIFICATIONS", "user-set", "user-fixed")
    launch()
    before = settings()
    baseline = config(before)
    target = row(before, "Distance (meters)", r"[0-9]+")
    if target is None or baseline[3] == "57":
        raise RuntimeError("Unexpected fresh distance")
    tap(target[0])
    editor = wait_for(lambda r: next((n for n in r.iter("node") if n.get("package") == PACKAGE
                                    and n.get("class") == "android.widget.EditText"), None))
    if editor.get("text") != baseline[3]:
        raise RuntimeError("Distance editor initial value mismatch")
    tap(editor)
    device("shell", "input", "keyevent", "KEYCODE_MOVE_END")
    for _ in baseline[3]:
        device("shell", "input", "keyevent", "KEYCODE_DEL")
    device("shell", "input", "text", "57")
    tap(wait_for(lambda r: find_label(r, "Save", {PACKAGE})))
    wait_for(lambda r: r if (v := row(r, "Distance (meters)", r"[0-9]+")) and v[1] == "57" else None)
    device("shell", "am", "force-stop", PACKAGE)
    launch()
    expected = config(settings())
    if expected != baseline[:3] + ("57",) + baseline[4:]:
        raise RuntimeError("Synthetic setting not durably saved")
    log(pair[0][0] + "_nondefault_configuration_reopened=PASS")

    device("shell", "am", "force-stop", PACKAGE)
    offline()
    if device("install", "-r", paths[1], timeout=90).splitlines()[-1:] != ["Success"]:
        raise RuntimeError("Signed in-place upgrade failed")
    if package_observation(pair[1][3]) != first_install:
        raise RuntimeError("First install time changed")
    log("in_place_upgrade_and_install_time=PASS")
    launch()
    after = config(settings())
    if after != expected:
        raise RuntimeError("Visible configuration changed after upgrade")
    log("device_id_url_accuracy_distance_heartbeat_preserved=PASS")
    log("queue_gps_password_migration=NOT_VERIFIED")
    log("upgrade_lab=PASS")


if __name__ == "__main__":
    try:
        run()
    except Exception as error:
        # Never emit raw UI, command stdout, or synthetic identifiers.
        print("Upgrade lab FAILED: " + (str(error) if isinstance(error, RuntimeError) else type(error).__name__))
        raise SystemExit(1)
