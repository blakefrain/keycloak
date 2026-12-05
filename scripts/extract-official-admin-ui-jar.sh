#!/bin/sh
# Extract stock org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar from
# quay.io/keycloak/keycloak:${KEYCLOAK_VERSION} into OUT_JAR.
#
# Prefers: crane export | tar
# Fallback: docker create/cp (local dev)
# POSIX sh so it runs in crane:debug (/busybox/sh, no bash).
set -eu

: "${KEYCLOAK_VERSION:?KEYCLOAK_VERSION is required}"
OUT_JAR="${OUT_JAR:-$(pwd)/official-org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar}"
IMAGE="quay.io/keycloak/keycloak:${KEYCLOAK_VERSION}"
JAR_IN_IMAGE="opt/keycloak/lib/lib/main/org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar"

echo "==> Extracting ${JAR_IN_IMAGE} from ${IMAGE}"

CRANE_BIN=""
if command -v crane >/dev/null 2>&1; then
  CRANE_BIN="$(command -v crane)"
elif [ -x /ko-app/crane ]; then
  CRANE_BIN=/ko-app/crane
fi

if [ -n "$CRANE_BIN" ]; then
  TMP="$(mktemp)"
  # shellcheck disable=SC2064
  trap 'rm -f "$TMP"' EXIT
  if ! "$CRANE_BIN" export "$IMAGE" - | tar -xOf - "$JAR_IN_IMAGE" > "$TMP" 2>/dev/null; then
    "$CRANE_BIN" export "$IMAGE" - | tar -xOf - "./$JAR_IN_IMAGE" > "$TMP"
  fi
  if [ ! -s "$TMP" ]; then
    echo "ERROR: could not extract $JAR_IN_IMAGE via crane export" >&2
    exit 1
  fi
  mkdir -p "$(dirname "$OUT_JAR")"
  mv "$TMP" "$OUT_JAR"
  trap - EXIT
elif command -v docker >/dev/null 2>&1; then
  cid="$(docker create "$IMAGE")"
  docker cp "$cid:/opt/keycloak/lib/lib/main/org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar" "$OUT_JAR"
  docker rm "$cid" >/dev/null
else
  echo "ERROR: need crane or docker to extract the official admin-ui JAR" >&2
  exit 1
fi

ls -la "$OUT_JAR"
echo "==> Wrote $OUT_JAR"
