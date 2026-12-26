#!/bin/bash
# Lấy ONNX Runtime cho iPhone từ gói chính thức của Microsoft trên NuGet. Chạy một lần trước khi build.
# Gói Swift của Microsoft (onnxruntime-swift-package-manager) không tải được nữa: https://devblogs.microsoft.com/foundry/foundry-local-repository-update
set -euo pipefail
cd "$(dirname "$0")"

version=1.20.0
sha256=36dbafacb1bc532e92d02371bd70582a61105872561fc9982314854d1c7ebf72
[ -d onnxruntime.xcframework ] && exit 0

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -fsSL --retry 3 -o "$work/goi.zip" \
  "https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/$version/microsoft.ml.onnxruntime.$version.nupkg"
echo "$sha256  $work/goi.zip" | shasum -a 256 -c -
unzip -qj "$work/goi.zip" runtimes/ios/native/onnxruntime.xcframework.zip -d "$work"
unzip -q "$work/onnxruntime.xcframework.zip" -d "$work"
cp "$work/onnxruntime.xcframework/ios-arm64/onnxruntime.framework/Headers/onnxruntime_c_api.h" COnnxRuntime/
mv "$work/onnxruntime.xcframework" .
