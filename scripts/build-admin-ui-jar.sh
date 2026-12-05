#!/usr/bin/env bash
# Build org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar from a
# patched Keycloak source tree (tag KEYCLOAK_VERSION + multiselect patch).
#
# Env:
#   KEYCLOAK_SRC       Path to keycloak checkout (required)
#   KEYCLOAK_VERSION   e.g. 26.8.2 (required)
#   OUT_DIR            Where to write the JAR (default: cwd)
#   SKIP_PNPM_INSTALL  Set to 1 to skip pnpm install
set -euo pipefail

: "${KEYCLOAK_SRC:?KEYCLOAK_SRC is required}"
: "${KEYCLOAK_VERSION:?KEYCLOAK_VERSION is required}"
OUT_DIR="${OUT_DIR:-$(pwd)}"
JAR_NAME="org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar"
WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

JS="$KEYCLOAK_SRC/js"
test -d "$JS" || { echo "ERROR: missing $JS — is KEYCLOAK_SRC a Keycloak checkout?" >&2; exit 1; }

echo "==> Building @keycloak/keycloak-admin-ui in $JS"
cd "$JS"
if [[ "${SKIP_PNPM_INSTALL:-0}" != "1" ]]; then
  corepack enable >/dev/null 2>&1 || true
  pnpm install --frozen-lockfile
fi
pnpm --filter @keycloak/keycloak-admin-ui build

RESOURCES="$JS/apps/admin-ui/target/classes/theme/keycloak.v2/admin/resources"
test -d "$RESOURCES" || { echo "ERROR: build output missing: $RESOURCES" >&2; exit 1; }

echo "==> Assembling $JAR_NAME"
STAGE="$WORKDIR/jar"
mkdir -p "$STAGE/META-INF" "$STAGE/theme/keycloak.v2/admin"

# Theme metadata + English messages + ftl from maven-resources
cp -a "$JS/apps/admin-ui/maven-resources/META-INF/." "$STAGE/META-INF/"
cp -a "$JS/apps/admin-ui/maven-resources/theme/keycloak.v2/admin/." "$STAGE/theme/keycloak.v2/admin/"

# Community translations when present (matches release packaging withTranslations)
if [[ -d "$JS/apps/admin-ui/maven-resources-community/theme" ]]; then
  cp -a "$JS/apps/admin-ui/maven-resources-community/theme/." "$STAGE/theme/"
fi

# Replace/overlay built assets (hashed JS/CSS)
rm -rf "$STAGE/theme/keycloak.v2/admin/resources"
cp -a "$RESOURCES" "$STAGE/theme/keycloak.v2/admin/resources"

# Minimal manifest (official uses Maven JAR Plugin; content is what matters)
cat > "$STAGE/META-INF/MANIFEST.MF" <<EOF
Manifest-Version: 1.0
Created-By: keycloak-multiselect-patch
Keycloak-Version: ${KEYCLOAK_VERSION}

EOF

mkdir -p "$OUT_DIR"
(
  cd "$STAGE"
  # Prefer jar(1); fall back to zip so a JDK is optional
  if command -v jar >/dev/null 2>&1; then
    jar cf "$OUT_DIR/$JAR_NAME" META-INF theme
  else
    zip -qr "$OUT_DIR/$JAR_NAME" META-INF theme
  fi
)

# Sanity: theme JSON and resources present
python3 - <<PY
import zipfile, sys
z = zipfile.ZipFile("$OUT_DIR/$JAR_NAME")
names = z.namelist()
need = [
  "META-INF/keycloak-themes.json",
  "theme/keycloak.v2/admin/theme.properties",
]
missing = [n for n in need if n not in names]
if missing:
  print("ERROR: JAR missing", missing, file=sys.stderr); sys.exit(1)
assets = [n for n in names if n.startswith("theme/keycloak.v2/admin/resources/assets/") and n.endswith(".js")]
if not assets:
  print("ERROR: no JS assets in JAR", file=sys.stderr); sys.exit(1)
blob = b"".join(z.read(n) for n in assets if not n.endswith(".map.js"))
# spot-check fix markers (minified)
text = blob.decode("utf-8", "ignore")
if "chipGroupComponent" not in text:
  print("WARNING: chipGroupComponent not found in assets (unexpected)", file=sys.stderr)
print(f"OK {len(names)} entries, {len(assets)} js assets -> $OUT_DIR/$JAR_NAME")
PY

ls -la "$OUT_DIR/$JAR_NAME"
