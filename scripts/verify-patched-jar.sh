#!/usr/bin/env bash
# Post-build checks on the patched admin-ui JAR.
#
# Env:
#   KEYCLOAK_VERSION   required (e.g. 26.8.2)
#   PATCHED_JAR        path to patched JAR (default: ./org.keycloak.keycloak-admin-ui-${VERSION}.jar)
#   OFFICIAL_JAR       path to stock JAR from quay (required for META-INF / entry compare)
set -euo pipefail

: "${KEYCLOAK_VERSION:?KEYCLOAK_VERSION is required}"
: "${OFFICIAL_JAR:?OFFICIAL_JAR is required (stock admin-ui JAR from quay image)}"

JAR_NAME="org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar"
PATCHED_JAR="${PATCHED_JAR:-$(pwd)/${JAR_NAME}}"

test -f "$PATCHED_JAR" || { echo "ERROR: patched JAR not found: $PATCHED_JAR" >&2; exit 1; }
test -f "$OFFICIAL_JAR" || { echo "ERROR: official JAR not found: $OFFICIAL_JAR" >&2; exit 1; }

export PATCHED_JAR OFFICIAL_JAR KEYCLOAK_VERSION

python3 - <<'PY'
import os, sys, zipfile, json

patched_path = os.environ["PATCHED_JAR"]
official_path = os.environ["OFFICIAL_JAR"]
version = os.environ["KEYCLOAK_VERSION"]

patched = zipfile.ZipFile(patched_path)
official = zipfile.ZipFile(official_path)
p_names = set(patched.namelist())
o_names = set(official.namelist())

print(f"==> Patched JAR entries: {len(p_names)}")
print(f"==> Official JAR entries: {len(o_names)}")

# Sane size: theme JARs are large; empty/corrupt builds fail here
if len(p_names) < 50:
    print(f"ERROR: patched JAR has only {len(p_names)} entries (expected dozens+)", file=sys.stderr)
    sys.exit(1)

# Required theme metadata present in both
required = [
    "META-INF/keycloak-themes.json",
    "theme/keycloak.v2/admin/theme.properties",
]
for name in required:
    if name not in p_names:
        print(f"ERROR: patched JAR missing required entry: {name}", file=sys.stderr)
        sys.exit(1)
    if name not in o_names:
        print(f"ERROR: official JAR missing required entry: {name}", file=sys.stderr)
        sys.exit(1)

# META-INF keycloak-themes.json must match official (same theme registration)
p_themes = json.loads(patched.read("META-INF/keycloak-themes.json"))
o_themes = json.loads(official.read("META-INF/keycloak-themes.json"))
if p_themes != o_themes:
    print("ERROR: META-INF/keycloak-themes.json differs from official", file=sys.stderr)
    print(" patched:", p_themes, file=sys.stderr)
    print(" official:", o_themes, file=sys.stderr)
    sys.exit(1)
print("==> META-INF/keycloak-themes.json matches official")

# theme.properties should match (parent=base, darkMode, etc.)
p_props = patched.read("theme/keycloak.v2/admin/theme.properties")
o_props = official.read("theme/keycloak.v2/admin/theme.properties")
if p_props != o_props:
    print("ERROR: theme.properties differs from official", file=sys.stderr)
    sys.exit(1)
print("==> theme/keycloak.v2/admin/theme.properties matches official")

# Official non-asset entries should not disappear (messages, ftl, META-INF aside from our manifest)
# Allow hashed assets under resources/assets/ to differ (rebuild changes hashes).
def is_rebuildable(name: str) -> bool:
    return (
        name.startswith("theme/keycloak.v2/admin/resources/")
        or name == "META-INF/MANIFEST.MF"
        or name.startswith("META-INF/maven/")
    )

missing_from_patched = sorted(
    n for n in o_names if not is_rebuildable(n) and n not in p_names and not n.endswith("/")
)
if missing_from_patched:
    print("ERROR: patched JAR is missing non-rebuildable entries from official JAR:", file=sys.stderr)
    for n in missing_from_patched[:50]:
        print(f"  - {n}", file=sys.stderr)
    if len(missing_from_patched) > 50:
        print(f"  … and {len(missing_from_patched) - 50} more", file=sys.stderr)
    sys.exit(1)
print(f"==> No official non-rebuildable entries missing ({len(o_names) - sum(1 for n in o_names if is_rebuildable(n))} checked)")

# Fix markers in compiled JS assets
js_assets = [
    n for n in p_names
    if n.startswith("theme/keycloak.v2/admin/resources/assets/")
    and n.endswith(".js")
    and not n.endswith(".map.js")
]
if not js_assets:
    print("ERROR: no JS assets in patched JAR", file=sys.stderr)
    sys.exit(1)

blob = b"".join(patched.read(n) for n in js_assets)
text = blob.decode("utf-8", "ignore")
markers = {
    "chipGroupComponent": "chipGroupComponent" in text,
    "multiselect-checkboxes": "multiselect-checkboxes" in text,
}
missing_markers = [k for k, ok in markers.items() if not ok]
if missing_markers:
    print("ERROR: patched JAR assets missing fix markers:", missing_markers, file=sys.stderr)
    sys.exit(1)
print("==> Fix markers present in compiled assets:", ", ".join(markers))

# Entry count should be in the same ballpark as official (rebuild can differ slightly)
ratio = len(p_names) / max(len(o_names), 1)
if ratio < 0.5 or ratio > 2.0:
    print(
        f"ERROR: entry count wildly different (patched={len(p_names)} official={len(o_names)} ratio={ratio:.2f})",
        file=sys.stderr,
    )
    sys.exit(1)
print(f"==> Entry count sane (ratio={ratio:.2f})")
print(f"OK patched JAR checks passed for {version}: {patched_path}")
PY
