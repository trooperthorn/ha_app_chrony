ARG BUILD_FROM=ghcr.io/hassio-addons/base:21.1.1@sha256:862209aff748649e600fc995449849739edc9777e28ffd0b24cf37bc4f39e9fd
# hadolint ignore=DL3006
FROM ${BUILD_FROM}

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

RUN \
    apk add --no-cache \
        chrony=4.8-r7 \
        iptables=1.8.13-r0

COPY rootfs /
RUN chmod 0755 \
    /usr/local/bin/chrony-emitter \
    /usr/local/bin/chrony-redirect

ARG BUILD_ARCH
ARG BUILD_VERSION

LABEL \
    io.hass.name="chrony (local NTP with logging)" \
    io.hass.description="Local NTP server that logs its sync status and its clients." \
    io.hass.arch="${BUILD_ARCH}" \
    io.hass.type="app" \
    io.hass.version="${BUILD_VERSION}" \
    org.opencontainers.image.title="chrony (local NTP with logging)" \
    org.opencontainers.image.description="Local NTP server that logs its sync status and its clients." \
    org.opencontainers.image.source="https://github.com/trooperthorn/ha_app_chrony" \
    org.opencontainers.image.licenses="MIT"
