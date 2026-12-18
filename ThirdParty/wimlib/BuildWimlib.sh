#!/bin/sh
#
# Builds the bundled wimlib-imagex from the pinned upstream source tarball.
#
# The script is run manually only when the pinned wimlib version changes.
# Regular Xcode builds copy and sign the prebuilt binary from bin/ and do not
# compile wimlib. The upstream source is built without modifications.

set -eu

WIMLIB_VERSION="1.14.5"
WIMLIB_TARBALL_SHA256="84221a3abd5b91228f15f8e6065c335a336237b5738197b75bf419eea561a194"
DEPLOYMENT_TARGET="14.6"
ARCHITECTURES="arm64 x86_64"

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
TARBALL="$SCRIPT_DIR/source/wimlib-$WIMLIB_VERSION.tar.gz"
OUTPUT="$SCRIPT_DIR/bin/wimlib-imagex"

WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/wimlib-build.XXXXXX")
trap 'rm -rf "$WORK_DIR"' EXIT

actual_sha256=$(shasum -a 256 "$TARBALL" | awk '{print $1}')
if [ "$actual_sha256" != "$WIMLIB_TARBALL_SHA256" ]; then
    echo "error: source tarball checksum mismatch: $actual_sha256" >&2
    exit 1
fi

SDK_PATH=$(xcrun --sdk macosx --show-sdk-path)
jobs=$(sysctl -n hw.ncpu)
slices=""

for arch in $ARCHITECTURES; do
    case "$arch" in
        arm64) host="aarch64-apple-darwin" ;;
        x86_64) host="x86_64-apple-darwin" ;;
        *) echo "error: unsupported architecture $arch" >&2; exit 1 ;;
    esac

    build_dir="$WORK_DIR/$arch"
    mkdir -p "$build_dir"
    tar -xzf "$TARBALL" -C "$build_dir" --strip-components 1

    (
        cd "$build_dir"
        # configure requires a pkg-config executable even though the disabled
        # ntfs-3g and FUSE options are the only modules it would query.
        ./configure \
            --host="$host" \
            --disable-shared \
            --enable-static \
            --disable-dependency-tracking \
            --without-ntfs-3g \
            --without-fuse \
            PKG_CONFIG=/usr/bin/true \
            CC="$(xcrun --find clang) -arch $arch" \
            CFLAGS="-O2 -isysroot $SDK_PATH -mmacosx-version-min=$DEPLOYMENT_TARGET" \
            LDFLAGS="-isysroot $SDK_PATH -mmacosx-version-min=$DEPLOYMENT_TARGET"
        make -j "$jobs" wimlib-imagex
    )

    slices="$slices $build_dir/wimlib-imagex"
done

mkdir -p "$(dirname "$OUTPUT")"
# shellcheck disable=SC2086
lipo -create $slices -output "$OUTPUT"
strip -x "$OUTPUT"
chmod 0755 "$OUTPUT"

linked_libraries=$(otool -L "$OUTPUT" | awk '$0 !~ /:$/ {print $1}' | sort -u)
if [ "$linked_libraries" != "/usr/lib/libSystem.B.dylib" ]; then
    echo "error: unexpected linked libraries:" >&2
    echo "$linked_libraries" >&2
    exit 1
fi

lipo -info "$OUTPUT"
echo "wimlib-imagex sha256: $(shasum -a 256 "$OUTPUT" | awk '{print $1}')"
