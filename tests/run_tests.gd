extends SceneTree
## Lancer :  godot --headless --path . -s tests/run_tests.gd
## (code de sortie 0 si tout passe, 1 sinon)

const Interp = preload("res://scripts/interpreter.gd")
const Libre = preload("res://scripts/libre.gd")
const VM = preload("res://scripts/vm.gd")
const World = preload("res://scripts/world.gd")
const Etapes = preload("res://scripts/etapes.gd")
const Debogueur = preload("res://scripts/debogueur.gd")
const PyOps = preload("res://scripts/pyops.gd")

const ALL_SYNTAX := ["boucle_while", "conditions", "variables", "arithmetique", "boucle_for", "fonctions", "listes", "dictionnaires"]
const ALL_BUILTINS := ["print", "range", "abs", "min", "max", "int", "str", "len"]

var fails := 0
var passed := 0


func _init() -> void:
	test_cases()
	test_errors()
	test_gating()
	test_levels()
	test_debogueur()
	test_produit()
	test_caisses()
	test_fin_journee()
	test_tenues()
	test_deplacer()
	test_pas_de_bousculade()
	test_hs()
	test_reflexion()
	test_tuto()
	test_noms_inconnus()
	test_mur()
	test_plan()
	test_debug_couloirs()
	test_monnaie()
	test_stands()
	test_partage_communes()
	test_libre()
	test_drive()
	test_mauvaises()
	print("")
	print("=== %d tests réussis, %d échecs ===" % [passed, fails])
	quit(1 if fails > 0 else 0)


func ok(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		passed += 1
	else:
		fails += 1
		print("ÉCHEC : %s %s" % [name, detail])


# ---------- 1. comparaison avec CPython ----------

func run_program(src: String) -> Dictionary:
	var res := Interp.compile(src, ALL_SYNTAX, [], ALL_BUILTINS)
	if not res.ok:
		return {"error": "Ligne %d : %s" % [res.line, res.msg], "out": []}
	var vm := VM.new(res.code, null, ALL_BUILTINS)
	vm.budget = 100000000
	var guard := 0
	while not vm.done and vm.error.is_empty() and guard < 100:
		vm.step()
		guard += 1
	if not vm.error.is_empty():
		return {"error": "Ligne %d : %s" % [vm.error.line, vm.error.msg], "out": vm.printed}
	return {"error": "", "out": vm.printed}


func test_cases() -> void:
	var dir := DirAccess.open("res://tests/cases")
	var names: Array = []
	for f in dir.get_files():
		if f.ends_with(".py"):
			names.append(f.trim_suffix(".py"))
	names.sort()
	for name in names:
		var src := FileAccess.get_file_as_string("res://tests/cases/%s.py" % name)
		var expected := FileAccess.get_file_as_string("res://tests/cases/%s.out" % name)
		var r := run_program(src)
		var got_text := ""
		for line in r.out:
			got_text += str(line) + "\n"
		if r.error != "":
			ok(false, "CPython/" + name, "erreur : " + r.error + " (après %d lignes de sortie)" % r.out.size())
			continue
		if got_text == expected:
			ok(true, "CPython/" + name)
		else:
			var gl := got_text.split("\n")
			var el := expected.split("\n")
			var bad := 0
			while bad < mini(gl.size(), el.size()) and gl[bad] == el[bad]:
				bad += 1
			var g := gl[bad] if bad < gl.size() else "(rien)"
			var e := el[bad] if bad < el.size() else "(rien)"
			ok(false, "CPython/" + name, "ligne de sortie %d : obtenu « %s », attendu « %s »" % [bad + 1, g, e])
	print("%d programmes comparés à CPython" % names.size())


# ---------- 2. erreurs d'exécution et de syntaxe ----------

func expect_error(name: String, src: String, line: int, fragment: String) -> void:
	var r := run_program(src)
	var msg: String = r.error
	ok(msg.begins_with("Ligne %d" % line) and msg.contains(fragment), "erreur/" + name,
		"obtenu « %s », attendu ligne %d contenant « %s »" % [msg, line, fragment])


func test_errors() -> void:
	expect_error("div0", "x = 1\ny = 0\nprint(x // y)\n", 3, "ZeroDivisionError")
	expect_error("div0_float", "print(1 / 0)\n", 1, "ZeroDivisionError")
	expect_error("mod0", "print(5 % 0)\n", 1, "ZeroDivisionError")
	expect_error("nom_inconnu", "a = 1\nprint(b)\n", 2, "NameError")
	expect_error("parentheses_oubliees", "t = [1]\nn = len\n", 2, "il manque les parenthèses après « len »")
	expect_error("parentheses_oubliees_def", "def f():\n    return 1\nx = f\n", 3, "écris f().")
	expect_error("parentheses_oubliees_args", "def f(a, b):\n    return a\nprint(f)\n", 3, "écris f(a, b).")
	expect_error("argument_sans_parentheses", "print 3\n", 1, "Écris print(3).")
	expect_error("argument_sans_parentheses_appel", "t = [1]\nprint len(t)\n", 2, "Écris print(len(t)).")
	expect_error("argument_sans_parentheses_texte", "print \"bonjour\"\n", 1, "Écris print(\"bonjour\").")
	expect_error("type", "print(\"a\" + 1)\n", 1, "TypeError")
	expect_error("comparaison_types", "print(\"a\" < 1)\n", 1, "TypeError")
	expect_error("import", "x = 1\nimport math\n", 2, "pas disponible")
	expect_error("return_hors_def", "x = 1\nreturn x\n", 2, "en dehors d'une fonction")
	expect_error("def_dans_boucle", "while True:\n    def f():\n        pass\n", 2, "tout à gauche")
	expect_error("def_mauvais_nombre", "def f(a, b):\n    return a\nprint(f(1))\n", 3, "attend 2 argument")
	expect_error("recursion_infinie", "def f(n):\n    return f(n + 1)\nprint(f(0))\n", 2, "RecursionError")
	expect_error("locale_hors_fonction", "def f():\n    y = 2\nf()\nprint(y)\n", 4, "NameError")
	expect_error("appel_avant_def", "print(f(1))\ndef f(x):\n    return x\n", 1, "NameError")
	expect_error("cle_absente", "d = {\"a\": 1}\nprint(d[\"b\"])\n", 2, "KeyError")
	expect_error("accolade", "d = {\"a\" 1}\n", 1, "« : »")
	expect_error("in_entier", "print(1 in 5)\n", 1, "TypeError")
	expect_error("indice_hors_liste", "t = [1, 2]\nprint(t[2])\n", 2, "IndexError")
	expect_error("tuple_non_modifiable", "p = (1, 2)\np[0] = 3\n", 2, "ne se modifie pas")
	expect_error("methode_inconnue", "t = []\nt.ajouter(3)\n", 2, "AttributeError")
	expect_error("crochet_non_ferme", "t = [1, 2\n", 1, "crochet")
	expect_error("pop_vide", "t = []\nt.pop()\n", 2, "IndexError")
	expect_error("unpack_trop", "a, b = 1, 2, 3\n", 1, "ValueError")
	expect_error("unpack_pas_tuple", "x = 3\na, b = x\n", 2, "TypeError")
	expect_error("unpack_cible", "a, 3 = 1, 2\n", 1, "noms de variables")
	expect_error("def_nom_materiel", "def print(x):\n    pass\n", 1, "déjà une fonction")
	expect_error("parenthese", "print((1 + 2)\n", 1, "parenthèse")
	expect_error("deux_points", "if 1\n    pass\n", 1, "«")
	expect_error("indentation", "if 1:\npass\n", 2, "bloc indenté")
	expect_error("indentation_incoherente", "if 1:\n        x = 1\n    y = 2\n", 3, "indentation")
	expect_error("tabulation", "if 1:\n\tx = 1\n", 2, "espaces")
	expect_error("break_hors_boucle", "break\n", 1, "boucle")
	expect_error("for_pas_range", "for i in 5:\n    pass\n", 1, "range")
	expect_error("range0", "for i in range(0, 5, 0):\n    pass\n", 1, "ValueError")
	expect_error("affectation_invalide", "3 = x\n", 1, "affecter")
	expect_error("caractere", "x = 3 $ 4\n", 1, "Caractère")
	expect_error("texte_non_termine", "print(\"abc)\n", 1, "Texte non terminé")
	# boucle sans action : pas une erreur, le robot perd son tour (thinking), sans aucun message
	var res := Interp.compile("while True:\n    pass\n", ALL_SYNTAX, [], ALL_BUILTINS)
	var vm := VM.new(res.code, null, ALL_BUILTINS)
	vm.step()
	vm.step()
	ok(vm.error.is_empty() and vm.thinking, "boucle sans action = le robot perd son tour (cerveau), pas une erreur")


# ---------- 3. déblocage progressif ----------

func gate(src: String, syntaxe: Array) -> String:
	var res := Interp.compile(src, syntaxe, ["avancer"], ["print", "range"])
	return "" if res.ok else "Ligne %d : %s" % [res.line, res.msg]


func test_gating() -> void:
	ok(gate("while True:\n    avancer()\n", ["boucle_while"]) == "", "gating/while_ok")
	ok(gate("avancer()\n", []) == "", "gating/appel_ok")
	var ml := gate("t = []\n", ["variables"])
	ok(ml.contains("liste") and ml.contains("plus loin"), "gating/liste_refusee", ml)
	var mf := gate("def f():\n    avancer()\n", ["boucle_while"])
	ok(mf.begins_with("Ligne 1") and mf.contains("def") and mf.contains("plus loin"), "gating/def_refuse", mf)
	ok(gate("def f():\n    avancer()\nf()\n", ["fonctions"]) == "", "gating/def_ok")
	mf = gate("def avancer():\n    pass\n", ["fonctions"])
	ok(mf.contains("déjà une fonction du robot"), "gating/def_nom_materiel", mf)
	var m := gate("while True:\n    avancer()\n", [])
	ok(m.begins_with("Ligne 1") and m.contains("while") and m.contains("plus loin"), "gating/while_refuse", m)
	m = gate("if True:\n    avancer()\n", ["boucle_while"])
	ok(m.begins_with("Ligne 1") and m.contains("if") and m.contains("plus loin"), "gating/if_refuse", m)
	m = gate("x = 3\n", ["boucle_while", "conditions"])
	ok(m.begins_with("Ligne 1") and m.contains("plus loin"), "gating/variable_refusee", m)
	m = gate("while not True:\n    avancer()\n", ["boucle_while"])
	ok(m.contains("not") and m.contains("plus loin"), "gating/not_refuse", m)
	m = gate("while True:\n    avancer()\n    avancer() + 1\n", ["boucle_while"])
	ok(m.begins_with("Ligne 3") and m.contains("plus loin"), "gating/calcul_refuse", m)
	m = gate("for i in range(3):\n    avancer()\n", ["boucle_while", "conditions", "variables", "arithmetique"])
	ok(m.begins_with("Ligne 1") and m.contains("plus loin"), "gating/for_refuse", m)
	m = gate("for i in range(3):\n    avancer()\n", ["boucle_for", "variables"])
	ok(m == "", "gating/for_ok", m)
	m = gate("reculer()\n", [])
	ok(m == "", "gating/fonction inconnue : pas d'erreur avant l'exécution", m)


# ---------- 4. niveaux : la solution de référence doit gagner ----------

## « tuto#3 » : l'étape 3 (comptée de 0) du niveau à étapes « tuto ».
func load_level(id: String) -> Dictionary:
	var k := -1
	if id.contains("#"):
		k = int(id.get_slice("#", 1))
		id = id.get_slice("#", 0)
	var txt := FileAccess.get_file_as_string("res://levels/%s.json" % id)
	var d = JSON.parse_string(txt)
	if not d is Dictionary:
		return {}
	if d.has("etapes"):
		return Etapes.etape(d, maxi(k, 0))
	return d


## La liste des niveaux, chaque étape d'un niveau à étapes comptant pour un niveau.
func niveaux_index() -> Array:
	var out: Array = []
	for id in JSON.parse_string(FileAccess.get_file_as_string("res://levels/index.json")):
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://levels/%s.json" % id))
		if d is Dictionary and d.has("etapes"):
			for k in d.etapes.size():
				out.append("%s#%d" % [id, k])
		else:
			out.append(id)
	return out


func compile_all(level: Dictionary, sources: Dictionary) -> Dictionary:
	var compiled := {}
	for id in sources:
		if String(id).begins_with("#"):
			continue
		var spec := {}
		for sp in level.get("robots", []):
			if sp.id == id:
				spec = sp
		var lib := ""
		if spec.has("importe"):
			lib = load_level(spec.importe.niveau).solutions[spec.importe.get("robot", id)]
		var com := ""  # fonctions communes : la solution, pour les robots qui ne sont pas repris tels quels
		if level.get("communes", false) and not (spec.has("fige") or spec.get("lecture_seule", false)):
			com = String(sources.get("#communes", level.get("solution_communes", "")))
		var res := Interp.compile_robot(level, spec, sources[id], lib, com)
		if not res.ok:
			print("   (compilation %s) Ligne %d : %s" % [id, res.line, res.msg])
			return {}
		compiled[id] = res.code
	return compiled


func play(level: Dictionary, compiled: Dictionary, seed_value: int) -> World:
	var w := World.new(level, compiled, seed_value)
	var guard := 0
	while w.status == "en_cours" and guard < 1000:
		w.tick()
		guard += 1
	return w


func test_produit() -> void:
	# scène 5 : frotter toutes les cases prend trop de temps (le magasin ouvre) : on perd
	var lv := load_level("tuto#4")
	var c := compile_all(lv, {"robo": "nettoyer()\nfor i in range(9):\n    deplacer(ouest)\n    nettoyer()\n"})
	var lost := 0
	for s in range(1, 21):
		if play(lv, c, s).status == "defaite":
			lost += 1
	ok(lost == 20, "taches/frotter partout : trop lent", "(%d/20)" % lost)
	# frotter une case propre n'est pas une panne, juste du temps perdu
	var w := World.new(lv, compile_all(lv, {"robo": "nettoyer()\n"}), 1)
	w.tick()
	w.tick()
	ok(not w.robots[0].hs, "taches/case propre : pas de panne")
	# scène 7 : un seul passage ne suffit pas pour les taches tenaces
	var l7 := load_level("tuto#5")
	var c7 := compile_all(l7, {"robo": "for i in range(9):\n    deplacer(est)\n    if sol() == \"sale\":\n        nettoyer()\n"})
	lost = 0
	for s in range(1, 41):
		if play(l7, c7, s).status == "defaite":
			lost += 1
	ok(lost >= 35, "taches tenaces/un seul passage : perd presque toujours", "(%d/40)" % lost)


func test_deplacer() -> void:
	# le robot laveur se déplace dans une direction absolue, sans orientation
	var lv := load_level("tuto#1")
	var w := World.new(lv, compile_all(lv, {"robo": "deplacer(est)\ndeplacer(ouest)\ndeplacer(est)\nnettoyer()\n"}), 1)
	var g := 0
	while w.status == "en_cours" and g < 100:
		w.tick()
		g += 1
	ok(w.status == "victoire", "deplacer/est, ouest, est puis nettoyer", w.status)
	var w2 := World.new(lv, compile_all(lv, {"robo": "deplacer(nord)\n"}), 1)
	w2.tick()
	w2.tick()
	ok(w2.robots[0].hs, "deplacer/vers un rayon : le robot se cogne")
	var bad := Interp.compile("deplacer(\"haut\")\n", lv.syntaxe, lv.api, lv.builtins)
	var w3 := World.new(lv, {"robo": bad.code}, 1)
	w3.tick()
	w3.tick()
	ok(w3.robots[0].hs, "deplacer/direction inconnue : ValueError")
	# fonctions acquises : aller est dans la boîte à outils au niveau de la caméra, on ne la réécrit pas
	var lcam := load_level("camera")
	var zspec: Dictionary = lcam.robots[1]
	var rz := Interp.compile_robot(lcam, zspec, "")
	ok(rz.ok, "acquis/aller fournie par le jeu", str(rz.get("msg", "")))
	var rdef := Interp.compile_robot(lcam, lcam.robots[2], "def aller(i, j):\n    pass\n")
	ok(not rdef.ok and String(rdef.msg).contains("boîte à outils") and int(rdef.line) == int(rdef.nlib) + 1, "acquis/réécrire aller est refusé", str(rdef))
	var t3 := load_level("tuto#2")
	ok(Interp.chars_used(t3.solutions.robo) <= int(t3.memoire), "deplacer/tuto 3 : la solution tient dans la mémoire", str(Interp.chars_used(t3.solutions.robo)))


func test_pas_de_bousculade() -> void:
	# les clients ne se marchent pas dessus (dans le magasin) : on attend que la case se libère
	var lv := load_level("tuto#8")
	var c := compile_all(lv, lv.solutions)
	var ov := 0
	for sd in range(1, 6):
		var w := World.new(lv, c, sd)
		while w.status == "en_cours":
			w.tick()
			var occ := {}
			for cl in w.clients:
				if cl.state != "actif" or int(cl.ry) >= w.sidewalk_y:
					continue
				var p := Vector2i(cl.x, cl.ry)
				if occ.has(p):
					ov += 1
				occ[p] = true
	ok(ov <= 40, "magasin/les clients ne se marchent pas dessus", "%d chevauchements" % ov)


func test_tenues() -> void:
	# tous les personnages sont différents, et ce sont les mêmes à chaque essai
	for id in ["tuto#8", "debug_magasin"]:
		var lv := load_level(id)
		var c := compile_all(lv, lv.solutions)
		var w1 := World.new(lv, c, 1)
		var w2 := World.new(lv, c, 7)
		var seen := {}
		var dup := 0
		var same := true
		var people: Array = w1.clients + w1.passersby
		var people2: Array = w2.clients + w2.passersby
		for k in people.size():
			var t: Dictionary = people[k].tenue
			var key := [t.hs, t.hc, t.tc]
			if seen.has(key):
				dup += 1
			seen[key] = true
			if str(t) != str(people2[k].tenue):
				same = false
		ok(dup == 0 and same, "magasin/%s tenues toutes différentes et stables" % id, "%d doublons" % dup)


func test_fin_journee() -> void:
	# la journée ne finit que quand le dernier client est sorti
	var lv := load_level("tuto#8")
	var c := compile_all(lv, lv.solutions)
	var restes := 0
	for sd in range(1, 11):
		var w := play(lv, c, sd)
		if w.status == "victoire":
			for cl in w.clients:
				if cl.state != "parti":
					restes += 1
	ok(restes == 0, "magasin/fin seulement quand tout le monde est sorti", str(restes))
	# fermeture anticipée des portes (clé « fermeture ») : plus personne n'entre, on finit plus tôt
	var lv2 := lv.duplicate(true)
	lv2.fermeture = 11.0
	var w2 := play(lv2, c, 1)
	ok(w2.status == "victoire" and w2.tick_n < int(lv.duree) and w2.closing_tick() == 95, "magasin/fermeture anticipée", "%s %d %d" % [w2.status, w2.tick_n, w2.closing_tick()])


func test_caisses() -> void:
	# jamais deux clients en même temps sur la même caisse (les autres attendent leur tour)
	var lv := load_level("debug_magasin")
	var c := compile_all(lv, lv.solutions)
	var conflits := 0
	var attente := 0
	var hors := 0
	var zone := 0
	for sd in range(1, 11):
		var w := World.new(lv, c, sd)
		while w.status == "en_cours":
			w.tick()
			var occ := {}
			for cl in w.clients:
				if cl.state == "actif" and cl.stage == "caisse" and (cl.co_state == "vide" or cl.co_state == "paie"):
					if occ.has(cl.lane):
						conflits += 1
					occ[cl.lane] = true
				if cl.state == "actif" and cl.phase == "file":
					attente += 1
				if cl.state == "actif" and cl.stage == "courses" and w.checkout_zone.has(cl.wt) and int(cl.step) > 3:
					zone += 1
				if cl.state == "actif":  # un client ne marche que sur des cases existantes (pas de « vol »)
					for pp in [cl.wf, cl.wt]:
						var kk: String = w.cells.get(pp, "")
						if kk == "" or kk == "mur":
							hors += 1
					if absi(cl.wf.x - cl.wt.x) + absi(cl.wf.y - cl.wt.y) > 1:  # jamais de saut
						hors += 1
	ok(conflits == 0, "caisses/un client à la fois", "(%d conflits)" % conflits)
	ok(hors == 0, "clients/toujours sur le sol (porte, trottoir, magasin), sans saut", "(%d)" % hors)
	ok(zone == 0, "clients/la zone des caisses est réservée à ceux qui ont fini", "(%d)" % zone)
	ok(attente > 0, "caisses/des clients font la queue")


func test_levels() -> void:
	var index: Array = niveaux_index()
	# les anciens niveaux de l'entrepôt restent testés (le moteur les fait toujours tourner)
	for i in range(1, 7):
		index.append("entrepot/tuto_%d" % i)
	index.append_array(["entrepot/niveau_01", "entrepot/niveau_02"])
	for id in index:
		var lv := load_level(id)
		ok(not lv.is_empty(), "niveau/" + id + "/lisible")
		if lv.is_empty() or lv.get("debug", false):  # les niveaux de débogage ne se gagnent pas
			continue
		var compiled := compile_all(lv, lv.solutions)
		ok(not compiled.is_empty(), "niveau/%s/solutions compilent" % id)
		if compiled.is_empty():
			continue
		for spec in lv.robots:
			ok(lv.solutions.has(spec.id), "niveau/%s/solution du robot %s" % [id, spec.id])
		var wins := 0
		var first_loss := ""
		var ng := int(lv.get("graines_test", 60))  # (le drive : une journée coûte cher à simuler)
		for s in range(1, ng + 1):
			var w := play(lv, compiled, s)
			if w.status == "victoire":
				wins += 1
			elif first_loss == "":
				first_loss = "graine %d : %s %s" % [s, w.status, w.message]
		ok(wins == ng, "niveau/%s/solution gagne sur %d graines" % [id, ng], "(%d/%d) %s" % [wins, ng, first_loss])
		# le code de départ ne doit jamais produire d'erreur : la partie se termine par victoire ou défaite
		var start_code := {"#communes": lv.get("communes_initial", "")}
		for spec in lv.robots:
			start_code[spec.id] = lv.solutions[spec.id] if spec.has("fige") else spec.get("code_initial", lv.code_initial)
		var start_compiled := compile_all(lv, start_code)
		ok(not start_compiled.is_empty(), "niveau/%s/code de départ compile" % id)
		var start_bad := ""
		for s in range(1, 41):
			var w0 := play(lv, start_compiled, s)
			if w0.status != "victoire" and w0.status != "defaite":
				start_bad = "graine %d : %s %s" % [s, w0.status, w0.message]
				break
		ok(start_bad == "", "niveau/%s/code de départ finit par victoire ou défaite" % id, start_bad)
		# des robots qui ne font rien ne doivent PAS gagner à tous les coups
		var idle := {}
		for spec in lv.robots:
			idle[spec.id] = []
		var idle_wins := 0
		for s in range(1, 61):
			if play(lv, idle, s).status == "victoire":
				idle_wins += 1
		ok(idle_wins < 60, "niveau/%s/ne rien faire ne suffit pas" % id, "(%d/60 victoires sans rien faire)" % idle_wins)
		print("niveau %s : solution %d/%d, robots inactifs %d/60" % [id, wins, ng, idle_wins])


## Une erreur ne stoppe pas le jeu : le robot est hors service (HS) et n'arrête plus personne.
func test_hs() -> void:
	var lv := load_level("entrepot/niveau_01")
	# programme qui ne compile pas : code null = HS dès le départ, la partie se joue quand même
	var w := play(lv, {"garde": null}, 5)
	ok(w.robots[0].hs and w.status == "defaite", "hs/code null : robot HS, la partie va à son terme", w.status)
	var wins := 0
	for s in range(1, 41):
		if play(lv, {"garde": null}, s).status == "victoire":
			wins += 1
	ok(wins == 0, "hs/un robot HS n'arrête aucun intrus", "(%d victoires)" % wins)
	# erreur d'exécution : le robot tombe en panne, la partie continue
	var res := Interp.compile("avancer()\ntourner(\"haut\")\n", lv.syntaxe, lv.api, lv.builtins)
	ok(res.ok, "hs/programme à erreur d'exécution compile")
	var w2 := World.new(lv, {"garde": res.code}, 5)
	var guard := 0
	while w2.status == "en_cours" and guard < 1000:
		w2.tick()
		guard += 1
	ok(w2.robots[0].hs and w2.events.size() == 1 and w2.status != "en_cours" and w2.tick_n > 2,
		"hs/erreur d'exécution : robot HS, un événement, la partie continue", "%s tick %d" % [w2.status, w2.tick_n])


## La réflexion est gratuite si elle est légère ; trop longue, elle compte comme une action.
func test_reflexion() -> void:
	var lv1 := load_level("entrepot/niveau_01")
	var lv3 := load_level("entrepot/niveau_02")
	lv3.syntaxe = lv3.syntaxe + ["variables", "arithmetique"]  # pour tester une boucle qui calcule
	# une boucle infinie sans action ne bloque rien, dès le premier niveau (et avec variables ensuite)
	for case in [[lv1, "while True:\n    pass\n"], [lv3, "i = 0\nwhile True:\n    i = i + 1\n"]]:
		var res := Interp.compile(case[1], case[0].syntaxe, case[0].api, case[0].builtins)
		ok(res.ok, "reflexion/compile : " + case[1].substr(0, 12), str(res))
		if not res.ok:
			continue
		var w := World.new(case[0], {"garde": res.code}, 3)
		var seen := false
		var guard := 0
		while w.status == "en_cours" and guard < 1000:
			w.tick()
			seen = seen or w.robots[0].vm.thinking
			guard += 1
		ok(w.status != "en_cours" and w.events.is_empty() and seen, "reflexion/boucle sans action ne bloque pas (cerveau affiché)", w.status)
	# réflexion légère : jamais de cerveau
	var sol := compile_all(lv1, lv1.solutions)
	var w1 := World.new(lv1, sol, 3)
	var never := true
	var g := 0
	while w1.status == "en_cours" and g < 1000:
		w1.tick()
		never = never and not w1.robots[0].vm.thinking
		g += 1
	ok(never, "reflexion/réflexion légère = gratuite, jamais de cerveau")
	# réflexion lourde : le robot avance moins vite qu'un robot qui agit directement
	var light := Interp.compile("while True:\n    avancer()\n", lv3.syntaxe, lv3.api, lv3.builtins)
	var heavy := Interp.compile("while True:\n    i = 0\n    while i < 150:\n        i = i + 1\n    avancer()\n", lv3.syntaxe, lv3.api, lv3.builtins)
	var wl := World.new(lv3, {"garde": light.code}, 3)
	var wh := World.new(lv3, {"garde": heavy.code}, 3)
	for t in 3:
		wl.tick()
		wh.tick()
	ok(wh.robots[0].pos < wl.robots[0].pos, "reflexion/réflexion lourde = moins d'actions", "léger %d, lourd %d" % [wl.robots[0].pos, wh.robots[0].pos])


## Tuto : mémoire en caractères, assommer dans le vide, alternance voleur / pas de voleur.
func test_tuto() -> void:
	var I = Interp
	ok(I.chars_used("avancer()\n") == 9, "tuto/chars simple", str(I.chars_used("avancer()\n")))
	ok(I.chars_used("# commentaire\n\nassommer()  # fin\n") == 10, "tuto/chars commentaires et lignes vides ignorés", str(I.chars_used("# commentaire\n\nassommer()  # fin\n")))
	ok(I.chars_used("x = \"#a\"\n") == 8, "tuto/chars # dans une chaîne compte", str(I.chars_used("x = \"#a\"\n")))
	# tuto 3 : la solution « à la main » tient dans la mémoire
	var t3 := load_level("entrepot/tuto_3")
	ok(I.chars_used(t3.solutions.garde) <= int(t3.memoire), "tuto/3 solution dans la mémoire", str(I.chars_used(t3.solutions.garde)))
	# tuto 4 : 14 fois avancer() ne tient pas, la boucle for tient
	var t4 := load_level("entrepot/tuto_4")
	var by_hand := "avancer()\n".repeat(14) + "assommer()\n"
	ok(I.chars_used(by_hand) > int(t4.memoire), "tuto/4 à la main dépasse la mémoire", str(I.chars_used(by_hand)))
	ok(I.chars_used(t4.solutions.garde) <= int(t4.memoire), "tuto/4 la boucle for tient", str(I.chars_used(t4.solutions.garde)))
	var rej := I.compile(by_hand, t4.syntaxe, t4.api, t4.builtins)
	ok(rej.ok, "tuto/4 syntaxe à la main acceptée par le jeu (la limite est celle de la mémoire)")
	# tuto 5 : trois voleurs figés, à des endroits tirés au hasard ; un balayage aveugle tombe en panne
	var t5 := load_level("entrepot/tuto_5")
	var blind := compile_all(t5, {"garde": "for i in range(9):\n    avancer()\n    assommer()\n"})
	var blind_wins := 0
	var cells_seen := {}
	for sd in range(1, 41):
		var wb := play(t5, blind, sd)
		if wb.status == "victoire":
			blind_wins += 1
		for it in wb.intruders:
			cells_seen[it.x] = true
	ok(blind_wins == 0, "tuto/5 assommer sans regarder ne gagne jamais", "(%d victoires)" % blind_wins)
	ok(cells_seen.size() >= 5, "tuto/5 les voleurs changent de place selon l'attaque", str(cells_seen.keys()))
	var w5 := World.new(t5, {}, 7)
	var xs := w5.intruders.map(func(it): return it.x)
	ok(xs.size() == 3 and xs.size() == {xs[0]: 1, xs[1]: 1, xs[2]: 1}.size(), "tuto/5 trois voleurs sur des cases différentes", str(xs))
	# assommer dans le vide met le robot hors service
	var lv := load_level("entrepot/niveau_01")
	var res := compile_all(lv, {"garde": "assommer()\n"})
	var w := World.new(lv, res, 3)
	w.tick()
	ok(w.robots[0].hs and w.events.size() == 1 and String(w.events[0].msg).contains("personne"), "tuto/assommer dans le vide : robot HS", str(w.events))


## Une fonction inconnue ou pas encore disponible n'échoue qu'à l'exécution de sa ligne.
func test_debug_couloirs() -> void:
	# le second couloir du moteur (niveaux avec "couloir2") : praticable, fermé, séparé du premier
	var lv := load_level("debug_01")
	lv["couloir2"] = true
	lv["longueur"] = 12
	lv["robots"] = [{"id": "garde", "depart": 0, "couloir": 2}]
	var w := World.new(lv, {"garde": []}, 1)
	ok(w.robots[0].ry == World.COR_B, "debug/un robot peut démarrer dans le second couloir")
	ok(w.walkable(0, World.COR_B) and w.walkable(11, World.COR_B) and not w.walkable(12, World.COR_B) and not w.walkable(0, World.COR_B - 1),
		"debug/le second couloir est praticable, fermé et séparé du premier")
	# le niveau de test : un couloir de 4 cases, le voleur de ronde le parcourt en entier
	var lv2 := load_level("debug_01")
	var w2 := World.new(lv2, compile_all(lv2, lv2.solutions), 1)
	var xs := {}
	for _t in 60:
		w2.tick()
		xs[w2.intruders[0].x] = true
	ok(xs.size() == 4 and not w2.intruders[0].loot, "debug/le voleur fait les cent pas sur les 4 cases", str(xs.keys()))


func test_plan() -> void:
	# niveau dessiné en texte : le couloir en L
	var lv := load_level("entrepot/niveau_02")
	var w := World.new(lv, {}, 1)
	var outs := w.windows.map(func(x): return [x.pos, x.out])
	ok(outs == [[Vector2i(6, 0), Vector2i(0, -1)], [Vector2i(0, 7), Vector2i(-1, 0)]], "plan/fenêtres et leur côté extérieur", str(outs))
	ok(w.walkable(1, 7) and w.walkable(6, 1) and not w.walkable(7, 1) and not w.walkable(0, 7) and not w.walkable(7, 7) and not w.walkable(2, 2),
		"plan/cases praticables (couloir) et non praticables (porte verrouillée, fenêtre, mur, dehors)")
	ok(w.robots[0].pos == 1 and w.robots[0].ry == 7, "plan/départ du robot sur une case [x, y]")
	# chaque voleur va voler dans la réserve de sa fenêtre
	var rooms_ok := true
	for sd in range(1, 21):
		var w2 := World.new(lv, {}, sd)
		var guard := 0
		while w2.status == "en_cours" and guard < 400:
			w2.tick()
			guard += 1
		for it in w2.intruders:
			if it.target != Vector2i.ZERO:
				var expect_right: bool = it.side == 0  # fenêtre du nord -> réserve de droite (x 8-9)
				if (it.target.x >= 8) != expect_right:
					rooms_ok = false
	ok(rooms_ok, "plan/chaque voleur vole dans la réserve la plus proche de sa fenêtre")
	ok(World.new(load_level("entrepot/niveau_01"), {}, 1).windows.size() == 2, "plan/niveau 1 : deux fenêtres")
	# portes : le voleur crochète pendant `crochetage` ticks, devant la porte ; ensuite elle reste ouverte
	var lv1 := load_level("entrepot/niveau_01")
	var w3 := World.new(lv1, {}, 4)
	var start := -1
	var opened := -1
	var door := Vector2i.ZERO
	var guard2 := 0
	while w3.status == "en_cours" and guard2 < 400:
		w3.tick()
		guard2 += 1
		for it in w3.intruders:
			if it.phase == "crochete" and start < 0:
				start = w3.tick_n
				door = it.path[0]
		if start >= 0 and opened < 0 and w3.doors[door].state == "ouverte":
			opened = w3.tick_n
	ok(start > 0 and opened - start == int(lv1.crochetage), "porte/le crochetage dure %d ticks" % int(lv1.crochetage), "%d -> %d" % [start, opened])
	ok(opened > 0 and w3.walkable(door.x, door.y) and w3._look({"pos": door.x, "ry": door.y + 1, "dir": Vector2i(0, -1)}, Vector2i(0, -1)) != "mur",
		"porte/une fois crochetée, la porte reste ouverte (le robot peut passer)")
	# assommé pendant qu'il crochète : la porte reste verrouillée
	var sol1 := compile_all(lv1, lv1.solutions)
	var caught_picking := 0
	var stuck := 0
	for sd in range(1, 41):
		var w5 := World.new(lv1, sol1, sd)
		var g5 := 0
		while w5.status == "en_cours" and g5 < 400:
			w5.tick()
			g5 += 1
		for it in w5.intruders:
			if it.state == "arrete" and it.phase == "crochete":
				caught_picking += 1
		for d in w5.doors:
			if w5.doors[d].state == "crochetage":
				stuck += 1
	ok(caught_picking > 0 and stuck == 0, "porte/voleur assommé en plein crochetage : la porte reste verrouillée", "%d assommés en crochetant, %d portes bloquées" % [caught_picking, stuck])
	var w4 := World.new(lv1, {}, 4)
	ok(not w4.walkable(1, 3) and w4._look({"pos": 1, "ry": 4, "dir": Vector2i(0, -1)}, Vector2i(0, -1)) == "mur", "porte/verrouillée : un mur pour le robot")


func test_mur() -> void:
	var lv := load_level("debug_01")  # couloir de 4 cases, robot en 0 tourné vers l'est
	var w := World.new(lv, compile_all(lv, {"garde": "for i in range(4):\n    avancer()\n"}), 1)
	for _t in 6:
		w.tick()
	ok(w.robots[0].hs and w.events.size() == 1 and String(w.events[0].msg).contains("mur") and w.robots[0].pos == 3,
		"mur/avancer dans un mur met le robot en panne", str(w.events))


func test_noms_inconnus() -> void:
	var lv := load_level("entrepot/tuto_2")
	var typo := compile_all(lv, {"garde": "avancer()\nassomer()\n"})
	ok(not typo.is_empty(), "noms/la faute de frappe compile")
	var w := World.new(lv, typo, 1)
	w.tick()
	ok(not w.robots[0].hs, "noms/pas d'erreur avant d'atteindre la ligne fautive")
	w.tick()
	ok(w.robots[0].hs and w.events.size() == 1 and w.events[0].line == 2 and String(w.events[0].msg).contains("assomer"),
		"noms/erreur à la ligne fautive, au moment de l'exécution", str(w.events))
	# une fonction d'un autre niveau (regarder n'est pas encore disponible au tuto 2)
	var lv2 := load_level("entrepot/tuto_2")
	var early := compile_all(lv2, {"garde": "regarder()\n"})
	var w2 := World.new(lv2, early, 1)
	w2.tick()
	ok(w2.robots[0].hs and String(w2.events[0].msg).contains("pas disponible"), "noms/fonction pas encore disponible : erreur à l'exécution", str(w2.events))


func test_monnaie() -> void:
	var lv := load_level("monnaie")
	var w0 := World.new(lv, compile_all(lv, lv.solutions), 1)
	ok(w0.pieces_optimales(8) == [4, 4] and w0.pieces_optimales(20) == [6, 6, 4, 4] and w0.pieces_optimales(9) == [4, 4, 1] and w0.pieces_optimales(0) == [],
		"monnaie/le moins de pièces possible", str([w0.pieces_optimales(8), w0.pieces_optimales(20)]))
	# versions fausses : le glouton (6 d'abord), une pièce de 1 à la fois, la récursion sans mémoire (trop lente)
	var fausses := {
		"glouton": "while True:\n    m = a_rendre()\n    if m > 0:\n        for p in [6, 4, 1]:\n            while a_rendre() >= p:\n                rendre(p)\n    else:\n        attendre(1)\n",
		"une_a_une": "while True:\n    if a_rendre() > 0:\n        rendre(1)\n    else:\n        attendre(1)\n",
		"recursion_naive": "def meilleur(m):\n    if m == 0:\n        return []\n    best = []\n    for p in [1, 4, 6]:\n        if p <= m:\n            e = meilleur(m - p) + [p]\n            if len(best) == 0 or len(e) < len(best):\n                best = e\n    return best\nwhile True:\n    m = a_rendre()\n    if m > 0:\n        for p in meilleur(m):\n            rendre(p)\n    else:\n        attendre(1)\n",
	}
	for nm in fausses:
		var src: Dictionary = lv.solutions.duplicate()
		src["sou"] = fausses[nm]
		var c := compile_all(lv, src)
		var wins := 0
		for sd in range(1, 21):
			if play(lv, c, sd).status == "victoire":
				wins += 1
		ok(wins <= 2, "monnaie/%s : perd" % nm, "(%d/20 victoires)" % wins)
	# une pièce de trop : Otto perd de l'argent
	var src2: Dictionary = lv.solutions.duplicate()
	src2["sou"] = "while True:\n    if a_rendre() > 0:\n        rendre(6)\n    else:\n        attendre(1)\n"
	var w2 := play(lv, compile_all(lv, src2), 1)
	ok(w2.status == "defaite" and w2.message.contains("Otto perd de l'argent"), "monnaie/pièce de trop : perdu", w2.message)
	# erreurs : une pièce qui n'existe pas, personne à qui rendre
	for cas in [["rendre(5)\n", "pas de pièce de 5"], ["rendre(1)\n", "personne n'attend"]]:
		var src3: Dictionary = lv.solutions.duplicate()
		src3["sou"] = "while a_rendre() == 0:\n    attendre(1)\n" + cas[0] if cas[1].begins_with("pas") else cas[0]
		var w3 := World.new(lv, compile_all(lv, src3), 1)
		var sou: Dictionary = w3.robots[2]
		var g := 0
		while w3.status == "en_cours" and sou.vm.error.is_empty() and g < 1000:
			w3.tick()
			g += 1
		ok(String(sou.vm.error.get("msg", "")).contains(cas[1]), "monnaie/erreur %s" % cas[1], str(sou.vm.error))


func test_stands() -> void:
	# le marché frais (sans foule) : un robot qui fonce droit vers le stand se coince derrière les rayons
	var lv0 := load_level("stands")
	var glouton := "def ecart(a, b):\n    d = 0\n    for k in range(2):\n        if a[k] > b[k]:\n            d = d + a[k] - b[k]\n        else:\n            d = d + b[k] - a[k]\n    return d\n\nwhile True:\n    cible = appel()\n    if cible == None:\n        attendre(1)\n    else:\n        while position() != cible:\n            best = None\n            for v in voisins(position()):\n                if best == None or ecart(v, cible) < ecart(best, cible):\n                    best = v\n            aller(best)\n        servir()\n"
	var cg := compile_all(lv0, {"hop": glouton})
	var wg := 0
	for sd in range(1, 6):
		if play(lv0, cg, sd).status == "victoire":
			wg += 1
	ok(wg == 0, "stands/aller droit vers le stand : perd", "(%d/5 victoires)" % wg)
	# jour de dégustation : le parcours en largeur (le plus court en cases) prend la foule de plein fouet
	var lv := load_level("stands_foule")
	var bfs := "def plus_court(depart, arrivee):\n    avant = {depart: depart}\n    file = [depart]\n    while len(file) > 0:\n        u = file.pop(0)\n        if u == arrivee:\n            break\n        for v in voisins(u):\n            if v not in avant:\n                avant[v] = u\n                file.append(v)\n    chemin = []\n    c = arrivee\n    while c != depart:\n        chemin = [c] + chemin\n        c = avant[c]\n    return chemin\n\nwhile True:\n    cible = appel()\n    if cible == None:\n        attendre(1)\n    else:\n        for c in plus_court(position(), cible):\n            aller(c)\n        servir()\n"
	var c := compile_all(lv, {"hop": bfs})
	var wins := 0
	for sd in range(1, 11):
		if play(lv, c, sd).status == "victoire":
			wins += 1
	ok(wins <= 1, "stands/parcours en largeur : perd", "(%d/10 victoires)" % wins)
	# erreurs : un pas trop grand, un mur, servir hors d'un stand, cout d'un mur
	for cas in [["aller((1, 1))\n", "case voisine"], ["aller((6, 10))\naller((5, 10))\n", "obstacle"], ["servir()\n", "derrière aucun stand"], ["cout((0, 0))\n", "pas du sol"]]:
		var w := World.new(lv, compile_all(lv, {"hop": cas[0]}), 1)
		var g := 0
		while w.status == "en_cours" and w.robots[0].vm.error.is_empty() and g < 50:
			w.tick()
			g += 1
		ok(String(w.robots[0].vm.error.get("msg", "")).contains(cas[1]), "stands/erreur %s" % cas[1], str(w.robots[0].vm.error))
	# le meilleur trajet du jeu (le fantôme d'Otto) : sans foule, c'est le plus court
	var w0 := World.new(lv, compile_all(lv, lv.solutions), 1)
	ok(int(w0._chemin_rapide(Vector2i(3, 2), Vector2i(15, 2), {}).temps) == 12, "stands/chemin le plus rapide sans foule")


## Le plan de la caméra : une variable partagée par tous les robots, et les fonctions communes.
func test_partage_communes() -> void:
	var lv := load_level("stands_plan")
	var comp := compile_all(lv, lv.solutions)
	var w := World.new(lv, comp, 3)
	for i in 6:
		w.tick()
	var cam: Dictionary = {}
	var hop: Dictionary = {}
	for rb in w.robots:
		if rb.id == "cam":
			cam = rb
		elif rb.id == "hop":
			hop = rb
	ok(w.partage.has("plan") and w.partage.plan.d.size() == 16 * 18, "partage/la caméra a rempli le plan", str(w.partage.get("plan", null).d.size() if w.partage.has("plan") else -1))
	ok(hop.vm.vars.get("plan") == cam.vm.vars.get("plan"), "partage/le même dictionnaire pour Hop et la caméra")
	ok(w.partage.plan.d.get([0, 0]) == "mur" and w.partage.plan.d.get([2, 2]) is int, "partage/mur et nombre de personnes", str([w.partage.plan.d.get([0, 0]), w.partage.plan.d.get([2, 2])]))
	# on ne remplace pas la variable partagée (ni par une affectation, ni par un paramètre, ni par une boucle)
	var hspec: Dictionary = lv.robots[0]
	for src in ["plan = {}\n", "for plan in range(3):\n    pass\n", "def f(plan):\n    return 1\n", "plan += 1\n"]:
		var r := Interp.compile_robot(lv, hspec, src, "", "")
		ok(not r.ok and String(r.msg).contains("partagé"), "partage/refus : " + src.split("\n")[0], str(r.get("msg", "")))
	ok(Interp.compile_robot(lv, hspec, "plan[(1, 1)] = 5\n", "", "").ok, "partage/on peut changer une case")
	# dans les fonctions communes, on n'écrit que des fonctions
	var rc := Interp.compile_robot(lv, hspec, "", "", "def f():\n    return 1\nx = 3\n")
	ok(not rc.ok and int(rc.line) == 3 and String(rc.msg).contains("que des fonctions"), "communes/pas de programme principal", str(rc))
	# une fonction commune qui utilise du matériel que le robot n'a pas : un message clair
	var cspec: Dictionary = {}
	for sp in lv.robots:
		if sp.id == "cam":
			cspec = sp
	var rr := Interp.compile_robot(lv, cspec, "aller_a((2, 3))\n", "", String(lv.solution_communes))
	ok(rr.ok, "communes/la caméra peut appeler aller_a (compilation)")
	var w2 := World.new(lv, {"cam": rr.code, "hop": [], "bip": comp.bip}, 1)
	var g := 0
	while w2.status == "en_cours" and g < 20:
		w2.tick()
		g += 1
	var cam2: Dictionary = {}
	for rb in w2.robots:
		if rb.id == "cam":
			cam2 = rb
	var msg := String(cam2.vm.error.get("msg", ""))
	ok(msg.contains("fonction commune « aller_a »") and msg.contains("position()") and msg.contains("Caméra"), "communes/erreur à l'exécution", msg)
	# ce qui manque à chaque robot (pour la boîte à outils)
	var info := Interp.communes_info(String(lv.solution_communes))
	ok(info.ok and info.funcs.size() == 4, "communes/quatre fonctions", str(info.funcs.size()))
	var connues: Array = World.API_ARITY.keys()
	ok(Interp.communes_manque(info.funcs, "aller_a", cspec.api, connues) == ["position", "aller"], "communes/aller_a : il manque position et aller à la caméra", str(Interp.communes_manque(info.funcs, "aller_a", cspec.api, connues)))
	ok(Interp.communes_manque(info.funcs, "plus_court", cspec.api, connues).is_empty(), "communes/plus_court : utilisable par la caméra")
	ok(Interp.communes_manque(info.funcs, "aller_a", hspec.api, connues).is_empty(), "communes/aller_a : utilisable par Hop")
	ok(info.funcs[0].doc.begins_with("les cases du sol"), "communes/description = commentaire sous def", info.funcs[0].doc)
	# Hop n'a plus voisins() : le message le dit
	var rv := Interp.compile_robot(lv, hspec, "voisins((2, 2))\n", "", "")
	var w3 := World.new(lv, {"hop": rv.code, "cam": [], "bip": comp.bip}, 1)
	w3.tick()
	ok(String(w3.robots[0].vm.error.get("msg", "")).contains("Hop n'a plus voisins()"), "plan/voisins retiré", str(w3.robots[0].vm.error))
	# scanner : hors du magasin, mauvais argument
	for cas in [["scanner((16, 0))\n", "hors du magasin"], ["scanner(3)\n", "attend une case"]]:
		var rs := Interp.compile_robot(lv, cspec, cas[0], "", "")
		var w4 := World.new(lv, {"cam": rs.code, "hop": [], "bip": comp.bip}, 1)
		w4.tick()
		var cr: Dictionary = {}
		for rb in w4.robots:
			if rb.id == "cam":
				cr = rb
		ok(String(cr.vm.error.get("msg", "")).contains(cas[1]), "plan/scanner : " + cas[1], str(cr.vm.error))
	# une caméra qui ne regarde qu'une fois : le plan vieillit, Hop fonce dans la foule
	var once := "for i in range(16):\n    for j in range(18):\n        plan[(i, j)] = scanner((i, j))\n"
	var srcs: Dictionary = lv.solutions.duplicate()
	srcs["cam"] = once
	var c1 := compile_all(lv, srcs)
	var w1 := 0
	for sd in range(1, 9):
		if play(lv, c1, sd).status == "victoire":
			w1 += 1
	ok(w1 <= 1, "plan/caméra qui ne regarde qu'une fois : perd", "(%d/8 victoires)" % w1)
	# le parcours en largeur sur le plan (un pas = 1) : perd aussi
	var srcs2: Dictionary = lv.solutions.duplicate()
	srcs2["#communes"] = String(lv.solution_communes).replace("t = temps[u] + cout(v)", "t = temps[u] + 1")
	var c2 := compile_all(lv, srcs2)
	var w5 := 0
	for sd in range(1, 9):
		if play(lv, c2, sd).status == "victoire":
			w5 += 1
	ok(w5 <= 1, "plan/parcours en largeur : perd", "(%d/8 victoires)" % w5)


## Le mode libre : une journée fabriquée par le jeu se joue comme un niveau, puis on fait les comptes.
func test_libre() -> void:
	var laveur := "while True:\n    while regarder(nord) == \"mur\":\n        if sol() == \"sale\":\n            nettoyer()\n        deplacer(est)\n    deplacer(ouest)\n    while regarder(nord) == \"mur\":\n        if sol() == \"sale\":\n            nettoyer()\n        deplacer(ouest)\n    deplacer(est)\n"
	var caissier := "while True:\n    if scan_termine():\n        total = 0\n        for p in liste_prix():\n            total += p\n        encaisser(total)\n    else:\n        attendre(1)\n"
	var lib := Libre.new()
	ok(int(lib.e.jour) == 1 and int(lib.e.allees) == 1 and int(lib.e.laveurs) == 1, "libre/état de départ")
	var lv: Dictionary = lib.niveau()
	var comp := {}
	for sp in lv.robots:
		var r := Interp.compile_robot(lv, sp, laveur, "", "")
		ok(r.ok, "libre/le laveur compile", str(r.get("msg", "")))
		comp[sp.id] = r.code
	var w := play(lv, comp, 7)
	ok(w.status == "victoire" and int(w.recette) > 0 and int(w.clients_servis) == int(lv.clients.nombre), "libre/une journée : tous les clients paient", "%s recette %d servis %d" % [w.status, w.recette, w.clients_servis])
	var argent0 := int(lib.e.argent)
	var b: Dictionary = lib.fin_journee(w)
	ok(int(lib.e.jour) == 2 and int(lib.e.argent) == argent0 + int(b.benefice) and int(b.salaires) == Libre.SALAIRE, "libre/les comptes du soir", str(b))
	# des achats : il faut l'argent, le magasin grandit, les robots caissiers remplacent les caissières
	lib.e.argent = 0
	ok(not lib.acheter("allee"), "libre/pas d'achat sans argent")
	lib.e.argent = 5000
	ok(lib.acheter("allee") and lib.acheter("caisse") and lib.acheter("caissier:0") and not lib.acheter("caissier:0"), "libre/achats")
	ok(int(lib.e.allees) == 2 and int(lib.e.caisses) == 2 and lib.e.robots_caisse == [0], "libre/le magasin a grandi", str(lib.e))
	var lv2: Dictionary = lib.niveau()
	ok(lv2.plan.size() == Array(lv.plan).size() + 4, "libre/deux rangées de plus par allée et par caisse")
	var comp2 := {}
	for sp in lv2.robots:
		comp2[sp.id] = Interp.compile_robot(lv2, sp, caissier if sp.get("caissier", false) else laveur, "", "").code
	var w2 := World.new(lv2, comp2, 8)
	ok(w2.lanes.size() == 2, "libre/deux caisses", str(w2.lanes.size()))
	var g := 0
	while w2.status == "en_cours" and g < 2000:
		w2.tick()
		g += 1
	ok(w2.status == "victoire" and int(w2.clients_servis) == int(lv2.clients.nombre), "libre/un robot caissier à la caisse 1", "%s servis %d/%d" % [w2.status, w2.clients_servis, lv2.clients.nombre])
	var b2: Dictionary = lib.fin_journee(w2)
	ok(int(b2.salaires) == Libre.SALAIRE, "libre/une seule caissière à payer", str(b2.salaires))
	# un robot caissier qui se trompe : l'argent est perdu, mais la journée continue
	var faux := "while True:\n    if scan_termine():\n        encaisser(1)\n    else:\n        attendre(1)\n"
	var comp3 := {}
	for sp in lv2.robots:
		comp3[sp.id] = Interp.compile_robot(lv2, sp, faux if sp.get("caissier", false) else laveur, "", "").code
	var w3 := play(lv2, comp3, 8)
	ok(w3.status == "victoire", "libre/un mauvais prix ne fait pas perdre la partie", "%s %s" % [w3.status, w3.message])
	# des robots qui ne font rien : des taches partout, il viendra moins de monde
	var lib4 := Libre.new()
	var w4 := play(lib4.niveau(), {"robo1": []}, 3)
	var b4: Dictionary = lib4.fin_journee(w4)
	ok(int(b4.demain) < 12, "libre/un magasin sale fait fuir les clients", str(b4))


## Le drive : prendre les produits dans l'ordre de la liste, ou toujours le plus proche, ne suffit pas.
func test_drive() -> void:
	var lv := load_level("drive")
	var debut := "while len(plan) < 16 * 18:\n    attendre(1)\ncases = rayons()\n"
	var liste := debut + "while True:\n    liste = commande()\n    if liste == None:\n        attendre(1)\n    else:\n        for p in liste:\n            aller_a(cases[p])\n            prendre(p)\n        aller_a(comptoir())\n        remettre()\n"
	var proche := debut + "while True:\n    liste = commande()\n    if liste == None:\n        attendre(1)\n    else:\n        reste = []\n        for p in liste:\n            reste.append(p)\n        while len(reste) > 0:\n            ici = distances_depuis(position())\n            k = 0\n            for i in range(len(reste)):\n                if ici[cases[reste[i]]] < ici[cases[reste[k]]]:\n                    k = i\n            p = reste.pop(k)\n            aller_a(cases[p])\n            prendre(p)\n        aller_a(comptoir())\n        remettre()\n"
	for cas in [[liste, "dans l'ordre de la liste"], [proche, "toujours le plus proche"]]:
		var srcs := {"pic": cas[0], "poc": cas[0], "cam": lv.solutions.cam}
		var c := compile_all(lv, srcs)
		var wins := 0
		for sd in range(1, 5):
			if play(lv, c, sd).status == "victoire":
				wins += 1
		ok(wins == 0, "drive/%s : perd" % cas[1], "(%d/4 victoires)" % wins)
	# erreurs : sans commande, mauvais produit, mauvaise case, panier incomplet, deux commandes
	var cas_err := [
		["prendre(\"lait\")\n", "pas de commande"],
		[debut + "while commande() == None:\n    attendre(1)\nprendre(\"caviar\")\n", "pas un produit du magasin"],
		[debut + "l = None\nwhile l == None:\n    l = commande()\n    attendre(1)\nprendre(l[0])\n", "ce produit se prend en"],
		[debut + "l = None\nwhile l == None:\n    l = commande()\n    attendre(1)\naller_a(comptoir())\nremettre()\n", "il manque"],
		[debut + "l = None\nwhile l == None:\n    l = commande()\n    attendre(1)\ncommande()\n", "déjà une commande"],
	]
	for ce in cas_err:
		var cc := compile_all(lv, {"pic": ce[0], "poc": "", "cam": lv.solutions.cam})
		var w := World.new(lv, cc, 2)
		var g := 0
		while w.status == "en_cours" and w.robots[0].vm.error.is_empty() and g < 400:
			w.tick()
			g += 1
		ok(String(w.robots[0].vm.error.get("msg", "")).contains(ce[1]), "drive/erreur : " + ce[1], str(w.robots[0].vm.error))
	# le fantôme d'Otto essaie tous les ordres : sur une commande connue, il trouve le meilleur
	var w2 := World.new(lv, {}, 1)
	var st: Dictionary = w2.stands[0]
	st.commande = ["lait", "savon", "riz", "farine"]
	var rbx := {"id": "x", "nom": "X", "trajet": {"depart": st.service, "t0": 0, "temps": 1000, "cases": [st.service], "foule0": {}}}
	w2._juger_commande(rbx, st)
	ok(rbx.dernier.lent and int(rbx.dernier.opt) > 0 and Array(rbx.dernier.chemin_opt).size() >= int(rbx.dernier.opt) - 4, "drive/meilleur ordre", str([rbx.dernier.opt, Array(rbx.dernier.chemin_opt).size()]))


## (Phase de test) Chaque niveau a une mauvaise réponse typique, qui compile et perd (sur sa journée).
func test_mauvaises() -> void:
	var idx: Array = niveaux_index()
	for id in idx:
		var lv := load_level(id)
		if lv.get("debug", false) or not lv.has("solutions"):
			continue
		ok(lv.has("test_mauvaise"), "mauvaise/%s : il y a une mauvaise réponse" % id)
		if not lv.has("test_mauvaise"):
			continue
		var tm: Dictionary = lv.test_mauvaise
		var srcs: Dictionary = lv.solutions.duplicate()
		for rid in tm.robots:
			srcs[rid] = tm.robots[rid]
		if tm.has("communes"):
			srcs["#communes"] = tm.communes
		var comp := compile_all(lv, srcs)
		var w := play(lv, comp, int(tm.get("graine", 1)))
		ok(w.status != "victoire" and String(tm.get("note", "")) != "", "mauvaise/%s : elle perd" % id, "%s %s" % [w.status, w.message])
		var errs: Array = []  # un programme qui fait mal les choses, pas une erreur de Python
		for rb in w.robots:
			if not Dictionary(rb.vm.error).is_empty():
				errs.append("%s : %s" % [rb.nom, rb.vm.error.get("msg", "")])
		ok(errs.is_empty(), "mauvaise/%s : sans erreur à l'exécution" % id, str(errs))



## Mode débogage : avancer pas à pas (en continuant la journée) donne exactement la même journée que
## la rejouer depuis le début jusqu'à la même étape, et que la jouer sans arrêt.
func test_debogueur() -> void:
	for cas in [["caisse_somme", "bip", true], ["stands_plan", "hop", false], ["tuto#8", "robo", false]]:
		var lv := load_level(cas[0])
		var srcs: Dictionary = lv.solutions.duplicate()
		if cas[2]:
			for rid in lv.test_mauvaise.robots:
				srcs[rid] = lv.test_mauvaise.robots[rid]
		var spec := {}
		for sp in lv.robots:
			if sp.id == cas[1]:
				spec = sp
		var com := String(lv.get("solution_communes", "")) if lv.get("communes", false) else ""
		var res := Interp.compile_robot(lv, spec, srcs[cas[1]], "", com)
		var comp := compile_all(lv, srcs)
		var d := Debogueur.new(lv, comp, 3, cas[1], int(res.nlib), int(res.nlib) + int(res.get("ncom", 0)) + int(res.ned))
		d.faire_journal()
		var w_ref := play(lv, comp, 3)
		ok(d.journal.size() > 10 and d.fin_statut == w_ref.status, "débogage/%s : journal complet" % cas[0], "%d étapes, %s / %s" % [d.journal.size(), d.fin_statut, w_ref.status])
		var pas: Array = []
		var n: int = mini(d.journal.size(), 400)
		for k in n:
			var w = d.monde_a(k)
			pas.append(_etat_dbg(w, cas[1]))
		var ecarts := 0
		for k in [0, 1, n / 3, n / 2, n - 1]:
			var d2 := Debogueur.new(lv, comp, 3, cas[1], d.lo, d.hi)
			d2.journal = d.journal
			if _etat_dbg(d2.monde_a(k), cas[1]) != pas[k]:
				ecarts += 1
		ok(ecarts == 0, "débogage/%s : avancer = rejouer depuis le début" % cas[0], "%d écarts" % ecarts)
		var wf = d.monde_a(d.journal.size())
		ok(wf.status == w_ref.status and wf.tick_n == w_ref.tick_n and wf.mecontentement == w_ref.mecontentement, "débogage/%s : même fin de journée" % cas[0], "%s %d %d / %s %d %d" % [wf.status, wf.tick_n, wf.mecontentement, w_ref.status, w_ref.tick_n, w_ref.mecontentement])


func _etat_dbg(w, rid: String) -> String:
	var vm = null
	for rb in w.robots:
		if rb.id == rid:
			vm = rb.vm
	var v := []
	for key in vm.vars:
		v.append([key, PyOps._repr(vm.vars[key])])
	return str([w.tick_n, w.mecontentement, vm.pc, v, w.clients.map(func(c): return [c.x, c.ry, c.state])])
