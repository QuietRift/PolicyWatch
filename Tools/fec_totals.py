"""Build the Policy Watch campaign-finance totals for Congress on your Mac (never in the app).

Usage: python3 fec_totals.py 2026 roster-119.json
Key: FEC_API_KEY, or the CONGRESS_API_KEY you already use (one api.data.gov key works for both).
Sources:
  OpenFEC /v1/candidates/  (candidates for the cycle, to find each member's FEC candidate ID)
  OpenFEC /v1/candidates/totals/  (receipts, spending and cash on hand for the cycle)
  fec_ids.json in this folder  (IDs you looked up and checked by hand; they always win)
Verify parameter and field names against https://api.open.fec.gov/developers/
"""
import datetime as dt
import hashlib
import json
import os
import re
import sys
import time
import unicodedata
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

API = "https://api.open.fec.gov/v1/"
AGENT = "PolicyWatchMoney/1.0"
CANDIDATE = re.compile(r"[HSP][0-9A-Z]{8}")
BIOGUIDE = re.compile(r"[A-Z][0-9]{6}")
STATES = {
    "Alabama": "AL", "Alaska": "AK", "Arizona": "AZ", "Arkansas": "AR", "California": "CA",
    "Colorado": "CO", "Connecticut": "CT", "Delaware": "DE", "Florida": "FL", "Georgia": "GA",
    "Hawaii": "HI", "Idaho": "ID", "Illinois": "IL", "Indiana": "IN", "Iowa": "IA",
    "Kansas": "KS", "Kentucky": "KY", "Louisiana": "LA", "Maine": "ME", "Maryland": "MD",
    "Massachusetts": "MA", "Michigan": "MI", "Minnesota": "MN", "Mississippi": "MS",
    "Missouri": "MO", "Montana": "MT", "Nebraska": "NE", "Nevada": "NV", "New Hampshire": "NH",
    "New Jersey": "NJ", "New Mexico": "NM", "New York": "NY", "North Carolina": "NC",
    "North Dakota": "ND", "Ohio": "OH", "Oklahoma": "OK", "Oregon": "OR", "Pennsylvania": "PA",
    "Rhode Island": "RI", "South Carolina": "SC", "South Dakota": "SD", "Tennessee": "TN",
    "Texas": "TX", "Utah": "UT", "Vermont": "VT", "Virginia": "VA", "Washington": "WA",
    "West Virginia": "WV", "Wisconsin": "WI", "Wyoming": "WY", "District of Columbia": "DC",
    "Puerto Rico": "PR", "Guam": "GU", "American Samoa": "AS", "Virgin Islands": "VI",
    "Northern Mariana Islands": "MP",
}
OFFICES = {"U.S. House": "H", "U.S. Senate": "S"}


def plain(text):
    """'Sánchez' reads 'SANCHEZ'. Used only to compare last names."""
    text = unicodedata.normalize("NFKD", text or "")
    return "".join(c for c in text if c.isalpha() or c == " ").upper().strip()


def last_name(text):
    """'Smith, John A.' and 'SMITH, JOHN A. MR.' both read 'SMITH'."""
    return plain((text or "").split(",")[0])


def seat_key(office, state, district):
    """('H', 'OH', 4) and the FEC's ('H', 'OH', '04') read the same."""
    district = int(district or 0) if office == "H" else 0
    return office, state, district


def reviewed_ids(path):
    """IDs you checked by hand. The file must be reviewed before the tool uses it."""
    if not Path(path).exists():
        return {}
    data = json.loads(Path(path).read_text())
    if not data.get("ids"):
        return {}
    if not (data.get("reviewedBy") or "").strip() or not (data.get("reviewedOn") or "").strip():
        raise ValueError("Review " + str(path) + " and fill in reviewedBy and reviewedOn")
    ids = data.get("ids") or {}
    for member, candidate in ids.items():
        if not BIOGUIDE.fullmatch(member) or not CANDIDATE.fullmatch(candidate or ""):
            raise ValueError(str(path) + " needs Bioguide IDs mapped to FEC candidate IDs")
    return ids


def match(members, candidates, manual):
    """Bioguide ID -> FEC candidate ID. Same office, state and district, and the same last
    name; if two candidates share it, the incumbent. Anything unsure is listed for review
    instead of guessed."""
    by_seat = {}
    for item in candidates:
        key = seat_key(item.get("office"), item.get("state"), item.get("district"))
        by_seat.setdefault(key, []).append(item)
    found, unsure = {}, []
    for member in members:
        if member["id"] in manual:
            found[member["id"]] = manual[member["id"]]
            continue
        key = seat_key(OFFICES[member["chamber"]], STATES.get(member["state"]), member.get("district"))
        same = [c for c in by_seat.get(key, []) if last_name(c.get("name")) == last_name(member["sortName"])]
        if len(same) > 1:
            same = [c for c in same if c.get("incumbent_challenge") == "I"]
        if len(same) == 1:
            found[member["id"]] = same[0]["candidate_id"]
        else:
            unsure.append(member["name"] + " (" + member["id"] + ", " + member["state"] + ")")
    return found, unsure


def totals_row(member_id, item, cycle):
    """One OpenFEC totals row in, one Policy Watch row out. Missing numbers stay null."""
    def number(field):
        value = item.get(field)
        return None if value is None else round(float(value), 2)
    candidate = item["candidate_id"]
    return dict(
        id=member_id,
        candidateId=candidate,
        name=item.get("name") or "",
        receipts=number("receipts"),
        disbursements=number("disbursements"),
        cashOnHand=number("last_cash_on_hand_end_period"),
        individuals=number("individual_contributions"),
        committees=number("other_political_committee_contributions"),
        parties=number("political_party_committee_contributions"),
        candidate=number("candidate_contribution"),
        coverageStart=(item.get("coverage_start_date") or "")[:10] or None,
        coverageEnd=(item.get("coverage_end_date") or "")[:10] or None,
        source="https://www.fec.gov/data/candidate/" + candidate + "/?cycle=" + str(cycle),
    )


def fetch(path, params, key):
    query = urlencode(dict(params, api_key=key), doseq=True)
    request = Request(API + path + "?" + query, headers={"User-Agent": AGENT})
    with urlopen(request, timeout=30) as response:
        payload = response.read()
    time.sleep(0.5)
    return payload


def pages(path, params, key, raw):
    results, page = [], 1
    while True:
        payload = fetch(path, dict(params, page=page, per_page=100), key)
        raw.append(payload)
        data = json.loads(payload)
        results.extend(data.get("results") or [])
        if page >= (data.get("pagination") or {}).get("pages", 1):
            return results
        page += 1


def build(cycle, roster_path, ids_path="fec_ids.json"):
    if cycle % 2 or not 2020 <= cycle <= 2040:
        raise ValueError("Use an even election year such as 2026")
    key = os.environ.get("FEC_API_KEY") or os.environ["CONGRESS_API_KEY"]
    roster = json.loads(Path(roster_path).read_text())
    members = [m for m in roster["members"] if m["chamber"] in OFFICES]
    manual = reviewed_ids(ids_path)
    raw = []
    candidates = []
    for office in ("H", "S"):
        candidates += pages("candidates/", dict(cycle=cycle, office=office), key, raw)
    found, unsure = match(members, candidates, manual)
    wanted = sorted(set(found.values()))
    rows = {}
    for start in range(0, len(wanted), 50):
        batch = wanted[start:start + 50]
        for item in pages("candidates/totals/", dict(candidate_id=batch, cycle=cycle,
                                                     election_full="false"), key, raw):
            rows[item["candidate_id"]] = item
    members_out = [totals_row(member, rows[candidate], cycle)
                   for member, candidate in sorted(found.items()) if candidate in rows]
    missing = [member for member, candidate in found.items() if candidate not in rows]
    digest = hashlib.sha256(b"\n".join(raw)).hexdigest()
    archive = Path("snapshots")
    archive.mkdir(exist_ok=True)
    try:
        with (archive / ("fec-" + digest + ".json")).open("xb") as output:
            output.write(b"\n".join(raw))
    except FileExistsError:
        pass
    result = dict(source="OpenFEC API · candidates/totals", cycle=cycle, congress=roster["congress"],
                  captured=dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
                  snapshot_id=digest, members=members_out)
    out = Path("money-" + str(cycle) + ".json")
    with NamedTemporaryFile("w", dir=".", delete=False) as tmp:
        json.dump(result, tmp, indent=1, ensure_ascii=False)
    Path(tmp.name).replace(out)
    print(out, {"Matched": len(members_out), "Needs review": len(unsure) + len(missing)})
    for line in unsure:
        print("  Not matched:", line)
    for member in missing:
        print("  No totals for this cycle:", member, found[member])


if __name__ == "__main__":
    try:
        build(int(sys.argv[1]), sys.argv[2])
    except HTTPError as error:
        if error.code == 429:
            sys.exit("Rate limit. Wait an hour and run it again. Keep the saved file.")
        sys.exit("FEC HTTP " + str(error.code) + ". Check the key. Keep the saved file.")
    except (OSError, URLError, KeyError, ValueError, IndexError) as error:
        sys.exit("Money failed (" + type(error).__name__ + ": " + str(error)
                 + "). Check the key, the cycle, the roster file and fec_ids.json.")
