import datetime as dt
import hashlib
import json
import os
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, urlparse
from urllib.request import Request, urlopen

API = "https://api.congress.gov/v3/member/congress/"
SENATE = "https://www.senate.gov/general/contact_information/senators_cfm.xml"
AGENT = "PolicyWatchRoster/1.0"
BIOGUIDE = re.compile(r"[A-Z][0-9]{6}")
PHOTO_HOSTS = {"www.congress.gov", "www.whitehouse.gov"}
CHAMBERS = {"House of Representatives": "U.S. House", "Senate": "U.S. Senate"}
PARTIES = {"Democratic": "Democratic Party", "Republican": "Republican Party"}
TERRITORIES = {
    "District of Columbia": "Delegate", "Guam": "Delegate", "American Samoa": "Delegate",
    "Northern Mariana Islands": "Delegate", "Virgin Islands": "Delegate",
    "Puerto Rico": "Resident Commissioner",
}
# A Senate term ends on January 3 of a year with this remainder after dividing by 6.
CLASS_REMAINDER = {"Class I": 3, "Class II": 5, "Class III": 1}


def congress_years(congress):
    """The 119th Congress runs from 2025 to January 3, 2027."""
    start = 1789 + 2 * (congress - 1)
    return start, start + 2


def flip(name):
    """'Leahy, Patrick J.' becomes 'Patrick J. Leahy'."""
    last, comma, first = name.partition(",")
    return (first.strip() + " " + last.strip()).strip() if comma else name.strip()


def strip_tags(text):
    return re.sub(r"<[^>]+>", "", text or "").strip()


def https_url(text, hosts):
    """Keeps only HTTPS links to the listed official hosts."""
    parsed = urlparse(text or "")
    return text if parsed.scheme == "https" and parsed.hostname in hosts else None


def gov_url(text):
    """Keeps only HTTPS links to a .gov site, such as whitehouse.gov or state.gov."""
    parsed = urlparse(text or "")
    host = parsed.hostname or ""
    return text if parsed.scheme == "https" and host.endswith(".gov") else None


def reviewed(data, name):
    if not data.get("reviewedBy") or not data.get("reviewedOn"):
        raise ValueError("Review " + name + " and fill in reviewedBy and reviewedOn")


def term_end(chamber, senate_class, congress):
    _, end = congress_years(congress)
    if chamber == "U.S. House":
        return str(end) + "-01-03"
    remainder = CLASS_REMAINDER.get(senate_class)
    if remainder is None:
        return None
    year = end
    while year % 6 != remainder:
        year += 1
    return str(year) + "-01-03"


def terms_of(item):
    terms = item.get("terms") or []
    if isinstance(terms, dict):
        terms = terms.get("item") or []
    return [term for term in terms if isinstance(term, dict)]


def member(item, classes, congress):
    """One Congress.gov list item in, one Policy Watch roster row out."""
    bioguide = item.get("bioguideId") or ""
    if not BIOGUIDE.fullmatch(bioguide):
        raise ValueError("Bad Bioguide ID")
    terms = terms_of(item)
    if not terms:
        raise ValueError("Member has no terms")
    current = max(terms, key=lambda term: term.get("startYear") or 0).get("chamber")
    chamber = CHAMBERS.get(current)
    if chamber is None:
        raise ValueError("Unknown chamber")
    years = [t["startYear"] for t in terms if t.get("chamber") == current and t.get("startYear")]
    state = item.get("state") or ""
    district = item.get("district") if chamber == "U.S. House" else None
    role = "Senator" if chamber == "U.S. Senate" else TERRITORIES.get(state, "Representative")
    depiction = item.get("depiction") or {}
    photo = https_url(depiction.get("imageUrl"), PHOTO_HOSTS)
    return dict(
        id=bioguide,
        name=flip(item.get("name") or ""),
        sortName=(item.get("name") or "").strip(),
        chamber=chamber,
        state=state,
        district=district,
        role=role,
        party=PARTIES.get(item.get("partyName"), item.get("partyName") or "Party not listed"),
        since=min(years) if years else None,
        termEnds=term_end(chamber, classes.get(bioguide), congress),
        photo=photo,
        photoCredit=(strip_tags(depiction.get("attribution")) or "Credit not listed")
        if photo else None,
        source="https://bioguide.congress.gov/search/bio/" + bioguide,
    )


def president(path):
    """president.json is typed and checked by a person. Nothing is guessed."""
    data = json.loads(Path(path).read_text())
    reviewed(data, "president.json")
    source = https_url(data.get("source"), {"www.whitehouse.gov"})
    if not re.fullmatch(r"PRES-[0-9]{2}", data.get("id") or "") or not source:
        raise ValueError("president.json needs an id like PRES-47 and a whitehouse.gov source")
    photo = gov_url(data.get("photo"))
    return dict(
        id=data["id"], name=data["name"], sortName=data["sortName"], chamber="President",
        state="United States", district=None, role="President", party=data["party"],
        since=data["since"], termEnds=data["termEnds"], photo=photo,
        photoCredit=data.get("photoCredit") if photo else None, source=source, rank=0,
    )


def cabinet(path):
    """The Vice President and the 15 department heads, in order of succession.
    cabinet.json is typed and checked by a person, like president.json."""
    data = json.loads(Path(path).read_text())
    reviewed(data, "cabinet.json")
    rows = []
    for item in data.get("members") or []:
        source = gov_url(item.get("source"))
        if not re.fullmatch(r"CAB-[A-Z]+", item.get("id") or "") or not source:
            raise ValueError("Each cabinet member needs an id like CAB-STATE and a .gov source")
        if not item.get("name") or not item.get("role") or not isinstance(item.get("rank"), int):
            raise ValueError("Each cabinet member needs a name, a role and a whole-number rank")
        photo = gov_url(item.get("photo"))
        rows.append(dict(
            id=item["id"], name=item["name"], sortName=item.get("sortName") or item["name"],
            chamber="Cabinet", state="United States", district=None, role=item["role"],
            party=item.get("party") or "", since=item.get("since"), termEnds=item.get("termEnds"),
            photo=photo, photoCredit=(item.get("photoCredit") or "Credit not listed") if photo else None,
            source=source, rank=item["rank"],
        ))
    ranks = [row["rank"] for row in rows]
    ids = [row["id"] for row in rows]
    if len(set(ranks)) != len(ranks) or len(set(ids)) != len(ids) or len(rows) > 25:
        raise ValueError("cabinet.json has a repeated id or rank, or too many people")
    return sorted(rows, key=lambda row: row["rank"])


def normalize(items, classes, congress, chief, captured, executive=()):
    rows = {}
    for item in items:
        row = member(item, classes, congress)
        if row["id"] in rows and rows[row["id"]] != row:
            raise ValueError("Conflicting duplicate member")
        rows[row["id"]] = row
    members = sorted((r for r in rows.values() if r["chamber"] != "U.S. Senate" or r["id"] in classes), key=lambda row: row["sortName"])
    house = sum(row["chamber"] == "U.S. House" for row in members)
    senate = sum(row["chamber"] == "U.S. Senate" for row in members)
    if not house or not senate or house > 441 or senate > 100:
        raise ValueError("Unexpected member counts: House " + str(house) + ", Senate " + str(senate))
    members = ([chief] if chief else []) + list(executive) + members
    return dict(source="Congress.gov API v3 · member/congress/" + str(congress),
                congress=congress, captured=captured, members=members)


def fetch(url, key=None):
    headers = {"User-Agent": AGENT}
    if key:
        headers["X-Api-Key"] = key
    with urlopen(Request(url, headers=headers), timeout=30) as response:
        return response.read()


def fetch_members(congress, key):
    """Every current member, 250 per page. Returns the items and the raw pages."""
    items, pages, offset = [], [], 0
    while True:
        query = urlencode(dict(currentMember="true", limit=250, offset=offset, format="json"))
        payload = fetch(API + str(congress) + "?" + query, key)
        pages.append(payload)
        batch = json.loads(payload).get("members") or []
        items.extend(batch)
        if len(batch) < 250:
            return items, pages
        offset += 250


def fetch_classes():
    """Bioguide ID to Senate class, from the Senate's own contact list."""
    root = ET.fromstring(fetch(SENATE))
    return {m.findtext("bioguide_id"): m.findtext("class") for m in root.iter("member")}


def build(congress, president_path="president.json", cabinet_path="cabinet.json"):
    if not 100 <= congress <= 130:
        raise ValueError("Use a Congress number such as 119")
    key = os.environ["CONGRESS_API_KEY"]
    chief = president(president_path) if Path(president_path).exists() else None
    executive = cabinet(cabinet_path) if Path(cabinet_path).exists() else []
    items, pages = fetch_members(congress, key)
    classes = fetch_classes()
    stamp = dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")
    roster = normalize(items, classes, congress, chief, stamp, executive)
    raw = b"\n".join(pages)
    digest = hashlib.sha256(raw).hexdigest()
    archive = Path("snapshots")
    archive.mkdir(exist_ok=True)
    try:
        with (archive / ("roster-" + digest + ".json")).open("xb") as output:
            output.write(raw)
    except FileExistsError:
        pass
    roster["snapshot_id"] = digest
    out = Path("roster-" + str(congress) + ".json")
    with NamedTemporaryFile("w", dir=".", delete=False) as tmp:
        json.dump(roster, tmp, indent=2, ensure_ascii=False)
    Path(tmp.name).replace(out)
    counts = {}
    for row in roster["members"]:
        counts[row["chamber"]] = counts.get(row["chamber"], 0) + 1
    print(out, counts)


if __name__ == "__main__":
    try:
        build(int(sys.argv[1]))
    except HTTPError as error:
        hint = error.headers.get("Retry-After", "later") if error.headers else "later"
        if error.code == 429:
            sys.exit("Rate limit. Retry " + hint + ". Keep the saved roster.")
        sys.exit("HTTP " + str(error.code) + ". Keep the saved roster.")
    except (OSError, URLError, KeyError, ValueError, IndexError, ET.ParseError) as error:
        sys.exit("Roster failed (" + type(error).__name__ + ": " + str(error)
                 + "). Check the key, connection, Congress number, president.json and cabinet.json.")
