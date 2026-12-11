import unittest

from state_data import unique


class UniqueBillTests(unittest.TestCase):
    def test_a_repeated_bill_is_kept_once(self):
        rows = [dict(id="ocd-bill/1", label="HB 1"), dict(id="ocd-bill/2", label="SB 2"),
                dict(id="ocd-bill/1", label="HB 1 again")]
        kept = unique(rows)
        self.assertEqual([row["id"] for row in kept], ["ocd-bill/1", "ocd-bill/2"])
        self.assertEqual(kept[0]["label"], "HB 1")


if __name__ == "__main__":
    unittest.main()
