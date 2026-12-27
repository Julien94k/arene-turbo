#!/usr/bin/env bash
# Parcourt le jeu et enregistre des images dans captures/<scénario>/ (tests/capture.gd).
# usage : outils/capturer.sh [jeu_libre bots match garage]
# Sous Windows, la fenêtre s'ouvre sur un bureau caché. Sous Linux sans écran, dans un écran virtuel (xvfb-run).
set -uo pipefail
. "$(dirname "$0")/godot.sh"
[ $# -eq 0 ] && set -- jeu_libre bots match garage
"$GODOT" --headless --path "$RACINE" --import >/dev/null 2>&1
code=0
for s in "$@"; do
	dossier="$RACINE/captures/$s"
	rm -rf "$dossier"
	mkdir -p "$dossier"
	journal="$dossier/journal.txt"
	if command -v cygpath >/dev/null; then
		# Une manette tenue pour un autre jeu agirait aussi dans la fenêtre cachée : SDL n'en ouvre aucune.
		BUREAU_CACHE_COMMANDE="$(printf '%s\n' "$(cygpath -w "$GODOT")" --path "$(cygpath -w "$RACINE")" res://tests/capture.tscn -- \
			"--scenario=$s" "--dossier=$(cygpath -m "$dossier")")" SDL_XINPUT_ENABLED=0 SDL_JOYSTICK_RAWINPUT=0 SDL_JOYSTICK_HIDAPI=0 SDL_DIRECTINPUT_ENABLED=0 \
			SDL_JOYSTICK_DIRECTINPUT=0 SDL_JOYSTICK_WGI=0 SDL_JOYSTICK_GAMEINPUT=0 \
			powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$RACINE/outils/bureau_cache.ps1")" 420 > "$journal" 2>&1
	else
		ecran=()
		[ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && ecran=(xvfb-run -a -s "-screen 0 1280x720x24")
		"${ecran[@]}" timeout 1200 "$GODOT" --path "$RACINE" res://tests/capture.tscn -- "--scenario=$s" "--dossier=$dossier" > "$journal" 2>&1
	fi
	if grep -q "scénario terminé" "$journal" && ! grep -q "SCRIPT ERROR\|Assertion" "$journal"; then
		echo "$s : ok, $(ls "$dossier"/*.png | wc -l) images"
	else
		echo "$s : ÉCHEC, voir captures/$s/journal.txt"
		code=1
	fi
done
exit $code
