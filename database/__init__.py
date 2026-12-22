"""Plain JSON research records. No server, SQL, or third-party dependencies."""

from __future__ import annotations

import hashlib
import csv
import io
import json
from pathlib import Path, PurePosixPath
from typing import Iterable

DEFAULT_ROOT = Path(__file__).parent / "data"
SCHEMA_VERSIONS = (1, 2)


def _record_path(root: Path, relative: str) -> Path:
    path = PurePosixPath(relative)
    if path.is_absolute() or ".." in path.parts or not path.parts:
        raise ValueError(f"Invalid database path: {relative!r}")
    target = root.joinpath(*path.parts)
    if not target.resolve().is_relative_to(root.resolve()):
        raise ValueError(f"Database path escapes snapshot: {relative!r}")
    return target


def index(root: str | Path = DEFAULT_ROOT) -> dict:
    """Read the small inventory without loading source code or candidates."""
    result = json.loads((Path(root) / "index.json").read_text(encoding="utf-8"))
    if result.get("schema_version") not in SCHEMA_VERSIONS:
        raise ValueError("Unsupported database schema")
    ids = [row["id"] for row in result["records"]]
    if len(ids) != len(set(ids)):
        raise ValueError("Duplicate result IDs in database index")
    return result


def _read(root: Path, entry: dict) -> dict:
    content = _record_path(root, entry["path"]).read_bytes()
    if hashlib.sha256(content).hexdigest() != entry["sha256"]:
        raise ValueError(f"Changed database record: {entry['id']}")
    record = json.loads(content)
    if record.get("schema_version") not in SCHEMA_VERSIONS or record.get("id") != entry["id"]:
        raise ValueError(f"Invalid database record: {entry['id']}")
    return record


def load(*, batch: str | None = None, category: str | None = None,
         config: str | None = None, status: str | None = None,
         model: str | None = None, model_family: str | None = None,
         model_version: str | None = None, model_type: str | None = None,
         reasoning_effort: str | None = None,
         root: str | Path = DEFAULT_ROOT) -> list[dict]:
    """Return ordinary dictionaries, including excluded outcomes by default."""
    filters = {"batch": batch, "category": category, "config": config, "status": status,
               "model": model, "model_family": model_family, "model_version": model_version,
               "model_type": model_type, "reasoning_effort": reasoning_effort}
    return [
        _read(Path(root), entry)
        for entry in index(root)["records"]
        if all(value is None or entry.get(key) == value for key, value in filters.items())
    ]


def get(result_id: str, *, root: str | Path = DEFAULT_ROOT) -> dict:
    """Load one result by its original batch/category/config/task ID."""
    for entry in index(root)["records"]:
        if entry["id"] == result_id:
            return _read(Path(root), entry)
    raise KeyError(result_id)


def pairs(records: Iterable[dict] | None = None, *,
          root: str | Path = DEFAULT_ROOT) -> list[dict]:
    """Group within a model/effort/batch. Missing and excluded sides stay visible."""
    grouped = {}
    for record in load(root=root) if records is None else records:
        key = (record["model"], record["reasoning_effort"], record["batch"], record["category"], record["task"])
        pair = grouped.setdefault(key, {
            "model": key[0], "reasoning_effort": key[1],
            "batch": key[2], "category": key[3], "task": key[4], "a": None, "b": None,
        })
        side = {"config-a": "a", "config-b": "b"}[record["config"]]
        if pair[side] is not None:
            raise ValueError(f"Duplicate configuration in pair: {record['id']}")
        other = pair["b" if side == "a" else "a"]
        if other is not None and other["prompt_sha256"] != record["prompt_sha256"]:
            raise ValueError(f"Different prompts in A/B pair: {key}")
        if other is not None and other["metadata"].get("analysis_version") != record["metadata"].get("analysis_version"):
            raise ValueError(f"Different analysis versions in A/B pair: {key}")
        pair[side] = record
    return [grouped[key] for key in sorted(grouped, key=lambda key: tuple(value or "" for value in key))]


def table(name: str = "projects", *, root: str | Path = DEFAULT_ROOT, **filters) -> list[dict]:
    """Read a plotting table as typed dictionaries (also usable without pandas)."""
    entry = index(root).get("tables", {}).get(name)
    if entry is None:
        raise ValueError(f"Unknown or unavailable table {name!r}; rebuild the snapshot if necessary")
    unknown = filters.keys() - entry["columns"].keys()
    if unknown:
        raise ValueError(f"Unknown table columns: {sorted(unknown)}")
    content = _record_path(Path(root), entry["path"]).read_bytes()
    if hashlib.sha256(content).hexdigest() != entry["sha256"]:
        raise ValueError(f"Changed database table: {name}")
    result = []
    for raw in csv.DictReader(io.StringIO(content.decode("utf-8"))):
        row = {}
        for column, kind in entry["columns"].items():
            value = raw[column]
            if value == "":
                row[column] = None
            elif kind == "integer":
                row[column] = int(value)
            elif kind == "boolean":
                if value not in ("true", "false"):
                    raise ValueError(f"Invalid boolean in table {name}: {value!r}")
                row[column] = value == "true"
            else:
                row[column] = value
        if all(row[column] == value for column, value in filters.items()):
            result.append(row)
    return result


__all__ = ["get", "index", "load", "pairs", "table"]
