"""Immutable signed beta UI upgrade lab. Hosted disposable AVD only.

No real device/credentials, enrollment, GPS requests, or network operations.
Writes are limited to synthetic distance=57 and an optional disposable password.
No uninstall, clear-data or filesystem injection between versions.
"""
import hashlib
import os
import re
import secrets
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


BETA8_PAIR = (
    PAIRS[1],
    ("beta8", "zalgps-10.2.0-beta.8.apk", 72140782, 166,
     "f75615c6f4d0a9a0b78757691889ba88d2a9bc100a5a8a8232bc5110680ce15d"),
)


def validate_pair(pair):
    """Only source-reviewed exact artifact pins may be installed."""
    if pair != PAIRS and pair != BETA8_PAIR:
        raise ValueError("Unapproved upgrade pair")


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


def run(pair=PAIRS, *, credential_check=False):
    validate_pair(pair)
    if credential_check and pair != BETA8_PAIR:
        raise ValueError("Credential scenario requires the reviewed beta7-beta8 pair")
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

    def isolated(deadline=None):
        def timeout():
            if deadline is None:
                return 40
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise RuntimeError("Offline guard failed")
            return remaining

        serials = [line.split()[0] for line in cmd(adb, "devices", timeout=timeout()).splitlines()[1:] if line.strip()]
        if serials != [SERIAL] or device("shell", "getprop", "ro.kernel.qemu", timeout=timeout()) != "1":
            raise RuntimeError("Not the disposable emulator")

    def offline():
        deadline = time.monotonic() + 30
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise RuntimeError("Offline guard failed")
            isolated(deadline=deadline)
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise RuntimeError("Offline guard failed")
            airplane = device("shell", "settings", "get", "global", "airplane_mode_on",
                              timeout=remaining) == "1"
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise RuntimeError("Offline guard failed")
            wifi = device("shell", "settings", "get", "global", "wifi_on",
                          timeout=remaining) == "0"
            log(f"offline_diagnostic airplane_mode={airplane} wifi_disabled={wifi}")
            if time.monotonic() >= deadline:
                raise RuntimeError("Offline guard failed")
            if airplane and wifi:
                return
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise RuntimeError("Offline guard failed")
            time.sleep(min(2, remaining))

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

    def wait_for(predicate, *, scroll=False, stage=None):
        # Only fixed stage names are logged; never dump UI text, XML, or credentials.
        if stage is not None:
            log(f"ui_stage_{stage}=START")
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
                if stage is not None:
                    log(f"ui_stage_{stage}=PASS")
                return value
            if scroll:
                scroller = next((n for n in root.iter("node") if n.get("package") == PACKAGE
                                 and n.get("scrollable") == "true"), None)
                if scroller is not None:
                    x, y = center(scroller)
                    offline()
                    device("shell", "input", "swipe", str(x), str(y+120), str(x), str(y-220), "450")
            time.sleep(2)
        if stage is not None:
            log(f"ui_stage_{stage}=FAIL")
        raise RuntimeError("Expected UI observation not found")

    def launch():
        offline()
        device("shell", "input", "keyevent", "82")
        device("shell", "am", "start", "-W", "-n", PACKAGE + "/.MainActivity", timeout=60)

    def app_label(root, label):
        return find_label(root, label, {PACKAGE})

    def edit_password(value, submit):
        editor = wait_for(lambda r: next((n for n in r.iter("node")
            if n.get("package") == PACKAGE
            and n.get("class") == "android.widget.EditText"
            and n.get("password") == "true"), None), stage="credential_editor")
        tap(editor)
        # Synthetic hex only, never written to a file or emitted to stdout.
        offline()
        device("shell", "input", "text", value)
        tap(wait_for(lambda r: app_label(r, submit), stage="credential_submit"))

    def require_protected(root):
        # Home may show the device ID; never use it alone as proof of settings.
        for label in ("Server URL", "Location accuracy", "Distance (meters)",
                      "Stationary heartbeat (seconds)", "Advanced settings"):
            if app_label(root, label) is not None or row(root, label, r".+"):
                raise RuntimeError("Protected configuration exposed before authentication")

    def open_settings():
        tap(wait_for(lambda r: app_label(r, "Change settings"), scroll=True, stage="open_settings"))

    def settings(password=None):
        open_settings()
        if password is not None:
            prompt = wait_for(lambda r: r if app_label(r, "OK") is not None
                              and any(n.get("package") == PACKAGE and n.get("password") == "true"
                                      for n in r.iter("node")) else None, stage="valid_credential_prompt")
            require_protected(prompt)
            edit_password(password, "OK")
        return wait_for(lambda r: r if row(r, "Device identifier", r"[0-9]{8}") and
                        row(r, "Server URL", r"https://gps\.go7s\.net/") else None,
                        stage="settings_visible")

    def wrong_password(value):
        open_settings()
        prompt = wait_for(lambda r: r if app_label(r, "OK") is not None
                          and any(n.get("package") == PACKAGE and n.get("password") == "true"
                                  for n in r.iter("node")) else None, stage="wrong_credential_prompt")
        require_protected(prompt)
        edit_password(value, "OK")
        denied = wait_for(lambda r: r if app_label(r, "Wrong password") is not None else None,
                          stage="wrong_credential_denial")
        require_protected(denied)
        # Do not keep guessing or exercise the limiter on real devices.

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

    password = None
    if credential_check:
        password = secrets.token_hex(8)
        wrong = secrets.token_hex(8)
        while wrong == password:
            wrong = secrets.token_hex(8)
        tap(wait_for(lambda r: app_label(r, "Advanced settings"), scroll=True, stage="baseline_advanced"))
        tap(wait_for(lambda r: app_label(r, "Password"), scroll=True, stage="baseline_password_item"))
        edit_password(password, "Save")
        # Require actual baseline auth after process recreation, not just
        # successful tapping of the old password editor.
        device("shell", "am", "force-stop", PACKAGE)
        launch()
        wrong_password(wrong)
        if config(settings(password)) != expected:
            raise RuntimeError("Baseline configuration changed during credential setup")
        log("beta7_password_required_and_valid=PASS")

    device("shell", "am", "force-stop", PACKAGE)
    offline()
    if device("install", "-r", paths[1], timeout=90).splitlines()[-1:] != ["Success"]:
        raise RuntimeError("Signed in-place upgrade failed")
    if package_observation(pair[1][3]) != first_install:
        raise RuntimeError("First install time changed")
    log("in_place_upgrade_and_install_time=PASS")
    launch()
    if credential_check:
        wrong_password(wrong)
        log("beta8_wrong_password_denied_and_fields_hidden=PASS")
    after = config(settings(password))
    if after != expected:
        raise RuntimeError("Visible configuration changed after upgrade")
    log("device_id_url_accuracy_distance_heartbeat_preserved=PASS")
    if credential_check:
        log("beta8_original_password_authenticates=PASS")
        device("shell", "am", "force-stop", PACKAGE)
        launch()
        if config(settings(password)) != expected:
            raise RuntimeError("Configuration changed after credential restart")
        log("beta8_password_after_restart=PASS")
        log("password_migration_ui=PASS")
        log("secure_storage_record_and_queue_gps=NOT_VERIFIED")
    else:
        log("queue_gps_password_migration=NOT_VERIFIED")
    log("upgrade_lab=PASS")


if __name__ == "__main__":
    try:
        import argparse
        parser = argparse.ArgumentParser()
        parser.add_argument("--pair", choices=("beta6-beta7", "beta7-beta8"),
                            default="beta6-beta7")
        parser.add_argument("--credential-check", action="store_true")
        args = parser.parse_args()
        run(BETA8_PAIR if args.pair == "beta7-beta8" else PAIRS,
            credential_check=args.credential_check)
    except Exception as error:
        # Never emit raw UI, command stdout, or synthetic identifiers.
        print("Upgrade lab FAILED: " + (str(error) if isinstance(error, RuntimeError) else type(error).__name__))
        raise SystemExit(1)
