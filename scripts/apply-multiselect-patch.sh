#!/usr/bin/env bash
# Apply patches/multiselect-chip-clear.patch to a Keycloak source tree.
# Fails loudly if the patch does not apply (e.g. new upstream release drifted).
set -euo pipefail

: "${KEYCLOAK_SRC:?KEYCLOAK_SRC is required}"
PATCH_FILE="${PATCH_FILE:-$(cd "$(dirname "$0")/.." && pwd)/patches/multiselect-chip-clear.patch}"

test -f "$PATCH_FILE" || { echo "ERROR: patch not found: $PATCH_FILE" >&2; exit 1; }
test -d "$KEYCLOAK_SRC/.git" -o -d "$KEYCLOAK_SRC/js" || {
  echo "ERROR: KEYCLOAK_SRC does not look like a Keycloak tree: $KEYCLOAK_SRC" >&2
  exit 1
}

echo "==> Applying $PATCH_FILE to $KEYCLOAK_SRC"
cd "$KEYCLOAK_SRC"

if git apply --check "$PATCH_FILE" 2>/tmp/patch-check.err; then
  git apply --index "$PATCH_FILE" 2>/dev/null || git apply "$PATCH_FILE"
  echo "==> Patch applied cleanly"
  exit 0
fi

# Fallback: patch(1) for trees without git apply friendliness
if patch -p1 --dry-run < "$PATCH_FILE" >/tmp/patch-dry.out 2>&1; then
  patch -p1 < "$PATCH_FILE"
  echo "==> Patch applied cleanly (patch -p1)"
  exit 0
fi

cat >&2 <<EOF
ERROR: multiselect patch did not apply to this Keycloak tree.

This usually means KEYCLOAK_VERSION is newer than the patch was written for,
or the admin-ui / ui-shared files drifted.

What to do:
  1. Check upstream PR https://github.com/keycloak/keycloak/pull/55140 — if merged
     into this release line, you no longer need this patched image; use the
     official quay.io/keycloak/keycloak:\${KEYCLOAK_VERSION} instead.
  2. Otherwise refresh patches/multiselect-chip-clear.patch against the new tag
     (git diff <tag> <tag-with-fix> for the files listed in the patch header).

git apply --check said:
$(cat /tmp/patch-check.err 2>/dev/null || true)

patch --dry-run said:
$(cat /tmp/patch-dry.out 2>/dev/null || true)
EOF
exit 1
