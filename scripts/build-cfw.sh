#!/bin/bash
# Compile current CFW sources without modifying TrimUICFW's device build.
set -euo pipefail
cfw=${SMARTPRO_CFW:?Set SMARTPRO_CFW to the TrimUICFW checkout}
d="$PWD/build/cfw"
mkdir -p "$d"
docker build -t smartpro-cfw-builder -f "$cfw/tools/docker/trimui-shell-arm64.Dockerfile" "$cfw/tools/docker"
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/build \
  -v "$cfw/firmware/ui/trimui-shell:/src:ro" -v "$d:/build" -w /build \
  smartpro-cfw-builder sh -ec '
  cmake -S /src -B native -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_SYSTEM_NAME=Linux -DCMAKE_SYSTEM_PROCESSOR=aarch64 \
    -DCMAKE_C_COMPILER=aarch64-linux-gnu-gcc -DCMAKE_CXX_COMPILER=aarch64-linux-gnu-g++ \
    -DTRIMUI_SHELL_WITH_LVGL=ON -DTRIMUI_SHELL_FETCH_LVGL=ON \
    -DTRIMUI_SHELL_REQUIRE_LVGL=ON -DBUILD_TESTING=OFF
  cmake --build native --target trimui-shell --parallel 6
  aarch64-linux-gnu-strip --strip-unneeded -o trimui-shell.new native/trimui-shell
  mv trimui-shell.new trimui-shell
  file trimui-shell
'