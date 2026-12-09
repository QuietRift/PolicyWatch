import json
import os
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from urllib.error import HTTPError

from congress_roster import build, cabinet, flip, member, normalize, president, term_end


def item(bioguide, name, chamber, state, district=None, party="Democratic", photo=True):
    data = {
        "bioguideId": bioguide, "name": name, "state": state, "district": district,
        "partyName": party,
        "terms": {"item": [{"chamber": chamber, "startYear": 2019}]},
    }
    if photo:
        data["depiction"] = {
            "imageUrl": "https://www.congress.gov/img/member/" + bioguide.lower() + "_200.jpg",
            "attribution": "<a href=\"https://www.senate.gov\">Courtesy U.S. Senate</a>",
        }
    return data


SENATOR = item("S000001", "Sample, Alex", "Senate", "Michigan")
REP = item("H000001", "Person, Jamie R.", "House of Representatives", "Ohio", 4, "Republican")
AT_LARGE = item("H000002", "Wide, Sam", "House of Representatives", "Wyoming", 0)
DELEGATE = item("H000003", "Island, Lee", "House of Representatives", "Puerto Rico", 0)
CLASSES = {"S000001": "Class II"}


class RosterTests(unittest.TestCase):
    def test_names_flip_to_reading_order(self):
        self.assertEqual(flip("Person, Jamie R."), "Jamie R. Person")
        self.assertEqual(flip("Cher"), "Cher")

    def test_term_ends_follow_chamber_and_class(self):
        self.assertEqual(term_end("U.S. House", None, 119), "2027-01-03")
        self.assertEqual(term_end("U.S. Senate", "Class II", 119), "2027-01-03")
        self.assertEqual(term_end("U.S. Senate", "Class III", 119), "2029-01-03")
        self.assertEqual(term_end("U.S. Senate", "Class I", 119), "2031-01-03")
        self.assertEqual(term_end("U.S. Senate", "Class II", 120), "2033-01-03")
        self.assertIsNone(term_end("U.S. Senate", None, 119))

    def test_member_rows(self):
        senator = member(SENATOR, CLASSES, 119)
        self.assertEqual(senator["chamber"], "U.S. Senate")
        self.assertIsNone(senator["district"])
        self.assertEqual(senator["photoCredit"], "Courtesy U.S. Senate")
        self.assertEqual(senator["party"], "Democratic Party")
        self.assertEqual(member(DELEGATE, {}, 119)["role"], "Resident Commissioner")
        self.assertEqual(member(AT_LARGE, {}, 119)["district"], 0)

    def test_photos_only_from_official_hosts(self):
        other = dict(REP, depiction={"imageUrl": "https://example.com/a.jpg"})
        row = member(other, {}, 119)
        self.assertIsNone(row["photo"])
        self.assertIsNone(row["photoCredit"])
        self.assertIsNone(member(item("H000009", "No, Photo", "House of Representatives",
                                      "Ohio", 1, photo=False), {}, 119)["photo"])

    def test_bad_and_conflicting_rows_fail(self):
        with self.assertRaises(ValueError):
            member(dict(REP, bioguideId="bad"), {}, 119)
        changed = dict(REP, partyName="Independent")
        with self.assertRaises(ValueError):
            normalize([SENATOR, REP, changed], CLASSES, 119, None, "t")
        roster = normalize([SENATOR, REP, REP], CLASSES, 119, None, "t")
        self.assertEqual(len(roster["members"]), 2)

    def test_president_must_be_reviewed(self):
        with TemporaryDirectory() as root:
            path = Path(root) / "president.json"
            data = dict(json.loads((Path(__file__).parent / "president.json").read_text()), reviewedBy="", reviewedOn="")
            path.write_text(json.dumps(data))
            with self.assertRaises(ValueError):
                president(path)
            data.update(reviewedBy="Kevin", reviewedOn="2026-12-04",
                        photo="https://example.com/p.jpg")
            path.write_text(json.dumps(data))
            row = president(path)
            self.assertEqual(row["chamber"], "President")
            self.assertIsNone(row["photo"])

    def test_cabinet_is_reviewed_and_in_succession_order(self):
        with TemporaryDirectory() as root:
            path = Path(root) / "cabinet.json"
            data = json.loads((Path(__file__).parent / "cabinet.json").read_text())
            data.update(reviewedBy="", reviewedOn="")
            path.write_text(json.dumps(data))
            with self.assertRaises(ValueError):
                cabinet(path)
            data.update(reviewedBy="Kevin", reviewedOn="2026-12-04")
            data["members"].reverse()
            data["members"][0]["photo"] = "https://example.com/x.jpg"
            path.write_text(json.dumps(data))
            rows = cabinet(path)
            self.assertEqual(rows[0]["id"], "CAB-VP")
            self.assertEqual([row["rank"] for row in rows], sorted(row["rank"] for row in rows))
            self.assertTrue(all(row["chamber"] == "Cabinet" for row in rows))
            self.assertTrue(all(row["photo"] is None or row["photo"].startswith("https://")
                                for row in rows))
            data["members"][1]["rank"] = data["members"][0]["rank"]
            path.write_text(json.dumps(data))
            with self.assertRaises(ValueError):
                cabinet(path)

    def test_executive_comes_first(self):
        chief = dict(id="PRES-47", sortName="Z", chamber="President")
        deputy = dict(id="CAB-VP", sortName="Y", chamber="Cabinet")
        roster = normalize([SENATOR, REP], CLASSES, 119, chief, "t", [deputy])
        self.assertEqual([row["id"] for row in roster["members"]][:2], ["PRES-47", "CAB-VP"])

    def test_rate_limit_preserves_roster(self):
        with TemporaryDirectory() as root, patch.dict(os.environ, CONGRESS_API_KEY="test"):
            previous = os.getcwd()
            try:
                os.chdir(root)
                page = json.dumps({"members": [SENATOR, REP]}).encode()
                with patch("congress_roster.fetch", return_value=page), \
                        patch("congress_roster.fetch_classes", return_value=CLASSES):
                    build(119)
                path = Path("roster-119.json")
                saved = path.read_bytes()
                error = HTTPError("test", 429, "limit", {}, None)
                with patch("congress_roster.fetch", side_effect=error):
                    with self.assertRaises(HTTPError):
                        build(119)
                self.assertEqual(saved, path.read_bytes())
            finally:
                os.chdir(previous)


if __name__ == "__main__":
    unittest.main()