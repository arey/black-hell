#!/usr/bin/env bash
# Builds the browser version in build/web: the page, js-dos (DOSBox in WebAssembly) and the 1995 game.
# Needs bash, npm, node, tar and zip.
set -euo pipefail

JSDOS_VERSION=8.5.4
JSDOS_INTEGRITY=sha512-NpYDvulMUxiRf61g43hs9IVCYumIhEIES6+WDbwoAzxkz46/HpBdhh6Aj+NN/mJI4ugx8hc5tqCOTrRGOxQfsA==

root=$(cd "$(dirname "$0")/.." && pwd)
out=$root/build/web
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

(cd "$tmp" && npm pack --silent "js-dos@$JSDOS_VERSION" >/dev/null)
archive=$tmp/js-dos-$JSDOS_VERSION.tgz
actual=sha512-$(node -e 'process.stdout.write(require("crypto").createHash("sha512").update(require("fs").readFileSync(process.argv[1])).digest("base64"))' "$archive")
if [ "$actual" != "$JSDOS_INTEGRITY" ]; then
    echo "js-dos $JSDOS_VERSION: unexpected checksum $actual" >&2
    exit 1
fi
tar -xzf "$archive" -C "$tmp"

rm -rf "$out"
mkdir -p "$out/emulators" "$tmp/bundle/.jsdos"
cp "$root/web/index.html" "$tmp/package/dist/js-dos.js" "$tmp/package/dist/js-dos.css" "$out/"
for file in emulators.js wdosbox.js wdosbox.wasm wlibzip.js wlibzip.wasm; do
    cp "$tmp/package/dist/emulators/$file" "$out/emulators/"
done

# A js-dos bundle is a zip of the DOS drive and .jsdos/dosbox.conf.
cp "$root"/BIN/* "$tmp/bundle/"
rm "$tmp/bundle/"{CHKLIST.MS,CODEPAL.EXE,OPTIONS.TPU,SETUP.EXE}
cp "$root/web/dosbox.conf" "$tmp/bundle/.jsdos/"
(cd "$tmp/bundle" && zip -qr "$out/black-hell.jsdos" .)

echo "Built in $out"
