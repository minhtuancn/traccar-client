"""Isolated SQLite reference for atomic local configuration commits.

NOT an Android adapter. A receipt means only that the synthetic snapshot
was committed; it must never be sent as an applied ACK to a live server.
"""
import json
import sqlite3
from contextlib import contextmanager

from provisioning.config_policy import RANGES, ENUMS, validate_patch

KEYS = frozenset(RANGES) | frozenset(ENUMS) | {"adaptive_tracking"}


class Conflict(ValueError):
    pass


class SnapshotStore:
    def __init__(self, path):
        self.db = sqlite3.connect(path, isolation_level=None, timeout=5)
        self.db.execute("PRAGMA synchronous=FULL")
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS state (
                singleton INTEGER PRIMARY KEY CHECK(singleton=1),
                epoch INTEGER NOT NULL, revision INTEGER NOT NULL,
                consent INTEGER NOT NULL, settings TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS receipt (
                epoch INTEGER NOT NULL, revision INTEGER NOT NULL,
                PRIMARY KEY(epoch, revision)
            );
        """)

    @contextmanager
    def transaction(self):
        self.db.execute("BEGIN IMMEDIATE")
        try:
            yield
            self.db.commit()
        except BaseException:
            self.db.rollback()
            raise

    def initialize(self, epoch, revision, settings):
        # Synthetic local settings may be broader than the remote policy.
        if set(settings) - KEYS:
            raise ValueError("only reviewed preference keys")
        with self.transaction():
            self.db.execute("INSERT INTO state VALUES (1,?,?,1,?)",
                            (epoch, revision, json.dumps(settings)))

    def read(self):
        row = self.db.execute("SELECT epoch,revision,consent,settings FROM state").fetchone()
        if row is None:
            raise Conflict("not initialized")
        return row[0], row[1], bool(row[2]), json.loads(row[3])

    def commit_reviewed(self, payload, *, base, epoch, baseline, approved,
                        fail_after_snapshot=False):
        """CAS snapshot and synthetic receipt in one transaction."""
        if approved is not True:
            raise Conflict("explicit approval required")
        with self.transaction():
            current_epoch, current_revision, consent, settings = self.read()
            if not consent or current_epoch != epoch or current_revision != base:
                raise Conflict("scope or revision changed")
            revision, patch = validate_patch(payload, current_revision)
            if set(baseline) != set(patch):
                raise Conflict("baseline must cover all requested keys")
            for key, value in baseline.items():
                if settings.get(key) != value:
                    raise Conflict("local setting changed")
            self.db.execute("UPDATE state SET revision=?,settings=? WHERE singleton=1",
                            (revision, json.dumps({**settings, **patch})))
            if fail_after_snapshot:
                raise OSError("synthetic storage fault")
            self.db.execute("INSERT INTO receipt VALUES (?,?)", (epoch, revision))

    def pending_receipts(self):
        epoch, _, consent, _ = self.read()
        if not consent:
            return []
        return self.db.execute(
            "SELECT revision FROM receipt WHERE epoch=? ORDER BY revision", (epoch,)
        ).fetchall()

    def revoke(self):
        with self.transaction():
            self.db.execute("UPDATE state SET consent=0,epoch=epoch+1 WHERE singleton=1")

    def close(self):
        self.db.close()
