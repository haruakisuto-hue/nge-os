FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files

FROM quay.io/fedora/fedora-bootc:44

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache/libdnf5 \
    --mount=type=tmpfs,dst=/tmp \
    bash -c 'set -e; cp -r /ctx/system_files/* / 2>/dev/null || true; chmod +x /ctx/build.sh; /ctx/build.sh'

RUN bootc container lint
