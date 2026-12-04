# Keycloak 26.8.2 — multiselect chip-clear patch image

Temporary image that layers the admin-ui fix from
`cursor/backport-multiselect-chip-clear-26-8-5668` (backport of
[#55021](https://github.com/keycloak/keycloak/pull/55021) /
upstream [#55140](https://github.com/keycloak/keycloak/pull/55140))
onto `quay.io/keycloak/keycloak:26.8.2`.

**Drop this once #55140 merges and you upgrade past that release.**

## What is replaced

Only one file:

```
/opt/keycloak/lib/lib/main/org.keycloak.keycloak-admin-ui-26.8.2.jar
```

`@keycloak/keycloak-ui-shared` is bundled into that theme JAR — there is no
separate `ui-shared` provider JAR to swap.

## Quick start (prebuilt JAR in this folder)

```bash
cd docker/patch-26.8
docker build -t keycloak-26.8.2-multiselect-patch:local .
docker run -d --name keycloak-26-8-multiselect-patch \
  -p 8080:8080 \
  -e KC_BOOTSTRAP_ADMIN_USERNAME=admin \
  -e KC_BOOTSTRAP_ADMIN_PASSWORD=admin \
  -e KC_HTTP_ENABLED=true \
  -e KC_HOSTNAME_STRICT=false \
  -v "$PWD/import:/opt/keycloak/data/import:ro" \
  keycloak-26.8.2-multiselect-patch:local \
  start-dev --import-realm --http-port=8080
```

Or with Compose (if the plugin is installed): `docker compose up -d --build`.

Admin console: http://127.0.0.1:8080/admin/master/console/  
Login: `admin` / `admin`  
Demo realm: `multiselect-demo`  
User with L2 chip: `blake-adm` / `password` (attribute `l2=ops` → chip **OPS56**)  
User for FOO persist check: `persistcheck1` / `password` (starts with `l2=foo`)

## Rebuild the JAR from source

From the **repo root** on this branch (or the backport branch):

```bash
./docker/patch-26.8/build-admin-ui-jar.sh
cd docker/patch-26.8
docker build -t keycloak-26.8.2-multiselect-patch:local .
# then docker run … as above
```

Requires: `pnpm`, JDK `jar`, Docker, and network access to pull the base image
for the stock JAR template.

## Verify

1. Realm **multiselect-demo** → Users → **blake-adm** → Details.
2. L2 shows one **OPS56** chip. Click **X** → chip gone (must not re-add label).
3. **Save** → success; field stays empty. Hard refresh → still empty.
4. Repeat with **persistcheck1** (starts as **FOO**): clear → save → stays empty
   after reload (the form-state seed fix).

## Caveats

- Admin UI assets only — server/Java code is stock 26.8.2.
- Rebuilt assets come from the backport branch tip, which may be slightly ahead
  of the `26.8.2` tag for unrelated admin-ui files. Behavior for the multiselect
  path matches the merged-to-main fix.
- Do not use in production longer than needed; switch back to the official image
  after the upstream backport lands.
