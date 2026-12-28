#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/Library/Frameworks/Python.framework/Versions/3.14/bin:$PATH"
command -v python3.14 >/dev/null || { echo 'Install Python 3.14 first (brew install python@3.14).'; exit 1; }
checkout() {
  local dir="$1" repo="$2" rev="$3"
  if [[ ! -d "$dir" ]]; then
    git init -q "$dir"
    git -C "$dir" remote add origin "https://github.com/$repo.git"
  fi
  if ! git -C "$dir" rev-parse --verify HEAD >/dev/null 2>&1; then
    git -C "$dir" fetch --depth=1 origin "$rev"
    git -C "$dir" checkout --detach "$rev"
  fi
  [[ "$(git -C "$dir" rev-parse HEAD)" == "$rev" ]] || { echo "Unexpected $dir version. Use a fresh folder."; exit 1; }
}
checkout Strata Niko1221/Strata 464a7bde8c67caf98a65a971fa8bc9856720941c
checkout llama.cpp ggml-org/llama.cpp 5f73971935fcf0c8a5fbd422d6423b9213c26948
python3.14 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
mkdir -p Models
mkdir -p build-q4
(
  cd build-q4
  file=strata-q4-lite-0.1.94-macos-arm64-metal.tar.gz
  if [[ ! -f "$file" ]]; then
    curl -fL --retry 3 "https://github.com/Niko1221/Strata/releases/download/v0.2.42/$file" -o "$file.part"
    mv "$file.part" "$file"
  fi
  echo "25b8d9d11b7c2bb55749509f72b2b05fb67029ce3845f8d0e040f18b82b0a956  $file" | shasum -a 256 -c -
  tar -xzf "$file"
  ./strata --geometry
)
echo 'Setup complete. Keep this folder together.'
