import datetime as dt
import json
import os
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from state_data import bill, build, current_session, gov_link, legislator, source_link, stage

PERSON = {"id": "ocd-person/1", "name": "Jordan Lake", "given_name": "Jordan", "family_name": "Lake",
          "party": "Democratic", "image": "https://senate.michigan.gov/photos/lake.jpg",
          "current_role": {"title": "Senator", "org_classification": "upper", "district": "12"},
          "links": [{"url": "https://example.com/lake"}, {"url": "https://senate.michigan.gov/lake"}],
          "openstates_url": "https://openstates.org/person/jordan-lake-1/"}
BILL = {"id": "ocd-bill/9", "identifier": "HB 4001", "title": "Sample  roads   bill",
        "latest_action_date": "2026-11-12T00:00:00", "latest_action_description": "Approved by Governor",
        "first_action_date": "2025-01-28", "abstracts": [{"abstract": "Moves  funds to roads."}],
        "sponsorships": [{"name": "Co Sponsor", "primary": False}, {"name": "Pat Lead", "primary": True}],
        "sources": [{"url": "https://www.legislature.mi.gov/Bills/Bill?ObjectName=2025-HB-4001"}],
        "openstates_url": "https://openstates.org/mi/bills/2025-2026/HB4001/"}
SESSIONS = [{"identifier": "2023-2024", "classification": "primary", "start_date": "2023-01-11"},
            {"identifier": "2025-2026", "classification": "primary", "start_date": "2025-01-08"},
            {"identifier": "2025S1", "classification": "special", "start_date": "2025-06-01"},
            {"identifier": "2027-2028", "classification": "primary", "start_date": "2027-01-13"}]


class StateDataTests(unittest.TestCase):
    def test_only_gov_links_and_open_states_pages(self):
        self.assertIsNotNone(gov_link("https://house.mi.gov/x.jpg"))
        self.assertIsNone(gov_link("http://house.mi.gov/x.jpg"))
        self.assertIsNone(gov_link("https://misenategop.com/x.jpg"))
        self.assertEqual(source_link(["https://example.com"], "https://openstates.org/p/"),
                         "https://openstates.org/p/")
        self.assertIsNone(source_link([], "https://example.com/p/"))

    def test_current_session_is_the_newest_started_regular_one(self):
        self.assertEqual(current_session(SESSIONS, dt.date(2026, 12, 5)), "2025-2026")
        self.assertEqual(current_session(SESSIONS, dt.date(2027, 2, 1)), "2027-2028")
        with self.assertRaises(ValueError):
            current_session(SESSIONS[2:3], dt.date(2026, 12, 5))

    def test_legislator_row(self):
        row = legislator(PERSON)
        self.assertEqual(row["chamber"], "State Senate")
        self.assertEqual(row["sortName"], "Lake, Jordan")
        self.assertEqual(row["party"], "Democratic Party")
        self.assertEqual(row["district"], "12")
        self.assertEqual(row["source"], "https://senate.michigan.gov/lake")
        self.assertTrue(row["photo"].startswith("https://senate.michigan.gov/"))

    def test_non_gov_photo_is_dropped_and_non_legislators_skipped(self):
        row = legislator(dict(PERSON, image="https://misenategop.com/x.jpg"))
        self.assertIsNone(row["photo"])
        governor = dict(PERSON, current_role={"org_classification": "executive"})
        self.assertIsNone(legislator(governor))

    def test_stage_rules(self):
        self.assertEqual(stage("Approved by Governor"), "Enacted")
        self.assertEqual(stage("Assigned PA 12'26"), "Enacted")
        self.assertEqual(stage("Vetoed by Governor"), "Failed")
        self.assertEqual(stage("Passed; given immediate effect"), "Pending")
        self.assertEqual(stage("Referred to Committee on Transportation"), "In committee")
        self.assertEqual(stage("Introduced by Representative Lead"), "Introduced")

    def test_bill_row(self):
        row = bill(BILL)
        self.assertEqual(row["label"], "HB 4001")
        self.assertEqual(row["title"], "Sample roads bill")
        self.assertEqual(row["summary"], "Moves funds to roads.")
        self.assertEqual(row["sponsor"], "Pat Lead")
        self.assertEqual(row["stage"], "Enacted")
        self.assertEqual(row["lastDay"], "2026-11-12")
        self.assertTrue(row["source"].startswith("https://www.legislature.mi.gov/"))

    def test_build_writes_one_state_file(self):
        def fake(path, key, params, raw):
            if path == "jurisdictions":
                return {"results": [{"name": "Michigan", "legislative_sessions": SESSIONS}],
                        "pagination": {"max_page": 1}}
            if path == "people":
                return {"results": [PERSON, dict(PERSON, id="ocd-person/2", name="Gov Person",
                                                 current_role={"org_classification": "executive"})],
                        "pagination": {"max_page": 1}}
            return {"results": [BILL], "pagination": {"max_page": 1}}

        class Day(dt.date):
            @classmethod
            def today(cls):
                return cls(2026, 12, 5)

        start = os.getcwd()
        with TemporaryDirectory() as folder, patch("state_data.fetch", side_effect=fake), \
                patch("state_data.dt.date", Day), \
                patch.dict(os.environ, {"OPEN_STATES_API_KEY": "test"}):
            os.chdir(folder)
            try:
                build("Michigan")
                data = json.loads(Path("state-michigan.json").read_text())
                self.assertEqual(data["session"], "2025-2026")
                self.assertEqual(len(data["legislators"]), 1)
                self.assertEqual(data["bills"][0]["id"], "ocd-bill/9")
            finally:
                os.chdir(start)


if __name__ == "__main__":
    unittest.main()
