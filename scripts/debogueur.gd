extends RefCounted
## Mode débogage : on rejoue une même journée (même graine, mêmes programmes) et on la regarde
## ligne par ligne, du point de vue d'un robot (celui qu'on suit).
##
## Principe (comme le pas à pas de Codexo) : la journée est d'abord jouée une fois en entier, en notant
## chaque étape du robot suivi (journal : [ligne globale, profondeur d'appel, tick]). Ensuite, pour
## montrer l'étape k, on rejoue la journée depuis le début jusqu'à l'instant où ce robot va exécuter
## sa k-ième étape : le jeu est déterministe, donc reculer est exact, sans rien enregistrer d'autre.

const World = preload("res://scripts/world.gd")
const MAX_ETAPES := 200000  # garde-fou (une journée entière de patrouille en fait quelques milliers)

var lv: Dictionary
var compiled: Dictionary
var graine: int
var rid: String  # le robot suivi
var lo := 0  # ses lignes visibles : ]lo, hi] (fonctions communes puis son programme)
var hi := 0
var journal: Array = []
var fin_statut := ""  # comment finit la journée (« victoire », « defaite »…) ou « coupe » (trop long)
var fin_message := ""


func _init(p_lv: Dictionary, p_compiled: Dictionary, p_graine: int, p_rid: String, p_lo: int, p_hi: int) -> void:
	lv = p_lv
	compiled = p_compiled
	graine = p_graine
	rid = p_rid
	lo = p_lo
	hi = p_hi


func _vm_de(w) -> Object:
	for rb in w.robots:
		if rb.id == rid:
			return rb.vm
	return null


## Joue la journée en entier et note les étapes du robot suivi.
func faire_journal() -> void:
	var w = World.new(lv, compiled, graine)
	var vm = _vm_de(w)
	if vm == null:
		return
	vm.dbg_journal = true
	vm.dbg_lo = lo
	vm.dbg_hi = hi
	var g := 0
	while w.status == "en_cours" and g < 100000 and vm.dbg_log.size() < MAX_ETAPES:
		w.tick()
		g += 1
	journal = vm.dbg_log
	fin_statut = w.status if w.status != "en_cours" else "coupe"
	fin_message = String(w.message)


## La journée jusqu'à l'étape k (le robot suivi va exécuter la ligne journal[k][0]) ; au-delà de la
## dernière étape, la journée jusqu'au bout. En avançant, on continue la journée déjà en cours ; en
## reculant, on la rejoue depuis le début (le jeu est déterministe : c'est exactement la même).
var w_cours = null
var k_cours := -1
var rejoue := false  # (le dernier monde_a a recommencé la journée depuis le début)


func monde_a(k: int, snap_at := -1):
	rejoue = false
	if w_cours == null or k < k_cours or (k_cours >= journal.size() and k != k_cours):
		rejoue = true
		w_cours = World.new(lv, compiled, graine)
		var vm0 = _vm_de(w_cours)
		vm0.dbg_lo = lo
		vm0.dbg_hi = hi
	var w = w_cours
	var vm = _vm_de(w)
	vm.dbg_stop = k if k < journal.size() else -1
	vm.dbg_snap_at = snap_at
	vm.dbg_arrete = false
	var g := 0
	if k != k_cours or w.tick_n == 0:
		while w.status == "en_cours" and g < 100000:
			w.tick()
			g += 1
			if vm.dbg_arrete:
				break
	k_cours = k
	return w


## La première étape après k qui ne rentre pas plus profond dans les appels (« passer par-dessus »).
func par_dessus(k: int) -> int:
	if k >= journal.size():
		return k
	var d := int(journal[k][1])
	var l := int(journal[k][0])
	var dedans := false  # (on est passé par une fonction appelée par cette ligne)
	for j in range(k + 1, journal.size()):
		if int(journal[j][1]) > d:
			dedans = true
			continue
		if dedans and int(journal[j][1]) == d and int(journal[j][0]) == l:
			continue  # le retour sur la même ligne, après la fonction : la ligne n'est pas finie
		return j
	return journal.size()


## La première étape après k qui sort de la fonction en cours (« sortir de la fonction »).
func sortir(k: int) -> int:
	if k >= journal.size():
		return k
	var d := int(journal[k][1])
	for j in range(k + 1, journal.size()):
		if int(journal[j][1]) < d:
			return j
	return journal.size()


## La prochaine étape sur l'une des lignes (globales) données ; sinon la fin.
func jusqu_a(k: int, lignes: Array) -> int:
	for j in range(k + 1, journal.size()):
		if lignes.has(int(journal[j][0])):
			return j
	return journal.size()


## La première étape à partir du tick t.
func au_tick(t: int) -> int:
	for j in journal.size():
		if int(journal[j][2]) >= t:
			return j
	return journal.size()
