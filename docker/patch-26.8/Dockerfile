# Patched Keycloak 26.8.2 with multiselect chip-clear + empty-attr seed fix
# (backport of keycloak/keycloak#55021 / upstream PR #55140).
#
# Replaces only:
#   /opt/keycloak/lib/lib/main/org.keycloak.keycloak-admin-ui-26.8.2.jar
# ui-shared is bundled into that admin-ui theme JAR (no separate provider JAR).
#
# Drop this image once #55140 merges into release/26.8 and you upgrade.

FROM quay.io/keycloak/keycloak:26.8.2

COPY org.keycloak.keycloak-admin-ui-26.8.2.jar \
     /opt/keycloak/lib/lib/main/org.keycloak.keycloak-admin-ui-26.8.2.jar
