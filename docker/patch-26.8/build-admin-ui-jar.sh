#!/usr/bin/env bash
# Rebuild org.keycloak.keycloak-admin-ui-26.8.2.jar from this repo's JS sources.
# Run from repo root on branch cursor/backport-multiselect-chip-clear-26-8-5668
# (or this docker-patch branch, which includes that fix).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT_DIR="$(cd "$(dirname "$0")" && pwd)"
KC_VERSION="${KC_VERSION:-26.8.2}"
IMAGE="${KC_IMAGE:-quay.io/keycloak/keycloak:${KC_VERSION}}"
JAR_NAME="org.keycloak.keycloak-admin-ui-${KC_VERSION}.jar"
WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

echo "==> Building admin-ui (pulls in ui-shared + admin-client)"
cd "$ROOT/js"
pnpm install --frozen-lockfile
pnpm --filter @keycloak/keycloak-admin-ui build

RESOURCES="$ROOT/js/apps/admin-ui/target/classes/theme/keycloak.v2/admin/resources"
test -d "$RESOURCES" || { echo "Missing build output: $RESOURCES" >&2; exit 1; }

echo "==> Extracting stock ${JAR_NAME} from ${IMAGE}"
cid="$(docker create "$IMAGE")"
docker cp "$cid:/opt/keycloak/lib/lib/main/${JAR_NAME}" "$WORKDIR/${JAR_NAME}"
docker rm "$cid" >/dev/null

echo "==> Replacing theme resources with patched build"
cd "$WORKDIR"
jar xf "$JAR_NAME"
rm -rf theme/keycloak.v2/admin/resources
cp -a "$RESOURCES" theme/keycloak.v2/admin/resources
rm -f "$JAR_NAME"
jar cf "$JAR_NAME" META-INF theme

cp "$WORKDIR/$JAR_NAME" "$OUT_DIR/$JAR_NAME"
echo "==> Wrote $OUT_DIR/$JAR_NAME ($(wc -c < "$OUT_DIR/$JAR_NAME") bytes)"
