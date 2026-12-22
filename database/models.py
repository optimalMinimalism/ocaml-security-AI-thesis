"""Keep exact model IDs alongside explicit version/type dimensions."""

import re

MODEL_ID = re.compile(r"(?P<family>[a-z][a-z0-9]*)-(?P<version>\d+(?:\.\d+)*)(?:-(?P<type>[a-z0-9]+(?:-[a-z0-9]+)*))?")
EFFORT = re.compile(r"[a-z][a-z0-9-]*")


def model_parts(model: str) -> dict:
    match = MODEL_ID.fullmatch(model)
    if match is None:
        raise ValueError(f"Unsupported model ID format; add an explicit parser for {model!r}")
    return {"model_family": match["family"], "model_version": match["version"],
            "model_type": match["type"]}


def profile_path(record: dict) -> str:
    parts = model_parts(record["model"])
    effort = record["reasoning_effort"]
    if effort is not None and (not isinstance(effort, str) or EFFORT.fullmatch(effort) is None):
        raise ValueError(f"Invalid reasoning effort: {effort!r}")
    return "/".join((parts["model_family"], parts["model_version"],
                     parts["model_type"] or "_none", effort or "_unspecified"))
