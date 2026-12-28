extends RefCounted
## Le mode libre (première version) : le magasin d'Otto, jour après jour. Les recettes de la journée
## paient les travaux et les robots ; des clients contents en amènent d'autres le lendemain.
## Tout l'état tient dans un dictionnaire (enregistré avec la progression) ; ce fichier fabrique,
## pour chaque journée, un niveau comme les autres (plan, clients, robots), puis fait le bilan.

const PRIX := {"allee": 400, "caisse": 350, "caissier": 500, "laveur": 300}
const SALAIRE := 60  # une caissière, par jour
const MAX_ALLEES := 4
const MAX_CAISSES := 4
const MAX_LAVEURS := 3
const DUREE := 400  # une journée, en secondes du jeu (de 8 h à 20 h)
const NOMS_CAISSIERS := ["Bip", "Bop", "Bap", "Bup"]
const NOMS_LAVEURS := ["Robo", "Roba", "Robi"]

var e: Dictionary = {}  # l'état : jour, argent, clients, allees, caisses, robots_caisse, laveurs, bilan


func _init(etat: Dictionary = {}) -> void:
	e = etat.duplicate(true) if not etat.is_empty() else nouveau()


static func nouveau() -> Dictionary:
	return {"jour": 1, "argent": 100, "clients": 12, "allees": 1, "caisses": 1, "robots_caisse": [], "laveurs": 1, "bilan": {}}


# ---------- le plan du magasin ----------

## Le magasin grandit par le bas : des allées entre deux rayons, puis les caisses, chacune avec sa file.
func plan() -> Array:
	var rows: Array = ["##################", "#GGGGGGGGGGGGGGGG#", "#,,,,,,,,,,,,,,,,#", "#,,RRRRRRRRRRRR,,#"]
	for a in int(e.allees):
		rows.append("#,,............,,#")
		rows.append("#,,RRRRRRRRRRRR,,#")
	rows.append("#,,,,,,,,,,,,,,,,#")
	for k in int(e.caisses):
		rows.append("#,,KKKKKKKKK,,,,,#")
		rows.append("#,,,,,,,,,,,,,,,,#")
	rows.append("#O################")
	return rows


func ligne_caisse(k: int) -> int:
	return 5 + 2 * int(e.allees) + 2 * k


func ligne_allee(a: int) -> int:
	return 4 + 2 * a


# ---------- la journée ----------

## Le niveau du jour, comme les niveaux du scénario (tout Python est ouvert).
func niveau() -> Dictionary:
	var robots: Array = []
	for i in int(e.laveurs):
		robots.append({"id": "robo%d" % (i + 1), "nom": NOMS_LAVEURS[i % NOMS_LAVEURS.size()],
			"depart": [3 + 2 * (i / int(e.allees)), ligne_allee(i % int(e.allees))], "orientation": "est",
			"api": ["deplacer", "ligne", "colonne", "nettoyer", "sol", "regarder", "attendre"], "code_initial": ""})
	for k in e.robots_caisse:
		robots.append({"id": "bip%d" % (int(k) + 1), "nom": NOMS_CAISSIERS[int(k) % NOMS_CAISSIERS.size()],
			"depart": [3, ligne_caisse(int(k))], "orientation": "est", "caissier": true,
			"api": ["scan_termine", "liste_prix", "encaisser", "attendre"],
			"code_initial": "# scan_termine() : vrai quand tous les articles du client sont passés\n# liste_prix() : la liste des prix ; encaisser(somme) : le client paie\n"})
	var n := int(e.clients)
	return {
		"id": "libre", "libre": true, "apparence": "libre%d" % int(e.jour), "theme": "magasin", "titre": "Jour %d" % int(e.jour),
		"enonce": _enonce(), "plan": plan(), "reflexion": 2000, "panne_defaite": false,
		"clients": {"nombre": n, "apparition": [2, 6], "ecart": maxi(4, int(DUREE * 0.7 / float(maxi(1, n)))),
			"periode": 3, "renverse": 0.35, "pause": 0.2, "sens_unique": true},
		"duree": DUREE, "objectif": "tenir", "mecontentement_max": 100000, "heures": [8.0, 20.0],
		"caisse": {"mode": "prix", "patience": 30},
		"communes": true, "communes_initial": "",
		"partage": {"tableau": "tableau[cle] : un dictionnaire partagé par tous les robots du magasin, pour se transmettre ce que l'on veut"},
		"robots": robots,
		"api": ["deplacer", "ligne", "colonne", "nettoyer", "sol", "regarder", "attendre"],
		"syntaxe": ["boucle_while", "conditions", "boucle_for", "variables", "arithmetique", "fonctions", "listes", "dictionnaires"],
		"builtins": ["range", "len", "print", "abs", "min", "max", "int", "str"],
		"code_initial": "",
	}


func _enonce() -> String:
	var t := ""
	if int(e.jour) == 1:
		t += "Le magasin est à toi. Otto te confie une petite boutique : une allée, une caisse tenue par une caissière, et Robo, le robot laveur. Chaque soir, tu fais les comptes ; avec l'argent gagné, tu agrandis le magasin et tu achètes des robots.\n\nDes clients contents en amènent d'autres le lendemain. Des clients mécontents (une tache, une attente trop longue, un prix faux) font fuir les suivants.\n\nPour commencer, programme Robo pour qu'il nettoie l'allée. Attention : quand le magasin s'agrandit, un programme qui compte les cases à la main ne suit plus.\n\n"
	t += "Jour %d. En caisse : %d ₽. Aujourd'hui, %d clients sont attendus." % [int(e.jour), int(e.argent), int(e.clients)]
	var humains: int = int(e.caisses) - e.robots_caisse.size()
	if humains > 0:
		t += " %s : %d ₽ de salaire ce soir." % ["Une caissière" if humains == 1 else "%d caissières" % humains, humains * SALAIRE]
	return t


## Fin de la journée : on fait les comptes, on prépare demain. Retourne le bilan.
func fin_journee(w) -> Dictionary:
	var humains: int = int(e.caisses) - e.robots_caisse.size()
	var salaires: int = humains * SALAIRE
	var recette := int(round(float(w.recette) * (1.0 + 0.25 * float(int(e.allees) - 1))))  # plus d'allées : de plus gros paniers
	var mec := int(w.mecontentement)
	var venus := int(w.clients_venus) if "clients_venus" in w else int(e.clients)
	var ratio := float(mec) / float(maxi(1, venus))
	var avant := int(e.clients)
	var apres := avant
	var avis := ""
	if ratio <= 0.05:
		apres = avant + maxi(2, int(round(avant * 0.2)))
		avis = "Les clients sont ravis : ils en parlent autour d'eux."
	elif ratio <= 0.15:
		apres = avant + maxi(1, int(round(avant * 0.05)))
		avis = "La plupart des clients sont contents."
	elif ratio <= 0.3:
		avis = "Trop de clients mécontents : personne de plus demain."
	else:
		apres = avant - maxi(1, int(round(avant * 0.15)))
		avis = "Beaucoup de clients sont repartis fâchés : il en viendra moins demain."
	var cap := capacite()
	if apres > cap:
		apres = cap
		avis += " Le magasin est plein : pour plus de clients, il faut l'agrandir (une allée ou une caisse de plus)."
	apres = maxi(8, apres)
	var b := {"jour": int(e.jour), "venus": venus, "servis": int(w.clients_servis) if "clients_servis" in w else venus,
		"mec": mec, "recette": recette, "salaires": salaires, "benefice": recette - salaires,
		"demain": apres, "avis": avis}
	e.argent = int(e.argent) + recette - salaires
	e.clients = apres
	e.jour = int(e.jour) + 1
	e.bilan = b
	return b


## Le plus de clients que le magasin peut accueillir en une journée.
func capacite() -> int:
	return mini(14 + 12 * (int(e.allees) - 1), 16 + 14 * (int(e.caisses) - 1))


# ---------- les achats ----------

## Les achats possibles ce soir : [clé, texte, prix, possible, raison si impossible].
func achats() -> Array:
	var out: Array = []
	var ok_a := int(e.allees) < MAX_ALLEES
	out.append(["allee", "Agrandir : une allée de plus (des paniers plus gros, plus de place)", PRIX.allee, ok_a, "" if ok_a else "le magasin ne peut pas grandir plus"])
	var ok_c := int(e.caisses) < MAX_CAISSES
	out.append(["caisse", "Une caisse de plus, avec une caissière (%d ₽ de salaire par jour)" % SALAIRE, PRIX.caisse, ok_c, "" if ok_c else "plus de place pour une caisse"])
	for k in int(e.caisses):
		if not e.robots_caisse.has(k):
			out.append(["caissier:%d" % k, "Un robot caissier à la caisse %d (plus de salaire à payer)" % (k + 1), PRIX.caissier, true, ""])
			break
	var ok_l := int(e.laveurs) < MAX_LAVEURS
	out.append(["laveur", "Un robot laveur de plus", PRIX.laveur, ok_l, "" if ok_l else "trois laveurs au plus"])
	return out


func acheter(cle: String) -> bool:
	for a in achats():
		if a[0] == cle and a[3] and int(e.argent) >= int(a[2]):
			e.argent = int(e.argent) - int(a[2])
			if cle == "allee":
				e.allees = int(e.allees) + 1
			elif cle == "caisse":
				e.caisses = int(e.caisses) + 1
			elif cle == "laveur":
				e.laveurs = int(e.laveurs) + 1
			elif cle.begins_with("caissier:"):
				e.robots_caisse.append(int(cle.split(":")[1]))
			return true
	return false
