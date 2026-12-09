import json
import os
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from federal_bills import bill_row, build, parse_label, plain_text, short_title, stage, web_url

DETAIL = {"bill": {
    "title": "To require a sample thing, and for other purposes.",
    "introducedDate": "2025-02-03",
    "latestAction": {"actionDate": "2026-11-20", "text": "Became Public Law No: 119-88."},
    "laws": [{"type": "Public Law", "number": "119-88"}],
    "sponsors": [{"fullName": "Rep. Person, Jamie R. [R-OH-4]", "bioguideId": "H000001"}],
    "policyArea": {"name": "Health"},
}}
TITLES = [{"title": "To require a sample thing.", "titleType": "Official Title as Introduced"},
          {"title": "Sample Act of 2025", "titleType": "Short Title(s) as Introduced"},
          {"title": "Sample Act", "titleType": "Short Title(s) as Enacted"}]
SUMMARIES = [{"updateDate": "2025-03-01", "text": "<p>Old.</p>"},
             {"updateDate": "2026-11-25", "text": "<p><strong>Sample Act</strong></p><p>This bill caps &amp; limits costs.</p>"}]


class FederalBillTests(unittest.TestCase):
    def test_labels_parse_every_way_they_are_written(self):
        self.assertEqual(parse_label("H.R. 1049"), ("hr", 1049))
        self.assertEqual(parse_label("H R 1049"), ("hr", 1049))
        self.assertEqual(parse_label("H.Res. 5"), ("hres", 5))
        self.assertEqual(parse_label("S.J.Res. 12"), ("sjres", 12))
        self.assertEqual(parse_label("S. 5"), ("s", 5))
        self.assertIsNone(parse_label("PN373"))
        self.assertIsNone(parse_label("No bill number"))

    def test_web_address_matches_congress_gov(self):
        self.assertEqual(web_url(119, "hr", 1049),
                         "https://www.congress.gov/bill/119th-congress/house-bill/1049")
        self.assertEqual(web_url(121, "sjres", 2),
                         "https://www.congress.gov/bill/121st-congress/senate-joint-resolution/2")

    def test_stage_follows_the_latest_action(self):
        self.assertEqual(stage("Became Public Law No: 119-1.", []), "Enacted")
        self.assertEqual(stage("Anything", [{"number": "119-1"}]), "Enacted")
        self.assertEqual(stage("Vetoed by President.", []), "Failed")
        self.assertEqual(stage("Passed/agreed to in House: On passage Passed by the Yeas and Nays.", []), "Pending")
        self.assertEqual(stage("Referred to the House Committee on Ways and Means.", []), "In committee")
        self.assertEqual(stage("Introduced in House", []), "Introduced")

    def test_summary_is_plain_and_short(self):
        self.assertEqual(plain_text("<p>Caps &amp; limits.</p>"), "Caps & limits.")
        long = "<p>" + "One sentence here. " * 80 + "</p>"
        cut = plain_text(long)
        self.assertLessEqual(len(cut), 700)
        self.assertTrue(cut.endswith("."))

    def test_short_title_prefers_the_enacted_one(self):
        self.assertEqual(short_title(TITLES), "Sample Act")
        self.assertIsNone(short_title(TITLES[:1]))

    def test_bill_row_has_every_field(self):
        row = bill_row(119, "hr", 1049, DETAIL, TITLES, SUMMARIES)
        self.assertEqual(row["id"], "us-119-hr-1049")
        self.assertEqual(row["label"], "H.R. 1049")
        self.assertEqual(row["stage"], "Enacted")
        self.assertEqual(row["summary"], "Sample Act This bill caps & limits costs.")
        self.assertEqual(row["sponsorId"], "H000001")
        self.assertEqual(row["lastDay"], "2026-11-20")

    def test_bill_without_summary_keeps_it_missing(self):
        row = bill_row(119, "hr", 1049, DETAIL, [], [])
        self.assertIsNone(row["summary"])
        self.assertIsNone(row["shortTitle"])

    def test_build_joins_voted_and_recent_bills(self):
        votes = {"house": {"votes": [{"bill": "H.R. 1049"}, {"bill": "No bill number"}]},
                 "senate": {"votes": [{"bill": "PN12"}, {"bill": "H.R. 1049"}]}}
        listing = {"bills": [{"type": "S", "number": "5", "latestAction": {"text": "Introduced"}},
                             {"type": "HRES", "number": "9", "latestAction": {"text": "Agreed to"}}]}

        def fake(path, key, **params):
            if path == "119":
                return json.dumps(listing).encode()
            if path.endswith("/titles"):
                return json.dumps({"titles": TITLES}).encode()
            if path.endswith("/summaries"):
                return json.dumps({"summaries": SUMMARIES}).encode()
            return json.dumps(DETAIL).encode()

        start = os.getcwd()
        with TemporaryDirectory() as folder, patch("federal_bills.fetch", side_effect=fake), \
                patch.dict(os.environ, {"CONGRESS_API_KEY": "test"}):
            os.chdir(folder)
            try:
                Path("votes-119.json").write_text(json.dumps(votes))
                build(119)
                data = json.loads(Path("bills-119.json").read_text())
                self.assertEqual(sorted(b["id"] for b in data["bills"]),
                                 ["us-119-hr-1049", "us-119-s-5"])
            finally:
                os.chdir(start)


if __name__ == "__main__":
    unittest.main()
