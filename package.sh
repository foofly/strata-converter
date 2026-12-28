#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
bash build-app.sh
cmake -S llama.cpp -B build-static -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF \
  -DGGML_NATIVE=OFF -DGGML_METAL=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_SERVER=OFF -DLLAMA_OPENSSL=OFF
cmake --build build-static --target llama-quantize -j 4
out="dist/Strata Converter"
mkdir -p "$out/build/bin"
cp build-static/bin/llama-quantize "$out/build/bin/"
cp llama.cpp/LICENSE "$out/llama.cpp-LICENSE"
cp convert.py ple.py split.py Setup.command requirements.txt README.md gguf-to-strata-LICENSE "$out/"
ditto 'Strata Converter.app' "$out/Strata Converter.app"
cd dist
ditto -c -k --keepParent "Strata Converter" Strata-Converter-arm64.zip
shasum -a 256 Strata-Converter-arm64.zip > SHA256SUMS
