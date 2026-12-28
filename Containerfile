# Allow build scripts to be referenced without being copied into the final image
FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files

# Base Image（Fedora 44 公式 bootc イメージを使用）
FROM quay.io/fedora/fedora-bootc:44

ARG NGEOS_VERSION=0.2.3
ARG NGEOS_FEDORA_DERIVED=0
ENV NGEOS_VERSION=${NGEOS_VERSION}
ENV NGEOS_FEDORA_DERIVED=${NGEOS_FEDORA_DERIVED}

### MODIFICATIONS
# system_files の配置と build.sh の実行
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    cp -r /ctx/system_files/* / 2>/dev/null || true && \
    /ctx/build.sh
RUN dnf install -y \
    glibc-langpack-ja \
    google-noto-sans-cjk-fonts \
    fcitx5-mozc \
    && dnf clean all
# grub2 / shim を更新した可能性があるため、bootupd の更新メタデータを再生成する
RUN bootupctl backend generate-update-metadata

### LINTING
# Verify final image and contents are correct.
RUN bootc container lint
