#!/bin/bash
# Build the optional Win64 feature-level probe with locally installed LLVM tools.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/probe
cd .build/probe
printf 'LIBRARY d3d11.dll\nEXPORTS\nD3D11CreateDevice\n' > d3d.def
printf 'LIBRARY kernel32.dll\nEXPORTS\nExitProcess\n' > kernel.def
for lib in d3d kernel; do
    "${DLLTOOL:-llvm-dlltool}" -m i386:x86-64 -d "$lib.def" -l "$lib.lib"
done
clang --target=x86_64-pc-windows-msvc -c ../../Scripts/GraphicsProbe.c -o graphics.obj
"${LLD:-lld}" -flavor link /subsystem:console /entry:mainCRTStartup /out:graphics.exe graphics.obj kernel.lib d3d.lib
echo "$PWD/graphics.exe"
