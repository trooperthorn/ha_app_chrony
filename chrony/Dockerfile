ARG BUILD_FROM=ghcr.io/hassio-addons/base:21.1.1@sha256:862209aff748649e600fc995449849739edc9777e28ffd0b24cf37bc4f39e9fd
# hadolint ignore=DL3006
FROM ${BUILD_FROM}

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# The base pins OpenSSL, so its fixed release is named here; tempio is the
# base image's only Go binary and this app does not use it.
RUN \
    apk upgrade --no-cache \
    && apk add --no-cache \
        chrony=4.8-r7 \
        iptables=1.8.13-r0 \
        libcrypto3=3.5.10-r0 \
        libssl3=3.5.10-r0 \
    && rm -f /usr/bin/tempio

COPY rootfs /
# The Marketplace copy of rootfs carries no executable bits.
RUN chmod 0755 \
    /etc/s6-overlay/s6-rc.d/*/run \
    /etc/s6-overlay/s6-rc.d/chrony/finish \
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
