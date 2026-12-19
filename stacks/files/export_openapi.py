"""Export the FastAPI app's OpenAPI document to api/openapi.json.

Run `python scripts/export_openapi.py`, or via the 'generated code' gate (scripts/check-generated.sh).
Deterministic output (sorted keys, trailing newline) so a stale export shows up as a git diff.
Set APP_MODULE to "package.module:attribute" if the app is not app.main:app.
"""
import importlib
import json
import os
import pathlib
import sys

sys.path.insert(0, os.getcwd())
module_name, _, attr = os.environ.get("APP_MODULE", "app.main:app").partition(":")
app = getattr(importlib.import_module(module_name), attr or "app")

out = pathlib.Path(os.environ.get("OPENAPI_SPEC", "api/openapi.json"))
out.parent.mkdir(parents=True, exist_ok=True)
out.write_text(json.dumps(app.openapi(), indent=2, sort_keys=True) + "\n")
print(f"wrote {out}")
