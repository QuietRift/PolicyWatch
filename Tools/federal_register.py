"""Build the Policy Watch Federal Register snapshot on your Mac (never in the app).
Usage: python3 federal_register.py
No key. Writes federal-register.json with the 20 newest documents, the same list the
Dashboard used to fetch live, so the app opens with real records and no internet.
"""
import datetime as dt
import json
import sys
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

API = "https://www.federalregister.gov/api/v1/documents.json"
AGENT = "PolicyWatchRegister/1.0"
COUNT = 20
FIELDS = ("document_number", "title", "type", "publication_date", "html_url", "pdf_url", "abstract")
HOME = "https://www.federalregister.gov/"


def fetch():
    query = urlencode(dict(order="newest", per_page=COUNT))
    request = Request(API + "?" + query, headers={"User-Agent": AGENT})
    with urlopen(request, timeout=30) as response:
        return json.loads(response.read())


def document(row):
    """Only the fields the app reads. A row with no number, title, type or Federal Register link is dropped."""
    if not all(row.get(name) for name in ("document_number", "title", "type", "publication_date")):
        return None
    if not str(row.get("html_url") or "").startswith(HOME):
        return None
    kept = {name: row.get(name) for name in FIELDS}
    if not str(kept["pdf_url"] or "").startswith("https://"):
        kept["pdf_url"] = None
    kept["agencies"] = [{"name": agency["name"]} for agency in row.get("agencies") or []
                        if agency.get("name")]
    return kept


def build(out="federal-register.json"):
    results = [row for row in map(document, fetch().get("results") or []) if row]
    if not results:
        raise ValueError("The Federal Register returned no documents")
    snapshot = dict(source="Federal Register API v1",
                    captured=dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                    results=results)
    with NamedTemporaryFile("w", dir=".", delete=False) as tmp:
        json.dump(snapshot, tmp, indent=1, ensure_ascii=False)
    Path(tmp.name).replace(out)
    print(out, len(results), "documents, newest", results[0]["publication_date"])


if __name__ == "__main__":
    try:
        build()
    except (HTTPError, URLError) as error:
        sys.exit("Could not reach the Federal Register: " + str(error))
