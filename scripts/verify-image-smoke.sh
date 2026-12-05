#!/usr/bin/env bash
# Smoke-check the kaniko-produced image.tar (or a local image name).
#
# Env:
#   KEYCLOAK_VERSION  required
#   IMAGE_TAR         path to image.tar from kaniko (preferred in Jenkins)
#   IMAGE_REF         optional local docker image ref for a live start smoke
#   SKIP_LIVE_START   set to 1 to skip docker run even if IMAGE_REF/docker exist
set -euo pipefail

: "${KEYCLOAK_VERSION:?KEYCLOAK_VERSION is required}"
JAR_NAME="org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar"
JAR_PATH="opt/keycloak/lib/lib/main/${JAR_NAME}"

if [[ -n "${IMAGE_TAR:-}" ]]; then
  test -f "$IMAGE_TAR" || { echo "ERROR: IMAGE_TAR not found: $IMAGE_TAR" >&2; exit 1; }
  echo "==> Checking $JAR_PATH inside $IMAGE_TAR"
  export IMAGE_TAR JAR_NAME

  # image.tar is a docker/OCI archive; find the layer that contains the JAR
  python3 - <<'PY'
import os, sys, tarfile, io

image_tar = os.environ["IMAGE_TAR"]
jar_suffix = os.environ["JAR_NAME"]
want = f"opt/keycloak/lib/lib/main/{jar_suffix}"
found = False
size = 0

def matches(name: str) -> bool:
    norm = name.lstrip("./")
    return norm == want or norm.endswith("/" + jar_suffix) or norm == jar_suffix

with tarfile.open(image_tar, "r:") as img:
    names = img.getnames()
    layer_members = []

    # Prefer docker-save manifest.json layer order (last layer wins for COPY).
    if "manifest.json" in names:
        import json
        manifests = json.loads(img.extractfile("manifest.json").read())
        for m in manifests:
            for layer_name in m.get("Layers", []):
                try:
                    layer_members.append(img.getmember(layer_name))
                except KeyError:
                    pass

    if not layer_members:
        # Fallback: Docker save <digest>/layer.tar  |  OCI blobs/sha256/<digest>
        layer_members = [
            m for m in img.getmembers()
            if m.isfile() and (
                m.name.endswith("/layer.tar")
                or m.name.endswith("layer.tar")
                or (m.name.startswith("blobs/") and m.size > 1000)
            )
        ]

    # Walk layers in order; later layers override earlier (COPY replaces base JAR).
    for lm in layer_members:
        f = img.extractfile(lm)
        if f is None:
            continue
        data = f.read()
        layer = None
        for mode in ("r:", "r:gz"):
            try:
                layer = tarfile.open(fileobj=io.BytesIO(data), mode=mode)
                break
            except tarfile.TarError:
                continue
        if layer is None:
            continue
        try:
            for n in layer.getnames():
                norm = n.lstrip("./")
                # whiteout removes a file in overlay
                base = norm.split("/")[-1]
                if base.startswith(".wh.") and base[4:] == jar_suffix.split("/")[-1]:
                    found = False
                    size = 0
                    continue
                if matches(n):
                    size = layer.getmember(n).size
                    found = True
        finally:
            layer.close()

    if not found:
        for n in names:
            if matches(n):
                found = True
                size = img.getmember(n).size
                break

if not found:
    print(f"ERROR: {want} not found in image archive", file=sys.stderr)
    sys.exit(1)
if size < 100_000:
    print(f"ERROR: JAR in image is suspiciously small ({size} bytes)", file=sys.stderr)
    sys.exit(1)
print(f"OK image contains {want} ({size} bytes)")
PY
fi

docker_cmd() {
  if docker info >/dev/null 2>&1; then
    docker "$@"
  elif command -v sudo >/dev/null 2>&1 && sudo docker info >/dev/null 2>&1; then
    sudo docker "$@"
  else
    return 127
  fi
}

# Optional live start (local docker); skipped in Jenkins by default when no docker
if [[ "${SKIP_LIVE_START:-0}" != "1" && -n "${IMAGE_REF:-}" ]] && docker_cmd info >/dev/null 2>&1; then
  echo "==> Live smoke: starting $IMAGE_REF briefly"
  name="kc-smoke-$$"
  docker_cmd rm -f "$name" >/dev/null 2>&1 || true
  docker_cmd run -d --name "$name" \
    -e KC_BOOTSTRAP_ADMIN_USERNAME=admin \
    -e KC_BOOTSTRAP_ADMIN_PASSWORD=admin \
    -e KC_HTTP_ENABLED=true \
    -e KC_HOSTNAME_STRICT=false \
    "$IMAGE_REF" start-dev --http-port=8080 >/dev/null
  ok=0
  for i in $(seq 1 45); do
    if docker_cmd logs "$name" 2>&1 | grep -q "Listening on"; then
      ok=1
      break
    fi
    sleep 2
  done
  docker_cmd exec "$name" ls -la "/opt/keycloak/lib/lib/main/${JAR_NAME}" >/dev/null
  docker_cmd rm -f "$name" >/dev/null
  if [[ "$ok" != "1" ]]; then
    echo "ERROR: Keycloak did not become ready in time" >&2
    exit 1
  fi
  echo "OK live smoke passed"
elif [[ -z "${IMAGE_TAR:-}" ]]; then
  echo "ERROR: set IMAGE_TAR and/or IMAGE_REF for smoke checks" >&2
  exit 1
else
  echo "==> Skipping live start (no IMAGE_REF/docker or SKIP_LIVE_START=1); archive path check done"
fi
