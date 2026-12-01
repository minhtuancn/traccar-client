"""Fail closed unless every expected isolated instrumentation test passed."""
import argparse
import re
import sys
from pathlib import Path

CLASS = "org.traccar.client.ConfigIntentJournalTest"
EXPECTED = {
    "persistsAcrossHelperReopen",
    "inspectionDoesNotCreateDatabaseAndReportsPending",
    "inspectionFailsClosedOnCorruptJournal",
    "secondIntentCannotReplaceFirst",
    "discardRequiresExactMatch",
    "corruptedStoredPatchIsNotTreatedAsMissingOrDiscarded",
    "invalidScopeAndRevisionDoNotPersist",
    "malformedOrForbiddenIntentsDoNotPersist",
}


POLICY_CLASS = "org.traccar.client.ManagedFieldRestrictionsTest"
POLICY_EXPECTED = {
    "emptyAndUnrelatedRestrictionsHaveNoLocks",
    "validBooleanLocksArePreserved",
    "pendingOrMalformedPolicyFailsClosed",
    "realUnmanagedEmulatorObservationIsReadable",
}

PROCESS_CLASS = "org.traccar.client.ConfigIntentProcessDeathTest"
PROCESS_EXPECTED = {"recoverInNewProcess"}
INSERT_EXPECTED = {"recoverUncommittedInsert"}
DISCARD_EXPECTED = {"recoverUncommittedDiscard"}


def verify(output: str, test_class=CLASS, expected=EXPECTED) -> None:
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
            if fields.get("class") != test_class or name not in expected:
                raise ValueError("Unexpected instrumentation status")
            if code == "1" and name not in started:
                started.add(name)
            elif code == "0" and name in started and name not in passed:
                passed.add(name)
            else:
                raise ValueError("Failed, skipped or duplicate instrumentation test")
            fields = {}
    if started != expected or passed != expected:
        raise ValueError("Instrumentation test coverage incomplete")
    if re.findall(r"^INSTRUMENTATION_CODE: (.*)$", output, re.M) != ["-1"]:
        raise ValueError("Instrumentation did not finish successfully")
    if not re.search(r"^OK \(" + str(len(expected)) + (r" test\)$" if len(expected) == 1 else r" tests\)$"), output, re.M):
        raise ValueError("Missing successful runner summary")
    if re.search(r"FAILURES!!!|INSTRUMENTATION_FAILED|INSTRUMENTATION_ABORTED", output):
        raise ValueError("Instrumentation reported failure")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("result", type=Path)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--managed-policy", action="store_true")
    modes.add_argument("--process-death", action="store_true")
    modes.add_argument("--uncommitted-insert", action="store_true")
    modes.add_argument("--uncommitted-discard", action="store_true")
    args = parser.parse_args()
    test_class, expected = CLASS, EXPECTED
    if args.managed_policy:
        test_class, expected = POLICY_CLASS, POLICY_EXPECTED
    elif args.process_death:
        test_class, expected = PROCESS_CLASS, PROCESS_EXPECTED
    elif args.uncommitted_insert:
        test_class, expected = PROCESS_CLASS, INSERT_EXPECTED
    elif args.uncommitted_discard:
        test_class, expected = PROCESS_CLASS, DISCARD_EXPECTED
    try:
        verify(args.result.read_text(), test_class, expected)
    except (ValueError, OSError) as exc:
        sys.exit(str(exc))
    print(f"Verified {len(expected)} isolated Android instrumentation tests")
