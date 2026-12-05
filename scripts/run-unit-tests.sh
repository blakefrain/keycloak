#!/usr/bin/env bash
# Run multiselect-related unit tests against a patched Keycloak JS tree.
# Expects KEYCLOAK_SRC (patched). Fails the build on any test failure.
#
# Runs package vitest suites that include:
#   - SelectComponent.test.tsx  (@keycloak/keycloak-ui-shared)
#   - form-state.test.ts        (@keycloak/keycloak-admin-ui)
set -euo pipefail

: "${KEYCLOAK_SRC:?KEYCLOAK_SRC is required}"
JS="$KEYCLOAK_SRC/js"
test -d "$JS" || { echo "ERROR: missing $JS" >&2; exit 1; }

test -f "$JS/libs/ui-shared/src/user-profile/SelectComponent.test.tsx" \
  || { echo "ERROR: SelectComponent.test.tsx missing — was the patch applied?" >&2; exit 1; }
test -f "$JS/apps/admin-ui/src/user/form-state.test.ts" \
  || { echo "ERROR: form-state.test.ts missing — was the patch applied?" >&2; exit 1; }

cd "$JS"
corepack enable >/dev/null 2>&1 || true
if [[ "${SKIP_PNPM_INSTALL:-0}" != "1" ]]; then
  pnpm install --frozen-lockfile
fi

# admin-ui wireit uses bare `vitest` (watch on TTY); CI disables watch.
export CI=true

echo "==> Unit tests: @keycloak/keycloak-ui-shared (includes SelectComponent.test.tsx)"
pnpm --filter @keycloak/keycloak-ui-shared test

echo "==> Unit tests: @keycloak/keycloak-admin-ui (includes form-state.test.ts)"
pnpm --filter @keycloak/keycloak-admin-ui test

echo "==> Unit tests passed"
