"""Shows what is stored in the Early Detection database (read only)."""
import json
import os
import sqlite3

DB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mindsense_local.db")

if not os.path.exists(DB):
    print("No database file yet:", os.path.abspath(DB))
    raise SystemExit(0)

conn = sqlite3.connect(DB)
print("Database file:", os.path.abspath(DB))
print()
print("Stored documents by collection:")
for path, count in conn.execute(
    "SELECT collection_path, COUNT(*) FROM documents GROUP BY collection_path"
):
    print(f"  {path}: {count}")

print()
print("Latest saved check-in:")
row = conn.execute(
    "SELECT data FROM documents WHERE collection_path LIKE '%/health_metrics' "
    "ORDER BY seq DESC LIMIT 1"
).fetchone()
if row:
    for key, value in json.loads(row[0]).items():
        print(f"  {key}: {value}")
else:
    print("  none yet")
conn.close()