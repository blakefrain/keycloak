# Patched Keycloak: swap admin-ui theme JAR onto the official image.
# ui-shared is bundled inside that JAR (no separate provider JAR).
#
# Expects build context to contain:
#   org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar
#
#   docker build --build-arg KEYCLOAK_VERSION=26.8.2 \
#     -t registry.beflab.org/blake/keycloak:26.8.2-multiselect-patch .

ARG KEYCLOAK_VERSION=26.8.2
FROM quay.io/keycloak/keycloak:${KEYCLOAK_VERSION}

ARG KEYCLOAK_VERSION
COPY org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar \
     /opt/keycloak/lib/lib/main/org.keycloak.keycloak-admin-ui-${KEYCLOAK_VERSION}.jar
