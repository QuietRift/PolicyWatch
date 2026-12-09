"""Build the Policy Watch roll-call vote file on your Mac (never in the app).

Usage: python3 roll_calls.py 119
Sources (no key needed):
  Clerk of the U.S. House, clerk.house.gov/evs/{year}/roll{nnn}.xml
  U.S. Senate, vote_menu_{congress}_{session}.xml and vote_{congress}_{session}_{nnnnn}.xml
  U.S. Senate member list, cvc_member_data.xml  (Senate LIS ID to Bioguide ID)
Every downloaded vote is kept in snapshots/ so the next run only fetches new votes.
"""
import datetime as dt
import json
import re
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

AGENT = "PolicyWatchVotes/1.0"
HOUSE = "https://clerk.house.gov/evs/{year}/roll{number:03d}.xml"
SENATE_MENU = "https://www.senate.gov/legislative/LIS/roll_call_lists/vote_menu_{c}_{s}.xml"
SENATE_VOTE = ("https://www.senate.gov/legislative/LIS/roll_call_votes/vote{c}{s}/"
               "vote_{c}_{s}_{n:05d}.xml")
SENATORS = "https://www.senate.gov/legislative/LIS_MEMBER/cvc_member_data.xml"
BIOGUIDE = re.compile(r"[A-Z][0-9]{6}")
# One letter per vote: Yes, No, Present, X = did not vote. "-" = not a member then.
CHOICES = {"Yea": "Y", "Aye": "Y", "Guilty": "Y", "Nay": "N", "No": "N", "Not Guilty": "N",
           "Present": "P", "Not Voting": "X"}
# Not votes on anything: attendance checks and the election of the Speaker.
SKIPPED_QUESTIONS = ("Call by States", "Call of the House", "Election of the Speaker")
BILL_PREFIXES = [("H CON RES", "H.Con.Res."), ("H J RES", "H.J.Res."), ("H RES", "H.Res."),
                 ("H R", "H.R."), ("S CON RES", "S.Con.Res."), ("S J RES", "S.J.Res."),
                 ("S RES", "S.Res."), ("S", "S.")]


def congress_years(congress):
    first = 1789 + 2 * (congress - 1)
    return first, first + 1


def bill_label(text):
    """'H R 1049' reads 'H.R. 1049'. Anything else is kept as given."""
    text = " ".join((text or "").split())
    for prefix, label in BILL_PREFIXES:
        if text.startswith(prefix + " ") and text[len(prefix) + 1:].isdigit():
            return label + " " + text[len(prefix) + 1:]
    return text


def house_vote(root, source):
    """One Clerk roll call in. One vote and {Bioguide ID: letter} out, or None to skip."""
    meta = root.find("vote-metadata")
    question = (meta.findtext("vote-question") or "").strip()
    if (meta.findtext("legis-num") or "").strip() == "QUORUM" or question in SKIPPED_QUESTIONS:
        return None
    year = int((meta.findtext("action-date") or "").strip()[-4:])
    number = int(meta.findtext("rollcall-num"))
    day = dt.datetime.strptime(meta.findtext("action-date").strip(), "%d-%b-%Y").date()
    positions = {}
    for row in root.iter("recorded-vote"):
        person = row.find("legislator")
        member = person.get("name-id", "")
        choice = CHOICES.get((row.findtext("vote") or "").strip())
        if not BIOGUIDE.fullmatch(member) or choice is None:
            raise ValueError("Unexpected House row in roll " + str(number) + ": " + member)
        positions[member] = choice
    bill = bill_label(meta.findtext("legis-num"))
    vote = dict(
        id="H-" + str(year) + "-" + str(number),
        day=day.isoformat(),
        bill=bill or "No bill number",
        title=(meta.findtext("vote-desc") or "").strip() or bill or question,
        question=question,
        result=(meta.findtext("vote-result") or "").strip(),
        source=source,
    )
    return vote, positions


def senate_vote(root, source, lis_to_bioguide):
    """One Senate roll call in. One vote and {Bioguide ID: letter} out."""
    congress = int(root.findtext("congress"))
    session = int(root.findtext("session"))
    number = int(root.findtext("vote_number"))
    stamp = " ".join(root.findtext("vote_date").split())
    day = dt.datetime.strptime(stamp, "%B %d, %Y, %I:%M %p").date()
    positions = {}
    for row in root.iter("member"):
        lis = (row.findtext("lis_member_id") or "").strip()
        # Senators who have left aren't on today's list. Keep them under their LIS ID.
        member = lis_to_bioguide.get(lis) or "LIS-" + lis
        choice = CHOICES.get((row.findtext("vote_cast") or "").strip())
        if not lis or choice is None:
            raise ValueError("Unexpected Senate row in vote " + str(number) + ": "
                             + (row.findtext("member_full") or ""))
        positions[member] = choice
    document = root.find("document")
    bill = ""
    if document is not None:
        bill = (document.findtext("document_name") or "").strip()
    question = (root.findtext("question") or "").strip()
    vote = dict(
        id="S-" + str(congress) + "-" + str(session) + "-" + str(number),
        day=day.isoformat(),
        bill=bill or "No bill number",
        title=(root.findtext("vote_title") or "").strip() or question,
        question=question,
        result=(root.findtext("vote_result") or "").strip(),
        source=source.replace(".xml", ".htm"),
    )
    return vote, positions


def pack(rows):
    """[(vote, positions)] in date order -> votes list and one letter string per member."""
    rows = sorted(rows, key=lambda row: (row[0]["day"], row[0]["id"]))
    ids = [vote["id"] for vote, _ in rows]
    if len(set(ids)) != len(ids):
        raise ValueError("Repeated vote ID")
    members = sorted({member for _, positions in rows for member in positions})
    strings = {member: "".join(positions.get(member, "-") for _, positions in rows)
               for member in members}
    return dict(votes=[vote for vote, _ in rows], positions=strings)


def fetch(url):
    with urlopen(Request(url, headers={"User-Agent": AGENT}), timeout=30) as response:
        return response.read()


def cached(url, name):
    """Reads snapshots/<name> if it exists. Otherwise downloads it, politely, and keeps it."""
    path = Path("snapshots") / name
    if path.exists():
        return path.read_bytes()
    payload = fetch(url)
    path.parent.mkdir(exist_ok=True)
    path.write_bytes(payload)
    time.sleep(0.2)
    return payload


def house_rows(congress, today):
    rows = []
    for year in congress_years(congress):
        if year > today.year:
            continue
        number = 1
        while True:
            url = HOUSE.format(year=year, number=number)
            try:
                payload = cached(url, "house-" + str(year) + "-" + str(number) + ".xml")
            except HTTPError as error:
                if error.code == 404:
                    break
                raise
            if b"<rollcall-vote" not in payload[:2000]:
                Path("snapshots", "house-" + str(year) + "-" + str(number) + ".xml").unlink()
                break
            row = house_vote(ET.fromstring(payload), url)
            if row:
                rows.append(row)
            number += 1
    return rows


def senate_rows(congress, today):
    senators = ET.fromstring(fetch(SENATORS))
    lis = {s.get("lis_member_id"): (s.findtext("bioguideId") or "").strip()
           for s in senators.iter("senator")}
    rows = []
    for session, year in zip((1, 2), congress_years(congress)):
        if year > today.year:
            continue
        menu = ET.fromstring(fetch(SENATE_MENU.format(c=congress, s=session)))
        numbers = sorted(int(v.findtext("vote_number")) for v in menu.iter("vote"))
        for number in numbers:
            url = SENATE_VOTE.format(c=congress, s=session, n=number)
            name = "senate-" + str(congress) + "-" + str(session) + "-" + str(number) + ".xml"
            rows.append(senate_vote(ET.fromstring(cached(url, name)), url, lis))
    return rows


def build(congress):
    if not 100 <= congress <= 130:
        raise ValueError("Use a Congress number such as 119")
    today = dt.date.today()
    house, senate = house_rows(congress, today), senate_rows(congress, today)
    if not house or not senate:
        raise ValueError("No votes found: House " + str(len(house)) + ", Senate " + str(len(senate)))
    result = dict(
        source="Clerk of the U.S. House and U.S. Senate roll-call votes",
        congress=congress,
        captured=dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        house=pack(house),
        senate=pack(senate),
    )
    out = Path("votes-" + str(congress) + ".json")
    with NamedTemporaryFile("w", dir=".", delete=False) as tmp:
        json.dump(result, tmp, separators=(",", ":"), ensure_ascii=False)
    Path(tmp.name).replace(out)
    print(out, {"House votes": len(house), "Senate votes": len(senate),
                "Through": max(row[0]["day"] for row in house + senate)})


if __name__ == "__main__":
    try:
        build(int(sys.argv[1]))
    except HTTPError as error:
        sys.exit("HTTP " + str(error.code) + " from " + error.url + ". Run it again later. "
                 + "Votes already downloaded are kept.")
    except (OSError, URLError, KeyError, ValueError, IndexError, TypeError, ET.ParseError) as error:
        sys.exit("Votes failed (" + type(error).__name__ + ": " + str(error)
                 + "). Check the connection and the Congress number.")
