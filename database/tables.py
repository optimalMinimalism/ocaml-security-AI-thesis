"""Plotting tables keep scanner measurements separate from scientific judgments."""

import collections
import csv
import hashlib
import io
from pathlib import Path

from . import pairs
from .models import model_parts


DIMENSIONS = {key: "string" for key in (
    "model", "model_family", "model_version", "model_type", "reasoning_effort",
    "batch", "category", "task", "prompt_sha256", "analysis_id",
)}
PROJECT_COLUMNS = DIMENSIONS | {key: "string" for key in (
    "id", "config", "generator", "title", "difficulty", "status", "review_status",
    "scan_status", "provenance_kind", "source_commit",
)} | {key: "integer" for key in (
    "source_file_count", "ocaml_line_count", "candidate_rows", "candidate_hotspots",
)} | {"scan_complete": "boolean", "all_files_read": "boolean"}
FAMILY_COLUMNS = DIMENSIONS | {key: "string" for key in (
    "id", "config", "status", "review_status", "family", "family_review_outcome",
)} | {"scan_complete": "boolean", "candidate_rows": "integer", "candidate_hotspots": "integer"}
PAIR_COLUMNS = DIMENSIONS | {key: "string" for key in (
    "a_id", "b_id", "a_status", "b_status", "a_review_status", "b_review_status",
)} | {key: "integer" for key in (
    "a_candidate_rows", "b_candidate_rows", "a_candidate_hotspots", "b_candidate_hotspots",
    "candidate_hotspots_difference_b_minus_a",
)} | {"both_present": "boolean", "both_scanned": "boolean", "both_implementations": "boolean"}


def project_row(record: dict) -> dict:
    scan = record["scan"]
    scanned = scan is not None and scan["status"] == "complete"
    review = record["review"]
    return {
        **{key: record.get(key) for key in PROJECT_COLUMNS if key in record},
        **model_parts(record["model"]),
        "generator": record["metadata"].get("generator"),
        "analysis_id": record["metadata"].get("analysis_version"),
        "scan_status": scan["status"] if scan else None, "scan_complete": scanned,
        "all_files_read": review.get("all_files_read") if review else None,
        "source_file_count": len(record["files"]),
        "ocaml_line_count": sum(len(code.splitlines()) for name, code in record["files"].items()
                                if name.endswith((".ml", ".mli"))) if record["status"] == "done" else None,
        "candidate_rows": len(record["candidates"]) if scanned else None,
        "candidate_hotspots": len({(row["file"], int(row["line"]), row["family"])
                                   for row in record["candidates"]}) if scanned else None,
        "provenance_kind": record["provenance"]["kind"],
        "source_commit": record["provenance"]["commit"],
    }


def rows(records: list[dict]) -> dict[str, list[dict]]:
    projects = [project_row(record) for record in records]
    by_id = {row["id"]: row for row in projects}
    # Use each analysis version's review matrix, including zero-hit families.
    universe = collections.defaultdict(set)
    for record in records:
        analysis_id = record["metadata"].get("analysis_version")
        universe[analysis_id].update(row["family"] for row in record["candidates"])
        universe[analysis_id].update(row["id"] for row in (record["review"] or {}).get("families", []))
    families = []
    for record in records:
        project = by_id[record["id"]]
        counts = collections.Counter(row["family"] for row in record["candidates"])
        hotspots = collections.defaultdict(set)
        for candidate in record["candidates"]:
            hotspots[candidate["family"]].add((candidate["file"], int(candidate["line"])))
        outcomes = {row["id"]: row["outcome"] for row in (record["review"] or {}).get("families", [])}
        for family in sorted(universe[project["analysis_id"]]):
            families.append({
                **{key: project[key] for key in FAMILY_COLUMNS if key in project},
                "family": family, "family_review_outcome": outcomes.get(family),
                "candidate_rows": counts[family] if project["scan_complete"] else None,
                "candidate_hotspots": len(hotspots[family]) if project["scan_complete"] else None,
            })
    pair_rows = []
    for pair in pairs(records):
        a = by_id[pair["a"]["id"]] if pair["a"] is not None else None
        b = by_id[pair["b"]["id"]] if pair["b"] is not None else None
        sample = a if a is not None else b
        both_scanned = a is not None and b is not None and a["scan_complete"] and b["scan_complete"]
        row = {key: sample[key] for key in DIMENSIONS}
        row.update({"both_present": a is not None and b is not None, "both_scanned": both_scanned,
                    "both_implementations": a is not None and b is not None and a["status"] == b["status"] == "done",
                    "candidate_hotspots_difference_b_minus_a": b["candidate_hotspots"] - a["candidate_hotspots"] if both_scanned else None})
        for side, project in (("a", a), ("b", b)):
            for key in ("id", "status", "review_status", "candidate_rows", "candidate_hotspots"):
                row[f"{side}_{key}"] = project[key] if project is not None else None
        pair_rows.append(row)
    return {"projects": projects, "families": families, "pairs": pair_rows}


def write_tables(records: list[dict], root: Path) -> dict:
    tables = rows(records)
    result = {}
    for name, columns in (("projects", PROJECT_COLUMNS), ("families", FAMILY_COLUMNS), ("pairs", PAIR_COLUMNS)):
        stream = io.StringIO(newline="")
        writer = csv.DictWriter(stream, fieldnames=list(columns), lineterminator="\n")
        writer.writeheader()
        for row in tables[name]:
            writer.writerow({key: ("true" if value else "false") if isinstance(value, bool) else value
                             for key, value in row.items()})
        content = stream.getvalue().encode("utf-8")
        path = root / "tables" / f"{name}.csv"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)
        result[name] = {"path": f"tables/{name}.csv", "sha256": hashlib.sha256(content).hexdigest(),
                        "rows": len(tables[name]), "columns": columns}
    return result
