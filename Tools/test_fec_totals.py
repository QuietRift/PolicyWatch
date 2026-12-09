import json
import os
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from fec_totals import build, last_name, match, reviewed_ids, seat_key, totals_row

REP = {"id": "H000001", "name": "Jamie R. Person", "sortName": "Person, Jamie R.",
       "chamber": "U.S. House", "state": "Ohio", "district": 4}
AT_LARGE = {"id": "H000002", "name": "Sam Wide", "sortName": "Wide, Sam",
            "chamber": "U.S. House", "state": "Wyoming", "district": 0}
SENATOR = {"id": "S000001", "name": "Alex Sánchez", "sortName": "Sánchez, Alex",
           "chamber": "U.S. Senate", "state": "Michigan", "district": None}
CANDIDATES = [
    {"candidate_id": "H0OH04001", "name": "PERSON, JAMIE R", "office": "H", "state": "OH",
     "district": "04", "incumbent_challenge": "I"},
    {"candidate_id": "H6OH04002", "name": "PERSON, PAT", "office": "H", "state": "OH",
     "district": "04", "incumbent_challenge": "C"},
    {"candidate_id": "H0WY00003", "name": "WIDE, SAM", "office": "H", "state": "WY",
     "district": "00", "incumbent_challenge": "I"},
    {"candidate_id": "S8MI00004", "name": "SANCHEZ, ALEX", "office": "S", "state": "MI",
     "district": "00", "incumbent_challenge": "I"},
]
TOTALS = {"candidate_id": "H0OH04001", "name": "PERSON, JAMIE R", "receipts": 1250000.5,
          "disbursements": 900000, "last_cash_on_hand_end_period": 400000,
          "individual_contributions": 800000, "other_political_committee_contributions": 300000,
          "political_party_committee_contributions": None, "candidate_contribution": 0,
          "coverage_start_date": "2025-01-01T00:00:00", "coverage_end_date": "2026-11-23T00:00:00"}


class FecTotalsTests(unittest.TestCase):
    def test_names_and_seats_compare_plainly(self):
        self.assertEqual(last_name("Sánchez, Alex"), "SANCHEZ")
        self.assertEqual(last_name("PERSON, JAMIE R MR."), "PERSON")
        self.assertEqual(seat_key("H", "OH", "04"), seat_key("H", "OH", 4))
        self.assertEqual(seat_key("S", "MI", "07"), ("S", "MI", 0))

    def test_match_uses_seat_name_and_incumbent(self):
        found, unsure = match([REP, AT_LARGE, SENATOR], CANDIDATES, {})
        self.assertEqual(found, {"H000001": "H0OH04001", "H000002": "H0WY00003",
                                 "S000001": "S8MI00004"})
        self.assertEqual(unsure, [])

    def test_unsure_matches_are_listed_not_guessed(self):
        moved = dict(REP, district=5)
        found, unsure = match([moved], CANDIDATES, {})
        self.assertEqual(found, {})
        self.assertEqual(len(unsure), 1)

    def test_hand_checked_ids_win(self):
        found, _ = match([REP], CANDIDATES, {"H000001": "H2OH04999"})
        self.assertEqual(found["H000001"], "H2OH04999")

    def test_hand_checked_file_must_be_reviewed(self):
        with TemporaryDirectory() as folder:
            path = Path(folder) / "fec_ids.json"
            path.write_text(json.dumps({"reviewedBy": "", "reviewedOn": "", "ids": {}}))
            self.assertEqual(reviewed_ids(path), {})
            path.write_text(json.dumps({"reviewedBy": "", "reviewedOn": "",
                                        "ids": {"H000001": "H2OH04999"}}))
            with self.assertRaises(ValueError):
                reviewed_ids(path)
            path.write_text(json.dumps({"reviewedBy": "K", "reviewedOn": "2026-12-05",
                                        "ids": {"H000001": "not an id"}}))
            with self.assertRaises(ValueError):
                reviewed_ids(path)

    def test_totals_keep_missing_numbers_missing(self):
        row = totals_row("H000001", TOTALS, 2026)
        self.assertEqual(row["receipts"], 1250000.5)
        self.assertIsNone(row["parties"])
        self.assertEqual(row["candidate"], 0)
        self.assertEqual(row["coverageEnd"], "2026-11-23")
        self.assertEqual(row["source"], "https://www.fec.gov/data/candidate/H0OH04001/?cycle=2026")

    def test_template_file_is_unreviewed_and_empty(self):
        data = json.loads((Path(__file__).parent / "fec_ids.json").read_text())
        self.assertEqual(data["ids"], {})

    def test_build_writes_matched_members(self):
        roster = {"congress": 119, "members": [REP, SENATOR,
                  {"id": "CAB-STATE", "chamber": "Cabinet", "name": "S", "sortName": "S", "state": ""}]}

        def fake(path, params, key):
            if path == "candidates/":
                rows = [c for c in CANDIDATES if c["office"] == params["office"]]
            else:
                rows = [TOTALS] if "H0OH04001" in params["candidate_id"] else []
            return json.dumps({"results": rows, "pagination": {"pages": 1}}).encode()

        start = os.getcwd()
        with TemporaryDirectory() as folder, patch("fec_totals.fetch", side_effect=fake), \
                patch.dict(os.environ, {"CONGRESS_API_KEY": "test"}, clear=True):
            os.chdir(folder)
            try:
                Path("roster-119.json").write_text(json.dumps(roster))
                build(2026, "roster-119.json")
                data = json.loads(Path("money-2026.json").read_text())
                self.assertEqual([m["id"] for m in data["members"]], ["H000001"])
                self.assertEqual(data["cycle"], 2026)
            finally:
                os.chdir(start)


if __name__ == "__main__":
    unittest.main()
