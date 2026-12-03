import unittest
import xml.etree.ElementTree as ET

from run_android_signed_upgrade import PAIRS, BETA8_PAIR, row, validate_pair

class UpgradeRowTests(unittest.TestCase):
    def test_merged_semantics(self):
        root = ET.fromstring('<hierarchy><node package="org.traccar.client" content-desc="Distance (meters)&#10;57"/></hierarchy>')
        self.assertEqual(row(root, "Distance (meters)", r"[0-9]+")[1], "57")

    def test_split_semantics(self):
        root = ET.fromstring('<hierarchy><node package="org.traccar.client"><node package="org.traccar.client" text="Distance (meters)"/><node package="org.traccar.client" text="57"/></node></hierarchy>')
        self.assertEqual(row(root, "Distance (meters)", r"[0-9]+")[1], "57")

    def test_ambiguous_values_fail_closed(self):
        root = ET.fromstring('<hierarchy><node package="org.traccar.client" content-desc="Distance (meters)&#10;57&#10;300"/></hierarchy>')
        self.assertIsNone(row(root, "Distance (meters)", r"[0-9]+"))

class UpgradePairTests(unittest.TestCase):
    def test_existing_pair_stays_immutable(self):
        validate_pair(PAIRS)
        with self.assertRaises(ValueError):
            validate_pair((PAIRS[0], PAIRS[1][:-1] + ("a" * 64,)))

    def test_exact_successor_pin_only(self):
        candidate = BETA8_PAIR[1]
        validate_pair(BETA8_PAIR)
        for invalid in [
            candidate[:2] + (0,) + candidate[3:],
            candidate[:3] + (165,) + candidate[4:],
            candidate[:4] + ("0" * 64,),
            candidate[:4] + ("a" * 64,),
            candidate[:4] + (PAIRS[1][4],),
            ("../beta8",) + candidate[1:],
            candidate[:1] + ("other.apk",) + candidate[2:],
        ]:
            with self.assertRaises(ValueError):
                validate_pair((PAIRS[1], invalid))

    def test_unapproved_baseline_is_rejected(self):
        candidate = ("beta8", "zalgps-10.2.0-beta.8.apk", 123, 166, "a" * 64)
        with self.assertRaises(ValueError):
            validate_pair((PAIRS[1][:-1] + ("b" * 64,), candidate))
