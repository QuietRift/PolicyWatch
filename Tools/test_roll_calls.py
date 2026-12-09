import datetime as dt
import json
import os
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from urllib.error import HTTPError

from roll_calls import bill_label, build, congress_years, house_vote, pack, senate_vote

HOUSE = """<?xml version="1.0"?>
<rollcall-vote><vote-metadata>
  <congress>119</congress><session>1st</session><rollcall-num>17</rollcall-num>
  <legis-num>H R 1049</legis-num><vote-question>On Passage</vote-question>
  <vote-result>Passed</vote-result><action-date>4-Dec-2025</action-date>
  <vote-desc>Sample Act</vote-desc>
</vote-metadata><vote-data>
  <recorded-vote><legislator name-id="A000001" party="D" state="NC">Able</legislator><vote>Yea</vote></recorded-vote>
  <recorded-vote><legislator name-id="B000002" party="R" state="OH">Baker</legislator><vote>Nay</vote></recorded-vote>
  <recorded-vote><legislator name-id="C000003" party="R" state="TX">Cole</legislator><vote>Not Voting</vote></recorded-vote>
  <recorded-vote><legislator name-id="D000004" party="D" state="MI">Dunn</legislator><vote>Present</vote></recorded-vote>
</vote-data></rollcall-vote>"""

QUORUM = HOUSE.replace("H R 1049", "QUORUM")

SENATE = """<?xml version="1.0"?>
<roll_call_vote><congress>119</congress><session>2</session><vote_number>124</vote_number>
  <vote_date>May 14, 2026,  01:32 PM</vote_date><question>On the Cloture Motion</question>
  <vote_title>Motion to Invoke Cloture: S. 5</vote_title><vote_result>Cloture Motion Agreed to</vote_result>
  <document><document_name>S. 5</document_name></document>
  <members>
    <member><member_full>Able (D-MD)</member_full><vote_cast>Yea</vote_cast><lis_member_id>S428</lis_member_id></member>
    <member><member_full>Baker (R-OH)</member_full><vote_cast>Not Voting</vote_cast><lis_member_id>S300</lis_member_id></member>
  </members></roll_call_vote>"""

LIS = {"S428": "A000382", "S300": "B000300"}
URL = "https://www.senate.gov/legislative/LIS/roll_call_votes/vote1192/vote_119_2_00124.xml"


class RollCallTests(unittest.TestCase):
    def test_bill_labels(self):
        self.assertEqual(bill_label("H R 1049"), "H.R. 1049")
        self.assertEqual(bill_label("H RES 5"), "H.Res. 5")
        self.assertEqual(bill_label("S J RES  12"), "S.J.Res. 12")
        self.assertEqual(bill_label("PN373"), "PN373")

    def test_congress_years(self):
        self.assertEqual(congress_years(119), (2025, 2026))
        self.assertEqual(congress_years(120), (2027, 2028))

    def test_house_vote_reads_every_choice(self):
        vote, positions = house_vote(ET.fromstring(HOUSE), "https://clerk.house.gov/x.xml")
        self.assertEqual(vote["id"], "H-2025-17")
        self.assertEqual(vote["day"], "2025-12-04")
        self.assertEqual(vote["bill"], "H.R. 1049")
        self.assertEqual(vote["title"], "Sample Act")
        self.assertEqual(positions, {"A000001": "Y", "B000002": "N", "C000003": "X", "D000004": "P"})

    def test_attendance_checks_are_skipped(self):
        self.assertIsNone(house_vote(ET.fromstring(QUORUM), "https://clerk.house.gov/x.xml"))

    def test_unknown_house_choice_stops_the_run(self):
        odd = HOUSE.replace("<vote>Yea</vote>", "<vote>Jeffries</vote>")
        with self.assertRaises(ValueError):
            house_vote(ET.fromstring(odd), "https://clerk.house.gov/x.xml")

    def test_senate_vote_maps_lis_to_bioguide(self):
        vote, positions = senate_vote(ET.fromstring(SENATE), URL, LIS)
        self.assertEqual(vote["id"], "S-119-2-124")
        self.assertEqual(vote["day"], "2026-05-14")
        self.assertEqual(vote["bill"], "S. 5")
        self.assertTrue(vote["source"].endswith(".htm"))
        self.assertEqual(positions, {"A000382": "Y", "B000300": "X"})

    def test_former_senator_is_kept_under_lis_id(self):
        _, positions = senate_vote(ET.fromstring(SENATE), URL, {"S428": "A000382"})
        self.assertEqual(positions["LIS-S300"], "X")

    def test_unknown_senate_choice_stops_the_run(self):
        odd = SENATE.replace("<vote_cast>Yea</vote_cast>", "<vote_cast>Maybe</vote_cast>")
        with self.assertRaises(ValueError):
            senate_vote(ET.fromstring(odd), URL, LIS)

    def test_pack_sorts_by_date_and_marks_non_members(self):
        later = (dict(id="H-2025-2", day="2025-02-01"), {"A000001": "N", "E000005": "Y"})
        first = (dict(id="H-2025-1", day="2025-01-09"), {"A000001": "Y"})
        packed = pack([later, first])
        self.assertEqual([v["id"] for v in packed["votes"]], ["H-2025-1", "H-2025-2"])
        self.assertEqual(packed["positions"], {"A000001": "YN", "E000005": "-Y"})

    def test_pack_rejects_repeated_votes(self):
        row = (dict(id="H-2025-1", day="2025-01-09"), {})
        with self.assertRaises(ValueError):
            pack([row, row])


    def test_build_writes_one_file_and_keeps_snapshots(self):
        senators = b'<senators><senator lis_member_id="S428"><bioguideId>A000382</bioguideId></senator></senators>'
        menu = b"<vote_summary><votes><vote><vote_number>00124</vote_number></vote></votes></vote_summary>"

        def fake(url):
            if "cvc_member_data" in url:
                return senators
            if "vote_menu_119_2" in url:
                return menu
            if "vote_menu" in url:
                return b"<vote_summary><votes/></vote_summary>"
            if "roll_call_votes" in url:
                return SENATE.encode()
            if url.endswith("roll001.xml") and "/2025/" in url:
                return HOUSE.encode()
            raise HTTPError(url, 404, "Not Found", None, None)

        class Day(dt.date):
            @classmethod
            def today(cls):
                return cls(2026, 12, 5)

        start = os.getcwd()
        with TemporaryDirectory() as folder, patch("roll_calls.fetch", side_effect=fake), \
                patch("roll_calls.time.sleep"), patch("roll_calls.dt.date", Day):
            os.chdir(folder)
            try:
                build(119)
                data = json.loads(Path("votes-119.json").read_text())
                self.assertEqual(len(data["house"]["votes"]), 1)
                self.assertEqual(data["senate"]["positions"]["A000382"], "Y")
                self.assertTrue(Path("snapshots", "house-2025-1.xml").exists())
            finally:
                os.chdir(start)


if __name__ == "__main__":
    unittest.main()
