#!/usr/bin/env python3
"""scripts/notam_mirror.py 단위 검사 — 바깥을 부르지 않는다.  python3 -m unittest scripts/test_notam_mirror.py"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import notam_mirror as nm  # noqa: E402

OK = {"list": "ok 290/290"}


def d(gen, count=290, status=OK):
    return {"generated": gen, "count": count, "status": dict(status), "notams": []}


class Pick(unittest.TestCase):
    def test_newer_mirror(self):
        out = nm.pick(d("2026-12-29T11:39:00Z"), d("2026-12-30T03:56:00Z"), "M")
        self.assertEqual((out["generated"], out["status"]["mirror"], out["status"]["list"]),
                         ("2026-12-30T03:56:00Z", "M", "ok 290/290"))

    def test_not_newer(self):
        self.assertIsNone(nm.pick(d("2026-12-30T03:56:00Z"), d("2026-12-30T03:56:00Z"), "M"))
        self.assertIsNone(nm.pick(d("2026-12-30T05:00:00Z"), d("2026-12-30T03:56:00Z"), "M"))

    def test_broken_mirror(self):
        self.assertIsNone(nm.pick(None, d("2026-12-30T03:56:00Z", count=0), "M"))
        self.assertIsNone(nm.pick(None, d("2026-12-30T03:56:00Z", status={"list": "err URLError"}), "M"))
        self.assertIsNone(nm.pick(None, ["x"], "M"))

    def test_no_current(self):
        self.assertIsNotNone(nm.pick(None, d("2026-12-30T03:56:00Z"), "M"))


if __name__ == "__main__":
    unittest.main()
