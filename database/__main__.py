"""Print the saved inventory: python3 -m database."""

import json

from . import index

data = index()
summary = {key: value for key, value in data.items() if key not in ("records", "tables")}
summary["tables"] = {name: {"path": entry["path"], "rows": entry["rows"]}
                     for name, entry in data.get("tables", {}).items()}
print(json.dumps(summary, indent=2, ensure_ascii=False))
