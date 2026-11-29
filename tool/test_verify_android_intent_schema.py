import re
import sqlite3
import tempfile
import unittest
from pathlib import Path


class NativeIntentSchemaTests(unittest.TestCase):
    def setUp(self):
        source = (Path(__file__).resolve().parents[1] /
                  "android/app/src/main/kotlin/org/traccar/client/ConfigIntentJournal.kt")
        match = re.search(r'const val SCHEMA = """(.*?)"""', source.read_text(), re.S)
        self.assertIsNotNone(match)
        self.temp = tempfile.TemporaryDirectory()
        self.path = Path(self.temp.name) / "test.sqlite3"
        self.db = sqlite3.connect(self.path)
        self.db.execute(match.group(1))
        self.db.commit()

    def tearDown(self):
        self.db.close()
        self.temp.cleanup()

    def insert(self, singleton=1, epoch=7, base=1, revision=2, baseline='{}', patch='{}'):
        self.db.execute("INSERT INTO pending_intent VALUES (?,?,?,?,?,?)",
                        (singleton, epoch, base, revision, baseline, patch))

    def test_one_pending_record_survives_reopen(self):
        self.insert()
        self.db.commit()
        self.db.close()
        self.db = sqlite3.connect(self.path)
        self.assertEqual(self.db.execute("SELECT revision FROM pending_intent").fetchall(), [(2,)])
        with self.assertRaises(sqlite3.IntegrityError):
            self.insert(revision=3)
        self.assertEqual(self.db.execute("SELECT revision FROM pending_intent").fetchall(), [(2,)])

    def test_failed_transaction_keeps_prior_state(self):
        self.insert()
        self.db.rollback()
        self.assertEqual(self.db.execute("SELECT count(*) FROM pending_intent").fetchone(), (0,))
        self.insert()
        self.db.commit()
        self.db.execute("DELETE FROM pending_intent")
        self.db.rollback()
        self.assertEqual(self.db.execute("SELECT count(*) FROM pending_intent").fetchone(), (1,))

    def test_revision_scope_and_size_constraints(self):
        for kwargs in ({"singleton": 2}, {"epoch": -1}, {"base": -1}, {"revision": 1},
                       {"revision": 9007199254740992}, {"patch": "x" * 4097},
                       {"baseline": ""}):
            with self.subTest(kwargs=kwargs), self.assertRaises(sqlite3.IntegrityError):
                self.insert(**kwargs)
