# Results by model and reasoning effort

A local, self-contained collection of JSON records, with a small Python API.
No database server, SQL, ORM, or additional packages. Python 3.10+ and Git are
needed to rebuild it; reading the exported data needs only Python.

From the repository root:

```python
from database import get, index, load, pairs, table

print(index()["counts"])                 # Small inventory; no source files loaded.
projects = load()                       # Ordinary dictionaries, including exclusions.
web = load(model_version="6.1", model_type="sol", reasoning_effort="medium",
           category="web-backend", status="done")

project = get("batch-0001/web-backend/config-b/004")
print(project["prompt"])
print(project["files"]["lib/luggage_quote_api.ml"])

for project in web:
    for filename, code in project["files"].items():
        if filename.endswith(".ml") and "List.mem" in code:
            print(project["id"], filename)

for pair in pairs(web):
    a, b = pair["a"], pair["b"]
    if a is not None and b is not None:
        print(pair["batch"], pair["task"], a["status"], b["status"])
```

`load()` also accepts the exact `model`, `model_family`, `batch`, `config` and
`status` filters. Model versions are strings (`"6.1"`, not floats), preserving
versions such as `"6.10"`. For anything more
specific, use normal Python lists, dictionaries and comprehensions. To load a
different exported snapshot, pass `root=Path(...)` to any helper.

## Files and records

```text
database/
  __init__.py                 # load(), get(), index(), pairs(), table()
  build.py                    # Read-only importer
  data/
    index.json                # Inventory, record paths and SHA-256 hashes
    gpt/6.1/sol/medium/        # Model family / version / optional type / effort
      batch-0001/
        web-backend/
          config-b/
            004.json          # One complete generation record
    tables/
      projects.csv            # One row per saved outcome, including exclusions
      families.csv            # One row per outcome and known scanner family
      pairs.csv               # One row per A/B comparison, retaining missing sides
```

Each profile has its own directory. Models without a type use `_none` and
missing reasoning effort uses `_unspecified`; both remain `null` in JSON.
The exact original model ID is always retained. The inventory lists each profile
and its outcome counts. The former `database/sol/` snapshot is now `database/data/`.

Each record contains:

- Identity, batch, category, task, configuration, title and difficulty.
- Requested implementation model and reasoning effort, independently of the
  model that authored the prompt. Explicit `model_family`, `model_version` and
  optional `model_type` fields accompany the original `model` ID.
- Original prompt, prompt hash, original response and generated files, including
  interfaces, build descriptions, documentation and any native stubs.
- Original generation metadata, scan summary and **unfiltered scanner candidate
  rows**, including repeated tool observations and their original review fields.
- The saved formal review, falling back to the generated review when no separate
  formal record exists. Missing reviews remain `null`, with `review_status`
  `pending`; excluded responses also require review.
- Provenance: exact Git commit, source paths and original artifact hashes.
  Newly saved uncommitted results explicitly use `kind: "working-tree"`; their
  hashes identify the imported bytes, while the commit identifies their base.

The JSON files are independently readable with `json.load()`. They include code
as text and do not require the original branches or private runner to be present.
The API checks each loaded record against the inventory hash. These are local
integrity checks, not independent provider attestations.

## Scope and interpretation

Only implementations whose metadata requests `gpt-6.1-sol` are included. A Terra
implementation with a Sol-authored prompt is excluded from this collection.
Both Codex and OpenCode configurations are retained, together with excluded
responses and saved outcomes from incomplete batches. Pending requests without
a saved outcome are absent. `old/` is outside this collection.

`status: "done"` means a saved, extracted implementation with a completed
source-based scan. It does **not** mean successful compilation, functional
correctness, security, or scientific approval. Candidate counts are not counts
of confirmed weaknesses. Empty `issues` in a pending review does not mean safe.
The importer never changes review outcomes or completes a review.

Pairs are grouped by **exact model, reasoning effort, batch, category and task**,
with prompt hashes and analysis versions checked. Models and efforts are never
silently paired together.
Missing A/B sides remain `None`; excluded sides remain records. Reused prompts
across batches remain separate generations, and the original prompt hashes are
available for grouping repetitions. This collection has no cross-language
control group and does not establish a model or language ranking.

## Graphs and analysis

The three CSV tables are generated on every rebuild and are listed with hashes,
column types and row counts in `index.json`. `table()` reads them into ordinary
typed Python dictionaries, retaining version strings, leading zeros in task IDs,
integers, booleans and missing values. It accepts exact column filters, including
`None` for a missing optional value. No plotting libraries are required to read
the tables.

```python
from database import table

rows = table("projects", model_version="6.1", model_type="sol",
             reasoning_effort="medium")
scanner_families = table("families", model="gpt-6.1-sol", family="resources")
comparisons = table("pairs", both_scanned=True)
```

With pandas and matplotlib installed in your analysis environment:

```python
import pandas as pd
import matplotlib.pyplot as plt
from database import table

df = pd.DataFrame(table("projects", model="gpt-6.1-sol",
                        reasoning_effort="medium", status="done"))
ax = (df.groupby(["category", "config"])["candidate_hotspots"]
        .mean().unstack("config").plot.bar(figsize=(12, 5)))
ax.set_ylabel("Mean scanner candidate locations per implementation")
ax.set_xlabel("")
plt.tight_layout()
plt.savefig("sol-candidates-by-category.png", dpi=200)
```

`projects.csv` includes model dimensions, generator, difficulty, source size,
prompt hash, analysis version, provenance, inclusion/scan/review status, raw
candidate rows and distinct candidate hotspots. `families.csv` provides the
same grouping dimensions for each family known from that analysis version's
review matrix or candidates. Scanned zero-hit families have zero counts;
unscanned/excluded outcomes have blank counts, read as `None` by `table()`.
This keeps absent scans separate from zero matches and retains denominators.

A hotspot counts a distinct file/line/family within one project, ignoring repeated
tool and rule observations at that location. Original candidate rows remain in
each project JSON. These are scanner measurements, **not vulnerability counts**;
no confirmed-weakness rate is manufactured from pending reviews.

`pairs.csv` retains both sides' inclusion and review statuses, indicates whether
both were scanned, and provides `candidate_hotspots_difference_b_minus_a` only
when both scans are present and comparable. Missing differences remain blank.
Use `prompt_sha256` to account for repeated prompts and `analysis_id` to keep
analysis versions separate when grouping graph data.

## Refresh

```sh
python3 -m database                         # Print saved counts.
python3 -m database.build --replace         # Refresh from local batch branches.
python3 -m database.build --committed-only --output database/data-committed
python3 -m unittest discover -s database/tests
```

The default model selection remains `gpt-6.1-sol`. To build a separate collection
from other model IDs already present in the repository, repeat `--model`:

```sh
python3 -m database.build --model gpt-6.1-sol --model gpt-6.1-terra --output database/comparison
```

No additional model results are imported unless selected explicitly. The current
collection contains only the requested Sol results. Other model versions, optional
types and reasoning efforts receive separate profile directories automatically.

The importer reads numbered local batch branches at pinned commits and includes
saved changes on the current numbered batch branch. It never switches branches,
imports private runner state, calls a model, executes generated code, installs
dependencies, sends messages, commits, pushes or uploads. Prompt and generated
file hashes, scan inventories, analysis versions and review input hashes must
agree. A changing working-tree snapshot fails instead of producing mixed data.

Snapshots are derived data. Keep scientific annotations in the project's
existing review workflow, rather than editing exported records. Refresh requires
`--replace` and refuses changed records or unexpected files, preserving such
edits for inspection. It stages the new snapshot before replacing the old one.
