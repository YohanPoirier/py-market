extends RefCounted
## Façade : texte du joueur -> code exécutable, en appliquant les règles du niveau.
##   texte -> lexer -> parser (arbre neutre) -> gating (règles du niveau) -> compilateur

const Lexer = preload("res://scripts/lexer.gd")
const Parser = preload("res://scripts/parser.gd")
const Gating = preload("res://scripts/gating.gd")
const Compiler = preload("res://scripts/compiler.gd")


## Fonctions que le joueur a écrites lui-même une première fois (et réussies) : dans les niveaux
## suivants (clé "acquis" du niveau), elles sont dans sa boîte à outils, écrites proprement par le jeu.
const ACQUIS := {
	"aller": {
		"niveau": "ordres",
		"doc": "aller(i, j) : va à la case de la ligne i et de la colonne j, d'abord le long de la ligne, puis le long de la colonne (la fonction que tu as écrite au niveau « La vigie »)",
		"src": "def aller(i, j):\n    while colonne() < j:\n        deplacer(est)\n    while colonne() > j:\n        deplacer(ouest)\n    while ligne() < i:\n        deplacer(sud)\n    while ligne() > i:\n        deplacer(nord)\n",
	},
}


## Retourne {"ok": true, "code": [...]} ou {"ok": false, "line": n, "msg": "..."}
static func compile(src: String, syntaxe: Array, api: Array, builtins: Array, partages: Array = []) -> Dictionary:
	var lx := Lexer.tokenize(src)
	if not lx.ok:
		return lx
	var ps := Parser.new()
	var pr := ps.parse(lx.tokens)
	if not pr.ok:
		return pr
	var g := Gating.new()
	var W = load("res://scripts/world.gd")  # toutes les fonctions de robot connues (pour un nom sans parenthèses)
	if W != null:
		g.connues = W.API_ARITY.keys()
	g.partages = partages
	var errs := g.check(pr.ast, syntaxe, api, builtins)
	if errs.size() > 0:
		return {"ok": false, "line": errs[0].line, "msg": errs[0].msg}
	var cp := Compiler.new()
	return {"ok": true, "code": cp.compile(pr.ast)}


## Mémoire du robot : nombre de caractères du programme, commentaires et lignes vides exclus
## (l'indentation, elle, compte). Le niveau peut fixer une limite (champ "memoire").
static func chars_used(src: String) -> int:
	var lines: Array = []
	for raw in src.split("\n"):
		var line: String = raw
		var in_str := ""
		for i in line.length():
			var ch := line[i]
			if in_str != "":
				if ch == in_str:
					in_str = ""
			elif ch == "\"" or ch == "'":
				in_str = ch
			elif ch == "#":
				line = line.substr(0, i)
				break
		line = line.rstrip(" \t\r")
		if line.strip_edges() != "":
			lines.append(line)
	return "\n".join(lines).length()


## Programme d'un robot fait de plusieurs morceaux, mis bout à bout : les fonctions acquises (écrites
## par le jeu), les fonctions reprises d'un niveau précédent (lecture seule), les fonctions communes à
## tous les robots du niveau (onglet « Fonctions communes »), le texte du joueur, puis le programme
## principal imposé par le niveau (clé "programme" du robot, lecture seule). Avec "zone": "fonctions",
## le joueur n'écrit que des fonctions ; "fonctions_requises" liste celles que le programme imposé appelle.
## Retourne le résultat de compile(), avec "nacq", "nlib", "ncom" et "ned" (nombres de lignes des
## morceaux) pour retrouver d'où vient une ligne en erreur.
static func compile_robot(level: Dictionary, spec: Dictionary, player: String, lib := "", communes := "") -> Dictionary:
	# les fonctions acquises (écrites par le jeu) passent en premier, puis les fonctions reprises
	var acquis: Array = level.get("acquis", [])
	var acq := ""
	for f in acquis:
		acq += String(ACQUIS[f].src)
	var nacq := 0 if acq == "" else acq.strip_edges(false, true).count("\n") + 1
	var all_lib := (acq + lib).strip_edges(false, true)
	var nlib := 0 if all_lib == "" else all_lib.count("\n") + 1
	var com := communes.strip_edges(false, true)
	var ncom := 0 if com.strip_edges() == "" else com.count("\n") + 1
	if ncom == 0:
		com = ""
	var ed := player.strip_edges(false, true)
	var ned := ed.count("\n") + 1
	var prog: String = spec.get("programme", "")
	var syntaxe: Array = level.get("syntaxe", [])
	var info := {"nlib": nlib, "ncom": ncom, "ned": ned, "nacq": nacq}
	if ncom > 0:  # dans les fonctions communes, on n'écrit que des fonctions
		var lxc := Lexer.tokenize(com + "\n")
		if lxc.ok:
			var prc := Parser.new().parse(lxc.tokens)
			if prc.ok:
				for st in prc.ast:
					if st.k != "def":
						var r0 := {"ok": false, "line": nlib + int(st.line),
							"msg": "Dans les fonctions communes, on n'écrit que des fonctions (def ...) : le programme de chaque robot est dans son propre éditeur."}
						r0.merge(info)
						return r0
	var lx := Lexer.tokenize(ed + "\n")
	if lx.ok:
		var pr := Parser.new().parse(lx.tokens)
		if pr.ok:
			var names: Array = []
			for st in pr.ast:
				if st.k == "def":
					names.append(st.name)
					if acquis.has(st.name):
						var r1 := {"ok": false, "line": nlib + ncom + int(st.line),
							"msg": "« %s » est déjà dans ta boîte à outils : utilise-la directement, sans la réécrire." % st.name}
						r1.merge(info)
						return r1
				elif spec.get("zone", "") == "fonctions":
					var r2 := {"ok": false, "line": nlib + ncom + int(st.line),
						"msg": "Ici, on n'écrit que des fonctions (def ...) : le programme principal est en dessous, en lecture seule."}
					r2.merge(info)
					return r2
			for f in spec.get("fonctions_requises", []):
				if not names.has(f):
					var r3 := {"ok": false, "line": nlib + ncom + 1,
						"msg": "Il manque la fonction « %s » : le programme principal l'utilise. Écris-la ici avec def %s(...):" % [f, f]}
					r3.merge(info)
					return r3
	var parts: Array = []
	if nlib > 0:
		parts.append(all_lib)
	if ncom > 0:
		parts.append(com)
	parts.append(ed)
	if prog != "":
		parts.append(prog)
	var res := compile("\n".join(parts) + "\n", syntaxe, spec.get("api", level.get("api", [])), level.get("builtins", []),
		Dictionary(level.get("partage", {})).keys())
	res.merge(info)
	if res.ok and ncom > 0:  # le robot saura quelles fonctions viennent des fonctions communes
		for ins in res.code:
			if int(ins[0]) == Compiler.DEF and int(ins[3]) > nlib and int(ins[3]) <= nlib + ncom:
				ins[2]["commune"] = true
	return res


## Les fonctions communes : pour chacune, ses paramètres, sa première ligne de commentaire et les
## fonctions qu'elle appelle. Sert à la boîte à outils de chaque robot (utilisable ou non).
## Retourne {"ok", "funcs": [{name, params, doc, appels}]} ; ok = false si le texte ne s'analyse pas.
static func communes_info(src: String) -> Dictionary:
	var lx := Lexer.tokenize(src.strip_edges(false, true) + "\n")
	if not lx.ok:
		return {"ok": false, "funcs": []}
	var pr := Parser.new().parse(lx.tokens)
	if not pr.ok:
		return {"ok": false, "funcs": []}
	var lines := src.split("\n")
	var out: Array = []
	for st in pr.ast:
		if st.k != "def":
			continue
		var appels: Array = []
		_appels(st.body, appels)
		var doc := ""
		var ln := int(st.line)  # première ligne de commentaire juste sous « def » : la description
		if ln < lines.size() and String(lines[ln]).strip_edges().begins_with("#"):
			doc = String(lines[ln]).strip_edges().trim_prefix("#").strip_edges()
		out.append({"name": st.name, "params": st.params, "doc": doc, "appels": appels})
	return {"ok": true, "funcs": out}


## Ce qu'il manque au robot (matériel api) pour se servir de la fonction commune nom : la liste des
## fonctions du matériel appelées (directement ou par d'autres fonctions communes) qu'il n'a pas.
static func communes_manque(funcs: Array, nom: String, api: Array, connues: Array) -> Array:
	var par_nom := {}
	for f in funcs:
		par_nom[f.name] = f
	var vu := {}
	var manque: Array = []
	var todo: Array = [nom]
	while not todo.is_empty():
		var n: String = todo.pop_back()
		if vu.has(n) or not par_nom.has(n):
			continue
		vu[n] = true
		for a in par_nom[n].appels:
			if par_nom.has(a):
				todo.append(a)
			elif connues.has(a) and not api.has(a) and not manque.has(a):
				manque.append(a)
	return manque


static func _appels(node, out: Array) -> void:
	if node is Array:
		for x in node:
			_appels(x, out)
	elif node is Dictionary:
		if node.get("k", "") == "call" and not out.has(node.name):
			out.append(node.name)
		for key in node:
			if key != "k":
				_appels(node[key], out)
