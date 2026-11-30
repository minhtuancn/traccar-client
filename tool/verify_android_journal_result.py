"""Fail closed unless every expected isolated instrumentation test passed."""
import re
import sys
from pathlib import Path

CLASS = "org.traccar.client.ConfigIntentJournalTest"
EXPECTED = {
    "persistsAcrossHelperReopen",
    "secondIntentCannotReplaceFirst",
    "discardRequiresExactMatch",
    "corruptedStoredPatchIsNotTreatedAsMissingOrDiscarded",
    "invalidScopeAndRevisionDoNotPersist",
    "malformedOrForbiddenIntentsDoNotPersist",
}


def verify(output: str) -> None:
    fields = {}
    started = set()
    passed = set()
    for line in output.splitlines():
        if line.startswith("INSTRUMENTATION_STATUS: "):
            key, _, value = line.removeprefix("INSTRUMENTATION_STATUS: ").partition("=")
            fields[key] = value
        elif line.startswith("INSTRUMENTATION_STATUS_CODE: "):
            code = line.removeprefix("INSTRUMENTATION_STATUS_CODE: ").strip()
            name = fields.get("test")
            if fields.get("class") != CLASS or name not in EXPECTED:
                raise ValueError("Unexpected instrumentation status")
            if code == "1" and name not in started:
                started.add(name)
            elif code == "0" and name in started and name not in passed:
                passed.add(name)
            else:
                raise ValueError("Failed, skipped or duplicate instrumentation test")
            fields = {}
    if started != EXPECTED or passed != EXPECTED:
        raise ValueError("Instrumentation test coverage incomplete")
    if re.findall(r"^INSTRUMENTATION_CODE: (.*)$", output, re.M) != ["-1"]:
        raise ValueError("Instrumentation did not finish successfully")
    if not re.search(r"^OK \(" + str(len(EXPECTED)) + r" tests\)$", output, re.M):
        raise ValueError("Missing successful runner summary")
    if re.search(r"FAILURES!!!|INSTRUMENTATION_FAILED|INSTRUMENTATION_ABORTED", output):
        raise ValueError("Instrumentation reported failure")


if __name__ == "__main__":
    try:
        verify(Path(sys.argv[1]).read_text())
    except (ValueError, OSError, IndexError) as exc:
        sys.exit(str(exc))
    print(f"Verified {len(EXPECTED)} isolated Android journal tests")
