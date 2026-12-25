#!/usr/bin/env bash
# 构建 InputMethodIndicator.app。
#
# 用法：
#   ./scripts/build-app.sh                     # release，本机架构
#   ./scripts/build-app.sh debug               # debug，本机架构
#   ./scripts/build-app.sh release universal   # release，x86_64 + arm64 通用二进制（用于发布）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIGURATION="${1:-release}"
ARCHITECTURE_MODE="${2:-native}"
MIN_MACOS_VERSION="11.0"
APP_NAME="InputMethodIndicator"
APP_DIR="$ROOT/build/$APP_NAME.app"

case "$CONFIGURATION" in
    release|debug) ;;
    *)
        echo "error: 第一个参数只能是 release 或 debug，收到：$CONFIGURATION" >&2
        exit 2
        ;;
esac

case "$ARCHITECTURE_MODE" in
    native|universal) ;;
    *)
        echo "error: 第二个参数只能是 native 或 universal，收到：$ARCHITECTURE_MODE" >&2
        exit 2
        ;;
esac

cd "$ROOT"

# 部分只装了 Command Line Tools 的环境缺少 xctest，SwiftPM 会报错；
# 如果本机同时装有 Xcode，则临时切到 Xcode 的 Developer 目录（不改全局设置）。
if ! xcrun --find xctest >/dev/null 2>&1 \
    && [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
    export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

mkdir -p "$ROOT/build"

if [ "$ARCHITECTURE_MODE" = "universal" ]; then
    for ARCH in x86_64 arm64; do
        echo "==> 构建 ${ARCH}（${CONFIGURATION}）"
        swift build -c "$CONFIGURATION" \
            --triple "${ARCH}-apple-macosx${MIN_MACOS_VERSION}" \
            --build-path "$ROOT/.build/$ARCH" \
            --product "$APP_NAME"
    done

    X86_BIN="$ROOT/.build/x86_64/$CONFIGURATION/$APP_NAME"
    ARM_BIN="$ROOT/.build/arm64/$CONFIGURATION/$APP_NAME"
    BIN_PATH="$ROOT/build/$APP_NAME.universal.bin"

    for SLICE in "$X86_BIN" "$ARM_BIN"; do
        if [ ! -x "$SLICE" ]; then
            echo "error: 缺少架构产物：$SLICE" >&2
            exit 1
        fi
    done

    lipo -create "$X86_BIN" "$ARM_BIN" -output "$BIN_PATH"

    ARCHS="$(lipo -archs "$BIN_PATH")"
    echo "==> 二进制架构：$ARCHS"
    for ARCH in x86_64 arm64; do
        case " $ARCHS " in
            *" $ARCH "*) ;;
            *)
                echo "error: 通用二进制缺少架构 ${ARCH}（实际：${ARCHS}）" >&2
                exit 1
                ;;
        esac
    done
else
    swift build -c "$CONFIGURATION" --product "$APP_NAME"
    BIN_DIR="$(swift build -c "$CONFIGURATION" --show-bin-path)"
    BIN_PATH="$BIN_DIR/$APP_NAME"
fi

if [ ! -x "$BIN_PATH" ]; then
    echo "error: 构建产物不存在：$BIN_PATH" >&2
    exit 1
fi

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/$APP_NAME"
cp "$ROOT/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
chmod +x "$APP_DIR/Contents/MacOS/$APP_NAME"

if [ "$ARCHITECTURE_MODE" = "universal" ]; then
    rm -f "$BIN_PATH"
fi

# 本机自用做 ad-hoc 签名；失败不影响本地运行。
if command -v codesign >/dev/null 2>&1; then
    codesign --force --sign - "$APP_DIR" >/dev/null 2>&1 \
        || echo "warning: ad-hoc codesign 失败（本地运行通常不受影响）" >&2
fi

echo "构建完成：${APP_DIR}（${CONFIGURATION}，${ARCHITECTURE_MODE}）"
echo "启动应用：open \"$APP_DIR\""
