#!/usr/bin/env bash
# Recompile Black Hell (MS-DOS, 16 bits) avec Free Pascal.
#
# Prérequis : fpc 3.2, nasm, make, curl, patch, iconv
#   Ubuntu : sudo apt-get install fp-compiler nasm make curl patch
#   macOS  : xcode-select --install, puis brew install fpc nasm
#
# Le compilateur croisé i8086 est construit une seule fois, dans build/fpc.
# Le jeu prêt à lancer est déposé dans build/dist. BIN/ n'est jamais modifié.
set -euo pipefail

FPC_VERSION=3.2.2
FPC_TAG=release_${FPC_VERSION//./_}
FPC_URL=https://gitlab.com/freepascal.org/fpc/source/-/archive/$FPC_TAG/source-$FPC_TAG.tar.gz
FPC_SHA256=c15ae8c7b1fd1e6da4194d669d538b833516af3251afca5de5bec50727c3528f

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BUILD=$ROOT/build
FPC_HOME=$BUILD/fpc
WORK=$BUILD/src
DIST=$BUILD/dist

# Modèle mémoire Large (pointeurs far, comme Turbo Pascal), code 80286 ({$G+}).
# -n ignore le fpc.cfg de la machine, -CX -XX n'embarque que le code utilisé.
TARGET_OPTS="-n -WmLarge -Cp80286 -CX -XX"

sha256() {
  if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1
}

build_compiler() {
  local tmp=$BUILD/fpc-src log=$BUILD/fpc.log src host_opts=
  echo "Construction du compilateur croisé Free Pascal $FPC_VERSION (journal : $log)"
  rm -rf "$tmp" "$FPC_HOME"
  mkdir -p "$tmp/bin" "$FPC_HOME/units"
  curl -fsSL --retry 3 -o "$tmp/fpc.tar.gz" "$FPC_URL"
  if [ "$(sha256 "$tmp/fpc.tar.gz")" != "$FPC_SHA256" ]; then
    echo "Somme de contrôle inattendue pour $FPC_URL" >&2
    exit 1
  fi
  tar xzf "$tmp/fpc.tar.gz" -C "$tmp"
  src=$tmp/source-$FPC_TAG
  # Sur macOS, l'éditeur de liens ne trouve la bibliothèque C que dans le SDK
  if [ "$(uname)" = Darwin ]; then host_opts=-XR$(xcrun --show-sdk-path); fi
  # Les processeurs ARM n'ont pas les réels 80 bits du x86 : le compilateur doit
  # les émuler, avec deux unités que Free Pascal ne construit pas sur macOS
  case $(uname -m) in
    arm64|aarch64)
      host_opts="$host_opts -dFPC_SOFT_FPUX80"
      cp "$src/rtl/inc/sfpux80.pp" "$src/rtl/inc/softfpu.pp" "$src/compiler/"
      ;;
  esac
  # Les Makefile de Free Pascal cherchent l'assembleur sous ce nom
  ln -s "$(command -v nasm)" "$tmp/bin/msdos-nasm"
  if ! {
    make -C "$src" compiler_cycle FPC="$(command -v fpc)" OS_TARGET=msdos CPU_TARGET=i8086 RELEASE=1 \
      OPT="$host_opts" &&
    PATH="$tmp/bin:$PATH" make -C "$src/rtl" all FPC="$src/compiler/ppcross8086" \
      OS_TARGET=msdos CPU_TARGET=i8086 BINUTILSPREFIX=msdos- OPT="$TARGET_OPTS" &&
    "$src/compiler/ppcross8086" -Tmsdos $TARGET_OPTS -Fu"$src/rtl/units/msdos" \
      -Fi"$src/packages/rtl-console/src/inc" -FU"$src/rtl/units/msdos" \
      "$src/packages/rtl-console/src/msdos/crt.pp"
  } >"$log" 2>&1; then
    tail -n 40 "$log" >&2
    exit 1
  fi
  cp "$src"/rtl/units/msdos/* "$FPC_HOME/units/"
  # Copié en dernier : sa présence indique une construction complète
  cp "$src/compiler/ppcross8086" "$FPC_HOME/ppcross8086"
  rm -rf "$tmp"
}

compile() {
  "$FPC_HOME/ppcross8086" -Tmsdos $TARGET_OPTS -Mtp -Rintel -B -v0we \
    -Fu"$FPC_HOME/units" "$1"
}

[ -x "$FPC_HOME/ppcross8086" ] || build_compiler

rm -rf "$WORK" "$DIST"
mkdir -p "$WORK" "$DIST"
cp "$ROOT"/SRC/*.PAS "$WORK/"
cd "$WORK"
patch --binary -p1 < "$ROOT/tools/free-pascal/black-hell.patch"
# Les sources sont en UTF-8 dans git : retour à la page de codes DOS
for f in *.PAS; do
  iconv -f UTF-8 -t CP437 "$f" > "$f.dos"
  mv "$f.dos" "$f"
done
compile BH.PAS
compile SETUP.PAS

cp "$ROOT"/BIN/* "$DIST/"
rm -f "$DIST/BH.EXE" "$DIST/SETUP.EXE" "$DIST/OPTIONS.TPU"
cp BH.exe "$DIST/BH.EXE"
cp SETUP.exe "$DIST/SETUP.EXE"
echo "Jeu recompilé : $DIST/BH.EXE"
