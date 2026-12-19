# Trouve Godot 4.7 (à « sourcer »). GODOT=chemin pour forcer un exécutable.
RACINE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [ -z "${GODOT:-}" ]; then
	for candidat in "$RACINE"/godot/Godot_v4.7*_win64.exe "$RACINE"/godot/Godot_v4.7*_linux.* godot4 godot; do
		if [[ "$candidat" != *_console.exe ]] && command -v "$candidat" >/dev/null 2>&1; then GODOT="$(command -v "$candidat")"; break; fi
	done
fi
if [ -z "${GODOT:-}" ]; then
	echo "Godot 4.7 introuvable : le mettre dans godot/ ou donner GODOT=chemin." >&2
	exit 1
fi
