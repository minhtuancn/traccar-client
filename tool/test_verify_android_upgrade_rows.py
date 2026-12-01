import unittest
import xml.etree.ElementTree as ET

from run_android_signed_upgrade import row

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
