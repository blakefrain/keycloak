// Keycloak multiselect-patch image pipeline (Beflab / Thermic home lab).
// Style matched to the existing beflabdemo Jenkinsfile conventions.
//
// Parameter KEYCLOAK_VERSION (e.g. 26.8.2) selects the upstream git tag and
// quay.io/keycloak/keycloak base image. Produces:
//   registry.beflab.org/blake/keycloak:${KEYCLOAK_VERSION}-multiselect-patch
//   registry.beflab.org/blake/keycloak:${KEYCLOAK_VERSION}-multiselect-patch-<sha>
//
pipeline {
  agent {
    kubernetes {
      yaml """
apiVersion: v1
kind: Pod
spec:
  hostAliases:
    - ip: "10.0.10.210"
      hostnames:
        - "registry.beflab.org"
  containers:
    - name: jnlp
      image: jenkins/inbound-agent:latest-jdk21
      resources:
        requests:
          memory: "256Mi"
          cpu: "100m"
    - name: git
      image: alpine/git:2.47.2
      command: ["cat"]
      tty: true
      resources:
        requests:
          memory: "128Mi"
          cpu: "50m"
    - name: node
      image: node:22-bookworm
      command: ["cat"]
      tty: true
      resources:
        requests:
          memory: "4Gi"
          cpu: "2"
        limits:
          memory: "8Gi"
          cpu: "4"
    - name: jdk
      image: eclipse-temurin:21-jdk-jammy
      command: ["cat"]
      tty: true
      resources:
        requests:
          memory: "512Mi"
          cpu: "250m"
    - name: hadolint
      image: hadolint/hadolint:v2.15.1-alpine
      command: ["cat"]
      tty: true
      resources:
        requests:
          memory: "64Mi"
          cpu: "50m"
    - name: kaniko
      image: ghcr.io/osscontainertools/kaniko:v1.29.2-debug
      command: ["cat"]
      tty: true
      resources:
        requests:
          memory: "1Gi"
          cpu: "500m"
        limits:
          memory: "4Gi"
          cpu: "2"
    - name: grype
      image: anchore/grype:v0.122.1-debug
      command: ["cat"]
      tty: true
      resources:
        requests:
          memory: "512Mi"
          cpu: "250m"
    - name: dockle
      image: goodwithtech/dockle:v0.4.15
      command: ["cat"]
      tty: true
      resources:
        requests:
          memory: "256Mi"
          cpu: "100m"
    - name: crane
      image: gcr.io/go-containerregistry/crane:debug@sha256:e78770b31258a3846f878036d9c1f63fbe4c871f9f56990bf77fd95c013e3c1b
      command: ["cat"]
      tty: true
      resources:
        requests:
          memory: "128Mi"
          cpu: "50m"
"""
    }
  }

  options {
    buildDiscarder(logRotator(numToKeepStr: '10'))
    disableConcurrentBuilds()
    skipDefaultCheckout()
    timeout(time: 90, unit: 'MINUTES')
  }

  parameters {
    string(
      name: 'KEYCLOAK_VERSION',
      defaultValue: '26.8.2',
      description: 'Upstream Keycloak release tag / quay tag (e.g. 26.8.2). Must exist on github.com/keycloak/keycloak and quay.io/keycloak/keycloak.'
    )
  }

  environment {
    REGISTRY = 'registry.beflab.org'
    IMAGE_REPO = 'blake/keycloak'
    GIT_CREDENTIALS_ID = 'git access'
  }

  stages {
    stage('Checkout') {
      steps {
        container('git') {
          withCredentials([usernamePassword(credentialsId: env.GIT_CREDENTIALS_ID, usernameVariable: 'GIT_USER', passwordVariable: 'GIT_PASS')]) {
            sh '''
              set -eux
              apk add --no-cache bash ca-certificates >/dev/null

              # -------------------------------------------------------------------------
              # TODO(Thermic): paste the Beflab CA PEM from your existing Jenkinsfile
              # (the same heredoc used in beflabdemo Checkout) between the markers below.
              # Do not commit a made-up certificate.
              # -------------------------------------------------------------------------
              cat > "$WORKSPACE/beflab-ca.crt" <<'BEF_LAB_CA_PEM'
-----BEGIN CERTIFICATE-----
REPLACE_WITH_BEFLAB_CA_PEM_FROM_EXISTING_JENKINSFILE
-----END CERTIFICATE-----
BEF_LAB_CA_PEM
              # -------------------------------------------------------------------------

              export GIT_SSL_CAINFO="$WORKSPACE/beflab-ca.crt"
              git config --global http.sslCAInfo "$GIT_SSL_CAINFO"
              git config --global credential.helper \
                '!f() { echo "username=${GIT_USER}"; echo "password=${GIT_PASS}"; }; f'

              # Clone this pipeline repo (Thermic: push jenkins-patched-image content here).
              # Override branch with PIPELINE_BRANCH if the GitLab default is not the patch repo.
              PIPELINE_BRANCH="${PIPELINE_BRANCH:-jenkins-patched-image}"
              rm -rf "$WORKSPACE/pipeline-src"
              git clone --depth 1 --branch "$PIPELINE_BRANCH" \
                https://git.beflab.org/blake/keycloak.git "$WORKSPACE/pipeline-src" \
              || git clone --depth 1 https://git.beflab.org/blake/keycloak.git "$WORKSPACE/pipeline-src"

              # Pipeline files live at repo root on the orphan branch layout.
              cp -a "$WORKSPACE/pipeline-src/." "$WORKSPACE/"
              test -f "$WORKSPACE/Dockerfile"
              test -f "$WORKSPACE/patches/multiselect-chip-clear.patch"
              test -x "$WORKSPACE/scripts/build-admin-ui-jar.sh" \
                || chmod +x "$WORKSPACE/scripts/"*.sh
            '''
          }
        }
      }
    }

    stage('Fetch upstream Keycloak') {
      steps {
        container('git') {
          sh '''
            set -eux
            apk add --no-cache bash curl ca-certificates >/dev/null

            # Tag format confirmed: plain SemVer on github.com/keycloak/keycloak (e.g. 26.8.2).
            # Agent pods need egress to github.com (HTTPS 443). If clone fails, add github.com
            # (and objects.githubusercontent.com) to the cluster egress / proxy allowlist.
            if ! curl -fsSIL --max-time 20 https://github.com/ >/dev/null; then
              echo "ERROR: github.com is not reachable from this pod (needed to clone keycloak/keycloak)." >&2
              echo "Allow HTTPS egress to github.com and objects.githubusercontent.com, then re-run." >&2
              exit 1
            fi

            rm -rf "$WORKSPACE/keycloak-src"
            git clone --depth 1 --branch "${KEYCLOAK_VERSION}" \
              https://github.com/keycloak/keycloak.git "$WORKSPACE/keycloak-src"

            cd "$WORKSPACE/keycloak-src"
            echo "Checked out $(git rev-parse --short HEAD) tag ${KEYCLOAK_VERSION}"
          '''
        }
      }
    }

    stage('Apply patch') {
      steps {
        container('jdk') {
          sh '''
            set -eux
            apt-get update -qq && apt-get install -y -qq git patch >/dev/null
            export KEYCLOAK_SRC="$WORKSPACE/keycloak-src"
            export PATCH_FILE="$WORKSPACE/patches/multiselect-chip-clear.patch"
            bash "$WORKSPACE/scripts/apply-multiselect-patch.sh"
          '''
        }
      }
    }

    stage('Unit tests') {
      steps {
        container('node') {
          sh '''
            set -eux
            apt-get update -qq && apt-get install -y -qq ca-certificates python3 >/dev/null
            corepack enable
            chmod +x "$WORKSPACE/scripts/"*.sh
            export KEYCLOAK_SRC="$WORKSPACE/keycloak-src"
            bash "$WORKSPACE/scripts/run-unit-tests.sh"
          '''
        }
      }
    }

    stage('Build admin-ui JAR') {
      steps {
        container('node') {
          sh '''
            set -eux
            apt-get update -qq && apt-get install -y -qq zip python3 ca-certificates >/dev/null
            corepack enable
            export KEYCLOAK_SRC="$WORKSPACE/keycloak-src"
            export KEYCLOAK_VERSION="${KEYCLOAK_VERSION}"
            export OUT_DIR="$WORKSPACE"
            # pnpm store already warm from Unit tests
            export SKIP_PNPM_INSTALL=1
            bash "$WORKSPACE/scripts/build-admin-ui-jar.sh"
            ls -la "$WORKSPACE"/org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar
          '''
        }
      }
    }

    stage('Verify patched JAR') {
      steps {
        container('crane') {
          sh(shell: '/busybox/sh', script: '''
            set -eux
            export KEYCLOAK_VERSION="${KEYCLOAK_VERSION}"
            export OUT_JAR="$WORKSPACE/official-org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar"
            # crane:debug is busybox-only; script is POSIX sh
            export PATH="/busybox:/ko-app:${PATH:-}"
            /busybox/sh "$WORKSPACE/scripts/extract-official-admin-ui-jar.sh"
          ''')
        }
        container('node') {
          sh '''
            set -eux
            export KEYCLOAK_VERSION="${KEYCLOAK_VERSION}"
            export PATCHED_JAR="$WORKSPACE/org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar"
            export OFFICIAL_JAR="$WORKSPACE/official-org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar"
            bash "$WORKSPACE/scripts/verify-patched-jar.sh"
          '''
        }
      }
    }

    stage('Lint Dockerfile') {
      steps {
        container('hadolint') {
          sh '''
            set -eux
            hadolint --failure-threshold warning "$WORKSPACE/Dockerfile"
          '''
        }
      }
    }

    stage('Build image') {
      steps {
        container('kaniko') {
          sh '''
            set -eux
            # Build context: Dockerfile + versioned admin-ui JAR only
            mkdir -p "$WORKSPACE/image-context"
            cp "$WORKSPACE/Dockerfile" "$WORKSPACE/image-context/"
            cp "$WORKSPACE/org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar" "$WORKSPACE/image-context/"

            /kaniko/executor \
              --context "$WORKSPACE/image-context" \
              --dockerfile "$WORKSPACE/image-context/Dockerfile" \
              --build-arg KEYCLOAK_VERSION="${KEYCLOAK_VERSION}" \
              --no-push \
              --tar-path "$WORKSPACE/image.tar" \
              --destination "${REGISTRY}/${IMAGE_REPO}:${KEYCLOAK_VERSION}-multiselect-patch"
          '''
        }
      }
    }

    stage('Image smoke') {
      steps {
        container('node') {
          sh '''
            set -eux
            export KEYCLOAK_VERSION="${KEYCLOAK_VERSION}"
            export IMAGE_TAR="$WORKSPACE/image.tar"
            export SKIP_LIVE_START=1
            bash "$WORKSPACE/scripts/verify-image-smoke.sh"
          '''
        }
      }
    }

    stage('Scan') {
      steps {
        // anchore/grype:*-debug is busybox-based: no /bin/sh (only /busybox/sh).
        // Jenkins durable-task defaults to /bin/sh → "process apparently never started".
        container('grype') {
          sh(shell: '/busybox/sh', script: '''
            set -eux
            /grype "$WORKSPACE/image.tar" --scope squashed --fail-on critical
          ''')
        }
        container('dockle') {
          sh '''
            set -eux
            dockle --exit-code 1 --exit-level WARN --input "$WORKSPACE/image.tar"
          '''
        }
      }
    }

    stage('Push') {
      steps {
        // crane:debug is also busybox-only (/busybox/sh, binary at /ko-app/crane).
        container('crane') {
          withCredentials([usernamePassword(credentialsId: env.GIT_CREDENTIALS_ID, usernameVariable: 'REG_USER', passwordVariable: 'REG_PASS')]) {
            sh(shell: '/busybox/sh', script: '''
              set -eux
              SHORT_SHA="$(cd "$WORKSPACE/keycloak-src" && git rev-parse --short HEAD)"
              PRIMARY="${KEYCLOAK_VERSION}-multiselect-patch"
              SHA_TAG="${PRIMARY}-${SHORT_SHA}"

              echo "$REG_PASS" | crane auth login "${REGISTRY}" -u "$REG_USER" --password-stdin

              crane push "$WORKSPACE/image.tar" "${REGISTRY}/${IMAGE_REPO}:${PRIMARY}"
              crane push "$WORKSPACE/image.tar" "${REGISTRY}/${IMAGE_REPO}:${SHA_TAG}"

              # Do NOT move floating "latest" — versioned tags only (multiple KC versions).
              echo "Pushed ${REGISTRY}/${IMAGE_REPO}:${PRIMARY}"
              echo "Pushed ${REGISTRY}/${IMAGE_REPO}:${SHA_TAG}"
            ''')
          }
        }
      }
    }
  }
}
