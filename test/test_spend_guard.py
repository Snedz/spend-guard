#!/usr/bin/env python3
"""Pure-Python policy simulator mirroring SpendGuard.sol. No keys, no RPC, no deploy."""
from __future__ import annotations

import unittest

DAY = 24 * 60 * 60


class SpendGuardSim:
    def __init__(self, period_length=DAY, period_cap=10_000, guardian=None):
        self.owner = "owner"
        self.guardian = guardian
        self.paused = False
        self.period_length = period_length
        self.period_cap = period_cap
        self.allowed = set()
        self.spent = {}

    def period_id(self, ts):
        return ts // self.period_length

    def remaining(self, ts):
        used = self.spent.get(self.period_id(ts), 0)
        return max(0, self.period_cap - used)

    def set_dest(self, dest, allowed, caller="owner"):
        assert caller == self.owner
        if allowed:
            self.allowed.add(dest)
        else:
            self.allowed.discard(dest)

    def set_paused(self, paused, caller="owner"):
        assert caller in (self.owner, self.guardian)
        self.paused = paused

    def preview(self, dest, amount, ts):
        if self.paused:
            return False, "paused", self.remaining(ts)
        if dest not in self.allowed:
            return False, "dest", self.remaining(ts)
        rem = self.remaining(ts)
        if amount > rem:
            return False, "cap", rem
        return True, "", rem - amount

    def check_and_record(self, dest, amount, ts):
        ok, reason, _ = self.preview(dest, amount, ts)
        if not ok:
            raise PermissionError(reason)
        pid = self.period_id(ts)
        self.spent[pid] = self.spent.get(pid, 0) + amount
        return True


class Tests(unittest.TestCase):
    def setUp(self):
        self.g = SpendGuardSim(period_cap=1000)
        self.g.set_dest("vault", True)
        self.t0 = 1_700_000_000

    def test_allow_under_cap(self):
        self.assertTrue(self.g.check_and_record("vault", 400, self.t0))
        self.assertEqual(self.g.remaining(self.t0), 600)

    def test_reject_unknown_dest(self):
        with self.assertRaises(PermissionError) as ctx:
            self.g.check_and_record("stranger", 1, self.t0)
        self.assertEqual(str(ctx.exception), "dest")

    def test_reject_over_cap(self):
        self.g.check_and_record("vault", 800, self.t0)
        with self.assertRaises(PermissionError) as ctx:
            self.g.check_and_record("vault", 201, self.t0)
        self.assertEqual(str(ctx.exception), "cap")
        self.assertEqual(self.g.remaining(self.t0), 200)

    def test_cap_resets_next_period(self):
        self.g.check_and_record("vault", 1000, self.t0)
        nxt = self.t0 + DAY
        self.assertEqual(self.g.remaining(nxt), 1000)
        self.assertTrue(self.g.check_and_record("vault", 1000, nxt))

    def test_guardian_pause(self):
        self.g.guardian = "guardian"
        self.g.set_paused(True, caller="guardian")
        with self.assertRaises(PermissionError) as ctx:
            self.g.check_and_record("vault", 1, self.t0)
        self.assertEqual(str(ctx.exception), "paused")

    def test_preview_does_not_spend(self):
        ok, reason, rem = self.g.preview("vault", 100, self.t0)
        self.assertTrue(ok)
        self.assertEqual(rem, 900)
        self.assertEqual(self.g.remaining(self.t0), 1000)


if __name__ == "__main__":
    unittest.main()
