import tempfile
import unittest
from pathlib import Path

from config_transaction_reference import Conflict, SnapshotStore


class ConfigTransactionTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.path = Path(self.temp.name) / "synthetic.sqlite3"
        self.store = SnapshotStore(self.path)
        self.initial = {"interval": 30, "distance": 25, "accuracy": "highest", "heartbeat": 0}
        self.store.initialize(7, 1, self.initial)
        self.payload = {"schema": 1, "revision": 2, "settings": {"interval": 60, "distance": 25}}

    def tearDown(self):
        self.store.close()
        self.temp.cleanup()

    def commit(self, **changes):
        args = dict(base=1, epoch=7, baseline={"interval": 30, "distance": 25}, approved=True)
        self.store.commit_reviewed(self.payload, **(args | changes))

    def test_atomic_snapshot_and_receipt_survive_reopen(self):
        self.commit()
        self.store.close()
        self.store = SnapshotStore(self.path)
        self.assertEqual(self.store.read(), (7, 2, True, {**self.initial, "interval": 60}))
        self.assertEqual(self.store.pending_receipts(), [(2,)])

    def test_fault_rolls_back_snapshot_and_receipt(self):
        with self.assertRaises(OSError):
            self.commit(fail_after_snapshot=True)
        self.assertEqual(self.store.read(), (7, 1, True, self.initial))
        self.assertEqual(self.store.pending_receipts(), [])
        self.commit()
        self.assertEqual(self.store.pending_receipts(), [(2,)])

    def test_conflicts_and_denial_leave_state_unchanged(self):
        for change in ({"approved": False}, {"base": 0}, {"epoch": 8},
                       {"baseline": {"interval": 30}},
                       {"baseline": {"interval": 30, "distance": 50}}):
            with self.subTest(change=change), self.assertRaises(Conflict):
                self.commit(**change)
        self.assertEqual(self.store.read(), (7, 1, True, self.initial))
        self.assertEqual(self.store.pending_receipts(), [])

    def test_replay_cannot_create_second_receipt(self):
        self.commit()
        with self.assertRaises(Conflict):
            self.commit()
        self.assertEqual(self.store.pending_receipts(), [(2,)])

    def test_revocation_blocks_commit_and_prior_scope_receipt(self):
        self.commit()
        self.store.revoke()
        self.assertEqual(self.store.pending_receipts(), [])
        with self.assertRaises(Conflict):
            self.commit(base=2, epoch=8)

    def test_forbidden_patch_cannot_touch_tracking_or_identity(self):
        for key in ("tracking", "id", "url", "buffer"):
            self.payload["settings"] = {key: True}
            with self.assertRaises(ValueError):
                self.commit(baseline={key: None})
        self.assertEqual(self.store.read(), (7, 1, True, self.initial))
