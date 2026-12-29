#!/bin/bash

# Build release binaries for all platforms, on either Linux or macOS.
#
# The binaries end up in the project root, named "riff-<version>-<platform>".

# Prerequisites
# -------------
#
# * Zig: https://ziglang.org/download/ or "brew install zig"
# * cargo-zigbuild: "brew install cargo-zigbuild", this installs Zig as well
# * MinGW: "apt install gcc-mingw-w64-x86-64" or "brew install mingw-w64"

set -eu -o pipefail

cd "$(dirname "$0")"

# The oldest macOS version our binaries should support. 11.0 is the first one
# with Apple Silicon support.
export MACOSX_DEPLOYMENT_TARGET=11.0

for tool in zig cargo-zigbuild x86_64-w64-mingw32-gcc; do
  if ! command -v "$tool" >/dev/null; then
    echo >&2 "ERROR: $tool not found, see Prerequisites at the top of $0"
    exit 1
  fi
done

rustup target add \
  aarch64-apple-darwin \
  x86_64-apple-darwin \
  aarch64-unknown-linux-musl \
  x86_64-unknown-linux-musl \
  x86_64-pc-windows-gnu

# Same as in the --version output, see GIT_VERSION in main.rs
VERSION=$(git describe --always --dirty=-modified)

TARGET_DIR="${CARGO_TARGET_DIR:-target}"
MACOS_BINARY="riff-$VERSION-universal-macos"
LINUX_X86_64_BINARY="riff-$VERSION-x86_64-linux"
LINUX_ARM64_BINARY="riff-$VERSION-aarch64-linux"
WINDOWS_BINARY="riff-$VERSION-x86_64-windows.exe"

function build_failed() {
  echo >&2
  echo >&2 "ERROR: Build failed. Maybe your Zig is too old?"
  echo >&2 "  Known good: 0.17.1"
  echo >&2 "  Known bad : 0.14.1, fails the Linux ARM64 build"
  echo >&2 "  Yours     : $(zig version), $(command -v zig)"
}
trap build_failed ERR

# Cargo doesn't always notice when the version number changes
touch src/main.rs

# This target is provided by cargo-zigbuild, it's Intel and ARM in one binary
cargo zigbuild --release --target=universal2-apple-darwin
cp "$TARGET_DIR/universal2-apple-darwin/release/riff" "$MACOS_BINARY"

cargo zigbuild --release --target=x86_64-unknown-linux-musl
cp "$TARGET_DIR/x86_64-unknown-linux-musl/release/riff" "$LINUX_X86_64_BINARY"

cargo zigbuild --release --target=aarch64-unknown-linux-musl
cp "$TARGET_DIR/aarch64-unknown-linux-musl/release/riff" "$LINUX_ARM64_BINARY"

cargo build --release --target=x86_64-pc-windows-gnu
cp "$TARGET_DIR/x86_64-pc-windows-gnu/release/riff.exe" "$WINDOWS_BINARY"

trap - ERR

# Test the binary that runs on this computer
case "$(uname -s)-$(uname -m)" in
Darwin-*) NATIVE_BINARY="$MACOS_BINARY" ;;
Linux-x86_64) NATIVE_BINARY="$LINUX_X86_64_BINARY" ;;
Linux-aarch64) NATIVE_BINARY="$LINUX_ARM64_BINARY" ;;
*)
  echo >&2 "ERROR: Don't know which binary to test on $(uname -s)-$(uname -m)"
  exit 1
  ;;
esac

if ! "./$NATIVE_BINARY" --version | grep -E " $VERSION\$" >/dev/null; then
  echo >&2
  echo >&2 "ERROR: Version number <$VERSION> not found in --version output:"
  "./$NATIVE_BINARY" --version
  exit 1
fi

echo
ls -lh "$MACOS_BINARY" "$LINUX_X86_64_BINARY" "$LINUX_ARM64_BINARY" "$WINDOWS_BINARY"
