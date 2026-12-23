#!/usr/bin/env bash
set -euo pipefail

ALPINE_VER="3.23.8"
ALPINE_TAR="alpine-minirootfs-${ALPINE_VER}-armv7.tar.gz"
ALPINE_URL="https://dl-cdn.alpinelinux.org/alpine/v3.23/releases/armv7/${ALPINE_TAR}"
ALPINE_SHA256="ef53a3a88f1a4d1ff7c3487b2d388ad55b192e3d59cb250e2e24731422a58c5c"

FUSE_EXFAT_VER="1.4.0"
FUSE_EXFAT_TAR="fuse-exfat-${FUSE_EXFAT_VER}.tar.gz"
FUSE_EXFAT_URL="https://github.com/relan/exfat/releases/download/v${FUSE_EXFAT_VER}/${FUSE_EXFAT_TAR}"
FUSE_EXFAT_SHA256="a1cfedc55e0e7a12c184605aa0f0bf44b24a3fb272449b20b2c8bbe6edb3001e"

EXFATPROGS_VER="1.4.5"
EXFATPROGS_TAR="exfatprogs-${EXFATPROGS_VER}.tar.gz"
EXFATPROGS_URL="https://github.com/exfatprogs/exfatprogs/releases/download/${EXFATPROGS_VER}/${EXFATPROGS_TAR}"
EXFATPROGS_SHA256="51b7e06691c583a35f5cc51a346843ffe3a68324dbe1c8beeaa34ac1d61dba81"

OUT_DIR="${1:-$HOME/Downloads/tarak_release_v2.4/exfat_bin}"
HOST_TMP="/tmp/tarak_exfat_tools_build"
DEV_TMP="/data/local/tmp/tarak_exfat_tools_build"

mkdir -p "$OUT_DIR" "$HOST_TMP"
trap 'rm -rf "$HOST_TMP"' EXIT

echo "=== 1. DOWNLOAD & VERIFY PINNED UPSTREAM TARBALLS ==="
curl -fsSL "$ALPINE_URL"     -o "$HOST_TMP/$ALPINE_TAR"
curl -fsSL "$FUSE_EXFAT_URL" -o "$HOST_TMP/$FUSE_EXFAT_TAR"
curl -fsSL "$EXFATPROGS_URL" -o "$HOST_TMP/$EXFATPROGS_TAR"

(
    cd "$HOST_TMP"
    printf '%s  %s\n' \
        "$ALPINE_SHA256"     "$ALPINE_TAR" \
        "$FUSE_EXFAT_SHA256" "$FUSE_EXFAT_TAR" \
        "$EXFATPROGS_SHA256" "$EXFATPROGS_TAR" \
        | sha256sum -c -
)

echo ""
echo "=== 2. PUSH TARBALLS TO KARAT ==="
adb shell "su -c 'rm -rf $DEV_TMP && mkdir -p $DEV_TMP && chown 2000:2000 $DEV_TMP && chmod 0775 $DEV_TMP'"
adb push "$HOST_TMP/$ALPINE_TAR"     "$DEV_TMP/$ALPINE_TAR"
adb push "$HOST_TMP/$FUSE_EXFAT_TAR" "$DEV_TMP/$FUSE_EXFAT_TAR"
adb push "$HOST_TMP/$EXFATPROGS_TAR" "$DEV_TMP/$EXFATPROGS_TAR"

echo ""
echo "=== 3. NATIVE ARMV7 STATIC BUILD INSIDE ALPINE CHROOT ==="
adb shell "su -c sh" << 'DEVEOF'
set -eu
BB="/data/adb/magisk/busybox"
WORK="/data/local/tmp/tarak_exfat_tools_build"
ROOT="$WORK/rootfs"

cleanup() {
    set +e
    for m in "$ROOT/dev/pts" "$ROOT/dev" "$ROOT/sys" "$ROOT/proc"; do
        umount "$m" 2>/dev/null || umount -l "$m" 2>/dev/null || true
    done
    if mount | grep -q "$ROOT"; then
        echo "WARNING: mount still active under $ROOT; skipping rm -rf for safety"
    else
        rm -rf "$WORK"
    fi
}
trap cleanup EXIT

mkdir -p "$ROOT"
"$BB" tar -xzf "$WORK/alpine-minirootfs-3.23.8-armv7.tar.gz" -C "$ROOT"
mkdir -p "$ROOT/src" "$ROOT/tmp" "$ROOT/proc" "$ROOT/sys" "$ROOT/dev/pts"
chmod 1777 "$ROOT/tmp"
cp "$WORK/fuse-exfat-1.4.0.tar.gz" "$WORK/exfatprogs-1.4.5.tar.gz" "$ROOT/src/"
printf 'nameserver 1.1.1.1\nnameserver 8.8.8.8\n' > "$ROOT/etc/resolv.conf"

mount -t proc proc "$ROOT/proc"
mount -t sysfs sysfs "$ROOT/sys"
mount -o bind /dev "$ROOT/dev"
mount -o bind /dev/pts "$ROOT/dev/pts"

/system/bin/chroot "$ROOT" /usr/bin/env -i \
    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    HOME=/root \
    TERM=xterm \
    TMPDIR=/tmp \
    /bin/sh -euxc '
        apk add --no-cache build-base pkgconfig linux-headers fuse3-dev fuse3-static util-linux-dev util-linux-static

        # 1) mount.exfat-fuse (relan/exfat v1.4.0 + libfuse3)
        cd /src
        tar -xzf fuse-exfat-1.4.0.tar.gz
        cd /src/fuse-exfat-1.4.0
        PKG_CONFIG="pkg-config --static" \
            CFLAGS="-Os -march=armv7-a -mfpu=neon-vfpv4 -mfloat-abi=hard" \
            LDFLAGS="-static" \
            ./configure --prefix=/usr --sbindir=/sbin
        make -j4
        strip fuse/mount.exfat-fuse
        cp fuse/mount.exfat-fuse /src/mount.exfat-fuse

        # 2) mkfs.exfat & fsck.exfat (exfatprogs 1.4.5)
        cd /src
        tar -xzf exfatprogs-1.4.5.tar.gz
        cd /src/exfatprogs-1.4.5
        CFLAGS="-Os -march=armv7-a -mfpu=neon-vfpv4 -mfloat-abi=hard" \
            PKG_CONFIG="pkg-config --static" ./configure --prefix=/usr --sbindir=/sbin --disable-shared --enable-static
        make -j4 LDFLAGS="-all-static"
        strip mkfs/mkfs.exfat fsck/fsck.exfat
        cp mkfs/mkfs.exfat /src/mkfs.exfat
        cp fsck/fsck.exfat /src/fsck.exfat

        chmod 0755 /src/mount.exfat-fuse /src/mkfs.exfat /src/fsck.exfat
        ls -lh /src/mount.exfat-fuse /src/mkfs.exfat /src/fsck.exfat
    '

for b in mount.exfat-fuse mkfs.exfat fsck.exfat; do
    cp "$ROOT/src/$b" "/data/local/tmp/$b"
    chmod 0755 "/data/local/tmp/$b"
done
DEVEOF

echo ""
echo "=== 4. VERIFY STATIC BINARIES ON KARAT & PULL TO MX1 ==="
adb shell "su -c '/data/local/tmp/mount.exfat-fuse -V && (/data/local/tmp/mkfs.exfat -V 2>&1 | grep exfatprogs) && (/data/local/tmp/fsck.exfat -V 2>&1 | grep exfatprogs)'"
for b in mount.exfat-fuse mkfs.exfat fsck.exfat; do
    adb pull "/data/local/tmp/$b" "$OUT_DIR/$b"
    chmod 0755 "$OUT_DIR/$b"
done

(
    cd "$OUT_DIR"
    sha256sum mount.exfat-fuse mkfs.exfat fsck.exfat > SHA256SUMS.txt
    file mount.exfat-fuse mkfs.exfat fsck.exfat
    ls -lh mount.exfat-fuse mkfs.exfat fsck.exfat
    cat SHA256SUMS.txt
)
