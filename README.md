# Keycloak multiselect-patch image (Jenkins)

Standalone pipeline repo: apply the admin-ui multiselect chip-clear fix onto any
Keycloak **26.8.x** release tag, build a patched image, push to
`registry.beflab.org/blake/keycloak`.

Upstream backport: https://github.com/keycloak/keycloak/pull/55140  
Original fix on main: https://github.com/keycloak/keycloak/pull/55021

## Files

| Path | Purpose |
|------|---------|
| `Jenkinsfile` | Kubernetes-agent pipeline (kaniko / grype / dockle / crane) |
| `Dockerfile` | `FROM quay.io/keycloak/keycloak:${KEYCLOAK_VERSION}` + JAR swap |
| `patches/multiselect-chip-clear.patch` | Chip clear + empty-attr seed + shared `isRootAttribute` |
| `scripts/apply-multiselect-patch.sh` | Apply patch; clear failure message if drift |
| `scripts/run-unit-tests.sh` | Vitest: SelectComponent + form-state (fails build) |
| `scripts/build-admin-ui-jar.sh` | pnpm admin-ui build → versioned theme JAR |
| `scripts/extract-official-admin-ui-jar.sh` | Pull stock admin-ui JAR from quay (crane/docker) |
| `scripts/verify-patched-jar.sh` | Fix markers + META-INF parity vs official JAR |
| `scripts/verify-image-smoke.sh` | Confirm JAR path in image.tar; optional live start |
| `import/multiselect-demo-realm.json` | Optional local smoke-test realm |

## Jenkins

1. Paste the **Beflab CA PEM** into the `Checkout` stage placeholder in `Jenkinsfile`
   (copy from your existing beflabdemo Jenkinsfile — do not invent a cert).
2. Job: **Pipeline** (or Multibranch) pointing at `https://git.beflab.org/blake/keycloak`
   (this repo after you push the `jenkins-patched-image` content).
3. Credentials ID: **`git access`** (`usernamePassword`) — GitLab user with
   `write_repository` (clone) and GitLab registry **`write_registry`** (crane push).
4. Parameter: `KEYCLOAK_VERSION` (default `26.8.2`). Tag format is the plain
   SemVer tag on `github.com/keycloak/keycloak` (e.g. `26.8.0`, `26.8.1`, `26.8.2`).
5. Pod needs egress to **github.com** / **objects.githubusercontent.com** (upstream
   clone + pnpm) and **quay.io** (base image). `registry.beflab.org` is mapped via
   `hostAliases` → `10.0.10.210`.

Image tags pushed:

- `registry.beflab.org/blake/keycloak:${KEYCLOAK_VERSION}-multiselect-patch`
- `registry.beflab.org/blake/keycloak:${KEYCLOAK_VERSION}-multiselect-patch-<sha>`

No floating `latest` (multiple Keycloak versions).

## Local rebuild (optional)

```bash
export KEYCLOAK_VERSION=26.8.2
git clone --depth 1 --branch "$KEYCLOAK_VERSION" https://github.com/keycloak/keycloak.git /tmp/kc
export KEYCLOAK_SRC=/tmp/kc
./scripts/apply-multiselect-patch.sh
./scripts/build-admin-ui-jar.sh
docker build --build-arg KEYCLOAK_VERSION=$KEYCLOAK_VERSION \
  -t keycloak-multiselect-patch:$KEYCLOAK_VERSION .
```

## Notes

- Vite “chunks larger than 500 kB” during `pnpm build` is a warning only; ignore it.
- Grype/crane images are busybox-based (no `/bin/sh`). The Jenkinsfile uses
  `sh(shell: '/busybox/sh', …)` so durable-task can start; without that you get
  `process apparently never started` / exit code `-2` on Scan or Push.

## When to stop using this

Once [#55140](https://github.com/keycloak/keycloak/pull/55140) merges (or a 26.8.x
release includes the fix), use the official image and retire this pipeline.
If a new tag fails `apply-multiselect-patch.sh`, refresh the patch or drop the overlay.
