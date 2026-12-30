extends RefCounted
## Machine virtuelle d'UN robot. step() est appelée une fois par tick.
##  - Les capteurs (coût 0) s'exécutent instantanément et le programme continue dans le même tick.
##  - Une action de coût c occupe le robot pendant c ticks.
##  - La réflexion est gratuite tant qu'elle reste sous le seuil `budget` (instructions par tick).
##    Au-delà, penser compte comme une action : le robot perd son tour (`thinking` vaut vrai pendant
##    ce tick, l'interface affiche une bulle de pensée) puis reprend où il en était. Ce n'est jamais une
##    erreur, même pour une boucle infinie sans action (`while True: pass`).

const Comp = preload("res://scripts/compiler.gd")
const PyOps = preload("res://scripts/pyops.gd")

var code: Array
var pc := 0
var stack: Array = []
var vars: Dictionary = {}  # variables de l'endroit où l'on est (globales, ou locales dans une fonction)
var globals_: Dictionary = {}
var funcs: Dictionary = {}  # fonctions écrites par le joueur : nom -> {"pc", "params"}
var frames: Array = []  # appels de fonctions en cours : {"pc" de retour, "vars" de l'appelant, "sp"}
const MAX_DEPTH := 1000  # comme Python (sys.getrecursionlimit())
var wait := 0
var done := false
var error: Dictionary = {}
var host = null
var builtins: Array = []
var api: Array = []  # fonctions du robot autorisées dans ce niveau (les autres : NameError à l'exécution)
var communes: Array = []  # fonctions qui viennent de l'onglet « Fonctions communes »
var printed: Array = []
var thinking := false  # vrai si, ce tick, la réflexion a pris le pas sur une action
var budget := 200  # seuil de réflexion gratuite (instructions par tick), fixé par le niveau
var last_line := 0
var robot_ref = null  # le robot (dictionnaire du monde) qui exécute cette VM
# mode débogage : une « étape » est l'arrivée sur une nouvelle ligne visible du joueur (son programme
# ou les fonctions communes : lignes globales dans ]dbg_lo, dbg_hi]). La VM s'arrête AVANT d'exécuter
# l'étape numéro dbg_stop (comptée de 0) ; avec dbg_journal, elle note chaque étape [ligne, profondeur
# d'appel, tick] sans s'arrêter.
var dbg_stop := -1
var dbg_journal := false
var dbg_log: Array = []
var dbg_lo := 0
var dbg_hi := 0
var dbg_count := 0
var dbg_prev := -1
var dbg_arrete := false
var dbg_n_reprise := -1
# (débogage) les valeurs renvoyées par les appels : [étapes déjà comptées, profondeur, appel, valeur]
var dbg_retours: Array = []
# (débogage) l'état des variables au début d'une étape (pour colorer ce que la ligne a changé)
var dbg_snap_at := -1
var dbg_snaps: Dictionary = {}  # étape -> état (on garde les deux derniers)  # (arrêt au milieu d'un tick : les instructions déjà faites ce tick-là)


## Un nom de fonction utilisé sans parenthèses (« avancer », « x = lire_pile », « print(len) »).
func _paren_msg(nm: String) -> String:
	var sans_arg := false
	var exemple := "%s(…)" % nm
	if funcs.has(nm):
		var params: Array = funcs[nm].get("params", [])
		sans_arg = params.is_empty()
		exemple = "%s(%s)" % [nm, ", ".join(params)]
	elif api.has(nm) and host != null and "API_ARITY" in host:
		sans_arg = int(host.API_ARITY.get(nm, 1)) == 0
	if sans_arg:
		exemple = "%s()" % nm
	return "Syntaxe incorrecte : il manque les parenthèses après « %s ». C'est une fonction : pour l'appeler, écris %s%s." % [
		nm, exemple, "" if sans_arg or funcs.has(nm) else ", avec entre les parenthèses ce que tu lui donnes"]


func _init(p_code: Array, p_host, p_builtins: Array) -> void:
	code = p_code
	host = p_host
	builtins = p_builtins
	globals_ = vars


func _fail(msg: String) -> void:
	error = {"line": last_line, "msg": msg}


func step() -> void:
	if done or not error.is_empty() or dbg_arrete:
		return
	var n := 0
	if dbg_n_reprise >= 0:  # on reprend au milieu du tick où le débogage s'était arrêté
		n = dbg_n_reprise
		dbg_n_reprise = -1
	else:
		thinking = false
		if wait > 0:
			wait -= 1
			return
	while n < budget:
		if pc >= code.size():
			done = true
			return
		n += 1
		var ins: Array = code[pc]
		if (dbg_stop >= 0 or dbg_journal) and int(ins[3]) != dbg_prev and int(ins[3]) > dbg_lo and int(ins[3]) <= dbg_hi:
			dbg_prev = int(ins[3])
			var idx := dbg_count
			dbg_count += 1
			if dbg_journal:
				dbg_log.append([int(ins[3]), frames.size(), int(host.tick_n) if host != null else 0])
			if idx == dbg_stop or idx == dbg_snap_at:
				_dbg_instantane(idx)
			if idx == dbg_stop:  # on s'arrête avant cette ligne (elle n'est pas exécutée) ; step() la reprendra
				dbg_arrete = true
				dbg_n_reprise = n - 1
				last_line = ins[3]
				return
		pc += 1
		last_line = ins[3]
		var op: int = ins[0]
		if op == Comp.PUSH:
			stack.push_back(ins[1])
		elif op == Comp.LOAD:
			if vars.has(ins[1]):
				stack.push_back(vars[ins[1]])
			elif not frames.is_empty() and globals_.has(ins[1]):  # dans une fonction : lecture d'une variable globale
				stack.push_back(globals_[ins[1]])
			elif funcs.has(ins[1]) or api.has(ins[1]) or builtins.has(ins[1]):
				_fail(_paren_msg(ins[1]))
				return
			elif host != null and host.has_api(ins[1]):
				_fail("NameError : la fonction « %s » n'est pas disponible dans cette mission." % ins[1])
				return
			else:
				_fail("NameError : la variable « %s » n'est pas définie (elle doit avoir reçu une valeur avant d'être utilisée)." % ins[1])
				return
		elif op == Comp.STORE:
			vars[ins[1]] = stack.pop_back()
		elif op == Comp.BINOP:
			var b = stack.pop_back()
			var a = stack.pop_back()
			var r = PyOps.binop(ins[1], a, b)
			if r is PyOps.PyError:
				_fail(r.msg)
				return
			stack.push_back(r)
		elif op == Comp.UNOP:
			var a1 = stack.pop_back()
			var r1 = PyOps.unop(ins[1], a1)
			if r1 is PyOps.PyError:
				_fail(r1.msg)
				return
			stack.push_back(r1)
		elif op == Comp.CMP or op == Comp.CMPK:
			var b2 = stack.pop_back()
			var a2 = stack.pop_back()
			var r2 = PyOps.cmp(ins[1], a2, b2)
			if r2 is PyOps.PyError:
				_fail(r2.msg)
				return
			if op == Comp.CMPK:
				stack.push_back(b2)
			stack.push_back(r2)
		elif op == Comp.JMP:
			pc = ins[1]
		elif op == Comp.JF:
			if not PyOps.truthy(stack.pop_back()):
				pc = ins[1]
		elif op == Comp.JFK:
			if not PyOps.truthy(stack.back()):
				pc = ins[1]
			else:
				stack.pop_back()
		elif op == Comp.JTK:
			if PyOps.truthy(stack.back()):
				pc = ins[1]
			else:
				stack.pop_back()
		elif op == Comp.CHAINJF:
			var r3 = stack.pop_back()
			if not PyOps.truthy(r3):
				stack.pop_back()
				stack.push_back(r3)
				pc = ins[1]
		elif op == Comp.POP:
			stack.pop_back()
		elif op == Comp.MKRANGE:
			var args: Array = []
			for i in ins[1]:
				args.push_front(stack.pop_back())
			var it = _make_range(args)
			if it == null:
				return
			stack.push_back(it)
		elif op == Comp.FORRANGE:
			var it2: Dictionary = stack.back()
			if (it2.step > 0 and it2.cur >= it2.stop) or (it2.step < 0 and it2.cur <= it2.stop):
				stack.pop_back()
				pc = ins[2]
			else:
				vars[ins[1]] = it2.cur
				it2.cur += it2.step
		elif op == Comp.MKTUPLE:
			var tup: Array = []
			for i in ins[1]:
				tup.push_front(stack.pop_back())
			stack.push_back(tup)
		elif op == Comp.UNPACK:
			var tv = stack.pop_back()
			if typeof(tv) != TYPE_ARRAY:
				_fail("TypeError : impossible de répartir un %s dans %d variables (il faut un tuple, par exemple (i, j))." % [PyOps.type_name(tv), ins[1]])
				return
			if tv.size() != ins[1]:
				_fail("ValueError : %d valeur(s) à répartir dans %d variable(s)." % [tv.size(), ins[1]])
				return
			for i in range(tv.size() - 1, -1, -1):
				stack.push_back(tv[i])
		elif op == Comp.MKLIST:
			var li: Array = []
			for i in ins[1]:
				li.push_front(stack.pop_back())
			stack.push_back(PyOps.PyList.new(li))
		elif op == Comp.MKDICT:
			var dd := {}
			var kv: Array = []
			for i in ins[1] * 2:
				kv.push_front(stack.pop_back())
			for i in ins[1]:
				var dk = kv[2 * i]
				if dk is PyOps.PyList or dk is PyOps.PyDict:
					_fail("TypeError : une %s ne peut pas servir de clé de dictionnaire." % ("liste" if dk is PyOps.PyList else "dictionnaire"))
					return
				dd[dk] = kv[2 * i + 1]
			stack.push_back(PyOps.PyDict.new(dd))
		elif op == Comp.DUP2:
			stack.push_back(stack[-2])
			stack.push_back(stack[-2])
		elif op == Comp.GETITEM:
			var gi = stack.pop_back()
			var go = stack.pop_back()
			if go is PyOps.PyDict:
				if not go.d.has(gi):
					_fail("KeyError : la clé %s n'est pas dans le dictionnaire (vérifie avant avec « in »)." % PyOps._repr(gi))
					return
				stack.push_back(go.d[gi])
				continue
			if typeof(go) == TYPE_STRING:
				var chars: Array = Array(String(go).split("")) if String(go) != "" else []
				var sk2 := _index(chars, gi)
				if sk2 < 0:
					return
				stack.push_back(chars[sk2])
				continue
			var gk := _index(go, gi)
			if gk < 0:
				return
			stack.push_back(go.items[gk] if go is PyOps.PyList else go[gk])
		elif op == Comp.SETITEM:
			var sv = stack.pop_back()
			var si = stack.pop_back()
			var so = stack.pop_back()
			if so is PyOps.PyDict:
				if si is PyOps.PyList or si is PyOps.PyDict:
					_fail("TypeError : une liste ne peut pas servir de clé de dictionnaire.")
					return
				so.d[si] = sv
				continue
			if not (so is PyOps.PyList):
				_fail("TypeError : on ne peut pas modifier un élément d'un %s%s." % [PyOps.type_name(so), " (un tuple ne se modifie pas)" if typeof(so) == TYPE_ARRAY else ""])
				return
			var sk := _index(so, si)
			if sk < 0:
				return
			so.items[sk] = sv
		elif op == Comp.CALLM:
			var margs: Array = []
			for i in ins[2]:
				margs.push_front(stack.pop_back())
			var mo = stack.pop_back()
			var mr = _method(mo, ins[1], margs)
			if mr is PyOps.PyError:
				_fail(mr.msg)
				return
			stack.push_back(mr)
		elif op == Comp.MKITER:
			var sq = stack.pop_back()
			if sq is PyOps.PyList:
				stack.push_back({"seq": sq.items, "k": 0})
			elif sq is PyOps.PyDict:
				stack.push_back({"seq": sq.d.keys(), "k": 0})  # for cle in d : les clés
			elif typeof(sq) == TYPE_STRING:
				stack.push_back({"seq": Array(String(sq).split("")) if String(sq) != "" else [], "k": 0})
			elif typeof(sq) == TYPE_ARRAY:
				stack.push_back({"seq": sq, "k": 0})
			else:
				_fail("TypeError : « for ... in » parcourt range(...), une liste, un tuple, un dictionnaire ou un texte, pas un %s." % PyOps.type_name(sq))
				return
		elif op == Comp.FORITER:
			var fit: Dictionary = stack.back()
			if int(fit.k) >= fit.seq.size():
				stack.pop_back()
				pc = ins[2]
			else:
				if ins[1] == null:  # for a, b in t : l'élément sera réparti par UNPACK
					stack.push_back(fit.seq[fit.k])
				else:
					vars[ins[1]] = fit.seq[fit.k]
				fit.k += 1
		elif op == Comp.DEF:
			funcs[ins[1]] = ins[2]
			if ins[2].get("commune", false) and not communes.has(ins[1]):
				communes.append(ins[1])
		elif op == Comp.RET:
			var rv = stack.pop_back()
			var fr: Dictionary = frames.pop_back()
			stack.resize(fr.sp)  # un « return » dans une boucle for laisse son itérateur sur la pile
			vars = fr.vars
			pc = fr.pc
			stack.push_back(rv)
			if dbg_stop >= 0 and fr.has("dbg0"):  # (une fonction du joueur : son retour, et où commence son exécution)
				_dbg_retour(String(fr.get("fn", "")) + "(" + String(fr.dbg_args) + ")", rv, int(fr.dbg0))
		elif op == Comp.CALL:
			var args2: Array = []
			for i in ins[2]:
				args2.push_front(stack.pop_back())
			if funcs.has(ins[1]):
				var f: Dictionary = funcs[ins[1]]
				if args2.size() != f.params.size():
					_fail("TypeError : %s(...) attend %d argument(s), mais en a reçu %d." % [ins[1], f.params.size(), args2.size()])
					return
				if frames.size() >= MAX_DEPTH:
					_fail("RecursionError : trop d'appels de fonctions imbriqués (une fonction qui s'appelle elle-même sans fin ?).")
					return
				frames.push_back({"pc": pc, "vars": vars, "sp": stack.size(), "fn": ins[1]})
				if dbg_stop >= 0:
					var tf: Array = []
					for a in args2:
						tf.append(PyOps._repr(a))
					frames[-1]["dbg0"] = dbg_count
					frames[-1]["dbg_args"] = ", ".join(tf)
				var loc := {}
				for k in f.params.size():
					loc[f.params[k]] = args2[k]
				vars = loc
				pc = f.pc
				continue
			var res = _call(ins[1], args2)
			if res == null:
				return
			stack.push_back(res.value)
			if dbg_stop >= 0 and res.value != null:
				var ta: Array = []
				for a in args2:
					ta.append(PyOps._repr(a))
				_dbg_retour("%s(%s)" % [ins[1], ", ".join(ta)], res.value)
			if res.cost > 0:
				wait = res.cost - 1
				return
	# seuil de réflexion dépassé sans action : le robot perd ce tour, on reprendra ici au tick suivant
	thinking = true


func _dbg_instantane(idx: int) -> void:
	var loc := {}
	for key in vars:
		loc[key] = PyOps._repr(vars[key])
	var glob := loc
	if not frames.is_empty():
		glob = {}
		for key in globals_:
			glob[key] = PyOps._repr(globals_[key])
	var part := {}
	if host != null and "partage" in host:
		for key in host.partage:
			part[key] = PyOps._repr(host.partage[key])
	dbg_snaps[idx] = {"depth": frames.size(), "loc": loc, "glob": glob, "part": part}
	while dbg_snaps.size() > 2:
		dbg_snaps.erase(dbg_snaps.keys().min())


func _dbg_retour(appel: String, v, debut := -1) -> void:
	var t: String = PyOps._repr(v)
	if t.length() > 80:
		t = t.substr(0, 79) + "…"
	if appel.length() > 50:
		appel = appel.substr(0, 49) + "…)"
	dbg_retours.append([dbg_count, frames.size(), appel, t, debut])
	if dbg_retours.size() > 400:
		dbg_retours = dbg_retours.slice(200)


## Indice k d'une liste ou d'un tuple (négatif : depuis la fin) ; -1 après une erreur.
func _index(o, i) -> int:
	var n := 0
	if o is PyOps.PyList:
		n = o.items.size()
	elif typeof(o) == TYPE_ARRAY:
		n = o.size()
	else:
		_fail("TypeError : on ne peut pas prendre un élément d'un %s avec [...]." % PyOps.type_name(o))
		return -1
	if typeof(i) != TYPE_INT and typeof(i) != TYPE_BOOL:
		_fail("TypeError : l'indice entre crochets doit être un entier, pas un %s." % PyOps.type_name(i))
		return -1
	var k := int(PyOps.num(i))
	if k < 0:
		k += n
	if k < 0 or k >= n:
		_fail("IndexError : l'indice %d est en dehors de la liste (elle a %d élément%s%s)." % [int(PyOps.num(i)), n, "s" if n > 1 else "", ", indices de 0 à %d" % (n - 1) if n > 0 else ""])
		return -1
	return k


func _method(o, name: String, args: Array):
	if o is PyOps.PyDict:
		match name:
			"get":
				if args.size() < 1 or args.size() > 2:
					return PyOps.err("TypeError : get(cle) ou get(cle, defaut).")
				return o.d.get(args[0], args[1] if args.size() == 2 else null)
			"keys":
				return PyOps.PyList.new(o.d.keys())
			"values":
				return PyOps.PyList.new(o.d.values())
		return PyOps.err("AttributeError : les dictionnaires n'ont pas de méthode « %s » dans ce jeu (on a get, keys et values)." % name)
	if typeof(o) == TYPE_STRING:
		var st: String = o
		match name:
			"startswith", "endswith":
				if args.size() != 1 or typeof(args[0]) != TYPE_STRING:
					return PyOps.err("TypeError : %s(texte) attend un texte." % name)
				return st.begins_with(args[0]) if name == "startswith" else st.ends_with(args[0])
			"upper":
				return st.to_upper()
			"lower":
				return st.to_lower()
		return PyOps.err("AttributeError : les textes n'ont pas de méthode « %s » dans ce jeu (on a startswith, endswith, upper et lower)." % name)
	if not (o is PyOps.PyList):
		return PyOps.err("AttributeError : un %s n'a pas de méthode « %s »." % [PyOps.type_name(o), name])
	match name:
		"append":
			if args.size() != 1:
				return PyOps.err("TypeError : append(x) ajoute une seule valeur à la fois.")
			o.items.append(args[0])
			return null
		"pop":
			if o.items.is_empty():
				return PyOps.err("IndexError : pop() sur une liste vide.")
			if args.is_empty():
				return o.items.pop_back()
			var k := _index(o, args[0])
			if k < 0:
				return PyOps.err(error.msg)
			return o.items.pop_at(k)
	return PyOps.err("AttributeError : les listes n'ont pas de méthode « %s » dans ce jeu (on a append et pop)." % name)


func _make_range(args: Array):
	for a in args:
		if typeof(a) != TYPE_INT and typeof(a) != TYPE_BOOL:
			_fail("TypeError : range(...) n'accepte que des nombres entiers.")
			return null
	var vals: Array = []
	for a in args:
		vals.append(PyOps.num(a))
	var start := 0
	var stop := 0
	var step := 1
	if vals.size() == 1:
		stop = vals[0]
	elif vals.size() == 2:
		start = vals[0]
		stop = vals[1]
	else:
		start = vals[0]
		stop = vals[1]
		step = vals[2]
	if step == 0:
		_fail("ValueError : le pas de range(...) ne peut pas être 0.")
		return null
	return {"cur": start, "stop": stop, "step": step}


## Une fonction du matériel que ce robot n'a pas. Si l'appel vient d'une fonction commune, on le dit :
## la fonction commune n'apporte pas le matériel avec elle.
func _absente_msg(name: String) -> String:
	var nom_robot := "ce robot"
	if robot_ref is Dictionary and robot_ref.has("nom"):
		nom_robot = String(robot_ref.nom)
	var dehors := ""
	var dedans := ""
	for fr in frames:
		if communes.has(String(fr.get("fn", ""))):
			if dehors == "":
				dehors = String(fr.fn)
			dedans = String(fr.fn)
	if dehors != "":
		var chez := "" if dedans == dehors else " (dans « %s »)" % dedans
		return "NameError : %s ne peut pas se servir de la fonction commune « %s » : elle utilise %s()%s, que %s n'a pas." % [
			nom_robot, dehors, name, chez, nom_robot]
	var retire: Dictionary = {}
	if host != null and "level" in host:
		retire = host.level.get("retire", {})
	if retire.has(name):
		return "NameError : %s" % String(retire[name])
	return "NameError : la fonction « %s » n'est pas disponible dans cette mission." % name


## Retourne {"value", "cost"} ou null en cas d'erreur (l'erreur est alors enregistrée).
func _call(name: String, args: Array):
	if builtins.has(name):
		var v = _builtin(name, args)
		if v is PyOps.PyError:
			_fail(v.msg)
			return null
		return {"value": v, "cost": 0}
	if host != null and host.has_api(name) and not api.has(name):
		_fail(_absente_msg(name))
		return null
	if host != null and host.has_api(name):
		var r = host.call_api(name, args, robot_ref)
		if r is PyOps.PyError:
			_fail(r.msg)
			return null
		return r
	_fail("NameError : la fonction « %s » n'existe pas (vérifie l'orthographe)." % name)
	return null


func _builtin(name: String, args: Array):
	match name:
		"print":
			var parts: Array = []
			for a in args:
				parts.append(PyOps.py_str(a))
			printed.append(" ".join(parts))
			return null
		"abs":
			if args.size() != 1 or not PyOps.is_num(args[0]):
				return PyOps.err("TypeError : abs(x) attend un seul nombre.")
			return absi(PyOps.num(args[0])) if typeof(PyOps.num(args[0])) == TYPE_INT else absf(args[0])
		"min", "max":
			if args.size() < 2:
				return PyOps.err("TypeError : %s(a, b, ...) attend au moins deux valeurs." % name)
			var best = args[0]
			for a in args:
				if not PyOps.is_num(a):
					return PyOps.err("TypeError : %s(...) n'accepte ici que des nombres." % name)
			for a in args:
				if (name == "min" and PyOps.num(a) < PyOps.num(best)) or (name == "max" and PyOps.num(a) > PyOps.num(best)):
					best = a
			return best
		"int":
			if args.size() != 1:
				return PyOps.err("TypeError : int(x) attend un seul argument.")
			var a0 = args[0]
			if typeof(a0) == TYPE_STRING:
				var s: String = a0.strip_edges()
				if s.is_valid_int():
					return s.to_int()
				return PyOps.err("ValueError : « %s » n'est pas un entier valide." % a0)
			if not PyOps.is_num(a0):
				return PyOps.err("TypeError : int(x) impossible pour un %s." % PyOps.type_name(a0))
			return int(PyOps.num(a0))
		"len":
			if args.size() != 1:
				return PyOps.err("TypeError : len(x) attend un seul argument.")
			if args[0] is PyOps.PyList:
				return args[0].items.size()
			if args[0] is PyOps.PyDict:
				return args[0].d.size()
			if typeof(args[0]) == TYPE_ARRAY:
				return args[0].size()
			if typeof(args[0]) == TYPE_STRING:
				return String(args[0]).length()
			return PyOps.err("TypeError : len(...) est impossible pour un %s." % PyOps.type_name(args[0]))
		"str":
			if args.size() != 1:
				return PyOps.err("TypeError : str(x) attend un seul argument.")
			return PyOps.py_str(args[0])
	return PyOps.err("La fonction « %s » n'existe pas." % name)
