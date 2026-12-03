import unittest
import xml.etree.ElementTree as ET
from run_android_ui_smoke import PACKAGE, center, find_label, redaction_regions


class UiSmokeTests(unittest.TestCase):
    def test_selects_exact_app_label_not_other_package(self):
        root = ET.fromstring(
            '<hierarchy><node package="other" text="Show status" bounds="[0,0][10,10]"/>'
            f'<node package="{PACKAGE}" content-desc="Show status" bounds="[10,20][50,60]"/>'
            '</hierarchy>'
        )
        self.assertEqual(center(find_label(root, "Show status", {PACKAGE})), (30, 40))
        self.assertIsNone(find_label(root, "Show", {PACKAGE}))

    def test_rejects_empty_or_invalid_bounds(self):
        for bounds in ("", "[0,0][0,1]", "bad"):
            with self.assertRaises(ValueError):
                center(ET.Element("node", bounds=bounds))

    def test_synthetic_identifier_nodes_are_masked(self):
        root = ET.fromstring(
            f'<hierarchy><node package="{PACKAGE}" content-desc="Device identifier 12345678" bounds="[0,10][50,40]"/>'
            f'<node package="{PACKAGE}" text="30 seconds" bounds="[0,50][50,80]"/>'
            f'<node package="{PACKAGE}" text="87654321" bounds="[10,90][90,120]"/></hierarchy>'
        )
        self.assertEqual(redaction_regions(root), [(0,10,50,40), (10,90,90,120)])
