#!/usr/bin/env bash
# Lance le jeu. La première fois, importe les images et les sons.
. "$(dirname "$0")/outils/godot.sh"
[ -d "$RACINE/.godot/imported" ] || "$GODOT" --headless --path "$RACINE" --import
exec "$GODOT" --path "$RACINE"
