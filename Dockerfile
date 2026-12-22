# syntax=docker/dockerfile:1
# Sandbox image for melange builds WITHOUT namespaces.
#
# Substrate Actors get no CAP_SYS_ADMIN (ate-api validates capabilities.add
# against a fixed list that excludes it) and no CAP_SYS_CHROOT, so melange's
# bubblewrap runner cannot create the namespaces it needs. proot gives the same
# root filesystem illusion through ptrace, which IS permitted: verified inside a
# live Actor (ptrace(PTRACE_TRACEME) -> 0).
#
# Alpine (musl) is the base on purpose: proot is packaged there, its signing
# keys ship in the base image, and it avoids apk.cgr.dev / packages.wolfi.dev,
# which answer 403 to this network.

ARG ALPINE_IMAGE=alpine:edge@sha256:568297b25f9e6906a07566e1758d7dcece54caecfc143fc3c2a7f454df4e646f

FROM ${ALPINE_IMAGE} AS seed
ARG MELANGE_VERSION=0.67.0
ARG MELANGE_SHA256=a74cd2f28f8087698dcd58b007831656700e39e3f994e780dc4b19e9cabf9345
ARG APKO_VERSION=1.5.24
ARG APKO_SHA256=45abf52f499f6bd8e835886560b9dfe424d95ff8a1de6db12028f77e5867e801
RUN apk add --no-cache curl ca-certificates \
 && curl -fsSL --retry 3 -o /tmp/melange.tgz \
      "https://github.com/chainguard-dev/melange/releases/download/v${MELANGE_VERSION}/melange_${MELANGE_VERSION}_linux_amd64.tar.gz" \
 && echo "${MELANGE_SHA256}  /tmp/melange.tgz" | sha256sum -c - \
 && tar -xzf /tmp/melange.tgz -C /tmp \
 && mv "/tmp/melange_${MELANGE_VERSION}_linux_amd64/melange" /usr/local/bin/melange \
 && curl -fsSL --retry 3 -o /tmp/apko.tgz \
      "https://github.com/chainguard-dev/apko/releases/download/v${APKO_VERSION}/apko_${APKO_VERSION}_linux_amd64.tar.gz" \
 && echo "${APKO_SHA256}  /tmp/apko.tgz" | sha256sum -c - \
 && tar -xzf /tmp/apko.tgz -C /tmp \
 && mv "/tmp/apko_${APKO_VERSION}_linux_amd64/apko" /usr/local/bin/apko \
 && chmod 755 /usr/local/bin/melange /usr/local/bin/apko

FROM ${ALPINE_IMAGE}
LABEL org.opencontainers.image.source="https://github.com/nexaflow-public/melange-sandbox"
# proot  - the unprivileged chroot the bwrap shim drives
# git    - melange pipelines fetch sources
# curl   - the fetch pipeline and ad-hoc debugging
# sfinfo/apk-tools: apko reads/writes apk metadata
# proot is only in edge/community; the base image enables edge/main alone.
# Checked with a group so the "|| append" cannot short-circuit the apk add.
RUN { grep -q community /etc/apk/repositories \
      || echo "https://dl-cdn.alpinelinux.org/alpine/edge/community" >> /etc/apk/repositories; } \
 && apk add --no-cache proot git curl wget ca-certificates tar gzip zstd findutils grep sed gawk \
 && command -v proot
COPY --from=seed /usr/local/bin/melange /usr/local/bin/melange
COPY --from=seed /usr/local/bin/apko /usr/local/bin/apko
# The shim: melange resolves "bwrap" from PATH (pkg/container/bubblewrap_runner.go).
COPY bin/bwrap /usr/local/bin/bwrap
RUN chmod 755 /usr/local/bin/bwrap && bwrap --unshare-user true && echo "bwrap shim self-check ok"
WORKDIR /data/workspace
