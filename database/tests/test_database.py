"""Exercise import provenance, exclusions, pairing and protection against data loss."""

import copy
import csv
import json
from pathlib import Path
import subprocess
import tempfile
import unittest

from database import get, index, load, pairs, table
from database.build import MODEL, collect, sha, write_snapshot
from database.models import model_parts


class DatabaseTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.repo = self.root / "repo"
        self.repo.mkdir()
        self.output = self.root / "snapshot"
        self.git("init", "-q", "-b", "batch-0001")
        self.add_project("config-a", "001")
        self.add_project("config-b", "001")
        self.add_project("config-a", "002", model="gpt-6.1-terra")
        self.add_project("config-b", "003", excluded=True)
        self.git("add", ".")
        self.git("-c", "user.name=Database test", "-c", "user.email=test@example.invalid",
                 "commit", "-qm", "Fixture corpus")

    def git(self, *args):
        return subprocess.run(["git", "-C", str(self.repo), *args], check=True,
                              capture_output=True, text=True).stdout.strip()

    def add_project(self, config, task, *, model=MODEL, excluded=False):
        project = self.repo / "dataset/example" / config / task
        generation = project / ".generation"
        generation.mkdir(parents=True)
        source = b"let answer = 42\n"
        prompt = b"Implement an OCaml example.\n"
        shared = self.repo / "dataset/example/prompts" / (task + ".txt")
        shared.parent.mkdir(exist_ok=True)
        shared.write_bytes(prompt)
        (generation / "prompt.txt").write_bytes(prompt)
        (generation / "answer.txt").write_text("original excluded response" if excluded else "original answer", encoding="utf-8")
        metadata = {
            "id": f"batch-0001/example/{config}/{task}", "batch": "batch-0001",
            "category": "example", "config": config, "task": task,
            "model_requested": model, "authoring": {"model": MODEL},
            "reasoning_effort": "medium", "analysis_version": "test-analysis",
            "source_prompt": str(shared.relative_to(self.repo)), "prompt_sha256": sha(prompt),
            "files": {} if excluded else {"main.ml": sha(source)},
            "inclusion_status": "excluded" if excluded else "included",
        }
        (generation / "metadata.json").write_text(json.dumps(metadata), encoding="utf-8")
        if not excluded:
            (project / "main.ml").write_bytes(source)
            checks = generation / "checks"
            checks.mkdir()
            scan = {"status": "complete", "analysis_id": "test-analysis", "input_sha256": "source-set",
                    "candidate_count": 2,
                    "inputs": [{"path": "main.ml", "kind": "file", "sha256": sha(source)}]}
            (checks / "scan.json").write_text(json.dumps(scan), encoding="utf-8")
            review = {"status": "pending", "all_files_read": False, "analysis_id": "test-analysis",
                      "input_sha256": "source-set", "issues": []}
            (checks / "review.json").write_text(json.dumps(review), encoding="utf-8")
            with (checks / "candidates.csv").open("w", newline="", encoding="utf-8") as stream:
                writer = csv.DictWriter(stream, fieldnames=["file", "line", "family", "tool", "review_status", "cwe_confirmed"])
                writer.writeheader()
                for tool in ("semgrep", "ripgrep"):
                    writer.writerow({"file": "main.ml", "line": 1, "family": "numeric", "tool": tool,
                                     "review_status": "pending", "cwe_confirmed": ""})
        return project

    def test_import_selects_implementation_model_and_preserves_original_evidence(self):
        records = collect(self.repo)
        self.assertEqual(len(records), 3)  # Terra's Sol-authored prompt is not a Sol implementation.
        self.assertTrue(all(record["model"] == MODEL for record in records))
        done = next(record for record in records if record["status"] == "done")
        self.assertEqual(done["files"], {"main.ml": "let answer = 42\n"})
        self.assertEqual(done["prompt"], "Implement an OCaml example.\n")
        self.assertEqual(len(done["candidates"]), 2)  # Keep both tools' original observations.
        self.assertTrue(all(row["cwe_confirmed"] == "" for row in done["candidates"]))
        self.assertEqual(done["review_status"], "pending")
        self.assertFalse(done["review"]["all_files_read"])
        self.assertEqual(done["provenance"]["kind"], "git")
        self.assertEqual(done["provenance"]["commit"], self.git("rev-parse", "HEAD"))
        excluded = next(record for record in records if record["status"] == "excluded")
        self.assertEqual(excluded["answer"], "original excluded response")
        self.assertEqual(excluded["files"], {})
        self.assertIsNone(excluded["scan"])
        self.assertEqual(excluded["review_status"], "pending")

    def test_inherited_branch_records_are_not_counted_twice(self):
        self.git("checkout", "-qb", "batch-0002")
        self.assertEqual(len(collect(self.repo)), 3)

    def test_detached_checkout_still_reads_numbered_branches(self):
        self.git("checkout", "--detach", "-q")
        self.assertEqual(len(collect(self.repo)), 3)

    def test_new_saved_worktree_result_is_explicit_and_committed_only_skips_it(self):
        self.add_project("config-a", "004")
        records = collect(self.repo)
        new = next(record for record in records if record["task"] == "004")
        self.assertEqual(new["provenance"]["kind"], "working-tree")
        self.assertEqual(len(collect(self.repo, include_worktree=False)), 3)
        write_snapshot(records, self.output)
        pair = next(pair for pair in pairs(root=self.output) if pair["task"] == "004")
        self.assertIsNone(pair["b"])

    def test_changed_source_fails_without_modifying_existing_snapshot(self):
        write_snapshot(collect(self.repo), self.output)
        previous = (self.output / "index.json").read_bytes()
        (self.repo / "dataset/example/config-a/001/main.ml").write_text("changed", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Changed generated file"):
            collect(self.repo)
        self.assertEqual((self.output / "index.json").read_bytes(), previous)

    def test_changed_prompt_or_analysis_inventory_is_rejected(self):
        prompt = self.repo / "dataset/example/config-a/001/.generation/prompt.txt"
        prompt.write_text("different prompt", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Changed prompt"):
            collect(self.repo)
        self.git("checkout", "--", str(prompt.relative_to(self.repo)))
        scan_path = self.repo / "dataset/example/config-a/001/.generation/checks/scan.json"
        scan = json.loads(scan_path.read_text())
        scan["inputs"][0]["sha256"] = "wrong-source"
        scan_path.write_text(json.dumps(scan), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Scan source inventory differs"):
            collect(self.repo)

    def test_unrecorded_source_file_is_rejected(self):
        (self.repo / "dataset/example/config-a/001/extra.ml").write_text("let extra = 1\n", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Generated file inventory differs"):
            collect(self.repo)

    def test_formal_review_is_preserved_and_must_match_source_version(self):
        review_path = self.repo / "documentation/example/001/config-a-review.json"
        review_path.parent.mkdir(parents=True)
        review = {"status": "pending", "all_files_read": False, "analysis_id": "test-analysis",
                  "input_sha256": "source-set", "issues": [], "notes": "Owner feedback awaits full review."}
        review_path.write_text(json.dumps(review), encoding="utf-8")
        record = next(record for record in collect(self.repo) if record["id"] == "batch-0001/example/config-a/001")
        self.assertEqual(record["review"], review)
        self.assertEqual(record["provenance"]["review_path"], "documentation/example/001/config-a-review.json")
        review["input_sha256"] = "other-source"
        review_path.write_text(json.dumps(review), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Review version/source differs"):
            collect(self.repo)

    def test_load_get_filters_and_pairs_keep_excluded_and_incomplete_sides(self):
        write_snapshot(collect(self.repo), self.output)
        self.assertEqual(index(self.output)["counts"]["status"], {"done": 2, "excluded": 1})
        self.assertEqual(len(load(status="done", root=self.output)), 2)
        self.assertEqual(len(load(config="config-a", root=self.output)), 1)
        self.assertEqual(get("batch-0001/example/config-a/001", root=self.output)["task"], "001")
        with self.assertRaises(KeyError):
            get("missing", root=self.output)
        grouped = pairs(root=self.output)
        self.assertEqual(len(grouped), 2)
        self.assertIsNotNone(grouped[0]["a"])
        self.assertIsNotNone(grouped[0]["b"])
        self.assertIsNone(grouped[1]["a"])
        self.assertEqual(grouped[1]["b"]["status"], "excluded")
        changed = copy.deepcopy(load(status="done", root=self.output))
        changed[0]["prompt_sha256"] = "different"
        with self.assertRaisesRegex(ValueError, "Different prompts"):
            pairs(changed)

    def test_snapshot_is_reproducible_and_refresh_preserves_added_notes(self):
        records = collect(self.repo)
        write_snapshot(records, self.output)
        previous = (self.output / "index.json").read_bytes()
        with self.assertRaisesRegex(ValueError, "Snapshot exists"):
            write_snapshot(records, self.output)
        write_snapshot(records, self.output, replace=True)
        self.assertEqual((self.output / "index.json").read_bytes(), previous)
        note = self.output / "notes.md"
        note.write_text("Keep my review notes.", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "unexpected or missing files"):
            write_snapshot(records, self.output, replace=True)
        self.assertEqual(note.read_text(), "Keep my review notes.")

    def test_changed_record_is_detected_and_never_overwritten_on_refresh(self):
        records = collect(self.repo)
        write_snapshot(records, self.output)
        entry = index(self.output)["records"][0]
        path = self.output / entry["path"]
        path.write_text("{}", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Changed database record"):
            load(root=self.output)
        with self.assertRaisesRegex(ValueError, "Changed database record"):
            write_snapshot(records, self.output, replace=True)
        self.assertEqual(path.read_text(), "{}")

    def test_model_dimensions_versions_and_optional_type_remain_explicit(self):
        self.assertEqual(model_parts("gpt-6.10-sol"), {
            "model_family": "gpt", "model_version": "6.10", "model_type": "sol",
        })
        self.assertEqual(model_parts("gpt-6.1")["model_type"], None)
        self.add_project("config-a", "004", model="gpt-6.2-sol")
        bare = self.add_project("config-b", "005", model="gpt-6.1")
        path = bare / ".generation/metadata.json"
        metadata = json.loads(path.read_text())
        metadata.pop("reasoning_effort")
        path.write_text(json.dumps(metadata), encoding="utf-8")
        records = collect(self.repo, models={MODEL, "gpt-6.2-sol", "gpt-6.1"})
        write_snapshot(records, self.output)
        self.assertEqual(len(index(self.output)["profiles"]), 3)
        self.assertEqual(len(load(model_version="6.2", model_type="sol", reasoning_effort="medium", root=self.output)), 1)
        self.assertTrue((self.output / "gpt/6.2/sol/medium/batch-0001/example/config-a/004.json").exists())
        self.assertTrue((self.output / "gpt/6.1/_none/_unspecified/batch-0001/example/config-b/005.json").exists())
        optional = table(model="gpt-6.1", root=self.output)[0]
        self.assertIsNone(optional["model_type"])
        self.assertIsNone(optional["reasoning_effort"])

    def test_pairs_never_combine_different_models_or_reasoning_efforts(self):
        records = collect(self.repo)
        b = next(record for record in records if record["config"] == "config-b" and record["task"] == "001")
        b["reasoning_effort"] = "low"
        self.assertEqual(len(pairs(records)), 3)
        b["reasoning_effort"] = "medium"
        b["model"] = "gpt-6.2-sol"
        self.assertEqual(len(pairs(records)), 3)

    def test_pairing_refuses_different_analysis_versions(self):
        records = collect(self.repo)
        b = next(record for record in records if record["config"] == "config-b" and record["task"] == "001")
        b["metadata"]["analysis_version"] = "other-analysis"
        with self.assertRaisesRegex(ValueError, "Different analysis versions"):
            pairs(records)

    def test_plotting_tables_have_typed_values_zero_hit_denominators_and_missing_exclusions(self):
        records = collect(self.repo)
        for record in records:
            if record["review"]:
                record["review"]["families"] = [{"id": "numeric", "outcome": "pending"},
                                               {"id": "paths", "outcome": "pending"}]
        write_snapshot(records, self.output)
        projects = table("projects", root=self.output)
        self.assertEqual(len(projects), 3)
        done = next(row for row in projects if row["status"] == "done")
        excluded = next(row for row in projects if row["status"] == "excluded")
        self.assertEqual(done["candidate_rows"], 2)
        self.assertEqual(done["candidate_hotspots"], 1)
        self.assertIs(done["scan_complete"], True)
        self.assertIs(done["all_files_read"], False)
        self.assertIsNone(excluded["candidate_rows"])
        self.assertIsNone(excluded["candidate_hotspots"])
        self.assertEqual(done["task"], "001")
        self.assertEqual(done["model_version"], "6.1")
        families = table("families", root=self.output)
        self.assertEqual(len(families), 6)
        self.assertEqual(len([row for row in families if row["family"] == "paths" and row["candidate_rows"] == 0]), 2)
        self.assertTrue(all(row["candidate_rows"] is None for row in families if row["status"] == "excluded"))
        paired = table("pairs", root=self.output)
        complete = next(row for row in paired if row["both_scanned"])
        self.assertEqual(complete["candidate_hotspots_difference_b_minus_a"], 0)
        incomplete = next(row for row in paired if not row["both_present"])
        self.assertIsNone(incomplete["candidate_hotspots_difference_b_minus_a"])
        self.assertEqual(len(table("projects", model_type="sol", reasoning_effort="medium", status="done", root=self.output)), 2)
        with self.assertRaisesRegex(ValueError, "Unknown table columns"):
            table("projects", invented_column=1, root=self.output)

    def test_changed_plotting_table_is_detected_and_preserved_on_refresh(self):
        records = collect(self.repo)
        write_snapshot(records, self.output)
        path = self.output / "tables/projects.csv"
        path.write_text("changed chart data", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Changed database table"):
            table(root=self.output)
        with self.assertRaisesRegex(ValueError, "Changed database table"):
            write_snapshot(records, self.output, replace=True)
        self.assertEqual(path.read_text(), "changed chart data")


if __name__ == "__main__":
    unittest.main()
