#!/bin/sh
# Builds a universal (Apple silicon + Intel) FFPiP.app and packs it into dist/FFPiP.zip for a release.
set -eu
cd "$(dirname "$0")"
ARCHS="arm64 x86_64" ./build.sh
rm -rf dist
mkdir -p dist
ditto -c -k --keepParent build/FFPiP.app dist/FFPiP.zip
echo "Packed dist/FFPiP.zip"
