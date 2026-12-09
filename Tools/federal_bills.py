"""Build the Policy Watch federal bill file on your Mac (never in the app).

Usage: python3 federal_bills.py 119
Key: CONGRESS_API_KEY (your api.data.gov key, 5,000 requests an hour)
Which bills: every bill that had a roll call in votes-<congress>.json (Phase 17), plus the
150 bills and joint resolutions with the most recent activity.
Sources: Congress.gov API v3 /bill, /bill/{congress}/{type}/{number}, its /titles and /summaries.
Verify field names against https://github.com/LibraryOfCongress/api.congress.gov
"""
import datetime as dt
import hashlib
import html
import json
import os
import re
import sys
import time
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

API = "https://api.congress.gov/v3/bill/"
AGENT = "PolicyWatchBills/1.0"
RECENT = 150
# Congress.gov type, label and web address part, in the order a label is tried.
TYPES = [("hconres", "H.Con.Res.", "house-concurrent-resolution"),
         ("hjres", "H.J.Res.", "house-joint-resolution"),
         ("hres", "H.Res.", "house-resolution"),
         ("hr", "H.R.", "house-bill"),
         ("sconres", "S.Con.Res.", "senate-concurrent-resolution"),
         ("sjres", "S.J.Res.", "senate-joint-resolution"),
         ("sres", "S.Res.", "senate-resolution"),
         ("s", "S.", "senate-bill")]
LAWMAKING = {"hr", "s", "hjres", "sjres"}
SHORT_TITLES = ["Short Title(s) as Enacted", "Short Title(s) as Passed House",
                "Short Title(s) as Passed Senate", "Short Title(s) as Reported to House",
                "Short Title(s) as Reported to Senate", "Short Title(s) as Introduced"]


def parse_label(text):
    """'H.R. 1049', 'HR 1049' or 'H R 1049' read ('hr', 1049). Nominations read None."""
    squeezed = re.sub(r"[\s.]", "", text or "").lower()
    for kind, _, _ in TYPES:
        if squeezed.startswith(kind) and squeezed[len(kind):].isdigit():
            return kind, int(squeezed[len(kind):])
    return None


def label(kind, number):
    return next(text for k, text, _ in TYPES if k == kind) + " " + str(number)


def web_url(congress, kind, number):
    part = next(path for k, _, path in TYPES if k == kind)
    ordinal = "th" if 10 <= congress % 100 <= 20 else {1: "st", 2: "nd", 3: "rd"}.get(congress % 10, "th")
    return ("https://www.congress.gov/bill/" + str(congress) + ordinal + "-congress/" + part + "/"
            + str(number))


def stage(action_text, laws):
    """One of the app's stages, from the latest action. Plain rules, no judgment."""
    text = (action_text or "").lower()
    if laws or "became public law" in text or "became private law" in text:
        return "Enacted"
    if any(word in text for word in ("failed", "vetoed", "pocket veto", "motion to proceed rejected")):
        return "Failed"
    if any(word in text for word in ("passed", "agreed to", "received in the", "resolving differences",
                                     "presented to president", "cleared for white house",
                                     "placed on the union calendar", "placed on senate legislative calendar",
                                     "reported", "ordered to be reported")):
        return "Pending"
    if "referred to" in text or "committee" in text or "subcommittee" in text:
        return "In committee"
    return "Introduced"


def plain_text(markup, limit=700):
    """CRS summaries come as HTML. Tags out, entities decoded, cut at a sentence."""
    text = " ".join(html.unescape(re.sub(r"<[^>]+>", " ", markup or "")).split())
    if len(text) <= limit:
        return text
    cut = text[:limit]
    end = cut.rfind(". ")
    return (cut[:end + 1] if end > limit // 2 else cut.rsplit(" ", 1)[0] + "…")


def short_title(titles):
    for kind in SHORT_TITLES:
        for item in titles:
            if item.get("titleType") == kind and item.get("title"):
                return item["title"].strip()
    return None


def sponsor_line(sponsors):
    if not sponsors:
        return None, None
    first = sponsors[0]
    return (first.get("fullName") or "").strip() or None, first.get("bioguideId")


def bill_row(congress, kind, number, detail, titles, summaries):
    bill = detail["bill"]
    latest = bill.get("latestAction") or {}
    newest = max(summaries, key=lambda s: s.get("updateDate") or "", default=None)
    sponsor, sponsor_id = sponsor_line(bill.get("sponsors"))
    return dict(
        id="us-" + str(congress) + "-" + kind + "-" + str(number),
        label=label(kind, number),
        title=(bill.get("title") or label(kind, number)).strip(),
        shortTitle=short_title(titles),
        stage=stage(latest.get("text"), bill.get("laws")),
        summary=plain_text(newest.get("text")) if newest else None,
        lastDay=latest.get("actionDate"),
        lastAction=(latest.get("text") or "").strip() or None,
        introduced=bill.get("introducedDate"),
        sponsor=sponsor,
        sponsorId=sponsor_id,
        policyArea=(bill.get("policyArea") or {}).get("name"),
        source=web_url(congress, kind, number),
    )


def fetch(path, key, **params):
    query = urlencode(dict(params, format="json"))
    request = Request(API + path + "?" + query, headers={"User-Agent": AGENT, "X-Api-Key": key})
    with urlopen(request, timeout=30) as response:
        payload = response.read()
    time.sleep(0.3)
    return payload


def voted_bills(congress):
    path = Path("votes-" + str(congress) + ".json")
    if not path.exists():
        return set()
    data = json.loads(path.read_text())
    found = set()
    for chamber in ("house", "senate"):
        for vote in data[chamber]["votes"]:
            parsed = parse_label(vote["bill"])
            if parsed:
                found.add(parsed)
    return found


def recent_bills(congress, key, raw):
    payload = fetch(str(congress), key, sort="updateDate desc", limit=250)
    raw.append(payload)
    found = []
    for item in json.loads(payload).get("bills") or []:
        kind = (item.get("type") or "").lower()
        if kind in LAWMAKING and (item.get("latestAction") or {}).get("text"):
            found.append((kind, int(item["number"])))
    return found[:RECENT]


def build(congress):
    if not 100 <= congress <= 130:
        raise ValueError("Use a Congress number such as 119")
    key = os.environ["CONGRESS_API_KEY"]
    raw = []
    wanted = sorted(voted_bills(congress) | set(recent_bills(congress, key, raw)))
    print("Downloading", len(wanted), "bills (3 requests each)…")
    rows = []
    for kind, number in wanted:
        path = str(congress) + "/" + kind + "/" + str(number)
        detail = fetch(path, key)
        titles = fetch(path + "/titles", key, limit=250)
        summaries = fetch(path + "/summaries", key, limit=250)
        raw += [detail, titles, summaries]
        rows.append(bill_row(congress, kind, number, json.loads(detail),
                             json.loads(titles).get("titles") or [],
                             json.loads(summaries).get("summaries") or []))
    rows.sort(key=lambda row: (row["lastDay"] or "", row["id"]), reverse=True)
    digest = hashlib.sha256(b"\n".join(raw)).hexdigest()
    archive = Path("snapshots")
    archive.mkdir(exist_ok=True)
    try:
        with (archive / ("bills-" + digest + ".json")).open("xb") as output:
            output.write(b"\n".join(raw))
    except FileExistsError:
        pass
    result = dict(source="Congress.gov API v3 · bill", congress=congress,
                  captured=dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
                  snapshot_id=digest, bills=rows)
    out = Path("bills-" + str(congress) + ".json")
    with NamedTemporaryFile("w", dir=".", delete=False) as tmp:
        json.dump(result, tmp, indent=1, ensure_ascii=False)
    Path(tmp.name).replace(out)
    counts = {}
    for row in rows:
        counts[row["stage"]] = counts.get(row["stage"], 0) + 1
    print(out, len(rows), "bills", counts)


if __name__ == "__main__":
    try:
        build(int(sys.argv[1]))
    except HTTPError as error:
        if error.code == 429:
            sys.exit("Rate limit. Wait an hour and run it again. Keep the saved file.")
        sys.exit("HTTP " + str(error.code) + ". Check the key. Keep the saved file.")
    except (OSError, URLError, KeyError, ValueError, IndexError) as error:
        sys.exit("Bills failed (" + type(error).__name__ + ": " + str(error)
                 + "). Check the key, the connection and the Congress number.")
