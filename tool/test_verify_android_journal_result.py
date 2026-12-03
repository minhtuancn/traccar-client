import unittest

from verify_android_journal_result import (
    CLASS, EXPECTED, PROCESS_CLASS, PROCESS_EXPECTED, verify,
    INSERT_EXPECTED, DISCARD_EXPECTED, POLICY_CLASS, POLICY_EXPECTED,
)


def transcript():
    lines = []
    for name in sorted(EXPECTED):
        for code in (1, 0):
            lines.extend([
                f"INSTRUMENTATION_STATUS: class={CLASS}",
                f"INSTRUMENTATION_STATUS: test={name}",
                f"INSTRUMENTATION_STATUS_CODE: {code}",
            ])
    return "\n".join(lines + ["OK (8 tests)", "INSTRUMENTATION_CODE: -1"])


class JournalResultTests(unittest.TestCase):
    def test_complete_result(self):
        verify(transcript())

    def test_failed_or_skipped_test(self):
        for code in (-1, -2, -3, -4):
            with self.subTest(code=code), self.assertRaises(ValueError):
                verify(transcript().replace("STATUS_CODE: 0", f"STATUS_CODE: {code}", 1))

    def test_missing_result(self):
        with self.assertRaises(ValueError):
            verify("\n".join(transcript().splitlines()[6:]))

    def test_wrong_class_and_duplicate(self):
        for output in (
            transcript().replace(CLASS, "Other", 1),
            transcript().replace("STATUS_CODE: 0", "STATUS_CODE: 1", 1),
        ):
            with self.assertRaises(ValueError):
                verify(output)

    def test_false_success_and_abort(self):
        for output in (
            "OK (8 tests)\nINSTRUMENTATION_CODE: -1",
            transcript().replace("CODE: -1", "CODE: 0"),
            transcript().replace("OK (8 tests)", "OK (0 tests)"),
            transcript() + "\nINSTRUMENTATION_ABORTED",
        ):
            with self.assertRaises(ValueError):
                verify(output)


class ProcessDeathResultTests(unittest.TestCase):
    def test_only_exact_recovery_case_can_pass(self):
        output = "\n".join([
            f"INSTRUMENTATION_STATUS: class={PROCESS_CLASS}",
            "INSTRUMENTATION_STATUS: test=recoverInNewProcess",
            "INSTRUMENTATION_STATUS_CODE: 1",
            f"INSTRUMENTATION_STATUS: class={PROCESS_CLASS}",
            "INSTRUMENTATION_STATUS: test=recoverInNewProcess",
            "INSTRUMENTATION_STATUS_CODE: 0",
            "OK (1 test)", "INSTRUMENTATION_CODE: -1",
        ])
        verify(output, PROCESS_CLASS, PROCESS_EXPECTED)
        for bad in (
            output.replace("recoverInNewProcess", "stageAndHold"),
            output.replace("STATUS_CODE: 0", "STATUS_CODE: -3"),
            output.replace("OK (1 test)", "OK (0 tests)"),
        ):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                verify(bad, PROCESS_CLASS, PROCESS_EXPECTED)

    def test_interrupted_transaction_results_are_not_interchangeable(self):
        for expected in (INSERT_EXPECTED, DISCARD_EXPECTED):
            name = next(iter(expected))
            output = "\n".join([
                f"INSTRUMENTATION_STATUS: class={PROCESS_CLASS}",
                f"INSTRUMENTATION_STATUS: test={name}",
                "INSTRUMENTATION_STATUS_CODE: 1",
                f"INSTRUMENTATION_STATUS: class={PROCESS_CLASS}",
                f"INSTRUMENTATION_STATUS: test={name}",
                "INSTRUMENTATION_STATUS_CODE: 0",
                "OK (1 test)", "INSTRUMENTATION_CODE: -1",
            ])
            verify(output, PROCESS_CLASS, expected)
            for other in (INSERT_EXPECTED, DISCARD_EXPECTED, PROCESS_EXPECTED):
                if other != expected:
                    with self.assertRaises(ValueError):
                        verify(output, PROCESS_CLASS, other)

class PolicyResultTests(unittest.TestCase):
    def test_policy_requires_all_four_exact_tests(self):
        lines = []
        for name in sorted(POLICY_EXPECTED):
            for code in (1, 0):
                lines.extend([
                    f"INSTRUMENTATION_STATUS: class={POLICY_CLASS}",
                    f"INSTRUMENTATION_STATUS: test={name}",
                    f"INSTRUMENTATION_STATUS_CODE: {code}",
                ])
        result = "\n".join(lines + ["OK (4 tests)", "INSTRUMENTATION_CODE: -1"])
        verify(result, POLICY_CLASS, POLICY_EXPECTED)
        for bad in (result.replace("STATUS_CODE: 0", "STATUS_CODE: -2", 1),
                    "\n".join(result.splitlines()[6:])):
            with self.assertRaises(ValueError):
                verify(bad, POLICY_CLASS, POLICY_EXPECTED)
