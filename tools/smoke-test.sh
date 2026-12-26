#!/usr/bin/env bash
# Lance build/dist/BH.EXE dans DOSBox, sans écran, et vérifie que le menu,
# le jeu à 1 joueur, le jeu à 2 joueurs et la page d'information s'affichent.
# Les captures sont déposées dans build/screenshots.
#
# Prérequis Ubuntu : sudo apt-get install dosbox xvfb xdotool imagemagick
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
DIST=$ROOT/build/dist
SHOTS=$ROOT/build/screenshots
TMP=$(mktemp -d)
PIDS=()

cleanup() {
  for pid in "${PIDS[@]}"; do kill "$pid" 2>/dev/null || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT

press() { xdotool keydown "$1"; sleep 0.05; xdotool keyup "$1"; sleep "$2"; }

fail() {
  echo "ÉCHEC $1" >&2
  cat "$TMP/dosbox.log" >&2
  exit 1
}

# Attend une image d'au moins $2 couleurs, jusqu'à 20 secondes. Elle doit aussi
# différer nettement de l'écran précédent $3, sinon la touche n'a rien fait.
check() {
  local colors=0 changed=0 try
  for try in $(seq 20); do
    [ ! -e "$TMP/c/EXITED" ] || fail "$1 : le jeu s'est arrêté"
    kill -0 "$DOSBOX" 2>/dev/null || fail "$1 : DOSBox s'est arrêté"
    import -window root "$SHOTS/$1.png"
    colors=$(identify -format %k "$SHOTS/$1.png")
    # compare renvoie 1 quand les images diffèrent
    [ -z "${3:-}" ] || changed=$(compare -metric AE "$SHOTS/$3.png" "$SHOTS/$1.png" null: 2>&1) || true
    if [ "$colors" -ge "$2" ] && { [ -z "${3:-}" ] || [ "${changed%%.*}" -ge 5000 ]; }; then
      echo "OK $1 ($colors couleurs${3:+, $changed pixels changés depuis $3})"
      return
    fi
    sleep 1
  done
  fail "$1 : $colors couleurs (minimum $2)${3:+, $changed pixels changés depuis $3 (minimum 5000)}"
}

start_game() {
  rm -rf "$TMP/c"
  cp -r "$DIST" "$TMP/c"
  dosbox -conf "$TMP/dosbox.conf" >"$TMP/dosbox.log" 2>&1 &
  DOSBOX=$!
  PIDS+=("$DOSBOX")
  sleep 2
  check menu 50
  sleep 2 # le menu ne lit le clavier qu'une fois affiché
}

stop_game() { kill "$DOSBOX"; wait "$DOSBOX" 2>/dev/null || true; }

rm -rf "$SHOTS"
mkdir -p "$SHOTS"
cat > "$TMP/dosbox.conf" <<CONF
[sdl]
output=surface
[dosbox]
memsize=16
[cpu]
cycles=fixed 20000
[mixer]
nosound=true
[autoexec]
mount c $TMP/c
c:
BH.EXE
echo fin > EXITED
CONF

export DISPLAY=:${SMOKE_DISPLAY:-99} SDL_VIDEODRIVER=x11
Xvfb "$DISPLAY" -screen 0 800x600x24 >/dev/null 2>&1 &
PIDS+=($!)
sleep 1

start_game
press Return 6
check 1-joueur 50 menu
stop_game

start_game
press Down 0.6
press Return 6
check 2-joueurs-selection 20 menu
press Return 0.8
press space 5
check 2-joueurs 20 2-joueurs-selection
stop_game

start_game
press Down 0.6
press Down 0.6
press Return 6
check options 50 menu
press Down 0.6
press Down 0.6
press Return 3
check info 50 options
stop_game
