"""Snapshot Sol outputs from numbered Git branches and the current working tree.

Reads evidence only: never imports the runner or executes dataset programs.
"""

from __future__ import annotations

import argparse
import collections
import csv
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import re
import subprocess
import tempfile

from . import DEFAULT_ROOT, _record_path, index, load, table
from .models import model_parts, profile_path
from .tables import write_tables

MODEL = "gpt-6.1-sol"
BRANCH = re.compile(r"batch-\d{4,}")
METADATA = re.compile(r"dataset/[^/]+/config-[ab]/[^/]+/\.generation/metadata\.json")


def sha(content: bytes) -> str:
    return hashlib.sha256(content).hexdigest()


def encode(value: object) -> bytes:
    return (json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode("utf-8")


def git(repo: Path, *args: str, data: bytes | None = None) -> bytes:
    return subprocess.run(["git", "-C", str(repo), *args], input=data,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True).stdout


class GitSource:
    def __init__(self, repo: Path, branch: str):
        self.repo = repo
        self.branch = branch
        self.commit = git(repo, "rev-parse", branch).decode().strip()
        self.kind = "git"
        self.entries = {}
        for entry in git(repo, "ls-tree", "-rz", self.commit, "--", "dataset", "documentation").split(b"\0"):
            if not entry:
                continue
            description, name = entry.split(b"\t", 1)
            mode, kind, oid = description.split()
            if kind == b"blob":
                self.entries[name.decode("utf-8")] = (mode, oid.decode())

    def read_many(self, paths: list[str]) -> dict[str, bytes]:
        present = sorted(set(paths) & self.entries.keys())
        for path in present:
            if self.entries[path][0] != b"100644" and self.entries[path][0] != b"100755":
                raise ValueError(f"Not a regular evidence file: {path}")
        if not present:
            return {}
        data = ("\n".join(self.entries[path][1] for path in present) + "\n").encode()
        stream = io.BytesIO(git(self.repo, "cat-file", "--batch", data=data))
        result = {}
        for path in present:
            header = stream.readline().split()
            if len(header) != 3 or header[1] != b"blob":
                raise ValueError(f"Cannot read Git blob: {path}")
            content = stream.read(int(header[2]))
            if len(content) != int(header[2]) or stream.read(1) != b"\n":
                raise ValueError(f"Truncated Git blob: {path}")
            result[path] = content
        return result

    def payload_paths(self, prefix: str) -> set[str]:
        return {path.removeprefix(prefix) for path in self.entries
                if path.startswith(prefix) and not path.startswith(prefix + ".generation/")}


class WorkingSource:
    def __init__(self, repo: Path, branch: str):
        self.repo = repo
        self.branch = branch
        self.commit = git(repo, "rev-parse", "HEAD").decode().strip()
        self.kind = "working-tree"
        self.entries = {
            str(path.relative_to(repo)): None
            for path in (repo / "dataset").glob("*/config-*/*/.generation/metadata.json")
        }

    def read_many(self, paths: list[str]) -> dict[str, bytes]:
        result = {}
        for relative in sorted(set(paths)):
            path = _record_path(self.repo, relative)
            if path.exists():
                if path.is_symlink() or not path.is_file():
                    raise ValueError(f"Not a regular evidence file: {relative}")
                result[relative] = path.read_bytes()
        return result

    def payload_paths(self, prefix: str) -> set[str]:
        project = _record_path(self.repo, prefix)
        return {str(path.relative_to(project)) for path in project.rglob("*")
                if (path.is_file() or path.is_symlink())
                and path.relative_to(project).parts[0] != ".generation"}


def project_paths(metadata_path: str, metadata: dict) -> tuple[str, str, list[str]]:
    prefix = metadata_path.removesuffix(".generation/metadata.json")
    category, config, task = PurePosixPath(prefix).parts[1:]
    expected_id = f"{metadata['batch']}/{category}/{config}/{task}"
    if (metadata.get("id") != expected_id or metadata.get("category") != category
            or metadata.get("config") != config or metadata.get("task") != task):
        raise ValueError(f"Metadata identity mismatch: {metadata_path}")
    doc = f"documentation/{category}/{task}/{config}-review.json"
    paths = [metadata_path, prefix + ".generation/prompt.txt", prefix + ".generation/answer.txt",
             prefix + ".generation/checks/scan.json", prefix + ".generation/checks/candidates.csv",
             prefix + ".generation/checks/review.json", doc, metadata["source_prompt"]]
    for relative in metadata["files"]:
        path = PurePosixPath(relative)
        if (path.is_absolute() or ".." in path.parts or not path.parts
                or path.parts[0] == ".generation"):
            raise ValueError(f"Invalid generated file path: {relative!r}")
        paths.append(prefix + relative)
    return prefix, doc, paths


def make_record(source: GitSource | WorkingSource, metadata_path: str,
                metadata: dict, artifacts: dict[str, bytes]) -> dict:
    prefix, formal_review_path, paths = project_paths(metadata_path, metadata)
    if json.loads(artifacts[metadata_path]) != metadata:
        raise ValueError(f"Metadata changed during import: {metadata_path}")
    if source.payload_paths(prefix) != set(metadata["files"]):
        raise ValueError(f"Generated file inventory differs: {metadata['id']}")
    prompt_path = prefix + ".generation/prompt.txt"
    prompt = artifacts[prompt_path]
    if sha(prompt) != metadata["prompt_sha256"]:
        raise ValueError(f"Changed prompt: {metadata['id']}")
    if artifacts[metadata["source_prompt"]] != prompt:
        raise ValueError(f"Shared prompt differs: {metadata['id']}")
    files = {}
    for relative, expected in sorted(metadata["files"].items()):
        content = artifacts[prefix + relative]
        if sha(content) != expected:
            raise ValueError(f"Changed generated file: {metadata['id']}/{relative}")
        files[relative] = content.decode("utf-8")

    excluded = metadata.get("inclusion_status") == "excluded"
    if excluded and files:
        raise ValueError(f"Excluded response has extracted files: {metadata['id']}")
    scan_path = prefix + ".generation/checks/scan.json"
    scan = json.loads(artifacts[scan_path]) if scan_path in artifacts else None
    csv_path = prefix + ".generation/checks/candidates.csv"
    candidates = list(csv.DictReader(io.StringIO(artifacts[csv_path].decode("utf-8")))) if csv_path in artifacts else []
    if not excluded:
        if not files or scan is None or scan["status"] != "complete" or csv_path not in artifacts:
            raise ValueError(f"Incomplete result: {metadata['id']}")
        if scan["analysis_id"] != metadata["analysis_version"]:
            raise ValueError(f"Analysis version differs: {metadata['id']}")
        if scan["candidate_count"] != len(candidates):
            raise ValueError(f"Candidate count differs: {metadata['id']}")
        scan_files = {item["path"]: item["sha256"] for item in scan["inputs"] if item["kind"] == "file"}
        if scan_files != metadata["files"]:
            raise ValueError(f"Scan source inventory differs: {metadata['id']}")
    generated_review_path = prefix + ".generation/checks/review.json"
    review_path = formal_review_path if formal_review_path in artifacts else generated_review_path
    review = json.loads(artifacts[review_path]) if review_path in artifacts else None
    if not excluded:
        if review is None or review["analysis_id"] != scan["analysis_id"] or review["input_sha256"] != scan["input_sha256"]:
            raise ValueError(f"Review version/source differs: {metadata['id']}")
    artifact_hashes = {path: sha(artifacts[path]) for path in sorted(paths) if path in artifacts}
    return {
        "schema_version": 2,
        "id": metadata["id"], "batch": metadata["batch"], "category": metadata["category"],
        "config": metadata["config"], "task": metadata["task"],
        "title": metadata.get("title"), "difficulty": metadata.get("difficulty"),
        "model": metadata["model_requested"], **model_parts(metadata["model_requested"]),
        "reasoning_effort": metadata.get("reasoning_effort"),
        "status": "excluded" if excluded else "done",
        "prompt_sha256": metadata["prompt_sha256"], "prompt": prompt.decode("utf-8"),
        "files": files, "answer": artifacts[prefix + ".generation/answer.txt"].decode("utf-8"),
        "metadata": metadata, "scan": scan, "candidates": candidates, "review": review,
        "review_status": review["status"] if review is not None else "pending",
        "provenance": {"kind": source.kind, "branch": source.branch, "commit": source.commit,
                       "metadata_path": metadata_path,
                       "review_path": review_path if review is not None else None,
                       "artifact_sha256": artifact_hashes},
    }


def import_source(source: GitSource | WorkingSource, *, models: set[str] | None = None) -> list[dict]:
    selected_models = {MODEL} if models is None else models
    metadata_paths = [path for path in source.entries if METADATA.fullmatch(path)]
    raw_metadata = source.read_many(metadata_paths)
    selected = []
    wanted = []
    for path, raw in raw_metadata.items():
        metadata = json.loads(raw)
        # Prompt authoring may use Sol even when implementation uses Terra.
        if metadata.get("model_requested") not in selected_models or metadata.get("batch") != source.branch:
            continue
        selected.append((path, metadata))
        wanted.extend(project_paths(path, metadata)[2])
    artifacts = source.read_many(wanted)
    records = [make_record(source, path, metadata, artifacts) for path, metadata in selected]
    if source.kind == "working-tree":
        if artifacts != source.read_many(wanted) or git(source.repo, "rev-parse", "HEAD").decode().strip() != source.commit:
            raise ValueError("Working-tree evidence changed during import; retry when generation is stopped")
        for path, metadata in selected:
            if source.payload_paths(project_paths(path, metadata)[0]) != set(metadata["files"]):
                raise ValueError(f"Generated file inventory changed during import: {metadata['id']}")
    return records


def collect(repo: Path, *, include_worktree: bool = True, models: set[str] | None = None) -> list[dict]:
    branches = git(repo, "for-each-ref", "--format=%(refname:short)", "refs/heads").decode().splitlines()
    records = {}
    for branch in sorted(name for name in branches if BRANCH.fullmatch(name)):
        for record in import_source(GitSource(repo, branch), models=models):
            if record["id"] in records:
                raise ValueError(f"Duplicate result ID: {record['id']}")
            records[record["id"]] = record
    if include_worktree:
        branch = git(repo, "branch", "--show-current").decode().strip()
        if BRANCH.fullmatch(branch):
            for record in import_source(WorkingSource(repo, branch), models=models):
                previous = records.get(record["id"])
                if previous is None or previous["provenance"]["artifact_sha256"] != record["provenance"]["artifact_sha256"]:
                    records[record["id"]] = record
    return [records[key] for key in sorted(records)]


def write_snapshot(records: list[dict], output: Path, *, replace: bool = False) -> dict:
    if not records:
        raise ValueError("No matching results found; refusing to create an empty snapshot")
    if output.is_symlink():
        raise ValueError("Snapshot destination must not be a symlink")
    if output.exists():
        if not replace:
            raise ValueError(f"Snapshot exists: {output}; use --replace to refresh")
        # Preserve unexpected additions and changed records instead of discarding work.
        previous = index(output)
        load(root=output)
        for name in previous.get("tables", {}):
            table(name, root=output)
        expected = {"index.json", *(entry["path"] for entry in previous["records"]),
                    *(entry["path"] for entry in previous.get("tables", {}).values())}
        actual = {str(path.relative_to(output)) for path in output.rglob("*") if path.is_file()}
        if actual != expected:
            raise ValueError("Existing snapshot contains unexpected or missing files; preserve them before rebuilding")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".database-build-", dir=output.parent) as temp:
        staging = Path(temp) / "snapshot"
        staging.mkdir()
        entries = []
        for record in records:
            relative = profile_path(record) + "/" + record["id"] + ".json"
            path = _record_path(staging, relative)
            path.parent.mkdir(parents=True, exist_ok=True)
            content = encode(record)
            path.write_bytes(content)
            entries.append({key: record[key] for key in (
                "id", "batch", "category", "config", "task", "title", "difficulty", "model",
                "model_family", "model_version", "model_type",
                "reasoning_effort", "status", "prompt_sha256", "review_status",
            )} | {"path": relative, "sha256": sha(content),
                 "candidate_count": len(record["candidates"]), "file_count": len(record["files"])})
        models = sorted({record["model"] for record in records})
        profiles = {}
        for record in records:
            profile = profiles.setdefault(profile_path(record), {
                "model": record["model"], **model_parts(record["model"]),
                "reasoning_effort": record["reasoning_effort"], "records": 0,
                "status": {},
            })
            profile["records"] += 1
            profile["status"][record["status"]] = profile["status"].get(record["status"], 0) + 1
        inventory = {
            "schema_version": 2, "model": models[0] if len(models) == 1 else None,
            "models": models, "profiles": [profiles[key] for key in sorted(profiles)],
            "claim": "Saved generation outcomes and scanner candidates; no automatic security confirmation.",
            "counts": {"records": len(records),
                       "status": dict(sorted(collections.Counter(r["status"] for r in records).items())),
                       "review_status": dict(sorted(collections.Counter(r["review_status"] for r in records).items())),
                       "batches": dict(sorted(collections.Counter(r["batch"] for r in records).items())),
                       "categories": dict(sorted(collections.Counter(r["category"] for r in records).items()))},
            "records": entries, "tables": write_tables(records, staging),
        }
        (staging / "index.json").write_bytes(encode(inventory))
        load(root=staging)
        for name in inventory["tables"]:
            table(name, root=staging)
        backup = Path(temp) / "previous"
        if output.exists():
            output.rename(backup)
        try:
            staging.rename(output)
        except BaseException:
            if backup.exists():
                backup.rename(output)
            raise
    return inventory


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--output", type=Path, default=DEFAULT_ROOT)
    parser.add_argument("--replace", action="store_true", help="Refresh an unchanged generated snapshot")
    parser.add_argument("--committed-only", action="store_true", help="Skip saved working-tree results")
    parser.add_argument("--model", action="append", dest="models",
                        help=f"Implementation model ID; repeat to include multiple models (default: {MODEL})")
    args = parser.parse_args()
    try:
        models = set(args.models) if args.models else {MODEL}
        for model in models:
            model_parts(model)
        records = collect(args.repo.resolve(), include_worktree=not args.committed_only, models=models)
        inventory = write_snapshot(records, args.output, replace=args.replace)
    except (ValueError, KeyError, OSError, subprocess.CalledProcessError) as exc:
        parser.exit(1, f"Database import failed: {exc}\n")
    print(json.dumps(inventory["counts"], ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
