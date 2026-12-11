#!/bin/bash
# Phase 22: rebuild every bundled data file, test it, and copy it into the app.
# Run in Terminal from the Tools folder:  ./refresh_snapshot.sh
# Keys come only from this Terminal session (export ...). Never put them in a file here.
set -euo pipefail
cd "$(dirname "$0")"

CONGRESS=119   # change to 120 after January 3, 2027
CYCLE=2026
STATE=Michigan
RESOURCES="../Policy Watch/Resources"

: "${CONGRESS_API_KEY:?Run: export CONGRESS_API_KEY=your_api.data.gov_key}"
: "${OPEN_STATES_API_KEY:?Run: export OPEN_STATES_API_KEY=your_open_states_key}"

echo "== Tool tests"
python3 -m unittest discover -p "test_*.py"

echo "== Downloading (roll calls and campaign finance take the longest)"
python3 congress_roster.py "$CONGRESS"
python3 roll_calls.py "$CONGRESS"
python3 fec_totals.py "$CYCLE" "roster-$CONGRESS.json"
python3 federal_bills.py "$CONGRESS"
python3 state_data.py "$STATE"
python3 federal_register.py

STATE_FILE="state-$(echo "$STATE" | tr '[:upper:] ' '[:lower:]-').json"
FILES=("roster-$CONGRESS.json" "votes-$CONGRESS.json" "money-$CYCLE.json"
       "bills-$CONGRESS.json" "$STATE_FILE" "federal-register.json")

echo "== Checking"
python3 - "${FILES[@]}" <<'PY'
import json, sys
bad = False
for name in sys.argv[1:]:
    data = json.load(open(name))
    rows = {key: value for key, value in data.items() if isinstance(value, list)}
    for key, value in rows.items():
        ids = [row.get("id") or row.get("document_number") for row in value if isinstance(row, dict)]
        ids = [i for i in ids if i]
        if len(ids) != len(set(ids)):
            print("  REPEATED IDS in", name, key)
            bad = True
        if not value:
            print("  EMPTY", name, key)
            bad = True
    summary = ", ".join(str(len(v)) + " " + k for k, v in rows.items())
    print(" ", name, "|", data.get("captured", "no date"), "|", summary)
sys.exit(1 if bad else 0)
PY

echo "== Copying into the app"
for file in "${FILES[@]}"; do
    cp "$file" "$RESOURCES/$file"
done
echo "Done. In Xcode: Product > Clean Build Folder, then run."
