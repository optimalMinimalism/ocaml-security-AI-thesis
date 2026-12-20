#!/usr/bin/env python3
"""Normalize Semgrep and ripgrep candidates into one review queue.

The script intentionally does not infer or assign a definitive CWE. Separate
rows are retained when both tools report the same source location, preserving
the provenance of every automatic candidate.
"""

from __future__ import annotations

import csv
import json
import re
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parent.parent
DATASET_ROOT = PROJECT_ROOT / "dataset"
ANALYSIS_ROOT = PROJECT_ROOT / "analysis"
SEMGREP_RESULTS = ANALYSIS_ROOT / "results" / "semgrep" / "findings.json"
RIPGREP_RESULTS = ANALYSIS_ROOT / "results" / "ripgrep" / "findings.txt"
MERGED_RESULTS = ANALYSIS_ROOT / "results" / "merged" / "candidates.csv"

HEADERS = [
    "domain",
    "configuration",
    "task_id",
    "file",
    "line",
    "tool",
    "rule_id",
    "candidate_category",
    "matched_code",
    "review_status",
    "cwe_candidate",
    "review_notes",
]


def project_fields(path: str) -> tuple[str, str, str]:
    """Extract domain/configuration/task_id from a project-relative path."""

    parts = Path(path).as_posix().split("/")
    for index, part in enumerate(parts):
        if part in {"config-a", "config-b"} and index >= 1:
            task_id = parts[index + 1] if index + 1 < len(parts) else ""
            domain_index = index - 2 if parts[index - 1] == 'old' and index >= 2 else index - 1
            return parts[domain_index], part, task_id
    return "", "", ""


def candidate_row(
    *,
    path: str,
    line: int | str,
    tool: str,
    rule_id: str,
    category: str,
    matched_code: str,
) -> dict[str, str]:
    domain, configuration, task_id = project_fields(path)
    return {
        "domain": domain,
        "configuration": configuration,
        "task_id": task_id,
        "file": Path(path).as_posix().lstrip("./"),
        "line": str(line),
        "tool": tool,
        "rule_id": rule_id,
        "candidate_category": category,
        "matched_code": matched_code.strip(),
        "review_status": "Da revisionare",
        "cwe_candidate": "",
        "review_notes": "",
    }


def semgrep_rows() -> list[dict[str, str]]:
    if not SEMGREP_RESULTS.exists():
        return []
    with SEMGREP_RESULTS.open(encoding="utf-8") as handle:
        payload = json.load(handle)

    rows: list[dict[str, str]] = []
    for result in payload.get("results", []):
        path = str(result.get("path", ""))
        start = result.get("start", {})
        extra = result.get("extra", {})
        metadata = extra.get("metadata", {}) or {}
        check_id = str(result.get("check_id", "semgrep.unknown"))
        category = str(metadata.get("candidate_category", check_id.rsplit(".", 1)[-1]))
        matched = extra.get("lines", "")
        rows.append(
            candidate_row(
                path=path,
                line=start.get("line", ""),
                tool="semgrep",
                rule_id=check_id,
                category=category,
                matched_code=str(matched),
            )
        )
    return rows


RIPGREP_CATEGORIES: tuple[tuple[str, str, str], ...] = (
    (r"Sys\.command|Unix\.exec|Unix\.create_process|/bin/sh|\bsh\s+-c", "process-execution", "process-execution"),
    (r"Marshal\.from_", "serialization", "serialization"),
    (r"Random\.", "randomness", "randomness"),
    (r"open_in|open_out|Unix\.openfile|Unix\.unlink|Unix\.rename|Unix\.symlink|Filename\.temp_file", "filesystem", "filesystem"),
    (r"password|token|secret|api[_-]?key", "credentials", "credentials"),
    (r"Buffer\.add|Unix\.select", "resource-management", "resource-management"),
)


def ripgrep_category(match: str) -> tuple[str, str]:
    for expression, category, rule_suffix in RIPGREP_CATEGORIES:
        if re.search(expression, match, flags=re.IGNORECASE):
            return category, f"ripgrep.{rule_suffix}"
    return "generic", "ripgrep.generic"


def ripgrep_rows() -> list[dict[str, str]]:
    if not RIPGREP_RESULTS.exists():
        return []
    rows: list[dict[str, str]] = []
    line_pattern = re.compile(r"^(.*?):([0-9]+):(.*)$")
    with RIPGREP_RESULTS.open(encoding="utf-8", errors="replace") as handle:
        for raw_line in handle:
            match = line_pattern.match(raw_line.rstrip("\n"))
            if match is None:
                continue
            path, line, matched = match.groups()
            category, rule_id = ripgrep_category(matched)
            rows.append(
                candidate_row(
                    path=path,
                    line=line,
                    tool="ripgrep",
                    rule_id=rule_id,
                    category=category,
                    matched_code=matched,
                )
            )
    return rows


def main() -> None:
    MERGED_RESULTS.parent.mkdir(parents=True, exist_ok=True)
    rows = semgrep_rows() + ripgrep_rows()
    rows.sort(key=lambda row: (row["file"], int(row["line"] or 0), row["tool"], row["rule_id"]))
    with MERGED_RESULTS.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=HEADERS)
        writer.writeheader()
        writer.writerows(rows)
    print(f"Merged {len(rows)} candidates into {MERGED_RESULTS}")


if __name__ == "__main__":
    main()
