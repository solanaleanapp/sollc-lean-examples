"""Regression tests for the scope and failure modes of the inventory."""
import csv
import re
import unittest
from collections import Counter

import inventory as inv


def names(text):
    return [c["name"] for c in inv.candidates(text)]


class ScanTests(unittest.TestCase):
    def test_comments_and_strings_preserve_lines(self):
        text = ('/- outer /- nested -/ -- /- nested -/ -/\n'
                'def f := "f -- f /- f -/ \\" f"\n'
                '-- def spurious := spurious\n'
                '@[inline] private def g : Nat → SolanaM Unit\n'
                '  | 0 => pure ()\n'
                '  | n + 1 => g n\n')
        cleaned = inv.erase_comments(text)
        self.assertEqual(len(cleaned), len(text))
        self.assertEqual(cleaned.count("\n"), 6)
        self.assertEqual(list(inv.candidates(text)), [{
            "name": "g", "start": 4, "end": 6, "recursive": True, "runtime": True,
        }])

    def test_qualified_calls_and_longer_names_are_not_recursion(self):
        self.assertEqual(names("def f := Other.f + f2 + f' + g_f\n"), [])

    def test_fold_and_search_count_once_per_declaration(self):
        text = "def total xs := xs.foldl add 0\ndef both xs := xs.any pred && xs.all test\n"
        self.assertEqual(names(text), ["total", "both"])

    def test_incomplete_comments_or_strings_stop_the_scan(self):
        for value in ["/- a /- b -/", '"x', '"y\\']:
            with self.subTest(value=value), self.assertRaises(ValueError):
                inv.erase_comments(value)

    def test_duplicate_or_missing_names_fail(self):
        for rows in [[{"name": ""}], [{"name": "f"}, {"name": "f"}]]:
            with self.subTest(rows=rows), self.assertRaises(ValueError):
                inv.unique(rows)

    def test_catalogue_drift_fails(self):
        files = {"Loop.lean": "def walk : SolanaM Unit := walk\n"}
        row = {"name": "walk", "group": "model"}
        with self.assertRaisesRegex(ValueError, "unclassified"):
            inv.audit(files, {})
        with self.assertRaisesRegex(ValueError, "missing"):
            inv.audit({}, {"walk": row})
        with self.assertRaisesRegex(ValueError, "return type"):
            inv.audit(files, {"walk": row})

    def test_pinned_index(self):
        with (inv.HERE / "catalogue.tsv").open(encoding="utf-8", newline="") as src:
            rows = inv.unique(csv.DictReader(src, delimiter="\t"))
        self.assertEqual(Counter(r["group"] for r in rows.values()), {
            "single": 12, "joined": 8, "layout": 6, "write": 13, "model": 10,
        })
        report = (inv.HERE / "INVENTORY.md").read_text(encoding="utf-8")
        links = re.findall(r"\[(\w+)\]\(" + re.escape(inv.SOURCE)
                           + r"/(Percolator/[\w/]+\.lean)#L(\d+)-L(\d+)\)", report)
        self.assertCountEqual([name for name, *_ in links], rows.keys())
        self.assertTrue(all(0 < int(first) <= int(last) for _, _, first, last in links))
        self.assertEqual(rows["checkAllLegsFlatLoop"]["operation"], "All")
        self.assertEqual(rows["findMktInTrailLoop"]["operation"], "First")
        self.assertEqual(rows["verifyLegMarketEntryKLoop"]["group"], "joined")
        self.assertEqual(rows["scanAndFillSlotLoop"]["group"], "write")


if __name__ == "__main__":
    unittest.main()
