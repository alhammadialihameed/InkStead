# syntax=docker/dockerfile:1
#
# inkstead-sync image: a static binary on an empty base (about 5 MB).
# Build from the repository root, because the server needs proto/:
#
#   docker build -f sync-server/Dockerfile -t inkstead-sync .
#   docker buildx build --platform linux/amd64,linux/arm64 \
#       -f sync-server/Dockerfile -t ghcr.io/inkstead/inkstead-sync:dev .
#
# Each platform compiles natively (under emulation in a multi-platform
# build), which is slow for the other architecture but needs no cross
# toolchain.

FROM rust:1.97-alpine AS build
RUN apk add --no-cache musl-dev
WORKDIR /src
COPY proto proto
COPY sync-server sync-server
WORKDIR /src/sync-server
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/src/sync-server/target \
    cargo build --release --locked \
    && cp target/release/inkstead-sync /inkstead-sync
# An empty data folder owned by the runtime user, and a temp folder for SQLite.
RUN mkdir -p /rootfs/data /rootfs/tmp \
    && chown 10001:10001 /rootfs/data \
    && chmod 1777 /rootfs/tmp

FROM scratch
COPY --from=build /rootfs/ /
COPY --from=build /inkstead-sync /inkstead-sync
ENV INKSTEAD_DATA_DIR=/data \
    INKSTEAD_LISTEN=0.0.0.0:8080 \
    TMPDIR=/tmp
USER 10001:10001
EXPOSE 8080
VOLUME ["/data"]
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s CMD ["/inkstead-sync", "healthcheck"]
ENTRYPOINT ["/inkstead-sync"]
CMD ["serve"]
