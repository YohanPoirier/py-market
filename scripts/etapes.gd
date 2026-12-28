extends RefCounted
## Un niveau en plusieurs étapes (le tuto) : le niveau de base donne le magasin et les robots, chaque
## étape (clé « etapes ») ajoute ou remplace ce qui change : l'heure, les taches, les fonctions, la
## mémoire, les clients, l'énoncé, la solution… et la case de départ du robot (« depart »).
## Le jeu joue l'étape k comme un niveau ordinaire : etape(base, k) en fait le niveau complet.

static func etape(base: Dictionary, k: int) -> Dictionary:
	var et: Array = base.get("etapes", [])
	var lv := base.duplicate(true)
	if et.is_empty():
		return lv
	k = clampi(k, 0, et.size() - 1)
	var e: Dictionary = et[k]
	for key in e:
		if key == "depart" or key == "orientation":
			continue
		lv[key] = e[key]
	if e.has("depart"):
		for r in lv.robots:
			if r.id == "robo":
				r["depart"] = e.depart
				r["orientation"] = e.get("orientation", r.get("orientation", "est"))
	lv["etape"] = k
	lv["nb_etapes"] = et.size()
	return lv


## La solution de la dernière étape (pour un robot qui reprend tel quel le programme du tuto).
static func derniere_solution(base: Dictionary, robot_id: String) -> String:
	var et: Array = base.get("etapes", [])
	if et.is_empty():
		return String(base.get("solutions", {}).get(robot_id, ""))
	return String(et[-1].get("solutions", {}).get(robot_id, ""))
