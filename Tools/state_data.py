"""Build the Policy Watch state legislature file on your Mac (never in the app).

Usage: python3 state_data.py Michigan            (the current session)
       python3 state_data.py Michigan 2025-2026  (a session you name)
Key: OPEN_STATES_API_KEY (free from open.pluralpolicy.com; it is not the api.data.gov key)
Sources: Open States API v3 /jurisdictions, /people and /bills. Open States collects these
records from each legislature's own website and links back to it.
Verify parameter and field names against https://docs.openstates.org/api-v3/
"""
import datetime as dt
import hashlib
import json
import os
import sys
import time
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, urlparse
from urllib.request import Request, urlopen

API = "https://v3.openstates.org/"
AGENT = "PolicyWatchState/1.0"
BILLS = 100
CHAMBERS = {"upper": "State Senate", "lower": "State House"}
PARTIES = {"Democratic": "Democratic Party", "Republican": "Republican Party"}
PAUSE = 7  # seconds between requests, to stay well under the free key's limit


def gov_link(text):
    """Only HTTPS links to a .gov site, such as legislature.mi.gov."""
    parts = urlparse(text or "")
    return text if parts.scheme == "https" and (parts.hostname or "").endswith(".gov") else None


def source_link(gov_candidates, fallback):
    """The legislature's own page when there is one, otherwise the Open States page."""
    for text in gov_candidates:
        if gov_link(text):
            return text
    parts = urlparse(fallback or "")
    if parts.scheme == "https" and parts.hostname == "openstates.org":
        return fallback
    return None


def current_session(sessions, today):
    """The newest regular session that has started. Special sessions are skipped."""
    started = [s for s in sessions
               if s.get("classification") == "primary"
               and (s.get("start_date") or "0000") <= today.isoformat()]
    if not started:
        raise ValueError("No regular session found. Name one, such as 2025-2026")
    return max(started, key=lambda s: (s.get("start_date") or "", s["identifier"]))["identifier"]


def sort_name(person):
    family, given = person.get("family_name"), person.get("given_name")
    if family:
        return family + (", " + given if given else "")
    words = (person.get("name") or "").split()
    return (words[-1] + ", " + " ".join(words[:-1])) if len(words) > 1 else person.get("name", "")


def legislator(person):
    """One Open States person in. One Policy Watch row out, or None if not a legislator."""
    role = person.get("current_role") or {}
    chamber = CHAMBERS.get(role.get("org_classification"))
    if not chamber or not person.get("id") or not person.get("name"):
        return None
    party = person.get("party") or "Party not listed"
    links = [link.get("url") for link in person.get("links") or []]
    return dict(
        id=person["id"],
        name=person["name"].strip(),
        sortName=sort_name(person),
        chamber=chamber,
        district=str(role.get("district") or "").strip() or "Not listed",
        party=PARTIES.get(party, party),
        photo=gov_link(person.get("image")),
        source=source_link(links, person.get("openstates_url")),
    )


def stage(text):
    """One of the app's stages, from the latest action. Plain rules, no judgment."""
    text = (text or "").lower()
    if any(word in text for word in ("approved by governor", "signed by governor", "assigned pa",
                                     "public act", "filed with secretary of state")):
        return "Enacted"
    if any(word in text for word in ("vetoed", "failed", "defeated")):
        return "Failed"
    if any(word in text for word in ("passed", "reported", "adopted", "presented to governor",
                                     "referred to second reading", "placed on third reading",
                                     "received in", "transmitted")):
        return "Pending"
    if "referred to committee" in text or "committee" in text:
        return "In committee"
    return "Introduced"


def bill(item):
    abstracts = [a.get("abstract") for a in item.get("abstracts") or [] if a.get("abstract")]
    primary = [s.get("name") for s in item.get("sponsorships") or [] if s.get("primary") and s.get("name")]
    return dict(
        id=item["id"],
        label=item["identifier"],
        title=" ".join((item.get("title") or item["identifier"]).split()),
        stage=stage(item.get("latest_action_description")),
        summary=" ".join(abstracts[0].split()) if abstracts else None,
        lastDay=(item.get("latest_action_date") or "")[:10] or None,
        lastAction=(item.get("latest_action_description") or "").strip() or None,
        introduced=(item.get("first_action_date") or "")[:10] or None,
        sponsor=primary[0] if primary else None,
        source=source_link([s.get("url") for s in item.get("sources") or []], item.get("openstates_url")),
    )


def fetch(path, key, params, raw):
    query = urlencode(params, doseq=True)
    request = Request(API + path + "?" + query, headers={"User-Agent": AGENT, "X-API-KEY": key})
    with urlopen(request, timeout=30) as response:
        payload = response.read()
    raw.append(payload)
    time.sleep(PAUSE)
    return json.loads(payload)


def pages(path, key, params, raw, limit=None):
    results, page = [], 1
    while True:
        data = fetch(path, key, dict(params, page=page), raw)
        results.extend(data.get("results") or [])
        if limit and len(results) >= limit:
            return results[:limit]
        if page >= (data.get("pagination") or {}).get("max_page", 1):
            return results
        page += 1


def unique(rows):
    """Each bill once, first copy kept. Open States pages shift while bills get new actions,
    so one bill can come back on two pages."""
    seen, kept = set(), []
    for row in rows:
        if row["id"] not in seen:
            seen.add(row["id"])
            kept.append(row)
    return kept


def build(jurisdiction, session=None):
    key = os.environ["OPEN_STATES_API_KEY"]
    raw = []
    if not session:
        states = pages("jurisdictions", key, dict(classification="state", per_page=52,
                                                    include="legislative_sessions"), raw)
        match = [j for j in states if j.get("name", "").lower() == jurisdiction.lower()]
        if not match:
            raise ValueError("No state named " + jurisdiction)
        session = current_session(match[0].get("legislative_sessions") or [], dt.date.today())
    people = pages("people", key, dict(jurisdiction=jurisdiction, per_page=50, include="links"), raw)
    legislators = sorted(filter(None, map(legislator, people)), key=lambda row: row["sortName"])
    items = pages("bills", key, dict(jurisdiction=jurisdiction, session=session, classification="bill",
                                     sort="latest_action_desc", per_page=20,
                                     include=["abstracts", "sponsorships", "sources"]), raw, BILLS)
    bills = unique([row for row in map(bill, items) if row["source"]])
    if not legislators or not bills:
        raise ValueError("Nothing found: " + str(len(legislators)) + " legislators, "
                         + str(len(bills)) + " bills")
    digest = hashlib.sha256(b"\n".join(raw)).hexdigest()
    archive = Path("snapshots")
    archive.mkdir(exist_ok=True)
    try:
        with (archive / ("state-" + digest + ".json")).open("xb") as output:
            output.write(b"\n".join(raw))
    except FileExistsError:
        pass
    result = dict(source="Open States API v3", jurisdiction=jurisdiction.title(), session=session,
                  captured=dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
                  snapshot_id=digest, legislators=legislators, bills=bills)
    out = Path("state-" + jurisdiction.lower().replace(" ", "-") + ".json")
    with NamedTemporaryFile("w", dir=".", delete=False) as tmp:
        json.dump(result, tmp, indent=1, ensure_ascii=False)
    Path(tmp.name).replace(out)
    counts = {}
    for row in legislators:
        counts[row["chamber"]] = counts.get(row["chamber"], 0) + 1
    print(out, "session", session, counts, "bills", len(bills))


if __name__ == "__main__":
    try:
        build(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
    except HTTPError as error:
        if error.code == 429:
            sys.exit("Rate limit. Wait and run it again later. Keep the saved file.")
        sys.exit("Open States HTTP " + str(error.code) + ". Check the key. Keep the saved file.")
    except (OSError, URLError, KeyError, ValueError, IndexError) as error:
        sys.exit("State data failed (" + type(error).__name__ + ": " + str(error)
                 + "). Check the key, the state name and the session.")
