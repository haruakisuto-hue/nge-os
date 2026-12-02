# Allow build scripts to be referenced without being copied into the final image
FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files

# Base Image（COSMICを載せるための最小ベースを指定）
FROM ghcr.io/ublue-os/base-main:latest

### [IM]MUTABLE /opt
# Google ChromeやVSCodeなど /opt にインストールするアプリを使う場合はコメントを外す
RUN rm /opt && mkdir /opt

### MODIFICATIONS
# system_files の配置と build.sh の実行
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    cp -r /ctx/system_files/* / 2>/dev/null || true && \
    /ctx/build.sh

### LINTING
# Verify final image and contents are correct.
RUN bootc container lint
