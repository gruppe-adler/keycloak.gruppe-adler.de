# syntax=docker/dockerfile:1.7

# The Keycloak version is written out in both FROM lines (not via ARG) so
# Dependabot can see and bump it. Images are pinned as tag@digest; Dependabot
# updates both. Keep the two Keycloak lines (tag and digest) in sync.

##########################################################################
# Stage 1: fetch the two extension jars from GitHub Packages (Maven)
##########################################################################
FROM maven:3.10.0-amazoncorretto-27@sha256:133af9a34f440022de319cef245e2553071193a03527b296be6a56a364c5d78e AS extensions

WORKDIR /build
COPY extensions/pom.xml extensions/settings.xml ./

# GH_PACKAGES_ACTOR / GH_PACKAGES_TOKEN are passed as BuildKit secrets so
# they never end up in an image layer or in `docker history`.
RUN --mount=type=secret,id=gh_actor \
    --mount=type=secret,id=gh_token \
    export GH_PACKAGES_ACTOR="$(cat /run/secrets/gh_actor)" && \
    export GH_PACKAGES_TOKEN="$(cat /run/secrets/gh_token)" && \
    mvn -B -s settings.xml dependency:copy-dependencies

##########################################################################
# Stage 2: build the Keycloak server with the extensions installed
##########################################################################
FROM quay.io/keycloak/keycloak:26.8.2-3@sha256:7e66a96e4739239070aeaf72e4c5decf0f7f682cfc725b9f7ea2b336eaba38b3 AS builder

COPY --from=extensions /build/target/providers/ /opt/keycloak/providers/

# Adjust to taste / move to runtime env if you prefer a non-baked config.
ENV KC_DB=postgres
RUN /opt/keycloak/bin/kc.sh build

##########################################################################
# Stage 3: final runtime image
##########################################################################
FROM quay.io/keycloak/keycloak:26.8.2-3@sha256:7e66a96e4739239070aeaf72e4c5decf0f7f682cfc725b9f7ea2b336eaba38b3

COPY --from=builder /opt/keycloak/ /opt/keycloak/

ENTRYPOINT ["/opt/keycloak/bin/kc.sh"]
CMD ["start", "--optimized", "--server-async-bootstrap=false"]
