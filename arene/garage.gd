extends RefCounted
## Personnalisation de la Fennec : stickers, palette de peinture et couleurs de turbo.
## Le choix du joueur est enregistré avec les réglages de l'arène (reglages_arene.gd, bloc « garage »).

## [nom, famille, description]. Le rang est le numéro lu par stickers.gdshaderinc.
const STICKERS := [
	["Uni", "Peinture seule", "La couleur principale, sans motif."],
	["Éclats", "Fixe", "Des pointes taillées à la serpe filent vers l'arrière."],
	["Brasier", "Animé", "Des flammes partent de la calandre et lèchent les flancs."],
	["Nébuleuse", "Animé", "Un nuage de gaz dérive lentement entre les étoiles."],
	["Circuit", "Animé", "Des impulsions courent le long des pistes, de l'avant vers l'arrière."],
	["Dissolution", "Animé", "L'accent ronge la peinture grain par grain, puis recule."],
	["Vertige", "Animé", "Des courbes serrées ondulent sans jamais se toucher."],
	["Ruche", "Animé", "Une vague de lumière traverse les alvéoles."],
	["Décalage", "Animé", "L'image saute et sépare ses couleurs, comme un signal perdu."],
	["Bandes", "Fixe", "Deux larges bandes de course et un filet au bas des portes."],
	["Spectre", "Animé", "Toutes les couleurs défilent sur des facettes. La peinture n'a pas d'effet."],
	["Aurore", "Animé", "Des rideaux de lumière flottent sur la carrosserie."],
]

## [nom, couleur]. Une couleur vide fait défiler l'arc-en-ciel.
const TURBOS := [
	["Menthe", "19ffaf"], ["Citron vert", "8dff2a"], ["Or", "ffa80f"], ["Orange", "ff4a06"],
	["Rouge", "ff1010"], ["Rose", "ff6fb5"], ["Magenta", "ff14b8"], ["Violet", "5a1cff"],
	["Cobalt", "1436ff"], ["Ciel", "3fc8ff"], ["Blanc titane", "f2f6ff"], ["Arc-en-ciel", ""],
]

const DEFAUT := {"sticker": 1, "principal": "07171c", "accent": "52dfd4", "turbo": 0}
const COLONNES := 12
const RANGS := 5
const _TONS := [[0.38, 0.98], [0.68, 0.96], [0.94, 0.82], [0.96, 0.48], [0.90, 0.20]]
const _GRIS := [1.0, 0.62, 0.30, 0.11, 0.025]


static func teinte(colonne: int, rang: int) -> Color:
	if colonne == COLONNES - 1:
		return Color(_GRIS[rang], _GRIS[rang], _GRIS[rang] * 1.02)
	return Color.from_hsv(colonne / float(COLONNES - 1), _TONS[rang][0], _TONS[rang][1])


static func couleur_turbo(rang: int, temps := 0.0) -> Color:
	return Color.from_hsv(fposmod(temps * 0.45, 1.0), 0.85, 1.0) if TURBOS[rang][1] == "" else Color(TURBOS[rang][1])


static func valider(perso: Dictionary) -> Dictionary:
	var net := DEFAUT.duplicate()
	for cle in ["sticker", "turbo"]:
		var v: Variant = perso.get(cle)
		if v is float or v is int:
			net[cle] = clampi(int(v), 0, (STICKERS if cle == "sticker" else TURBOS).size() - 1)
	for cle in ["principal", "accent"]:
		var v: Variant = perso.get(cle)
		if v is String and Color.html_is_valid(v):
			net[cle] = v
	return net


static func hasard() -> Dictionary:
	return {"sticker": randi_range(1, STICKERS.size() - 1), "turbo": randi_range(0, TURBOS.size() - 1),
		"principal": teinte(randi_range(0, COLONNES - 1), randi_range(2, RANGS - 1)).to_html(false),
		"accent": teinte(randi_range(0, COLONNES - 1), randi_range(0, 2)).to_html(false)}
