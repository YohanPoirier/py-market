extends Control
## Interface épurée : l'entrepôt en plein écran et des zones opaques par-dessus.
##   - en haut : une barre fine (bouton Menu, nom du niveau, bouton « Sorties ») ;
##   - au centre, par-dessus : un message à fermer (scénario au début du niveau) ou le menu
##     (recommencer, aide, retour au menu principal) ;
##   - en bas : lancement du code (Lancer + choix de l'attaque, Arrêter, vitesse) et résultat ;
##   - à gauche, collé au bord : l'éditeur du robot sur lequel on a cliqué (un éditeur par robot) ;
##   - à droite, collé au bord : les sorties (print, erreurs), toujours avec le nom du robot.

const Interp = preload("res://scripts/interpreter.gd")
const World = preload("res://scripts/world.gd")
const TitleScreen = preload("res://scripts/title_screen.gd")
const Libre = preload("res://scripts/libre.gd")
const Etapes = preload("res://scripts/etapes.gd")
const Debogueur = preload("res://scripts/debogueur.gd")
const PyOps = preload("res://scripts/pyops.gd")
const DBG_LINE := Color(0.95, 0.70, 0.20, 0.30)  # la ligne que le robot va exécuter (mode débogage)
## Écran d'accueil : "caisse" (gros plan sur une caisse, le menu est le ticket), "facade" (la rue au
## petit matin, le menu est la liste de courses) ou "entrepot" (l'ancien écran).
const ACCUEIL := "facade"
const ACCUEILS := {"caisse": "res://scripts/accueil/accueil_caisse.gd", "facade": "res://scripts/accueil/accueil_facade.gd"}
const RailView = preload("res://scripts/rail_view.gd")

const SAVE_PATH := "user://progression.cfg"
const TOP_H := 40
const BOTTOM_H := 64
const VITESSE_BASE := 3.0  # ticks par seconde à la vitesse normal (×1) ; Yohan l'a voulue trois fois plus rapide (28/12)
const SPEEDS := [["Lent", 0.5, "×0,5"], ["Normal", 1.0, "×1"], ["Rapide", 2.0, "×2"], ["Flash", 10.0, "×10"]]  # [nom, multiplicateur, étiquette]
const GREEN := Color(0.16, 0.50, 0.28)
const ATTACK_TIP := "Journée à lancer : une nouvelle, ou une ancienne à rejouer pour déboguer"
const ERROR_LINE := Color(0.9, 0.25, 0.25, 0.30)
const REPLAY_COLOR := Color(1.0, 0.82, 0.45)
const EDITOR_W := 520  # largeurs par défaut, modifiables à la souris
const OUT_W := 360
const PANEL_MIN_W := 280
var editor_w := float(EDITOR_W)
var out_w := float(OUT_W)
const MODAL_W := 440
const PANEL_BG := Color(0.09, 0.10, 0.13)
const BORDER := Color(0.20, 0.22, 0.27)

var levels: Array = []
var bases: Dictionary = {}  # id -> niveau à étapes complet (le tuto)
var etape_k: Dictionary = {}  # id -> étape en cours
var etape_max: Dictionary = {}  # id -> dernière étape atteinte
var unlocked := 1
var libre = null  # le mode libre en cours (scripts/libre.gd), ou null
var libre_etat: Dictionary = {}  # son état enregistré (jour, argent, magasin, robots)
var libre_bilan: Dictionary = {}  # le bilan de la dernière journée
var libre_label: Label  # barre du haut : jour, argent, recette du jour
var cur := 0
var codes: Dictionary = {}  # "niveau/robot" -> texte du programme
var world = null
var running := false
var timer := 0.0
var editors: Dictionary = {}  # id du robot -> CodeEdit
var marks: Dictionary = {}  # vue (id du robot, ou id#lib / id#prog) -> ligne surlignée
var views: Dictionary = {}  # vue -> CodeEdit : l'éditeur du joueur et les morceaux en lecture seule
var boxes: Dictionary = {}  # id du robot -> boîte qui contient ses vues
var offs: Dictionary = {}  # id du robot -> {"nlib", "ned"} : où commence chaque morceau du programme
var libs: Dictionary = {}  # id du robot -> fonctions reprises d'un niveau précédent (lecture seule)
var fixed_src: Dictionary = {}  # robot repris -> son programme d'origine (pour « Charger la bonne réponse »)
var fixed: Dictionary = {}  # id du robot -> vrai si son programme est repris tel quel d'un autre niveau
const COMMUNES := "communes"  # l'onglet « Fonctions communes » (un éditeur partagé par tous les robots)
var last_robot := ""  # le dernier robot ouvert (son onglet est à côté de celui des fonctions communes)
var tabs_row: HBoxContainer  # onglets : [robot] [Fonctions communes]
var tab_robot: Button
var tab_com: Button
var com_top_btn: Button  # bouton « Fonctions communes » de la barre du haut
var open_robot := ""
var tps := VITESSE_BASE  # ticks par seconde
var sim_paused := false  # vrai tant que le choix de vitesse est ouvert
var attacks: Dictionary = {}  # id du niveau -> liste des attaques déjà jouées (n° 1, 2, 3...)
var attack_choice := -1  # -1 : nouvelle attaque ; k : rejouer l'attaque n° k+1
const TESTS := true  # (phase de test) boutons « bonne réponse » / « mauvaise réponse » dans le menu ; à masquer avant la mise en ligne
var test_graine := -1  # (test) la journée à jouer avec la mauvaise réponse chargée, ou -1
var run_replay := false
var out_count := 0  # sorties non lues (pastille rouge), plafonnée à 50
var out_badge: PanelContainer
var warn_icon: Texture2D
var replay_btn: Button
var replay_bubble: PopupPanel
var replay_title: Label
var replay_text: Label
var out_badge_label: Label

var view
var menu_btn: Button
var modal: Control
var modal_box: VBoxContainer
var modal_kind := ""  # "" (fermé), scenario, menu, aide, principal
var unlock_all := false
var help_tab := "interface"
var result_info: Dictionary = {}
var title_label: Label
var mec_gauge: Control
var clock_label: Label
var btn_run: Button
var btn_stop: Button
var btn_restart: Button
var user_paused := false  # le joueur a mis la journée en pause (bouton ⏸)
var time_bar: Control
# mode débogage
var dbg = null  # le Debogueur en cours, ou null
var dbg_k := 0  # l'étape montrée
var dbg_bar: HBoxContainer
var dbg_info: Label
var dbg_vars: VBoxContainer  # le panneau des variables (mode débogage)
var dbg_vars_btn: Button
var dbg_vars_scroll: ScrollContainer
var dbg_vars_box: VBoxContainer
var dbg_vars_ouvert := true
var dbg_avant: Dictionary = {}  # cadre -> nom -> valeur (texte), à l'étape montrée juste avant
var dbg_rouge: Button  # « jusqu'au point rouge » (grisé tant qu'il n'y a pas de point rouge)
var dbg_btn: Button  # l'icône (la coccinelle) qui ouvre le mode
var dbg_bulle: PanelContainer = null  # la valeur d'une variable cliquée
var dbg_bulle_txt: Label
var dbg_glisse_x := -1.0  # (on glisse la poignée de l'heure)
var dbg_fait := -1  # l'étape (du journal) de la ligne qu'on vient d'exécuter
var dbg_fleche: Array = []  # [éditeur, ligne] : la ligne qui va s'exécuter au prochain clic
var dbg_glisse_cible := -1  # l'étape visée en glissant
var dbg_glisse_t := 0  # (ms) la dernière fois que le magasin a suivi la poignée
var dbg_puces: HBoxContainer = null  # « entrer dans … » / « revenir à l'appel », au bout de la ligne surlignée
var derniere_graine := -1  # la journée du dernier lancement (c'est elle qu'on débogue)
var fiche: PanelContainer = null  # la fiche du client cliqué
var fiche_txt: RichTextLabel
var speed_btn: Button
var speed_menu: PopupMenu
var attack_menu: PopupMenu
var attack_btn: Button
var out_btn: Button
var out_panel: PanelContainer
var editor_panel: PanelContainer
var toolbox: VBoxContainer  # boîte à outils : rappel des fonctions utilisables (repliable)
var toolbox_btn: Button
var title: Control  # écran d'accueil
var cam_btn: Button
var cam_follow := true  # caméra automatique : suit le robot dont l'éditeur est ouvert
var tex_cam_on: Texture2D
var tex_cam_off: Texture2D
var tex_cam_paused: Texture2D
var cam_paused := false  # le joueur a déplacé la vue : suivi suspendu jusqu'à la prochaine ouverture de l'éditeur
var tex_tb_open: Texture2D
var tex_tb_closed: Texture2D
const TOOLBOX_BG := Color(0.13, 0.15, 0.20)
var editor_title: Label
var mem_label: Label  # compteur de caractères (missions à mémoire limitée)
var editor_holder: VBoxContainer
var console: RichTextLabel


const FONT_MONNAIE := preload("res://fonts/DejaVuSans-Bold.ttf")  # (le texte de l'interface est assez gras)


## Le symbole de la monnaie du magasin (₽) manque à la police par défaut de l'interface (énoncés, boîte à
## outils, sorties) : nos polices DejaVu, qui l'ont, passent en premier secours.
func _symbole_monnaie() -> void:
	var fonts: Array = [ThemeDB.fallback_font]
	if ThemeDB.get_default_theme() != null:
		fonts.append(ThemeDB.get_default_theme().default_font)
	for df in fonts:
		if df != null and df is Font:
			var fb: Array[Font] = []
			fb.assign(df.fallbacks)
			if not fb.has(FONT_MONNAIE):
				fb.push_front(FONT_MONNAIE)
				df.fallbacks = fb


func _ready() -> void:
	_symbole_monnaie()
	_load_levels()
	_load_progress()
	_build_ui()
	_select_level(mini(unlocked - 1, levels.size() - 1))
	_build_title()
	_show_title()


# ---------- écran d'accueil ----------

func _build_title() -> void:
	title = load(ACCUEILS[ACCUEIL]).new() if ACCUEILS.has(ACCUEIL) else TitleScreen.new()
	add_child(title)
	move_child(modal, -1)  # les fenêtres (choix du niveau, confirmation) s'ouvrent par-dessus l'accueil
	title.new_game.connect(func():
		if FileAccess.file_exists(SAVE_PATH):
			_show_modal("nouvelle_partie")
		else:
			_start_new_game())
	title.load_game.connect(func():
		_hide_title()
		_select_level(mini(unlocked - 1, levels.size() - 1)))
	title.choose_level.connect(func(): _show_modal("principal"))
	title.quit_game.connect(func(): get_tree().quit())
	if title.has_signal("free_mode"):
		title.free_mode.connect(_start_libre)


func _show_title() -> void:
	_save_editors()
	_stop()
	_close_modal()
	_close_editor()
	title.refresh(FileAccess.file_exists(SAVE_PATH))
	title.visible = true


func _hide_title() -> void:
	if title != null:
		title.visible = false


## Mode libre : on reprend le magasin où on l'avait laissé (ou on l'ouvre pour la première fois).
func _start_libre() -> void:
	libre = Libre.new(libre_etat)
	libre_etat = libre.e
	_save_progress()
	_libre_jour()


## La journée du mode libre : un niveau fabriqué pour ce jour-là (le magasin tel qu'il est).
func _libre_jour() -> void:
	_close_modal()
	_hide_title()
	var lv: Dictionary = libre.niveau()
	var idx := -1
	for i in levels.size():
		if levels[i].get("libre", false):
			idx = i
	if idx < 0:
		levels.append(lv)
		idx = levels.size() - 1
	else:
		_save_editors()
		levels[idx] = lv
	_select_level(idx)


## Nouvelle partie : la progression et les programmes enregistrés sont effacés, on commence au tuto.
func _start_new_game() -> void:
	unlocked = 1
	for k in codes.keys():  # (le mode libre est une autre partie : on garde ses programmes)
		if not String(k).begins_with("libre/"):
			codes.erase(k)
	_save_progress()
	_hide_title()
	_select_level(0)


# ---------- données ----------

func _load_levels() -> void:
	var index = JSON.parse_string(FileAccess.get_file_as_string("res://levels/index.json"))
	for id in index:
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://levels/%s.json" % id))
		if d is Dictionary:
			if d.has("etapes"):
				bases[String(d.id)] = d
				d = Etapes.etape(d, 0)
			levels.append(d)


## Remplace le niveau à étapes i par son étape k (et la retient).
func _aller_etape(i: int, k: int) -> void:
	var lid := String(levels[i].id)
	if not bases.has(lid):
		return
	etape_k[lid] = clampi(k, 0, bases[lid].etapes.size() - 1)
	var et: Dictionary = bases[lid].etapes[int(etape_k[lid])]
	var marque := "%s#impose%d" % [lid, int(etape_k[lid])]
	if et.has("code_impose") and not codes.has(marque):
		codes[marque] = "1"
		# une étape qui arrive avec un programme déjà écrit (celui de Marcel) : il remplace le tien, la première fois
		for r in bases[lid].robots:
			codes["%s/%s" % [lid, r.id]] = String(et.code_impose)
			if i == cur and editors.has(r.id):  # (sinon l'éditeur ouvert réenregistrerait l'ancien programme)
				editors[r.id].text = String(et.code_impose)
	etape_max[lid] = maxi(int(etape_max.get(lid, 0)), int(etape_k[lid]))
	levels[i] = Etapes.etape(bases[lid], int(etape_k[lid]))


func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		unlocked = clampi(int(cfg.get_value("progression", "debloques", 1)), 1, maxi(1, levels.size()))
		if cfg.has_section("codes"):
			for k in cfg.get_section_keys("codes"):
				codes[k] = cfg.get_value("codes", k)
		libre_etat = cfg.get_value("libre", "etat", {})
		etape_max = cfg.get_value("progression", "etapes_max", {})
		var ek: Dictionary = cfg.get_value("progression", "etapes", {})
		for i in levels.size():
			var lid := String(levels[i].get("id", ""))
			if ek.has(lid):
				_aller_etape(i, int(ek[lid]))


func _save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progression", "debloques", unlocked)
	cfg.set_value("progression", "etapes", etape_k)
	cfg.set_value("progression", "etapes_max", etape_max)
	if not libre_etat.is_empty():
		cfg.set_value("libre", "etat", libre_etat)
	for k in codes:
		cfg.set_value("codes", k, codes[k])
	cfg.save(SAVE_PATH)


## Libellé d'un niveau : « Tuto 3/6 » pour les scènes du tuto, « Niveau n » (hors tuto) pour les autres.
func _tag(i: int) -> String:
	if levels[i].get("libre", false):
		return "Mode libre"
	if levels[i].has("nb_etapes"):
		return "%s %d/%d" % [levels[i].etiquette, int(levels[i].etape) + 1, int(levels[i].nb_etapes)]
	if levels[i].has("etiquette"):
		return levels[i].etiquette
	var n := 0
	for j in i + 1:
		if not levels[j].has("etiquette"):
			n += 1
	return "Niveau %d" % n


func _key(robot_id: String) -> String:
	return "%s/%s" % [levels[cur].id, robot_id]


## Les fonctions communes de départ : celles que le joueur a écrites au niveau « communes_de », sinon
## le texte « communes_initial » du niveau.
func _communes_de_depart(lv: Dictionary) -> String:
	var lid := String(lv.get("communes_de", ""))
	if lid != "" and codes.has("%s/%s" % [lid, COMMUNES]):
		return String(codes["%s/%s" % [lid, COMMUNES]])
	if lid != "":  # (niveau pas joué : on part de sa solution, comme pour un programme repris tel quel)
		for l2 in levels:
			if String(l2.get("id", "")) == lid:
				return String(l2.get("solution_communes", lv.get("communes_initial", "")))
	return String(lv.get("communes_initial", ""))


## Le code de départ d'un robot : son code initial, ou (« depart_de ») le programme que le joueur a
## écrit pour ce robot au niveau indiqué, pour l'améliorer.
func _code_de_depart(spec: Dictionary) -> String:
	var lid := String(spec.get("depart_de", ""))
	if lid != "" and codes.has("%s/%s" % [lid, spec.get("id", "")]):
		return String(codes["%s/%s" % [lid, spec.id]])
	return String(spec.get("code_initial", levels[cur].code_initial))


# ---------- construction de l'interface ----------

## Panneau opaque, à angles droits, avec un filet de séparation.
func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = BORDER
	sb.set_border_width_all(1)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l


func _spacer() -> Control:
	var s := Control.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return s


func _build_ui() -> void:
	# fond : l'entrepôt, plein écran
	view = RailView.new()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.inset_top = TOP_H  # l'entrepôt se centre entre les deux barres
	view.inset_bottom = BOTTOM_H
	view.robot_clicked.connect(_open_editor)
	view.background_clicked.connect(func(): _fiche_client(-1); _close_editor())
	view.client_clicked.connect(_fiche_client)
	view.view_moved.connect(func():
		cam_paused = true
		_update_follow())
	add_child(view)

	_build_editor_panel()
	_build_output_panel()
	_add_resize_handle(editor_panel, false)
	_add_resize_handle(out_panel, true)
	_build_bottom_bar()
	_build_menu()
	_build_modal()


func _build_menu() -> void:
	# barre fine du haut : bouton de menu + nom du niveau
	var top := _panel()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.custom_minimum_size = Vector2(0, TOP_H)
	add_child(top)
	# nom du niveau, centré sur toute la largeur de la barre (derrière les boutons, sans capter les clics)
	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 16)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(title_label)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 12)
	top.add_child(th)
	menu_btn = Button.new()
	menu_btn.text = "☰ Menu"
	menu_btn.pressed.connect(func(): _show_modal("menu"))
	th.add_child(menu_btn)
	com_top_btn = Button.new()
	com_top_btn.text = "Fonctions communes"
	com_top_btn.icon = _books_icon()
	com_top_btn.tooltip_text = "Les fonctions communes à tous les robots du magasin"
	com_top_btn.visible = false
	com_top_btn.pressed.connect(func():
		if open_robot == COMMUNES:
			_close_editor()
		else:
			_open_editor(COMMUNES))
	th.add_child(com_top_btn)
	th.add_child(_spacer())
	# horloge du magasin (l'heure avance au fil de la partie)
	clock_label = Label.new()
	clock_label.add_theme_font_size_override("font_size", 24)  # bien visible (retour de Yohan, 28/12)
	clock_label.add_theme_color_override("font_color", Color(1.0, 0.93, 0.70))
	clock_label.add_theme_constant_override("outline_size", 3)
	clock_label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.09))
	clock_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clock_label.tooltip_text = "Heure au magasin"
	clock_label.mouse_filter = Control.MOUSE_FILTER_PASS
	clock_label.visible = false
	th.add_child(clock_label)
	libre_label = Label.new()
	libre_label.add_theme_font_size_override("font_size", 15)
	libre_label.add_theme_color_override("font_color", Color(0.96, 0.85, 0.55))
	libre_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	libre_label.mouse_filter = Control.MOUSE_FILTER_PASS
	libre_label.tooltip_text = "Mode libre : l'argent en caisse, la recette et les clients mécontents de la journée"
	libre_label.visible = false
	th.add_child(libre_label)
	# jauge de mécontentement des clients (magasin) : une case par client mécontent, jusqu'au seuil
	mec_gauge = Control.new()
	mec_gauge.custom_minimum_size = Vector2(330, 0)
	mec_gauge.mouse_filter = Control.MOUSE_FILTER_PASS
	mec_gauge.tooltip_text = "Chaque client qui marche dans une tache est mécontent. Si la jauge est pleine, le patron arrête l'expérience."
	mec_gauge.draw.connect(_draw_mec_gauge)
	mec_gauge.visible = false
	th.add_child(mec_gauge)
	out_btn = Button.new()
	out_btn.text = "▤ Sorties"
	out_btn.tooltip_text = "Affiche ou masque les sorties des programmes (print et erreurs)"
	out_btn.pressed.connect(func(): _set_out(not out_panel.visible))
	th.add_child(out_btn)
	# pastille rouge façon notification : nombre de sorties non lues
	out_badge = PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.85, 0.15, 0.15)
	bsb.set_corner_radius_all(9)
	bsb.content_margin_left = 5
	bsb.content_margin_right = 5
	bsb.content_margin_top = 0
	bsb.content_margin_bottom = 0
	out_badge.add_theme_stylebox_override("panel", bsb)
	out_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	out_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	out_badge.offset_top = -2
	out_badge.offset_right = 8
	out_badge.visible = false
	out_badge_label = Label.new()
	out_badge_label.add_theme_font_size_override("font_size", 12)
	out_badge.add_child(out_badge_label)
	out_btn.add_child(out_badge)


## Ouvre (id ≥ 0) ou ferme (-1) la fiche d'un client : ce qu'il fait, son panier, ses plaintes.
func _fiche_client(id: int) -> void:
	view.client_choisi = id
	if fiche == null:
		fiche = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.10, 0.11, 0.15, 0.94)
		sb.border_color = Color(1.0, 0.85, 0.30, 0.8)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(8)
		sb.set_content_margin_all(10)
		fiche.add_theme_stylebox_override("panel", sb)
		fiche.mouse_filter = Control.MOUSE_FILTER_STOP
		var v := VBoxContainer.new()
		fiche.add_child(v)
		var x := Button.new()
		x.text = "×"
		x.flat = true
		x.size_flags_horizontal = Control.SIZE_SHRINK_END
		x.pressed.connect(func(): _fiche_client(-1))
		v.add_child(x)
		fiche_txt = RichTextLabel.new()
		fiche_txt.bbcode_enabled = true
		fiche_txt.fit_content = true
		fiche_txt.custom_minimum_size = Vector2(270, 0)
		fiche_txt.add_theme_font_size_override("normal_font_size", 14)
		fiche_txt.add_theme_font_size_override("bold_font_size", 15)
		v.add_child(fiche_txt)
		add_child(fiche)
	fiche.visible = id >= 0
	if id >= 0:
		_maj_fiche()
	view.queue_redraw()


func _maj_fiche() -> void:
	if fiche == null or not fiche.visible or world == null:
		return
	var cl: Dictionary = {}
	for c in world.clients:
		if int(c.id) == view.client_choisi:
			cl = c
	if cl.is_empty():
		fiche.visible = false
		return
	var etat := "fait ses courses"
	match String(cl.get("stage", "")):
		"stand": etat = "attend à un stand"
		"sortie": etat = "repart"
	if String(cl.get("co_state", "")) != "" or int(cl.get("lane", -1)) >= 0:
		etat = "passe en caisse"
	if cl.state == "parti":
		etat = "est reparti"
	var n := int(cl.get("items", 0))
	var lignes: Array = ["[b]Client n° %d[/b]" % (int(cl.id) + 1), "Il %s." % etat,
		"Panier : %s." % ("vide" if n == 0 else "%d article%s" % [n, "s" if n > 1 else ""])]
	var pl: Array = cl.get("plaintes_liste", [])
	if pl.is_empty():
		lignes.append("[color=#8fd18f]Content : aucune plainte.[/color]")
	else:
		lignes.append("[color=#f08a80]%d plainte%s :[/color]" % [pl.size(), "s" if pl.size() > 1 else ""])
		for e in pl:
			lignes.append("  %s — %s" % [_hhmm(world.heure(float(e[0]))), String(e[1])])
	fiche_txt.text = "\n".join(lignes)
	var vr: Rect2 = view.get_global_rect()
	fiche.position = Vector2(vr.end.x - fiche.size.x - 16 - (out_w if out_panel.visible else 0.0), TOP_H + 12)


func _update_clock() -> void:
	_maj_fiche()
	var en_libre: bool = world != null and cur < levels.size() and levels[cur].get("libre", false) and libre != null
	libre_label.visible = en_libre
	if en_libre:
		libre_label.text = "%d ₽ en caisse · recette %d ₽ · %d mécontent%s" % [int(libre.e.argent), int(world.recette), int(world.mecontentement), "s" if int(world.mecontentement) > 1 else ""]
	if time_bar != null:
		time_bar.queue_redraw()
	if world == null or not world.store or time_bar != null:  # (l'heure est sur la barre du bas)
		clock_label.visible = false
		return
	clock_label.visible = true
	if world.evac:  # le test incendie, un samedi, magasin fermé : le chrono de l'évacuation
		if world.evac_alarme_t < 0:
			clock_label.text = "🕗 Samedi · magasin fermé"
		else:
			var sec := clampi(world.tick_n - world.evac_alarme_t, 0, world.evac_limite)
			clock_label.text = "🚨 Évacuation : %d s / %d s" % [sec, world.evac_limite]
		return
	var h: float = world.heure(maxf(0.0, float(world.tick_n - 1) + view.alpha))
	var hh := int(floor(h))
	var mm := int(floor((h - hh) * 60.0 / 5.0)) * 5  # par pas de 5 minutes
	clock_label.text = "🕗 %d h %02d" % [hh, mm]


## La barre de l'heure, en bas : la journée de l'heure de début à l'heure de fin, gris-bleu quand
## le magasin est fermé, vert quand il est ouvert ; un curseur jaune à l'heure actuelle, écrite au-dessus.
## Pendant le test incendie : le chrono de l'évacuation.
func _draw_time_bar() -> void:
	if world == null or not world.store:
		return
	var tb := time_bar
	var font := get_theme_default_font()
	var r := Rect2(Vector2(10, 21), Vector2(tb.size.x - 20, 11))
	var c_ferme := Color(0.30, 0.34, 0.45)
	var c_ouvert := Color(0.28, 0.62, 0.38)
	var ink := Color(0.86, 0.88, 0.93)
	if world.evac:
		var frac := 0.0
		var txt := "Samedi · magasin fermé"
		if world.evac_alarme_t >= 0:
			var sec := clampi(world.tick_n - world.evac_alarme_t, 0, world.evac_limite)
			frac = float(sec) / float(maxi(1, world.evac_limite))
			txt = "Évacuation : %d s / %d s" % [sec, world.evac_limite]
		tb.draw_rect(r, c_ferme)
		tb.draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), Color(0.85, 0.30, 0.28))
		tb.draw_string(font, Vector2(r.position.x, 16), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
		return
	var duree := float(world.level.get("duree", 0))
	if duree <= 0.0:
		return
	var h0: float = world.heure(0.0)
	var h1: float = world.heure(duree)
	var ouvre := 8.0 if int(world.level.get("clients", {}).get("nombre", 0)) > 0 else 99.0
	var ferme := float(world.level.get("fermeture", h1))
	var hx := func(h: float) -> float: return r.position.x + r.size.x * clampf((h - h0) / maxf(h1 - h0, 0.001), 0.0, 1.0)
	# les plages fermé / ouvert
	tb.draw_rect(r, c_ferme)
	if ouvre < ferme:
		var xa: float = hx.call(maxf(ouvre, h0))
		var xb: float = hx.call(minf(ferme, h1))
		if xb > xa:
			tb.draw_rect(Rect2(Vector2(xa, r.position.y), Vector2(xb - xa, r.size.y)), c_ouvert)
	tb.draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0)
	# les heures pleines, en dessous (s'il y a la place)
	var pas := 1.0
	while (r.size.x / maxf((h1 - h0) / pas, 0.001)) < 38.0:
		pas *= 2.0
	var hh := ceilf(h0)
	while hh <= h1 + 0.001:
		if fmod(hh, pas) < 0.001:
			var x: float = hx.call(hh)
			tb.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y + 3), Color(1, 1, 1, 0.45), 1.0)
			tb.draw_string(font, Vector2(x - 20, r.end.y + 14), "%d h" % int(hh), HORIZONTAL_ALIGNMENT_CENTER, 40, 11, Color(ink, 0.75))
		hh += 1.0
	if h1 - h0 < 1.0:  # une étape du tuto : quelques minutes ; on écrit l'heure limite au bout
		tb.draw_string(font, Vector2(r.end.x - 80, r.end.y + 14), _hhmm(h1), HORIZONTAL_ALIGNMENT_RIGHT, 80, 11, Color(ink, 0.75))
	# le curseur et l'heure actuelle
	var h: float = world.heure(maxf(0.0, float(world.tick_n - 1) + view.alpha))
	if dbg != null and dbg_glisse_x >= 0.0:
		h = lerpf(h0, h1, clampf((dbg_glisse_x - r.position.x) / r.size.x, 0.0, 1.0))
	var cx: float = hx.call(h)
	if dbg != null:  # en mode débogage, on peut déplacer l'heure : une vraie poignée
		tb.draw_rect(Rect2(Vector2(cx - 1.5, r.position.y - 3), Vector2(3, r.size.y + 6)), Color(1.0, 0.85, 0.30))
		tb.draw_circle(Vector2(cx, r.get_center().y), 7.0, Color(1.0, 0.85, 0.30))
		tb.draw_arc(Vector2(cx, r.get_center().y), 7.0, 0, TAU, 20, Color(0.25, 0.2, 0.05), 1.5)
	else:  # sinon, la partie déjà passée est éclaircie, comme une barre de progression
		tb.draw_rect(Rect2(r.position, Vector2(cx - r.position.x, r.size.y)), Color(1, 1, 1, 0.28))
		tb.draw_line(Vector2(cx, r.position.y), Vector2(cx, r.end.y), Color(1.0, 0.85, 0.30), 2.0)
	var lbl := _hhmm(h)  # (ouvert / fermé : la couleur de la barre suffit)
	var tw := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var lx := clampf(cx - tw / 2.0, 0.0, tb.size.x - tw)
	tb.draw_string(font, Vector2(lx, 15), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.93, 0.70))


func _hhmm(h: float) -> String:
	var hh := int(floor(h + 0.0001))
	var mm := int(floor((h - hh) * 60.0 / 5.0 + 0.0001)) * 5  # par pas de 5 minutes
	return "%d h %02d" % [hh, mm]


func _draw_mec_gauge() -> void:
	if world == null or world.mec_max <= 0:
		return
	var font := ThemeDB.fallback_font
	var h := mec_gauge.size.y
	var n: int = world.mec_max
	var m: int = world.mecontentement
	mec_gauge.draw_string(font, Vector2(0, h / 2.0 + 5), "Mécontentement", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.85, 0.87, 0.91))
	var bw := minf(19.0, 160.0 / float(n))
	var x0 := 122.0
	for k in n:
		var r := Rect2(x0 + k * bw, h / 2.0 - 8, bw - 4, 16)
		mec_gauge.draw_rect(r, Color(0.90, 0.33, 0.29) if k < m else Color(0.17, 0.19, 0.24))
		mec_gauge.draw_rect(r, Color(0.23, 0.25, 0.31), false, 1.0)
	mec_gauge.draw_string(font, Vector2(x0 + n * bw + 6, h / 2.0 + 5), "%d/%d" % [m, n], HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
		Color(1.0, 0.54, 0.50) if m > 0 else Color(0.85, 0.87, 0.91))


## Donne à un bouton un fond plein de couleur, à angles arrondis.
func _apply_colors(btn: BaseButton, color: Color, border := false) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = color
		if state == "hover":
			sb.bg_color = color.lightened(0.15)
		elif state == "pressed" or state == "hover_pressed":
			sb.bg_color = color.darkened(0.2)
		elif state == "disabled":
			sb.bg_color = color.darkened(0.5)
		sb.set_corner_radius_all(6)
		sb.set_content_margin_all(8)
		if border:
			sb.border_color = Color(0.32, 0.36, 0.45)
			sb.set_border_width_all(1)
		btn.add_theme_stylebox_override(state, sb)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.flat = false  # les MenuButton sont plats par défaut


## Bouton plein, de couleur, plus visible que les boutons par défaut.
func _styled_button(text: String, color: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(140, 46)
	btn.add_theme_font_size_override("font_size", 18)
	_apply_colors(btn, color)
	return btn


func _build_bottom_bar() -> void:
	var bottom := _panel()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.custom_minimum_size = Vector2(0, BOTTOM_H)
	add_child(bottom)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bottom.add_child(bv)

	# ligne des commandes
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 12)
	bv.add_child(bh)
	# Lancer + petite flèche pour choisir l'attaque (nouvelle ou ancienne)
	var run_box := HBoxContainer.new()
	run_box.add_theme_constant_override("separation", 8)
	bh.add_child(run_box)
	btn_run = _styled_button("▶  Lancer", GREEN)
	btn_run.pressed.connect(_on_run_btn)
	run_box.add_child(btn_run)
	# recommencer : un petit bouton gris à côté, seulement pendant la journée (pour ne pas le confondre avec Lancer)
	btn_restart = Button.new()
	btn_restart.text = "↻"
	btn_restart.custom_minimum_size = Vector2(46, 46)
	btn_restart.add_theme_font_size_override("font_size", 20)
	btn_restart.tooltip_text = "Recommencer la journée depuis le début"
	_apply_colors(btn_restart, Color(0.30, 0.32, 0.37))
	btn_restart.pressed.connect(_on_run)
	btn_restart.visible = false
	run_box.add_child(btn_restart)
	attack_btn = Button.new()
	attack_btn.custom_minimum_size = Vector2(210, 46)
	attack_btn.add_theme_font_size_override("font_size", 16)
	attack_btn.tooltip_text = ATTACK_TIP
	_apply_colors(attack_btn, Color(0.17, 0.19, 0.24), true)
	# petit bouton d'avertissement, posé sur le bouton d'attaque (il a la priorité sur le clic)
	replay_btn = Button.new()
	replay_btn.flat = true
	replay_btn.icon = _warning_icon()
	replay_btn.tooltip_text = "Cliquer pour en savoir plus"
	replay_btn.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	replay_btn.offset_left = 6
	replay_btn.offset_right = 40
	replay_btn.offset_top = 4
	replay_btn.offset_bottom = -4
	replay_btn.visible = false
	replay_btn.pressed.connect(_show_replay_bubble)
	attack_btn.add_child(replay_btn)
	_build_replay_bubble()
	attack_menu = _make_popup()
	attack_menu.id_pressed.connect(_on_attack_chosen)
	attack_btn.pressed.connect(func(): _popup_above(attack_btn, attack_menu))
	run_box.add_child(attack_btn)
	attack_btn.visible = false  # (retour de Yohan : rejouer d'anciennes journées nuit à la lisibilité ; le mode débogage le remplace)
	# le mode débogage : une petite coccinelle
	dbg_btn = Button.new()
	dbg_btn.icon = _bug_icon()
	dbg_btn.custom_minimum_size = Vector2(46, 46)
	dbg_btn.tooltip_text = "Mode débogage : rejouer la journée ligne par ligne"
	_apply_colors(dbg_btn, Color(0.42, 0.24, 0.48))
	dbg_btn.pressed.connect(func(): _dbg_ouvrir())
	btn_stop = _styled_button("■  Arrêter", Color(0.45, 0.20, 0.20))
	btn_stop.custom_minimum_size = Vector2(120, 46)
	btn_stop.pressed.connect(_on_stop)
	bh.add_child(btn_stop)
	btn_stop.visible = false  # (retour de Yohan : inutile ; on arrête en modifiant le programme, ou avec ↻)
	# vitesse : petit bouton de couleur à icône de compteur ; les choix n'apparaissent qu'au clic,
	# et la simulation est en pause tant qu'on n'a pas choisi
	speed_btn = Button.new()
	speed_btn.icon = _gauge_icon()
	speed_btn.expand_icon = false
	speed_btn.custom_minimum_size = Vector2(46, 46)
	speed_btn.text = "×1"  # vitesse actuelle, à côté de l'icône
	speed_btn.add_theme_font_size_override("font_size", 15)
	speed_btn.tooltip_text = "Vitesse : Normal"
	_apply_colors(speed_btn, Color(0.20, 0.38, 0.62))
	speed_menu = _make_popup()
	for i in SPEEDS.size():
		speed_menu.add_radio_check_item("%s (%s)" % [SPEEDS[i][0], SPEEDS[i][2]], i)
		speed_menu.set_item_checked(i, float(SPEEDS[i][1]) * VITESSE_BASE == tps)
	speed_menu.id_pressed.connect(_on_speed_chosen)
	speed_menu.about_to_popup.connect(func(): sim_paused = true)
	speed_menu.popup_hide.connect(func(): sim_paused = false)
	speed_btn.pressed.connect(func(): _popup_above(speed_btn, speed_menu))
	bh.add_child(speed_btn)
	# l'heure : une barre « fermé / ouvert » et un curseur qui avance (à la place de l'horloge)
	time_bar = Control.new()
	time_bar.custom_minimum_size = Vector2(300, 46)
	time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_bar.draw.connect(_draw_time_bar)
	# la barre du mode débogage (à la place de Lancer et de la vitesse)
	dbg_bar = HBoxContainer.new()
	dbg_bar.add_theme_constant_override("separation", 6)
	dbg_bar.visible = false
	bh.add_child(dbg_bar)
	var mk := func(txt: String, tip: String, f: Callable, col := Color(0.20, 0.38, 0.62)) -> Button:
		var b := Button.new()
		b.text = txt
		b.tooltip_text = tip
		b.custom_minimum_size = Vector2(0, 46)
		b.add_theme_font_size_override("font_size", 15)
		_apply_colors(b, col)
		b.pressed.connect(f)
		dbg_bar.add_child(b)
		return b
	mk.call("  ✕  ", "Quitter le mode débogage", func(): _dbg_fermer(), Color(0.42, 0.24, 0.48))
	mk.call("◀ Reculer", "Revenir à l'étape d'avant", func(): _dbg_aller(dbg_k - 1))
	mk.call("Avancer ▶", "Exécuter la ligne suivante. Si elle appelle une de tes fonctions, celle-ci s'exécute d'un coup : pour la suivre, clique sur « entrer dans … » au bout de la ligne", func(): _dbg_aller(dbg.par_dessus(dbg_k), dbg_k))
	dbg_rouge = mk.call("▶▶", "Avancer jusqu'à la prochaine ligne marquée d'un point rouge. Pour en poser un, clique dans la marge, à gauche du numéro de la ligne", func(): _dbg_aller(dbg.jusqu_a(dbg_k, _dbg_points())))
	dbg_rouge.icon = _point_rouge_icon()
	dbg_rouge.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bh.add_child(time_bar)
	time_bar.gui_input.connect(_time_bar_input)
	dbg_info = Label.new()
	dbg_info.add_theme_font_size_override("font_size", 13)
	dbg_info.add_theme_color_override("font_color", Color(0.86, 0.88, 0.93))
	dbg_info.custom_minimum_size = Vector2(120, 0)
	dbg_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dbg_info.visible = false
	bh.add_child(dbg_info)
	var ressort := Control.new()  # (pousse la coccinelle tout à droite)
	ressort.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(ressort)
	bh.add_child(dbg_btn)
	_rebuild_attack_menu()


## Liste déroulante au style du jeu (fond sombre, survol bleu, pastilles de choix).
func _make_popup() -> PopupMenu:
	var pm := PopupMenu.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.13, 0.17)
	bg.border_color = Color(0.32, 0.36, 0.45)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(8)
	bg.set_content_margin_all(6)
	bg.shadow_color = Color(0, 0, 0, 0.5)
	bg.shadow_size = 6
	pm.add_theme_stylebox_override("panel", bg)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.22, 0.38, 0.62)
	hover.set_corner_radius_all(5)
	pm.add_theme_stylebox_override("hover", hover)
	pm.add_theme_font_size_override("font_size", 17)
	pm.add_theme_constant_override("v_separation", 12)
	pm.add_theme_constant_override("h_separation", 12)
	pm.add_theme_constant_override("item_start_padding", 10)
	pm.add_theme_constant_override("item_end_padding", 14)
	pm.add_theme_color_override("font_separator_color", Color(0.6, 0.65, 0.75))
	pm.add_theme_icon_override("radio_checked", _dot_icon(true))
	pm.add_theme_icon_override("radio_unchecked", _dot_icon(false))
	pm.min_size = Vector2i(190, 0)
	pm.max_size = Vector2i(420, 380)
	add_child(pm)
	return pm


func _dot_icon(checked: bool) -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 18 18">
<circle cx="9" cy="9" r="7" fill="none" stroke="#8a93a6" stroke-width="1.8"/>%s</svg>""" % ("<circle cx=\"9\" cy=\"9\" r=\"3.8\" fill=\"#6fd08c\"/>" if checked else "")
	var img := Image.new()
	img.load_svg_from_string(svg)
	return ImageTexture.create_from_image(img)


## Ouvre une liste juste au-dessus d'un bouton (les boutons sont en bas de l'écran).
func _popup_above(btn: Control, pm: PopupMenu) -> void:
	pm.reset_size()
	var sz := Vector2i(pm.get_contents_minimum_size())
	sz.x = maxi(sz.x, int(btn.size.x))
	sz.y = mini(sz.y, pm.max_size.y)
	var top_left := Vector2i(btn.get_screen_transform() * Vector2.ZERO)
	pm.popup(Rect2i(Vector2i(top_left.x, top_left.y - sz.y - 8), sz))


## Petite icône de compteur (cadran et aiguille), dessinée en SVG.
func _gauge_icon() -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="26" height="26" viewBox="0 0 24 24">
<path d="M3.5 18 A9 9 0 1 1 20.5 18" fill="none" stroke="white" stroke-width="2.2" stroke-linecap="round"/>
<line x1="12" y1="14.5" x2="16.8" y2="8.2" stroke="white" stroke-width="2.2" stroke-linecap="round"/>
<circle cx="12" cy="14.5" r="1.9" fill="white"/></svg>"""
	var img := Image.new()
	img.load_svg_from_string(svg)
	return ImageTexture.create_from_image(img)


func _on_speed_chosen(id: int) -> void:
	tps = float(SPEEDS[id][1]) * VITESSE_BASE
	view.move_fraction = 0.55 if float(SPEEDS[id][1]) <= 1.0 else 1.0  # rapide : glissement continu sur tout le tick
	view.move_linear = float(SPEEDS[id][1]) > 1.0
	for i in SPEEDS.size():
		speed_menu.set_item_checked(i, i == id)
	speed_btn.tooltip_text = "Vitesse : %s" % String(SPEEDS[id][0])
	speed_btn.text = String(SPEEDS[id][2])


# ---------- attaques ----------

# ---------- mode débogage ----------

func _bug_icon() -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="26" height="26" viewBox="0 0 24 24">
<g stroke="white" stroke-width="1.8" stroke-linecap="round" fill="none">
<line x1="4" y1="9" x2="7.5" y2="11"/><line x1="20" y1="9" x2="16.5" y2="11"/>
<line x1="3.5" y1="15" x2="7" y2="15"/><line x1="20.5" y1="15" x2="17" y2="15"/>
<line x1="5" y1="21" x2="8" y2="18.5"/><line x1="19" y1="21" x2="16" y2="18.5"/>
<line x1="9.5" y1="4" x2="10.8" y2="6.5"/><line x1="14.5" y1="4" x2="13.2" y2="6.5"/></g>
<ellipse cx="12" cy="14" rx="5.2" ry="6.6" fill="white"/>
<circle cx="12" cy="7.6" r="2.6" fill="white"/>
<line x1="12" y1="8" x2="12" y2="20.4" stroke="#6b3d7a" stroke-width="1.3"/>
<circle cx="10" cy="13" r="1" fill="#6b3d7a"/><circle cx="14" cy="16" r="1" fill="#6b3d7a"/></svg>"""
	var img := Image.new()
	img.load_svg_from_string(svg)
	return ImageTexture.create_from_image(img)


func _point_rouge_icon() -> Texture2D:
	var img := Image.new()
	img.load_svg_from_string("""<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><circle cx="8" cy="8" r="6" fill="#d9483b" stroke="white" stroke-width="1.2"/></svg>""")
	return ImageTexture.create_from_image(img)


## Le nom de la fonction (def) qui contient la ligne locale l (comptée de 1) de l'éditeur e, ou "".
func _def_de(e: CodeEdit, l: int) -> String:
	var re := RegEx.create_from_string("^(\\s*)def\\s+([A-Za-z_][A-Za-z_0-9]*)")
	var ind := _indent_de(e.get_line(l - 1))
	for j in range(l - 1, -1, -1):
		var m := re.search(e.get_line(j))
		if m != null and m.get_string(1).length() < ind:
			return m.get_string(2)
		if m != null and j == l - 1:
			return m.get_string(2)
	return ""


func _indent_de(t: String) -> int:
	var n := 0
	for ch in t:
		if ch == " ":
			n += 1
		elif ch == "\t":
			n += 4
		else:
			break
	return n


## Les puces au bout de la ligne surlignée : « entrer dans f() » si la ligne appelle une de tes
## fonctions (on la suit pas à pas), « revenir à l'appel » si l'on est dans une fonction.
func _dbg_puces_maj(e: CodeEdit, ligne_loc: int) -> void:
	if dbg_puces == null:
		dbg_puces = HBoxContainer.new()
		dbg_puces.add_theme_constant_override("separation", 4)
		dbg_puces.mouse_filter = Control.MOUSE_FILTER_PASS
		add_child(dbg_puces)  # (par-dessus tout : on le place sur l'éditeur, au bout de la ligne)
	for c in dbg_puces.get_children():
		dbg_puces.remove_child(c)
		c.queue_free()
	dbg_puces.set_meta("editeur", e)
	var k := dbg_k
	var j: Array = dbg.journal
	var puce := func(txt: String, tip: String, f: Callable) -> void:
		var b := Button.new()
		b.text = txt
		b.tooltip_text = tip
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 13)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.95, 0.70, 0.20, 0.92)
		sb.set_corner_radius_all(9)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 1
		sb.content_margin_bottom = 1
		var sh := sb.duplicate()
		sh.bg_color = Color(1.0, 0.82, 0.38)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sh)
		b.add_theme_stylebox_override("pressed", sh)
		b.add_theme_color_override("font_color", Color(0.15, 0.10, 0.02))
		b.add_theme_color_override("font_hover_color", Color(0.15, 0.10, 0.02))
		b.pressed.connect(f)
		dbg_puces.add_child(b)
	if false and k + 1 < j.size() and int(j[k + 1][1]) > int(j[k][1]):  # (remplacé par « inspecter », à côté des valeurs renvoyées)
		var lc := _locate(dbg.rid, int(j[k + 1][0]))
		var ev: CodeEdit = views.get(String(lc[0]))
		var nom := _def_de(ev, int(lc[1])) if ev != null else ""
		puce.call("↘ entrer dans %s()" % nom if nom != "" else "↘ entrer dans la fonction", "Suivre pas à pas la fonction que cette ligne appelle", func(): _dbg_aller(dbg_k + 1))
	if false and k < j.size() and int(j[k][1]) > 0:  # (retiré : à repenser, la navigation dans les appels)
		puce.call("↖ revenir à l'appel", "Finir la fonction d'un coup et revenir à la ligne qui l'a appelée", func(): _dbg_aller(dbg.sortir(dbg_k)))
	dbg_puces.visible = dbg_puces.get_child_count() > 0
	dbg_puces.set_meta("ligne", ligne_loc)
	_dbg_puces_place(e)


func _dbg_puces_place(e: CodeEdit) -> void:
	if dbg_puces == null or dbg_puces.get_meta("editeur", null) != e or not dbg_puces.visible:
		return
	if not e.is_visible_in_tree():
		dbg_puces.position = Vector2(-1000, -1000)
		return
	var l: int = int(dbg_puces.get_meta("ligne", 1)) - 1
	var r := e.get_rect_at_line_column(l, e.get_line(l).length())
	dbg_puces.reset_size()
	if r.position.x < 0:  # (ligne hors de la vue)
		dbg_puces.position = Vector2(-1000, -1000)
		return
	var x := minf(r.end.x + 14.0, e.size.x - dbg_puces.size.x - 14.0)
	var y := r.position.y + (r.size.y - dbg_puces.size.y) / 2.0
	if x < r.end.x + 6.0:  # pas la place au bout de la ligne : juste en dessous
		y = r.end.y + 1.0
	dbg_puces.position = e.get_global_position() + Vector2(x, y)


## Les valeurs écrites au bout des lignes : dans la fonction en cours (ou le programme principal),
## chaque ligne qui donne une valeur à une variable montre sa valeur actuelle, en gris.
func _dbg_valeurs_draw(e: CodeEdit) -> void:
	_dbg_puces_place(e)
	if true:  # (essai des valeurs au bout des lignes : pas retenu, remplacé par le panneau des variables)
		return
	if dbg == null or dbg_k >= dbg.journal.size() or world == null:
		return
	var lc := _locate(dbg.rid, int(dbg.journal[dbg_k][0]))
	if views.get(String(lc[0])) != e:
		return
	var vm = null
	for rb in world.robots:
		if rb.id == dbg.rid:
			vm = rb.vm
	if vm == null:
		return
	var cur_l: int = int(lc[1])
	# l'étendue : le corps de la fonction en cours, ou les lignes hors de toute fonction
	var nom := _def_de(e, cur_l) if int(dbg.journal[dbg_k][1]) > 0 else ""
	var lo_l := 1
	var hi_l := e.get_line_count()
	var dans_def := false
	if nom != "":
		for jj in range(cur_l, 0, -1):
			if RegEx.create_from_string("^\\s*def\\s+" + nom + "\\b").search(e.get_line(jj - 1)):
				lo_l = jj
				break
		var ind0 := _indent_de(e.get_line(lo_l - 1))
		for jj in range(lo_l + 1, e.get_line_count() + 1):
			var t := e.get_line(jj - 1)
			if t.strip_edges() != "" and _indent_de(t) <= ind0:
				hi_l = jj - 1
				break
		dans_def = true
	var re_aff := RegEx.create_from_string("^\\s*([A-Za-z_][A-Za-z_0-9]*(?:\\s*,\\s*[A-Za-z_][A-Za-z_0-9]*)*)\\s*(?:\\+|-|\\*|//|/|%)?=(?!=)")
	var re_for := RegEx.create_from_string("^\\s*for\\s+([A-Za-z_][A-Za-z_0-9]*(?:\\s*,\\s*[A-Za-z_][A-Za-z_0-9]*)*)\\s+in\\b")
	var re_def := RegEx.create_from_string("^\\s*def\\s+[A-Za-z_][A-Za-z_0-9]*\\s*\\(([^)]*)\\)")
	var font := e.get_theme_font("font")
	var fs := e.get_theme_font_size("font_size")
	for l in range(lo_l, hi_l + 1):
		var t := e.get_line(l - 1)
		if not dans_def and _indent_de(t) == 0 and t.strip_edges().begins_with("def "):
			continue  # (programme principal : on saute les fonctions)
		if not dans_def and _dans_une_def(e, l):
			continue
		var noms: Array = []
		var m := re_aff.search(t)
		if m == null:
			m = re_for.search(t)
		if m != null:
			for nm in m.get_string(1).split(","):
				noms.append(nm.strip_edges())
		elif dans_def and l == lo_l:
			var md := re_def.search(t)
			if md != null:
				for nm in md.get_string(1).split(","):
					if nm.strip_edges() != "":
						noms.append(nm.strip_edges().get_slice("=", 0).strip_edges())
		var morceaux: Array = []
		for nm in noms:
			if vm.vars.has(nm):
				var rv: String = PyOps._repr(vm.vars[nm])
				if rv.length() > 40:
					rv = rv.substr(0, 39) + "…"
				morceaux.append("%s = %s" % [nm, rv])
		if morceaux.is_empty():
			continue
		var r := e.get_rect_at_line_column(l - 1, t.length())
		if r.position.x < 0:
			continue
		var txt := "   ".join(morceaux)
		var x := r.end.x + 18.0
		if l == cur_l and dbg_puces != null and dbg_puces.visible:
			continue  # (la ligne surlignée porte déjà ses puces)
		e.draw_string(font, Vector2(x, r.position.y + r.size.y * 0.5 + fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 1, Color(0.62, 0.78, 0.62, 0.85))


func _centrer_plus_tard(e: CodeEdit, l: int) -> void:
	for i in 2:
		await get_tree().process_frame
	if is_instance_valid(e):
		e.set_line_as_center_visible(l)
		e.queue_redraw()


## Le panneau des variables : un cadre par fonction en cours (la plus récente en haut), puis le
## programme principal, puis les variables partagées ; « Créée » / « Modifiée » depuis l'étape d'avant.
func _dbg_vars_maj() -> void:
	if dbg == null or world == null:
		return
	var vm = null
	for rb in world.robots:
		if rb.id == dbg.rid:
			vm = rb.vm
	if vm == null:
		return
	for c in dbg_vars_box.get_children():
		dbg_vars_box.remove_child(c)
		c.queue_free()
	# les cadres : [titre, variables]
	var cadres: Array = []
	var depth: int = vm.frames.size()
	if depth > 0:
		var nom := "fonction"
		var ki := dbg_k if dbg_k < dbg.journal.size() else dbg_fait  # (en fin de journée : la dernière ligne exécutée)
		if ki >= 0 and ki < dbg.journal.size():
			var lc := _locate(dbg.rid, int(dbg.journal[ki][0]))
			var ev: CodeEdit = views.get(String(lc[0]))
			if ev != null:
				nom = _def_de(ev, int(lc[1]))
		cadres.append(["%s()" % nom, vm.vars])
		cadres.append(["Programme principal", vm.globals_])
	else:
		cadres.append(["Programme principal", vm.vars])
	if not world.partage.is_empty():
		cadres.append(["Variables partagées", world.partage])
	var nb := 0
	var maintenant: Dictionary = {}
	# ce que la dernière ligne exécutée a changé : on compare à l'état du début de cette ligne
	var avant: Dictionary = {}
	if dbg_fait >= 0 and vm.dbg_snaps.has(dbg_fait):
		var sn: Dictionary = vm.dbg_snaps[dbg_fait]
		if depth > 0 and int(sn.depth) == depth:
			avant[cadres[0][0]] = sn.loc
		avant["Programme principal"] = sn.glob
		avant["Variables partagées"] = sn.part
	for cd in cadres:
		var titre: String = cd[0]
		var vs: Dictionary = cd[1]
		var noms: Array = []
		for key in vs:
			var v = vs[key]
			if v is Object and v.has_method("call_fn"):  # (pas les fonctions)
				continue
			if String(key).begins_with("_") or vm.funcs.has(key):
				continue
			if titre != "Variables partagées" and world.partage.has(key):  # (montrées à part)
				continue
			noms.append(String(key))
		maintenant[titre] = {}
		var h := Label.new()
		h.text = titre
		h.add_theme_font_size_override("font_size", 13)
		h.add_theme_color_override("font_color", Color(0.62, 0.74, 0.95))
		dbg_vars_box.add_child(h)
		if noms.is_empty():
			var l0 := Label.new()
			l0.text = "    (aucune variable)"
			l0.add_theme_font_size_override("font_size", 13)
			l0.add_theme_color_override("font_color", Color(0.55, 0.57, 0.62))
			dbg_vars_box.add_child(l0)
		for nm in noms:
			var rv: String = PyOps._repr(vs[nm])
			if rv.length() > 120:  # (un grand dictionnaire comme plan : le début suffit)
				rv = rv.substr(0, 119) + "…"
			maintenant[titre][nm] = rv
			var etat := ""
			if avant.has(titre):
				var rv_plein: String = PyOps._repr(vs[nm])
				if not avant[titre].has(nm):
					etat = "Créée"
				elif avant[titre][nm] != rv_plein:
					etat = "Modifiée"
			var row := PanelContainer.new()
			var sb := StyleBoxFlat.new()
			sb.bg_color = {"Créée": Color(0.25, 0.55, 0.32, 0.35), "Modifiée": Color(0.85, 0.60, 0.15, 0.30)}.get(etat, Color(1, 1, 1, 0.03))
			sb.set_corner_radius_all(4)
			sb.content_margin_left = 8
			sb.content_margin_right = 6
			row.add_theme_stylebox_override("panel", sb)
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 10)
			row.add_child(hb)
			var ln := Label.new()
			ln.text = nm
			ln.custom_minimum_size = Vector2(90, 0)
			ln.add_theme_font_size_override("font_size", 14)
			ln.add_theme_color_override("font_color", Color(0.90, 0.92, 0.96))
			hb.add_child(ln)
			var lvv := Label.new()
			lvv.text = rv
			lvv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lvv.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			lvv.add_theme_font_size_override("font_size", 14)
			lvv.add_theme_color_override("font_color", Color(0.98, 0.85, 0.55))
			hb.add_child(lvv)
			if etat != "":
				var le := Label.new()
				le.text = etat
				le.add_theme_font_size_override("font_size", 12)
				le.add_theme_color_override("font_color", Color(0.75, 0.95, 0.75) if etat == "Créée" else Color(1.0, 0.82, 0.45))
				hb.add_child(le)
			dbg_vars_box.add_child(row)
			nb += 1
	dbg_avant = maintenant
	# les valeurs renvoyées par les appels de la ligne qu'on vient d'exécuter (sol(), une de tes fonctions…)
	if dbg_fait >= 0 and dbg_fait < dbg.journal.size():
		var d0 := int(dbg.journal[dbg_fait][1])
		var rets: Array = []
		for r in vm.dbg_retours:
			if int(r[0]) > dbg_fait and int(r[0]) <= dbg_k and int(r[1]) == d0:
				rets.append(r)
		if not rets.is_empty():
			var lcf := _locate(dbg.rid, int(dbg.journal[dbg_fait][0]))
			var h2 := Label.new()
			h2.text = "Valeurs renvoyées (ligne %d)" % int(lcf[1])
			h2.add_theme_font_size_override("font_size", 13)
			h2.add_theme_color_override("font_color", Color(0.62, 0.74, 0.95))
			dbg_vars_box.add_child(h2)
			for r in rets.slice(maxi(0, rets.size() - 6)):
				var row2 := PanelContainer.new()
				var sb2 := StyleBoxFlat.new()
				sb2.bg_color = Color(0.45, 0.60, 0.95, 0.18)
				sb2.set_corner_radius_all(4)
				sb2.content_margin_left = 8
				sb2.content_margin_right = 4
				row2.add_theme_stylebox_override("panel", sb2)
				var hb2 := HBoxContainer.new()
				row2.add_child(hb2)
				var l2 := Label.new()
				l2.text = "%s  →  %s" % [r[2], r[3]]
				l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				l2.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
				l2.add_theme_font_size_override("font_size", 14)
				l2.add_theme_color_override("font_color", Color(0.90, 0.92, 0.96))
				hb2.add_child(l2)
				var deb: int = int(r[4]) if r.size() > 4 else -1
				if deb >= 0 and deb < int(r[0]) and deb < dbg.journal.size() and int(dbg.journal[deb][1]) > d0:
					# une de tes fonctions : revenir à l'appel et la suivre pas à pas
					var bi := Button.new()
					bi.text = "inspecter"
					bi.tooltip_text = "Revenir au moment de cet appel et suivre la fonction ligne par ligne"
					bi.focus_mode = Control.FOCUS_NONE
					bi.add_theme_font_size_override("font_size", 13)
					_apply_colors(bi, Color(0.20, 0.38, 0.62))
					bi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					bi.pressed.connect(func(): _dbg_aller(deb))
					hb2.add_child(bi)
				dbg_vars_box.add_child(row2)
				nb += 1
	dbg_vars_btn.text = ("▾ Variables et retours (%d)" if dbg_vars_ouvert else "▸ Variables et retours (%d)") % nb
	dbg_vars_scroll.visible = dbg_vars_ouvert


## La ligne l (comptée de 1) est-elle dans le corps d'une fonction ?
func _dans_une_def(e: CodeEdit, l: int) -> bool:
	var t := e.get_line(l - 1)
	if t.strip_edges() == "":
		return false
	var ind := _indent_de(t)
	if ind == 0:
		return false
	for jj in range(l - 1, 0, -1):
		var u := e.get_line(jj - 1)
		if u.strip_edges() == "":
			continue
		if _indent_de(u) == 0:
			return u.strip_edges().begins_with("def ")
	return false


## Ouvre le mode débogage sur la journée du dernier lancement (ou une nouvelle), en suivant le robot
## dont l'éditeur est ouvert (sinon le premier qu'on programme).
func _dbg_ouvrir() -> void:
	_close_modal()
	if running:
		_stop()
	_save_editors()
	var lv: Dictionary = levels[cur]
	var rid := open_robot if open_robot != "" and open_robot != COMMUNES and editors.has(open_robot) else ""
	if rid == "":
		for spec in lv.get("robots", []):
			if editors.has(spec.id) and not fixed.get(spec.id, false):
				rid = spec.id
				break
	if rid == "":
		return
	var compiled := _compiler(true)
	if compiled.get(rid) == null:
		_log("[color=tomato]Mode débogage : le programme de %s ne compile pas (voir l'erreur ci-dessus).[/color]" % _robot_name(rid))
		_set_out(true)
		return
	if derniere_graine < 0:
		derniere_graine = test_graine if test_graine >= 0 else _new_attack_id()
	var o: Dictionary = offs[rid]
	dbg = Debogueur.new(lv, compiled, derniere_graine, rid, int(o.get("nacq", 0)), 1 << 30)  # (toutes les lignes, sauf la boîte à outils)
	dbg.faire_journal()
	if dbg.journal.is_empty():
		_log("[color=#f5c96b]Mode débogage : %s n'exécute aucune ligne.[/color]" % _robot_name(rid))
		dbg = null
		return
	_open_editor(rid)
	_dbg_barre(true)
	_dbg_aller(0)


func _dbg_fermer() -> void:
	if dbg == null:
		return
	dbg = null
	dbg_fleche = []
	_dbg_bulle_cacher()
	_dbg_barre(false)
	if dbg_puces != null:
		dbg_puces.visible = false
	for idv in views:
		views[idv].queue_redraw()
	_clear_marks()
	var lv_view: Dictionary = levels[cur].duplicate()
	lv_view["apercu"] = true  # (le magasin au repos, comme au choix du niveau)
	world = World.new(lv_view, {}, 0)
	view.world = world
	_update_run_label(false)
	view.queue_redraw()


func _dbg_barre(on: bool) -> void:
	btn_run.get_parent().visible = not on
	speed_btn.visible = not on
	dbg_bar.visible = on
	dbg_info.visible = on
	dbg_btn.visible = not on  # (déjà en mode débogage : on en sort avec ✕)
	dbg_vars.visible = on
	dbg_avant = {}
	time_bar.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	time_bar.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if on else Control.CURSOR_ARROW
	for id in views:
		var e: CodeEdit = views[id]
		e.gutters_draw_breakpoints_gutter = on
		e.highlight_current_line = not on  # (sinon la ligne du curseur ressemble à la ligne surlignée)


## Montre l'étape k : la journée rejouée jusque-là, la ligne que le robot va exécuter surlignée (dans son
## programme ou dans les fonctions communes), les sorties de la journée jusqu'à cet instant.
## Montre l'étape k ; depuis : l'étape de la ligne qu'on vient d'exécuter (par défaut, celle juste avant).
func _dbg_aller(k: int, depuis := -2) -> void:
	if dbg == null:
		return
	k = clampi(k, 0, dbg.journal.size())
	dbg_fait = depuis if depuis >= 0 and depuis < k else k - 1
	dbg_k = k
	_dbg_bulle_cacher()
	world = dbg.monde_a(k, dbg_fait)
	view.world = world
	view.alpha = 1.0
	if dbg.rejoue:  # la journée a été rejouée depuis le début : ses sorties aussi
		console.clear()
		_reset_out_count()
	_clear_marks()
	_drain_prints()
	var fin: bool = k >= dbg.journal.size()
	var rid: String = dbg.rid
	if not fin:
		var line := int(dbg.journal[k][0])
		var lc := _locate(rid, line)
		if String(lc[0]).ends_with("#com"):  # on suit l'appel dans l'onglet des fonctions communes
			if open_robot != COMMUNES:
				_open_editor(COMMUNES)
		elif open_robot != rid:
			_open_editor(rid)
		last_robot = rid
		# comme Codexo : surligner la ligne qu'on vient d'exécuter (ses effets sont déjà visibles) ;
		# une petite flèche dans la marge montre celle qui va s'exécuter au prochain clic
		if dbg_fait >= 0:
			_mark_line(rid, int(dbg.journal[dbg_fait][0]), DBG_LINE)
		var e: CodeEdit = views.get(String(lc[0]))
		dbg_fleche = [e, int(lc[1])]
		if e != null:
			e.set_caret_line(int(lc[1]) - 1)
			e.center_viewport_to_caret()
			_centrer_plus_tard(e, int(lc[1]) - 1)  # (une fois l'onglet et le panneau des variables en place)
			_dbg_puces_maj(e, int(lc[1]))
	else:
		dbg_fleche = []
		if dbg_fait >= 0:
			_mark_line(rid, int(dbg.journal[dbg_fait][0]), DBG_LINE)
		var vme = null
		for rb in world.robots:
			if rb.id == rid:
				vme = rb.vm
		if vme != null and not vme.error.is_empty():  # le robot est tombé en panne : on montre la ligne fautive
			var lce := _locate(rid, int(vme.error.line))
			if String(lce[0]).ends_with("#com"):
				if open_robot != COMMUNES:
					_open_editor(COMMUNES)
			elif open_robot != rid:
				_open_editor(rid)
			_mark_line(rid, int(vme.error.line), ERROR_LINE)
			var ee: CodeEdit = views.get(String(lce[0]))
			if ee != null:
				_centrer_plus_tard(ee, int(lce[1]) - 1)
		if dbg_puces != null:
			dbg_puces.visible = false
	dbg_rouge.disabled = _dbg_points().is_empty()
	_dbg_vars_maj()
	for idv in views:
		views[idv].queue_redraw()
	var h := _hhmm(world.heure(float(world.tick_n)))
	var en_panne := false
	for rb in world.robots:
		if rb.id == rid and not rb.vm.error.is_empty():
			en_panne = true
	if fin and en_panne:
		dbg_info.text = "%s est en panne :\nvoir l'erreur dans les sorties" % _robot_name(rid)
		_set_out(true)
	elif fin:
		var st: String = {"victoire": "Victoire", "defaite": "Échec", "coupe": "(journée trop longue : arrêtée)"}.get(dbg.fin_statut, "Fin")
		dbg_info.text = "Fin de la journée — %s\n%s" % [st, h]
	else:
		dbg_info.text = "Étape %d / %d\n%s" % [k + 1, dbg.journal.size(), h]
	view.queue_redraw()
	mec_gauge.queue_redraw()
	_update_clock()


## Les points d'arrêt (lignes cliquées dans la marge) du robot suivi, en lignes globales.
func _dbg_points() -> Array:
	var out: Array = []
	if dbg == null:
		return out
	var o: Dictionary = offs[dbg.rid]
	var e: CodeEdit = views.get(dbg.rid)
	if e != null:
		for l in e.get_breakpointed_lines():
			out.append(int(l) + 1 + int(o.nlib) + int(o.get("ncom", 0)))
	var ce: CodeEdit = views.get(COMMUNES)
	if ce != null:
		for l in ce.get_breakpointed_lines():
			out.append(int(l) + 1 + int(o.nlib))
	return out


func _tick_de_heure(hh: float) -> int:
	var h: Array = levels[cur].get("heures", [8.0, 20.0])
	var d := float(levels[cur].get("duree", 0))
	if d <= 0.0 or float(h[1]) <= float(h[0]):
		return 0
	return int(ceil(d * (hh - float(h[0])) / (float(h[1]) - float(h[0])))) + 1


## Mode débogage : un clic (ou un glissé) sur la barre de l'heure y amène la journée.
func _time_bar_input(ev: InputEvent) -> void:
	if dbg == null:
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:  # on attrape la poignée (ou on clique ailleurs sur la barre)
			dbg_glisse_x = ev.position.x
			dbg_glisse_cible = _dbg_etape_de_x(ev.position.x)
		else:  # on lâche : la journée exactement à cet endroit
			var k := _dbg_etape_de_x(ev.position.x)
			dbg_glisse_x = -1.0
			dbg_glisse_cible = -1
			_dbg_aller(k)
		time_bar.queue_redraw()
	elif ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and dbg_glisse_x >= 0.0:
		# en glissant : le magasin suit (voir _process, qui rejoue au plus quelques fois par seconde)
		dbg_glisse_x = ev.position.x
		dbg_glisse_cible = _dbg_etape_de_x(ev.position.x)
		time_bar.queue_redraw()


func _dbg_etape_de_x(x: float) -> int:
	var r := Rect2(Vector2(10, 21), Vector2(time_bar.size.x - 20, 11))
	var f := clampf((x - r.position.x) / r.size.x, 0.0, 1.0)
	var h: Array = levels[cur].get("heures", [8.0, 20.0])
	return dbg.au_tick(_tick_de_heure(lerpf(float(h[0]), float(h[1]), f)))


func _dbg_bulle_cacher() -> void:
	if dbg_bulle != null:
		dbg_bulle.visible = false


func _new_attack_id() -> int:
	return randi() % 100000


## Attaques déjà jouées sur le niveau courant (numérotées 1, 2, 3... dans l'ordre).
func _level_attacks() -> Array:
	var id: String = levels[cur].id
	if not attacks.has(id):
		attacks[id] = []
	return attacks[id]


func _rebuild_attack_menu() -> void:
	var pm := attack_menu
	pm.clear()
	pm.add_radio_check_item("Nouvelle journée", 0)
	var n := _level_attacks().size() if not levels.is_empty() else 0
	if n > 0:
		pm.add_separator("Journées déjà jouées")
	for k in n:
		pm.add_radio_check_item("Journée %d" % (k + 1), k + 1)
	for i in pm.item_count:
		if not pm.is_item_separator(i):
			pm.set_item_checked(i, pm.get_item_id(i) == attack_choice + 1)
	var replay := attack_choice >= 0
	attack_btn.text = ("Journée %d  ▾" % (attack_choice + 1)) if replay else "Nouvelle journée  ▾"
	replay_btn.visible = replay  # avertissement orange en rejeu
	attack_btn.tooltip_text = _replay_msg(attack_choice + 1) if replay else ATTACK_TIP


func _replay_msg(n: int) -> String:
	return "Rejeu de la journée %d : simple essai pour déboguer, cette partie ne valide pas le niveau." % n


func _on_attack_chosen(id: int) -> void:
	attack_choice = id - 1
	_rebuild_attack_menu()


func _build_editor_panel() -> void:
	# collé au bord gauche, entre la barre du haut et celle du bas
	editor_panel = _panel()
	editor_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	editor_panel.offset_left = 0
	editor_panel.offset_right = editor_w
	editor_panel.offset_top = TOP_H
	editor_panel.offset_bottom = -BOTTOM_H
	editor_panel.visible = false
	add_child(editor_panel)
	var ev := VBoxContainer.new()
	editor_panel.add_child(ev)
	var eh := HBoxContainer.new()
	ev.add_child(eh)
	editor_title = Label.new()
	editor_title.add_theme_font_size_override("font_size", 16)
	editor_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eh.add_child(editor_title)
	tex_cam_on = _svg_icon("""<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 24 24">
<path d="M2 9.5a2 2 0 0 1 2-2h9.5a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2z" fill="#b8c4d8"/>
<path d="M16.5 11.5L22 8v9l-5.5-3.5z" fill="#b8c4d8"/>
<circle cx="6.2" cy="6" r="3" fill="#b8c4d8"/>
<circle cx="12" cy="6" r="3" fill="#b8c4d8"/>
<circle cx="6.2" cy="6" r="1.2" fill="#1a1d27"/>
<circle cx="12" cy="6" r="1.2" fill="#1a1d27"/></svg>""")
	tex_cam_paused = _svg_icon("""<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 24 24">
<g opacity="0.55"><path d="M2 9.5a2 2 0 0 1 2-2h9.5a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2z" fill="#b8c4d8"/>
<path d="M16.5 11.5L22 8v9l-5.5-3.5z" fill="#b8c4d8"/>
<circle cx="6.2" cy="6" r="3" fill="#b8c4d8"/>
<circle cx="12" cy="6" r="3" fill="#b8c4d8"/>
<circle cx="6.2" cy="6" r="1.2" fill="#1a1d27"/>
<circle cx="12" cy="6" r="1.2" fill="#1a1d27"/></g>
<path d="M3 3L21 21" stroke="#1a1d27" stroke-width="4.6" stroke-linecap="round"/>
<path d="M3 3L21 21" stroke="#f5a524" stroke-width="2.4" stroke-linecap="butt" stroke-dasharray="3.4 2.6"/></svg>""")
	tex_cam_off = _svg_icon("""<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 24 24">
<g opacity="0.55"><path d="M2 9.5a2 2 0 0 1 2-2h9.5a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2z" fill="#b8c4d8"/>
<path d="M16.5 11.5L22 8v9l-5.5-3.5z" fill="#b8c4d8"/>
<circle cx="6.2" cy="6" r="3" fill="#b8c4d8"/>
<circle cx="12" cy="6" r="3" fill="#b8c4d8"/>
<circle cx="6.2" cy="6" r="1.2" fill="#1a1d27"/>
<circle cx="12" cy="6" r="1.2" fill="#1a1d27"/></g>
<path d="M3 3L21 21" stroke="#1a1d27" stroke-width="4.6" stroke-linecap="round"/>
<path d="M3 3L21 21" stroke="#e5534b" stroke-width="2.4" stroke-linecap="round"/></svg>""")
	cam_btn = _icon_button(tex_cam_on, "")
	cam_btn.pressed.connect(func():
		if cam_paused:
			cam_paused = false  # reprendre le suivi tout de suite
		else:
			cam_follow = not cam_follow  # préférence : suivi activé / désactivé
		_update_follow())
	eh.add_child(cam_btn)
	tex_tb_closed = _svg_icon("""<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 24 24">
<path d="M8.5 8V6a1.5 1.5 0 0 1 1.5-1.5h4A1.5 1.5 0 0 1 15.5 6v2" fill="none" stroke="#b8c4d8" stroke-width="2"/>
<rect x="3" y="8" width="18" height="12" rx="2" fill="#b8c4d8"/>
<rect x="3" y="12.2" width="18" height="1.6" fill="#1a1d27"/>
<rect x="10.5" y="11" width="3" height="4" rx="0.8" fill="#f5a524"/></svg>""")
	tex_tb_open = _svg_icon("""<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 24 24">
<rect x="5.5" y="11" width="3" height="3.5" rx="0.6" fill="#6b7689"/>
<rect x="15.5" y="11" width="3" height="3.5" rx="0.6" fill="#6b7689"/>
<rect x="3" y="3" width="18" height="9" rx="2" fill="#b8c4d8"/>
<rect x="5" y="5" width="14" height="5" rx="1" fill="#6b7689"/>
<path d="M3 13.8h18V18a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z" fill="#b8c4d8"/>
<rect x="10.5" y="13.8" width="3" height="3.4" rx="0.8" fill="#f5a524"/></svg>""")
	toolbox_btn = _icon_button(tex_tb_closed,
		"Boîte à outils : rappel des fonctions du niveau (un clic sur l'une d'elles l'insère)")
	toolbox_btn.toggle_mode = true
	var sb_on := StyleBoxFlat.new()
	sb_on.bg_color = TOOLBOX_BG
	sb_on.corner_radius_top_left = 6
	sb_on.corner_radius_top_right = 6
	sb_on.set_content_margin_all(4)
	toolbox_btn.add_theme_stylebox_override("pressed", sb_on)
	toolbox_btn.add_theme_stylebox_override("hover_pressed", sb_on)
	toolbox_btn.toggled.connect(func(on):
		toolbox.visible = on
		toolbox_btn.icon = tex_tb_open if on else tex_tb_closed)
	eh.add_child(toolbox_btn)
	var b_reset := _icon_button(_svg_icon("""<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 24 24">
<path d="M20 12a8 8 0 1 1-2.6-5.9" fill="none" stroke="#b8c4d8" stroke-width="2.2" stroke-linecap="round"/>
<path d="M20.5 3.5v5h-5" fill="none" stroke="#b8c4d8" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>"""),
		"Remettre le code de départ")
	b_reset.pressed.connect(_on_reset_code)
	eh.add_child(b_reset)
	var b_close := Button.new()
	b_close.text = "✕"
	b_close.flat = true
	b_close.pressed.connect(_close_editor)
	eh.add_child(b_close)
	tabs_row = HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 4)
	tabs_row.visible = false
	ev.add_child(tabs_row)
	tab_robot = _tab_button()
	tab_robot.pressed.connect(func():
		if last_robot != "":
			_open_editor(last_robot))
	tabs_row.add_child(tab_robot)
	tab_com = _tab_button()
	tab_com.text = "Fonctions communes"
	tab_com.icon = _books_icon()
	tab_com.tooltip_text = "Les fonctions écrites ici servent à tous les robots du magasin"
	tab_com.pressed.connect(func(): _open_editor(COMMUNES))
	tabs_row.add_child(tab_com)
	toolbox = VBoxContainer.new()
	toolbox.visible = false
	ev.add_child(toolbox)
	editor_holder = VBoxContainer.new()
	editor_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ev.add_child(editor_holder)
	mem_label = Label.new()  # « x caractères restants », comme un vieux SMS
	mem_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mem_label.visible = false
	ev.add_child(mem_label)
	# mode débogage : l'état des variables, repliable, en bas de l'éditeur (comme dans Codexo)
	dbg_vars = VBoxContainer.new()
	dbg_vars.visible = false
	dbg_vars.add_theme_constant_override("separation", 2)
	ev.add_child(dbg_vars)
	dbg_vars_btn = Button.new()
	dbg_vars_btn.flat = true
	dbg_vars_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	dbg_vars_btn.add_theme_font_size_override("font_size", 15)
	dbg_vars_btn.add_theme_color_override("font_color", Color(0.96, 0.79, 0.42))
	dbg_vars_btn.pressed.connect(func():
		dbg_vars_ouvert = not dbg_vars_ouvert
		_dbg_vars_maj())
	dbg_vars.add_child(dbg_vars_btn)
	dbg_vars_scroll = ScrollContainer.new()
	dbg_vars_scroll.custom_minimum_size = Vector2(0, 190)
	dbg_vars_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dbg_vars.add_child(dbg_vars_scroll)
	dbg_vars_box = VBoxContainer.new()
	dbg_vars_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dbg_vars_box.add_theme_constant_override("separation", 1)
	dbg_vars_scroll.add_child(dbg_vars_box)


func _tab_button() -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	var on := StyleBoxFlat.new()
	on.bg_color = Color(0.20, 0.24, 0.33)
	on.set_corner_radius_all(5)
	on.set_content_margin_all(5)
	var off := StyleBoxFlat.new()
	off.bg_color = Color(0.12, 0.13, 0.17)
	off.set_corner_radius_all(5)
	off.set_content_margin_all(5)
	for st in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(st, off)
	for st in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, on)
	b.add_theme_color_override("font_color", Color(0.70, 0.73, 0.80))
	b.add_theme_color_override("font_pressed_color", Color(0.95, 0.97, 1.0))
	b.add_theme_color_override("font_hover_pressed_color", Color(0.95, 0.97, 1.0))
	return b


## Trois livres sur une étagère : l'icône des fonctions communes.
func _books_icon() -> Texture2D:
	return _svg_icon("""<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 24 24">
<rect x="3" y="5" width="4.2" height="14" rx="0.8" fill="#7fb8f0"/>
<rect x="8" y="3.5" width="4.2" height="15.5" rx="0.8" fill="#f5c96b"/>
<rect x="13.2" y="6" width="4" height="13" rx="0.8" transform="rotate(-14 15.2 12.5)" fill="#9fd89a"/>
<rect x="3.9" y="8" width="2.4" height="1.2" fill="#1a1d27"/>
<rect x="8.9" y="7" width="2.4" height="1.2" fill="#1a1d27"/>
<rect x="2" y="19.2" width="20" height="1.8" rx="0.6" fill="#b8c4d8"/></svg>""")


## Onglets du panneau : le robot ouvert et les fonctions communes (seulement si le niveau en a).
func _update_tabs() -> void:
	var has_com := editors.has(COMMUNES)
	tabs_row.visible = has_com
	if com_top_btn != null:
		com_top_btn.visible = has_com
	if not has_com:
		return
	tab_robot.visible = last_robot != ""
	tab_robot.text = _robot_name(last_robot) if last_robot != "" else ""
	tab_robot.button_pressed = open_robot != COMMUNES
	tab_com.button_pressed = open_robot == COMMUNES


func _toggle_toolbox() -> void:
	toolbox_btn.button_pressed = not toolbox_btn.button_pressed


func _svg_icon(svg: String) -> Texture2D:
	var img := Image.new()
	img.load_svg_from_string(svg)
	return ImageTexture.create_from_image(img)


func _icon_button(tex: Texture2D, tip: String) -> Button:
	var b := Button.new()
	b.icon = tex
	b.flat = true
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	return b


## Boîte à outils : les fonctions (et notions de syntaxe) disponibles dans le niveau en cours.
## Un clic sur une fonction l'insère dans l'éditeur à la position du curseur.
func _refresh_toolbox() -> void:
	for c in toolbox.get_children():
		toolbox.remove_child(c)
		c.queue_free()
	var lv: Dictionary = levels[cur]
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = TOOLBOX_BG
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	box.add_theme_stylebox_override("panel", sb)
	var link := Control.new()  # languette reliant le panneau à l'icône de la boîte à outils
	link.custom_minimum_size = Vector2(0, 6)
	link.draw.connect(func():
		var x: float = toolbox_btn.global_position.x + toolbox_btn.size.x / 2.0 - link.global_position.x
		var w: float = toolbox_btn.size.x
		link.draw_rect(Rect2(x - w / 2.0, 0, w, 6), TOOLBOX_BG))
	toolbox.add_theme_constant_override("separation", 0)
	toolbox.add_child(link)
	toolbox.add_child(box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	box.add_child(col)
	var items: Array = []  # [code à insérer, nom affiché, description] ; [] : titre de section
	var tools: Array = []
	var qui := {}  # (onglet des fonctions communes) fonction du matériel -> robots qui l'ont
	if open_robot == COMMUNES:
		for spec in lv.get("robots", []):
			if spec.has("fige") or spec.get("lecture_seule", false):
				continue
			for f in _robot_api(spec.id):
				if not tools.has(f):
					tools.append(f)
					qui[f] = []
				qui[f].append(String(spec.get("nom", spec.id)))
	else:
		tools = _robot_api(open_robot).duplicate()
		for f in lv.get("acquis", []):
			tools.append(f)
	for f in tools:
		var doc: String = _api_doc(f)
		var parts := doc.split(" : ", true, 1)
		var args: String = {"tourner": "est", "deplacer": "est", "regarder": "nord", "attendre": "1", "envoyer": "taches"}.get(f, "1") if World.API_ARITY.get(f, 2) == 1 else ("8, 13" if World.API_ARITY.get(f, 2) == 2 else "")
		var desc := String(parts[1]) if parts.size() > 1 else ""
		if qui.has(f):
			desc += " — " + ", ".join(qui[f])
		items.append([f + "(" + args + ")", String(parts[0]), desc])
	var partage: Dictionary = lv.get("partage", {})
	if not partage.is_empty():
		items.append(["#", "Variables partagées par tous les robots"])
		for nom in partage:
			items.append([String(nom), String(nom), String(partage[nom])])
	var bad: Array = []  # fonctions communes que ce robot ne peut pas utiliser : [nom affiché, raison]
	if editors.has(COMMUNES) and open_robot != COMMUNES:
		var info := Interp.communes_info(editors[COMMUNES].text)
		if not info.funcs.is_empty():
			items.append(["#", "Fonctions communes"])
		var api_r := _robot_api(open_robot)
		for f in info.funcs:
			var sig := "%s(%s)" % [f.name, ", ".join(f.params)]
			var manque := Interp.communes_manque(info.funcs, f.name, api_r, World.API_ARITY.keys())
			if manque.is_empty():
				items.append([sig, sig, String(f.doc) if f.doc != "" else "fonction commune"])
			else:
				var nr := _robot_name(open_robot)
				var fl: Array = manque.map(func(x): return String(x) + "()")
				var liste: String = fl[0] if fl.size() == 1 else ", ".join(fl.slice(0, -1)) + " et " + fl[-1]
				bad.append([sig, "Indisponible pour %s : %s utilise %s, que %s n'a pas." % [nr, f.name, liste, nr]])
	# un tableau : les noms dans une colonne de largeur fixe (le plus long), les descriptions alignées
	# à côté, en haut de la ligne ; une ligne sur deux légèrement plus claire
	var nom_w := 0.0
	var fnt: Font = get_theme_default_font()
	for it in items:
		if it[0] != "#":
			nom_w = maxf(nom_w, fnt.get_string_size(String(it[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x)
	var pair := false
	for it in items:
		if it[0] == "#":
			var h := Label.new()
			h.text = it[1]
			h.add_theme_font_size_override("font_size", 13)
			h.add_theme_color_override("font_color", Color(0.96, 0.79, 0.42))
			col.add_child(h)
			pair = false
			continue
		var cell_bg := PanelContainer.new()
		var sbr := StyleBoxFlat.new()
		sbr.bg_color = Color(1, 1, 1, 0.05 if pair else 0.0)
		sbr.set_corner_radius_all(4)
		sbr.content_margin_top = 3
		sbr.content_margin_bottom = 3
		cell_bg.add_theme_stylebox_override("panel", sbr)
		pair = not pair
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		cell_bg.add_child(row)
		var btn := Button.new()
		btn.text = it[1]
		btn.flat = true
		btn.custom_minimum_size.x = minf(nom_w, 170.0) + 12.0
		btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # (une longue signature passe à la ligne)
		for stn in ["normal", "hover", "pressed", "focus", "hover_pressed"]:  # sans marges : le nom et sa description commencent à la même hauteur
			var se := StyleBoxEmpty.new()
			se.content_margin_left = 6
			se.content_margin_right = 6
			btn.add_theme_stylebox_override(stn, se)
		btn.add_theme_font_size_override("font_size", 15)
		btn.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0))
		btn.add_theme_color_override("font_hover_color", Color(0.85, 0.95, 1.0))
		btn.pressed.connect(_insert_snippet.bind(it[0]))
		row.add_child(btn)
		var d := Label.new()
		d.text = it[2]
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d.add_theme_font_size_override("font_size", 13)
		d.add_theme_color_override("font_color", Color(0.78, 0.80, 0.86))
		d.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		d.add_theme_constant_override("line_spacing", 1)
		row.add_child(d)
		col.add_child(cell_bg)
	if not bad.is_empty():  # en dessous, dans une autre couleur : un clic dit pourquoi
		var h2 := Label.new()
		h2.text = "Fonctions communes indisponibles pour %s" % _robot_name(open_robot)
		h2.add_theme_font_size_override("font_size", 13)
		h2.add_theme_color_override("font_color", Color(0.86, 0.55, 0.55))
		col.add_child(h2)
		for b in bad:
			var why := Label.new()
			why.text = b[1]
			why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			why.add_theme_font_size_override("font_size", 13)
			why.add_theme_color_override("font_color", Color(0.95, 0.72, 0.72))
			why.visible = false
			var btn2 := Button.new()
			btn2.text = b[0]
			btn2.flat = true
			btn2.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn2.tooltip_text = b[1]
			btn2.add_theme_color_override("font_color", Color(0.80, 0.50, 0.50))
			btn2.add_theme_color_override("font_hover_color", Color(0.95, 0.65, 0.65))
			btn2.pressed.connect(func(): why.visible = not why.visible)
			col.add_child(btn2)
			col.add_child(why)


func _insert_snippet(code: String) -> void:
	if open_robot == "" or running or not editors.has(open_robot):
		return
	var ed: TextEdit = editors[open_robot]
	ed.insert_text_at_caret(code)
	ed.grab_focus()


## Poignée de redimensionnement sur le bord intérieur d'un panneau (à glisser à la souris).
func _add_resize_handle(panel: PanelContainer, on_left: bool) -> void:
	var h := Control.new()
	h.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	h.mouse_filter = Control.MOUSE_FILTER_STOP
	h.anchor_left = 1.0 if on_left else 0.0  # poignée du panneau de droite : ancrée au bord droit de l'écran
	h.anchor_right = h.anchor_left
	h.anchor_top = 0.0
	h.anchor_bottom = 1.0
	h.offset_top = TOP_H
	h.offset_bottom = -BOTTOM_H
	add_child(h)
	h.visible = false
	panel.visibility_changed.connect(func(): h.visible = panel.visible)
	var drag := {"on": false}
	var place := func():
		h.offset_left = (panel.offset_left if on_left else panel.offset_right) - 5.0
		h.offset_right = h.offset_left + 10.0
	place.call()
	h.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			drag.on = ev.pressed
		elif ev is InputEventMouseMotion and drag.on:
			var mx: float = get_viewport().get_mouse_position().x
			var maxw: float = size.x * 0.75
			if on_left:
				out_w = clampf(size.x - mx, PANEL_MIN_W, maxw)
				panel.offset_left = -out_w
			else:
				editor_w = clampf(mx, PANEL_MIN_W, maxw)
				panel.offset_right = editor_w
			place.call()
			_update_view_insets())


## Fenêtre des sorties, collée au bord droit : print, erreurs et remarques, avec le nom du robot.
func _build_output_panel() -> void:
	out_panel = _panel()
	out_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	out_panel.offset_left = -out_w
	out_panel.offset_right = 0
	out_panel.offset_top = TOP_H
	out_panel.offset_bottom = -BOTTOM_H
	out_panel.visible = false
	add_child(out_panel)
	var ov := VBoxContainer.new()
	out_panel.add_child(ov)
	var oh := HBoxContainer.new()
	ov.add_child(oh)
	var t := _label("Sorties")
	t.add_theme_font_size_override("font_size", 16)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	oh.add_child(t)
	var b_clear := Button.new()
	b_clear.text = "Effacer"
	b_clear.flat = true
	b_clear.pressed.connect(func(): console.clear())
	oh.add_child(b_clear)
	var b_close := Button.new()
	b_close.text = "✕"
	b_close.flat = true
	b_close.pressed.connect(func(): _set_out(false))
	oh.add_child(b_close)
	console = RichTextLabel.new()
	console.bbcode_enabled = true
	console.scroll_following = true
	console.selection_enabled = true
	console.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ov.add_child(console)


## Grosse bulle d'explication qui s'ouvre au clic sur l'avertissement orange.
func _build_replay_bubble() -> void:
	replay_bubble = PopupPanel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.13, 0.17)
	sb.border_color = Color(0.96, 0.65, 0.14)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(18)
	replay_bubble.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	replay_bubble.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	var ic := TextureRect.new()
	ic.texture = _warning_icon()
	ic.custom_minimum_size = Vector2(22, 22)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(ic)
	replay_title = _label("")
	replay_title.add_theme_font_size_override("font_size", 19)
	head.add_child(replay_title)
	replay_text = _label("Cette partie sert uniquement à déboguer : le niveau ne sera pas validé, même si ton robot gagne.\n\nPour jouer une journée pour de vrai, choisis « Nouvelle journée ».")
	replay_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	replay_text.custom_minimum_size = Vector2(360, 0)
	replay_text.add_theme_font_size_override("font_size", 16)
	v.add_child(replay_text)
	add_child(replay_bubble)


func _show_replay_bubble() -> void:
	replay_title.text = "Rejeu de la journée %d" % (attack_choice + 1)
	replay_bubble.reset_size()
	var top_left := Vector2i(replay_btn.get_screen_transform() * Vector2.ZERO)
	replay_bubble.popup(Rect2i(Vector2i(top_left.x, top_left.y - 220), Vector2i(400, 10)))
	await get_tree().process_frame
	replay_bubble.position = Vector2i(top_left.x, top_left.y - replay_bubble.size.y - 14)


func _warning_icon() -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 24 24">
<path d="M12 3 L22 20.5 H2 Z" fill="#f5a524" stroke="#f5a524" stroke-width="2" stroke-linejoin="round"/>
<rect x="11" y="9" width="2" height="6.5" rx="1" fill="#1a1a1a"/><circle cx="12" cy="17.6" r="1.2" fill="#1a1a1a"/></svg>"""
	var img := Image.new()
	img.load_svg_from_string(svg)
	return ImageTexture.create_from_image(img)


func _set_out(show: bool) -> void:
	out_panel.visible = show
	_update_view_insets()
	if show:
		_reset_out_count()


func _reset_out_count() -> void:
	out_count = 0
	if out_badge != null:
		out_badge.visible = false


func _count_out() -> void:
	out_count = mini(out_count + 1, 50)
	out_badge_label.text = "50+" if out_count >= 50 else str(out_count)
	out_badge.visible = true


func _make_editor() -> CodeEdit:
	var e := CodeEdit.new()
	e.draw.connect(func(): _dbg_valeurs_draw(e))  # (mode débogage : les valeurs au bout des lignes)
	e.size_flags_vertical = Control.SIZE_EXPAND_FILL
	e.gutters_draw_line_numbers = true
	e.indent_use_spaces = true
	e.indent_size = 4
	e.indent_automatic = true
	e.auto_brace_completion_enabled = true
	e.highlight_current_line = true
	e.add_theme_font_size_override("font_size", 16)
	var hl := CodeHighlighter.new()
	hl.number_color = Color(0.95, 0.75, 0.4)
	hl.symbol_color = Color(0.8, 0.8, 0.85)
	hl.function_color = Color(0.45, 0.75, 1.0)
	hl.member_variable_color = Color(0.9, 0.9, 0.9)
	for kw in ["while", "if", "elif", "else", "for", "in", "and", "or", "not", "pass", "break", "continue", "def", "return", "True", "False", "None"]:
		hl.add_keyword_color(kw, Color(0.95, 0.5, 0.6))
	hl.add_color_region("#", "", Color(0.5, 0.55, 0.6), true)
	hl.add_color_region("\"", "\"", Color(0.6, 0.85, 0.5))
	hl.add_color_region("'", "'", Color(0.6, 0.85, 0.5))
	e.syntax_highlighter = hl
	e.code_completion_enabled = true
	e.code_completion_requested.connect(func(): _complete(e))
	e.text_changed.connect(func(): _maybe_complete(e))
	e.text_changed.connect(func(): if running: _stop())  # sans bouton Arrêter : on corrige, ça s'arrête
	e.text_changed.connect(func(): if dbg != null: _dbg_fermer())  # (le débogage montrait l'ancien programme)
	e.breakpoint_toggled.connect(func(_l): if dbg != null: dbg_rouge.disabled = _dbg_points().is_empty())
	e.visible = false
	return e


## Autocomplétion : dès qu'on tape le début d'un nom, propose les fonctions du niveau,
## les mots-clés débloqués, les directions et les variables déjà écrites dans le programme.
func _maybe_complete(e: CodeEdit) -> void:
	var line := e.get_line(e.get_caret_line())
	var col := e.get_caret_column()
	var before := line.substr(0, col)
	if before.count("#") > 0 or before.count("\"") % 2 == 1:  # dans un commentaire ou une chaîne
		return
	var m := RegEx.create_from_string("[A-Za-z_][A-Za-z_0-9]*$").search(before)
	if m != null:
		e.request_code_completion()


func _complete(e: CodeEdit) -> void:
	var lv: Dictionary = levels[cur]
	var syn: Array = lv.get("syntaxe", [])
	var api: Array = _robot_api(open_robot)
	var cands: Dictionary = {}  # texte affiché -> [texte inséré, type]
	for f in api + Array(lv.get("acquis", [])):
		cands[f] = [f + ("()" if int(World.API_ARITY.get(f, 1)) == 0 else "("), CodeEdit.KIND_FUNCTION]
	for b in lv.get("builtins", []):
		cands[b] = [b + "(", CodeEdit.KIND_FUNCTION]
	if api.has("tourner") or api.has("deplacer") or api.has("regarder"):
		for d in ["nord", "sud", "est", "ouest"]:
			cands[d] = [d, CodeEdit.KIND_CONSTANT]
	var kws: Array = []
	if syn.has("boucle_while"):
		kws += ["while", "True", "False", "break"]
	if syn.has("boucle_for"):
		kws += ["for", "in", "range"]
	if syn.has("conditions"):
		kws += ["if", "elif", "else", "and", "or", "not", "True", "False"]
	for k in kws:
		if k == "range":
			continue
		cands[k] = [k, CodeEdit.KIND_PLAIN_TEXT]
	# variables : affectations et variables de boucle déjà présentes dans le programme
	for mm in RegEx.create_from_string("(?m)^\\s*([A-Za-z_][A-Za-z_0-9]*)\\s*=[^=]|\\bfor\\s+([A-Za-z_][A-Za-z_0-9]*)\\s+in\\b").search_all(e.text):
		var v := mm.get_string(1) if mm.get_string(1) != "" else mm.get_string(2)
		if not cands.has(v):
			cands[v] = [v, CodeEdit.KIND_VARIABLE]
	var line := e.get_line(e.get_caret_line()).substr(0, e.get_caret_column())
	var m := RegEx.create_from_string("[A-Za-z_][A-Za-z_0-9]*$").search(line)
	var prefix := m.get_string() if m != null else ""
	var names: Array = cands.keys()
	names.sort()
	var n := 0
	for name in names:
		if name.begins_with(prefix) and name != prefix:
			e.add_code_completion_option(cands[name][1], name, cands[name][0])
			n += 1
	if n > 0:
		e.update_code_completion_options(true)
	else:
		e.cancel_code_completion()


func _is_unlocked(i: int) -> bool:
	return unlock_all or i < unlocked or bool(levels[i].get("debug", false))


# ---------- fenêtre centrale (scénario, menu, aide, menu principal) ----------

func _build_modal() -> void:
	modal = Control.new()
	modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.mouse_filter = Control.MOUSE_FILTER_STOP  # bloque les clics sur le jeu derrière
	modal.visible = false
	add_child(modal)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal.add_child(center)
	var panel := _panel()
	panel.get_theme_stylebox("panel").set_content_margin_all(22)
	panel.custom_minimum_size = Vector2(MODAL_W, 0)
	center.add_child(panel)
	modal_box = VBoxContainer.new()
	modal_box.add_theme_constant_override("separation", 12)
	panel.add_child(modal_box)
	# un clic en dehors de la fenêtre (ou la touche Échap) la ferme, sauf pour la confirmation de remise à zéro
	modal.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if not panel.get_global_rect().has_point(ev.global_position) and not _modal_locked():
				_close_modal())


func _modal_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(cb)
	return b


func _modal_title(text: String, closable: bool) -> void:
	var row := HBoxContainer.new()
	modal_box.add_child(row)
	var t := _label(text)
	t.add_theme_font_size_override("font_size", 20)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t)
	if closable:
		var x := Button.new()
		x.text = "✕"
		x.flat = true
		x.pressed.connect(_close_modal)
		row.add_child(x)


func _show_modal(kind: String) -> void:
	modal_kind = kind
	for c in modal_box.get_children():
		modal_box.remove_child(c)
		c.queue_free()
	match kind:
		"scenario":
			var lv_s: Dictionary = levels[cur]
			_modal_title("%s — %s" % [_tag(cur), lv_s.titre], false)
			var l := _label(String(lv_s.get("enonce", "")) if String(lv_s.get("enonce", "")) != "" else "Scénario à venir.")
			l.add_theme_font_size_override("font_size", 17)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(MODAL_W - 20, 0)
			modal_box.add_child(l)
			if int(lv_s.get("memoire", 0)) > 0:
				var m := _label("Mémoire du robot : %d caractères au maximum (commentaires non comptés)." % int(lv_s.memoire))
				m.add_theme_color_override("font_color", Color(1.0, 0.75, 0.35))
				m.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				m.custom_minimum_size = Vector2(MODAL_W - 20, 0)
				modal_box.add_child(m)
			modal_box.add_child(_modal_button("C'est parti", _close_modal))
		"reset_code":
			_modal_title("Remettre le code de départ ?", false)
			var warn := _label("Le programme de %s sera remplacé par le code de départ du niveau. Cette action est définitive." % _robot_name(open_robot))
			warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			warn.custom_minimum_size = Vector2(380, 0)
			modal_box.add_child(warn)
			modal_box.add_child(_modal_button("Remettre le code de départ", _do_reset_code))
			modal_box.add_child(_modal_button("Annuler", _close_modal))
		"menu":
			_modal_title("Menu", true)
			modal_box.add_child(_modal_button("Recommencer le niveau", _restart_level))
			if levels[cur].has("nb_etapes"):  # revenir à une étape déjà atteinte
				var lid_m := String(levels[cur].id)
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 6)
				row.alignment = BoxContainer.ALIGNMENT_CENTER
				var lb := _label("Étape :")
				row.add_child(lb)
				for k in int(levels[cur].nb_etapes):
					var b := _modal_button(str(k + 1), func(): _close_modal(); _aller_etape(cur, k); _save_progress(); _select_level(cur))
					b.custom_minimum_size = Vector2(44, 0)
					b.disabled = k > int(etape_max.get(lid_m, 0)) and not TESTS
					b.toggle_mode = true
					b.button_pressed = k == int(levels[cur].etape)
					row.add_child(b)
				modal_box.add_child(row)
			modal_box.add_child(_modal_button("Aide", func(): _show_modal("aide")))
			modal_box.add_child(_modal_button("Retour à l'accueil", _show_title))
			if TESTS and levels[cur].has("solutions"):
				var ht := _label("Tests (pour la mise au point du jeu)")
				ht.add_theme_font_size_override("font_size", 14)
				ht.add_theme_color_override("font_color", Color(0.96, 0.79, 0.42))
				modal_box.add_child(ht)
				modal_box.add_child(_modal_button("Charger la bonne réponse", func(): _test_charger(false)))
				if levels[cur].has("test_mauvaise"):
					modal_box.add_child(_modal_button("Charger une mauvaise réponse", func(): _test_charger(true)))
		"aide":
			_modal_title("Aide", true)
			var tabs := HBoxContainer.new()
			tabs.add_theme_constant_override("separation", 8)
			modal_box.add_child(tabs)
			for tb in [["interface", "L'interface"], ["python", "Python"], ["robot", "Le robot"]]:
				var b := _modal_button(tb[1], func(): help_tab = tb[0]; _show_modal("aide"))
				b.toggle_mode = true
				b.button_pressed = (help_tab == tb[0])
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				tabs.add_child(b)
			var sc := ScrollContainer.new()
			sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			sc.custom_minimum_size = Vector2(620, minf(360.0, maxf(120.0, get_viewport_rect().size.y - 260.0)))
			modal_box.add_child(sc)
			var rt := RichTextLabel.new()
			rt.bbcode_enabled = true
			rt.fit_content = true
			rt.scroll_active = false
			rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var mono := SystemFont.new()
			mono.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "Courier New", "monospace"])
			mono.fallbacks = [preload("res://fonts/DejaVuSansMono.ttf")]
			rt.add_theme_font_override("mono_font", mono)
			rt.add_theme_color_override("default_color", Color(0.88, 0.9, 0.95))
			rt.text = _help_text(help_tab)
			sc.add_child(rt)
			modal_box.add_child(_modal_button("Retour", func(): _show_modal("menu")))
		"resultat":
			var rt := _label(String(result_info.title))
			rt.add_theme_font_size_override("font_size", 28)
			rt.add_theme_color_override("font_color", result_info.color)
			rt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			rt.custom_minimum_size = Vector2(0, 60)
			rt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			modal_box.add_child(rt)
			if result_info.title == "Échec":  # la cause de la défaite, pas pour une victoire
				var body := _label(String(result_info.text))
				body.add_theme_font_size_override("font_size", 17)
				body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				body.custom_minimum_size = Vector2(MODAL_W - 20, 0)
				modal_box.add_child(body)
			if result_info.title == "Échec":  # comprendre ce qui s'est passé : rejouer cette journée ligne par ligne
				modal_box.add_child(_modal_button("Déboguer cette journée", func(): _dbg_ouvrir()))
			if result_info.get("etape_suivante", false):
				modal_box.add_child(_modal_button("Étape suivante", func(): _aller_etape(cur, int(levels[cur].etape) + 1); _save_progress(); _select_level(cur)))
			if result_info.next:
				modal_box.add_child(_modal_button("Suite" if levels[cur + 1].has("etiquette") else "Niveau suivant", func(): _select_level(cur + 1)))
			if not result_info.next and not result_info.get("etape_suivante", false):  # après une victoire suivie d'un autre niveau, on passe obligatoirement à la suite
				modal_box.add_child(_modal_button("Fermer", _close_modal))
		"libre_bilan":
			var b: Dictionary = libre_bilan
			_modal_title("Fin du jour %d" % int(b.get("jour", 0)), false)
			var lines: Array = [
				"%d client%s, %d servi%s ; %d point%s de mécontentement." % [int(b.venus), "s" if int(b.venus) > 1 else "", int(b.servis), "s" if int(b.servis) > 1 else "", int(b.mec), "s" if int(b.mec) > 1 else ""],
				"Recette : %d ₽. Salaires : %d ₽. Bénéfice : %d ₽." % [int(b.recette), int(b.salaires), int(b.benefice)],
				String(b.avis),
				"Demain : %d clients attendus. En caisse : %d ₽." % [int(b.demain), int(libre.e.argent)],
			]
			var bl := _label("\n".join(lines))
			bl.add_theme_font_size_override("font_size", 16)
			bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			bl.custom_minimum_size = Vector2(MODAL_W - 20, 0)
			modal_box.add_child(bl)
			var ht := _label("Travaux et achats")
			ht.add_theme_font_size_override("font_size", 17)
			ht.add_theme_color_override("font_color", Color(0.96, 0.79, 0.42))
			modal_box.add_child(ht)
			for a in libre.achats():
				var ab := _modal_button("%s — %d ₽" % [a[1], int(a[2])], func():
					libre.acheter(String(a[0]))
					libre_etat = libre.e
					_save_progress()
					_show_modal("libre_bilan"))
				ab.add_theme_font_size_override("font_size", 15)
				ab.disabled = not a[3] or int(libre.e.argent) < int(a[2])
				ab.tooltip_text = String(a[4]) if not a[3] else ("" if int(libre.e.argent) >= int(a[2]) else "pas assez d'argent en caisse")
				modal_box.add_child(ab)
			modal_box.add_child(_modal_button("Ouvrir le magasin : jour %d" % int(libre.e.jour), _libre_jour))
			modal_box.add_child(_modal_button("Retour à l'accueil", _show_title))
		"nouvelle_partie":
			_modal_title("Nouvelle partie", true)
			var warn := _label("Ta partie en cours (niveaux débloqués et programmes) sera effacée. Cette action est définitive.")
			warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			warn.custom_minimum_size = Vector2(MODAL_W - 20, 0)
			modal_box.add_child(warn)
			modal_box.add_child(_modal_button("Effacer et commencer", _start_new_game))
			modal_box.add_child(_modal_button("Annuler", _close_modal))
		"principal":
			_modal_title("Choisir un niveau", true)
			# la liste défile si la fenêtre est trop petite pour tous les niveaux
			var lsc := ScrollContainer.new()
			lsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			lsc.custom_minimum_size = Vector2(0, minf(float(levels.size()) * 56.0, maxf(120.0, get_viewport_rect().size.y - 230.0)))
			modal_box.add_child(lsc)
			var lbox := VBoxContainer.new()
			lbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbox.add_theme_constant_override("separation", 12)
			lsc.add_child(lbox)
			for i in levels.size():
				if levels[i].get("libre", false):
					continue
				var b := _modal_button("%s — %s" % [_tag(i), levels[i].titre], func(): _select_level(i))
				b.disabled = not _is_unlocked(i)
				lbox.add_child(b)
			var cb := CheckBox.new()
			cb.text = "Tout débloquer"
			cb.button_pressed = unlock_all
			cb.toggled.connect(func(on): unlock_all = on; _show_modal("principal"))
			modal_box.add_child(cb)
	modal.visible = true


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and modal.visible:
		if _modal_locked():
			return
		_close_modal()
		get_viewport().set_input_as_handled()


# Après une victoire suivie d'un autre niveau, la fenêtre de résultat ne se ferme pas : on passe obligatoirement à la suite.
func _modal_locked() -> bool:
	if modal_kind == "libre_bilan":
		return true
	return modal.visible and modal_kind == "resultat" and bool(result_info.get("next", false))


func _close_modal() -> void:
	modal_kind = ""
	modal.visible = false


func _restart_level() -> void:
	_stop()
	console.clear()
	_reset_out_count()
	out_panel.visible = false
	_update_view_insets()
	attack_choice = -1
	_rebuild_attack_menu()
	var lv_view: Dictionary = levels[cur].duplicate()
	lv_view["apercu"] = true
	world = World.new(lv_view, {}, 0)
	view.world = world
	view.alpha = 1.0
	view.queue_redraw()
	_close_modal()


func _help_text(tab: String) -> String:
	var lv: Dictionary = levels[cur]
	var syn: Array = lv.get("syntaxe", [])
	var api: Array = lv.get("api", [])
	var t := ""
	match tab:
		"interface":
			t += "[b]L'entrepôt[/b]\nTon robot circule dans le couloir. Des voleurs forcent une fenêtre, volent un objet dans une salle puis essaient de ressortir avec : il doit les arrêter avant qu'ils ne sortent.\n\n"
			t += "[b]Programmer un robot[/b]\nClique sur un robot : son éditeur s'ouvre à gauche. Chaque robot a son propre programme. la petite boîte à outils déplie un rappel des fonctions du robot (un clic sur l'une d'elles l'insère dans ton code), ↻ remet le code de départ (après confirmation), ✕ ferme l'éditeur.\n\n"
			t += "[b]Lancer[/b]\n▶ Lancer (ou Ouverture, quand le magasin accueille des clients) démarre la journée. La petite flèche ▲ permet de choisir une nouvelle journée, ou de rejouer une ancienne (Journée 1, 2, 3…) pour déboguer : un rejeu ne valide pas le niveau. Pendant la journée, le bouton devient ↻ (recommencer), et modifier le programme arrête la journée. En bas, la barre de l'heure montre quand le magasin est fermé (gris-bleu) ou ouvert (vert) ; le curseur jaune avance avec l'heure.\n\n"
			t += "[b]Vitesse[/b]\nLe bouton compteur règle la vitesse. La simulation est en pause tant qu'on n'a pas choisi.\n\n"
			t += "[b]Réflexion[/b]\nSi le programme calcule trop longtemps avant d'agir, le robot perd son tour : une bulle de pensée s'affiche au-dessus de lui.\n\n"
			t += "[b]Sorties[/b]\nLa fenêtre de droite affiche les print et les erreurs, toujours avec le nom du robot concerné.\n\n"
			t += "[b]Menu[/b]\nRecommencer le niveau, ouvrir cette aide, retourner au menu principal."
		"python":
			var store_api := api.has("deplacer")
			var mv := "deplacer(est)" if api.has("deplacer") or not api.has("avancer") else "avancer()"
			t += "[b]Un programme[/b]\nUn programme est une suite d'instructions, une par ligne, exécutées dans l'ordre. Appeler une fonction s'écrit avec des parenthèses :\n[code]%s[/code]" % mv + "\nUn # commence un commentaire, ignoré par l'ordinateur. L'indentation (4 espaces) compte : elle indique ce qui appartient à un bloc.\n\n"
			if "boucle_while" in syn:
				t += "[b]Répéter : while[/b]\n[code]while True:\n    %s[/code]" % mv + "\nTrue signifie « vrai, toujours » : le bloc indenté se répète sans fin.\n\n"
			if "conditions" in syn:
				var cond := "regarder(est) == \"mur\"" if store_api else "regarder() == \"mur\""
				var alt := "deplacer(ouest)" if store_api else "tourner(ouest)"
				t += "[b]Décider : if / elif / else[/b]\n[code]if %s:\n    %s\nelse:\n    %s[/code]\nOn compare avec ==, !=, <, <=, >, >= et on combine avec and, or, not. elif signifie « sinon si ».\n\n" % [cond, alt if store_api else mv, mv if store_api else alt]
			if "variables" in syn:
				t += "[b]Variables[/b]\n[code]n = 3\nwhile n > 0:\n    %s\n    n = n - 1[/code]" % mv + "\nUne variable garde une valeur ; on peut la modifier.\n\n"
			if "arithmetique" in syn:
				t += "[b]Calculs[/b]\n[code]+  -  *  //  %[/code]\n// est la division entière (7 // 2 vaut 3) et % le reste (7 % 2 vaut 1).\n\n"
			if "boucle_for" in syn:
				t += "[b]Répéter n fois : for[/b]\n[code]for i in range(3):\n    %s[/code]" % mv + "\n\n"
			t += "[color=gray]D'autres notions se débloquent au fil des niveaux.[/color]"
		"robot":
			t += "[b]Fonctions du robot (ce niveau)[/b]\n"
			for f in api:
				t += "• " + _api_doc(f) + "\n"
			for b in lv.get("builtins", []):
				if b == "print":
					t += "• print(...) : affiche dans la fenêtre des sorties\n"
				elif b == "range":
					t += "• range(n) : à utiliser avec for\n"
	return t


# ---------- niveaux ----------

func _save_editors() -> void:
	if cur < levels.size():
		for id in editors:
			if editors[id].visible or id == COMMUNES:  # (tout se modifie, même un programme repris)
				codes[_key(id)] = editors[id].text
		for vid in views:  # les fonctions reprises et le programme d'Otto, s'ils ont été modifiés
			if String(vid).ends_with("#lib") or String(vid).ends_with("#prog"):
				codes[_key(String(vid).get_slice("#", 0)) + "#" + String(vid).get_slice("#", 1)] = views[vid].text


func _select_level(idx: int) -> void:
	if levels.is_empty():
		return
	_hide_title()
	_save_editors()
	_stop()
	_dbg_fermer()
	_fiche_client(-1)
	cur = idx
	var lv: Dictionary = levels[cur]
	title_label.text = "Tutoriel" if String(lv.get("etiquette", "")).begins_with("Tuto") else _tag(cur)
	# magasin ouvert aux clients : on lance la journée en ouvrant les portes
	_update_run_label(false)
	# un éditeur par robot
	for id in boxes:
		boxes[id].queue_free()
	editors.clear()
	boxes.clear()
	views.clear()
	offs.clear()
	libs.clear()
	fixed.clear()
	fixed_src.clear()
	marks.clear()
	open_robot = ""
	last_robot = ""
	test_graine = -1
	editor_panel.visible = false
	view.reset_view()
	_update_view_insets()
	for spec in lv.get("robots", [{"id": "robot", "nom": "Robot"}]):
		var box := VBoxContainer.new()
		box.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.visible = false
		editor_holder.add_child(box)
		boxes[spec.id] = box
		var e := _make_editor()
		e.visible = true
		var src_fixed := _code_from(spec.get("fige", ""), spec.get("fige_robot", spec.id))
		fixed[spec.id] = spec.has("fige")
		libs[spec.id] = ""
		if spec.has("importe"):
			libs[spec.id] = _code_from(spec.importe.niveau, spec.importe.get("robot", spec.id))
			var lab := _wlabel("Tes fonctions, écrites au niveau « %s » :" % _level_title(spec.importe.niveau))
			box.add_child(lab)
			var lv_lib := _ro_view(codes.get(_key(spec.id) + "#lib", libs[spec.id]))
			box.add_child(lv_lib)
			views[spec.id + "#lib"] = lv_lib
		if spec.get("lecture_seule", false):
			fixed[spec.id] = true
			e.text = ""
			e.editable = false
			e.visible = false
		elif fixed[spec.id]:
			box.add_child(_wlabel("Ton programme du niveau « %s », repris tel quel (tu peux le modifier) :" % _level_title(spec.fige)))
			e.text = codes.get(_key(spec.id), src_fixed)
			fixed_src[spec.id] = src_fixed
		else:
			e.text = codes.get(_key(spec.id), _code_de_depart(spec))
		if spec.get("zone", "") == "fonctions":
			box.add_child(_label("Tes fonctions :"))
		elif spec.has("importe"):
			box.add_child(_label("Ton programme :"))
		e.text_changed.connect(_update_memory)
		box.add_child(e)
		editors[spec.id] = e
		views[spec.id] = e
		if spec.has("programme"):
			box.add_child(_wlabel("Programme principal, installé par Otto (tu peux le modifier) :"))
			var pv := _ro_view(codes.get(_key(spec.id) + "#prog", spec.programme))
			box.add_child(pv)
			views[spec.id + "#prog"] = pv
	if lv.get("communes", false):
		var cbox := VBoxContainer.new()
		cbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cbox.visible = false
		editor_holder.add_child(cbox)
		boxes[COMMUNES] = cbox
		cbox.add_child(_wlabel("Tous les robots du magasin peuvent se servir de ces fonctions. On n'écrit ici que des fonctions (def ...) ; une fonction qui utilise le matériel d'un robot (aller(), servir()…) ne marche que pour les robots qui l'ont."))
		var ce := _make_editor()
		ce.visible = true
		ce.text = codes.get(_key(COMMUNES), _communes_de_depart(lv))
		cbox.add_child(ce)
		editors[COMMUNES] = ce
		views[COMMUNES] = ce
		fixed[COMMUNES] = false
		for spec in lv.get("robots", []):
			views[spec.id + "#com"] = ce
	_update_tabs()
	console.clear()
	_reset_out_count()
	out_panel.visible = false
	_update_view_insets()
	attack_choice = -1
	_rebuild_attack_menu()
	var lv_view: Dictionary = lv.duplicate()
	lv_view["apercu"] = true  # avant le lancement : pas de voleurs tirés au hasard
	world = World.new(lv_view, {}, 0)
	view.world = world
	view.alpha = 1.0
	view.queue_redraw()
	mec_gauge.visible = world.mec_max > 0 and not lv.get("libre", false)
	mec_gauge.queue_redraw()
	_update_clock()
	_show_modal("scenario")  # le scénario s'affiche au début du niveau


# ---------- éditeurs ----------

## Matériel d'un robot : le sien s'il en a un (la caméra), sinon celui du niveau.
func _robot_api(id: String) -> Array:
	for sp in levels[cur].get("robots", []):
		if sp.id == id and sp.has("api"):
			return sp.api
	return levels[cur].get("api", [])


func _wlabel(t: String) -> Label:
	var l := _label(t)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 100
	return l


## Programme d'un robot dans un autre niveau : celui que le joueur y a écrit, sinon la solution.
func _code_from(level_id: String, robot_id: String) -> String:
	if level_id == "":
		return ""
	if bases.has(level_id):  # le programme de la dernière étape (l'ouverture du magasin)
		var kf := "%s#fin/%s" % [level_id, robot_id]
		return String(codes[kf]) if codes.has(kf) else Etapes.derniere_solution(bases[level_id], robot_id)
	if codes.has("%s/%s" % [level_id, robot_id]):
		return codes["%s/%s" % [level_id, robot_id]]
	for l in levels:
		if l.id == level_id:
			return l.get("solutions", {}).get(robot_id, "")
	return ""


func _level_title(level_id: String) -> String:
	if bases.has(level_id):
		return String(bases[level_id].get("titre", level_id))
	for l in levels:
		if l.id == level_id:
			return l.get("titre", level_id)
	return level_id


## Morceau de programme en lecture seule (aussi haut que son texte, sans barre de défilement).
func _ro_view(text: String) -> CodeEdit:
	var v := _make_editor()
	v.visible = true
	v.text = text.strip_edges(false, true)
	v.highlight_current_line = false
	v.text_changed.connect(func():
		if running:
			_stop()
		if dbg != null:
			_dbg_fermer())
	v.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	v.scroll_fit_content_height = true
	v.add_theme_color_override("background_color", Color(0.10, 0.11, 0.14))
	v.add_theme_color_override("font_readonly_color", Color(0.78, 0.80, 0.86))
	return v


## D'où vient la ligne n du programme assemblé : [vue, ligne dans cette vue].
func _locate(id: String, line: int) -> Array:
	if not offs.has(id):
		return [id, line]
	var o: Dictionary = offs[id]
	if line <= int(o.get("nacq", 0)):
		return [id + "#acq", line]  # dans une fonction de la boîte à outils (pas affichée)
	if line <= int(o.nlib):
		return [id + "#lib", line - int(o.get("nacq", 0))]
	var nc := int(o.get("ncom", 0))
	if line <= int(o.nlib) + nc:
		return [id + "#com", line - int(o.nlib)]
	if line <= int(o.nlib) + nc + int(o.ned):
		return [id, line - int(o.nlib) - nc]
	return [id + "#prog", line - int(o.nlib) - nc - int(o.ned)]


func _where(id: String, line: int) -> String:
	var lc := _locate(id, line)
	if String(lc[0]).ends_with("#prog"):
		return "programme d'Otto, ligne %d" % lc[1]
	if String(lc[0]).ends_with("#acq"):
		return "dans une fonction de ta boîte à outils"
	if String(lc[0]).ends_with("#lib"):
		return "tes fonctions reprises, ligne %d" % lc[1]
	if String(lc[0]).ends_with("#com"):
		return "fonctions communes, ligne %d" % lc[1]
	return "ligne %d" % lc[1]

func _robot_name(id: String) -> String:
	if id == COMMUNES:
		return "Fonctions communes"
	for spec in levels[cur].get("robots", []):
		if spec.id == id:
			return spec.get("nom", id)
	return id


## L'entrepôt se centre dans l'espace laissé libre par l'éditeur et par les sorties.
## Documentation d'une fonction du robot (dans le magasin, regarder() voit des clients).
func _api_doc(f: String) -> String:
	var od: Dictionary = levels[cur].get("api_doc", {})  # (un niveau peut décrire autrement son matériel)
	if od.has(f):
		return String(od[f])
	if Interp.ACQUIS.has(f):
		return Interp.ACQUIS[f].doc
	if String(levels[cur].get("theme", "")) == "magasin" and World.API_DOC_MAGASIN.has(f):
		return World.API_DOC_MAGASIN[f]
	return World.API_DOC.get(f, f + "()")


func _update_view_insets() -> void:
	view.inset_left = editor_w if editor_panel.visible else 0.0
	view.inset_right = out_w if out_panel.visible else 0.0
	_update_follow()
	view.queue_redraw()


## Caméra automatique : tant que l'éditeur d'un robot est ouvert, la vue est centrée sur lui et le suit.
func _update_follow() -> void:
	view.set_follow(open_robot if (cam_follow and not cam_paused and editor_panel.visible and open_robot != "") else "")
	if cam_btn == null:
		return
	if not cam_follow:
		cam_btn.icon = tex_cam_off
		cam_btn.tooltip_text = "Caméra automatique désactivée (cliquer pour que la vue suive le robot)"
	elif cam_paused:
		cam_btn.icon = tex_cam_paused
		cam_btn.tooltip_text = "Caméra automatique suspendue car tu as déplacé la vue (cliquer pour reprendre le suivi ; il reprend aussi à la réouverture de l'éditeur)"
	else:
		cam_btn.icon = tex_cam_on
		cam_btn.tooltip_text = "Caméra automatique : la vue suit le robot (cliquer pour désactiver)"


func _open_editor(id: String) -> void:
	if not editors.has(id):
		return
	_close_modal()
	open_robot = id
	cam_paused = false  # la vue se remet à suivre le robot dès qu'on (ré)ouvre un éditeur
	for k in boxes:
		boxes[k].visible = (k == id)
		editors[k].editable = true  # (rien n'est en lecture seule ; pendant la journée, modifier le programme l'arrête)
	view.selected_id = "" if id == COMMUNES else id
	if id == COMMUNES:
		editor_title.text = "Fonctions communes"
	else:
		editor_title.text = "Programme — %s" % _robot_name(id)
		last_robot = id
	_update_tabs()
	_refresh_toolbox()
	_update_memory()
	editor_panel.visible = true
	_update_view_insets()


## Mémoire du robot : « x caractères restants » (rouge si on dépasse). Les commentaires ne comptent pas.
func _update_memory() -> void:
	var lim := int(levels[cur].get("memoire", 0))
	mem_label.visible = lim > 0
	if lim <= 0 or not editors.has(open_robot):
		return
	var left := lim - Interp.chars_used(editors[open_robot].text)
	if left >= 0:
		mem_label.text = "%d caractère%s restant%s" % [left, "s" if left > 1 else "", "s" if left > 1 else ""]
		mem_label.add_theme_color_override("font_color", Color(0.65, 0.85, 0.65) if left > 10 else Color(1.0, 0.75, 0.35))
	else:
		mem_label.text = "Mémoire pleine : %d caractère%s en trop" % [-left, "s" if -left > 1 else ""]
		mem_label.add_theme_color_override("font_color", Color(0.95, 0.35, 0.35))


func _close_editor() -> void:
	open_robot = ""
	view.selected_id = ""
	_update_tabs()
	editor_panel.visible = false
	_update_view_insets()


func _on_reset_code() -> void:
	if open_robot != "" and not running:
		_show_modal("reset_code")


func _do_reset_code() -> void:
	if open_robot == COMMUNES:
		editors[COMMUNES].text = _communes_de_depart(levels[cur])
	elif open_robot != "" and fixed_src.has(open_robot):  # un programme repris : sa version d'origine
		editors[open_robot].text = fixed_src[open_robot]
	elif open_robot != "" and editors.has(open_robot):
		var spec0 := {}
		for sp in levels[cur].get("robots", []):
			if sp.id == open_robot:
				spec0 = sp
		editors[open_robot].text = _code_de_depart(spec0)
	_close_modal()
	_update_memory()


# ---------- exécution ----------

## Compile le programme de chaque robot (avec les fonctions communes). Avec signaler, les erreurs
## de compilation vont dans les sorties et leur ligne est surlignée.
func _compiler(signaler: bool) -> Dictionary:
	var lv: Dictionary = levels[cur]
	var compiled := {}
	var mem_limit := int(lv.get("memoire", 0))
	var com_txt := String(editors[COMMUNES].text) if editors.has(COMMUNES) else ""
	for id in editors:
		if id == COMMUNES:
			continue
		var spec := {}
		for sp in lv.get("robots", []):
			if sp.id == id:
				spec = sp
		var avec_com := com_txt if not (spec.has("fige") or spec.get("lecture_seule", false)) else ""
		var lib_txt: String = views[id + "#lib"].text if views.has(id + "#lib") else String(libs.get(id, ""))
		if views.has(id + "#prog"):
			spec = spec.duplicate()
			spec["programme"] = views[id + "#prog"].text
		var res := Interp.compile_robot(lv, spec, editors[id].text, lib_txt, avec_com)
		offs[id] = {"nlib": int(res.get("nlib", 0)), "ned": int(res.get("ned", 0)), "nacq": int(res.get("nacq", 0)), "ncom": int(res.get("ncom", 0))}
		if mem_limit > 0 and Interp.chars_used(editors[id].text) > mem_limit:
			res = {"ok": false, "line": int(offs[id].nlib) + 1, "msg": "Mémoire pleine : le programme fait %d caractères, le robot n'en retient que %d. Raccourcis-le (une boucle peut aider)." % [Interp.chars_used(editors[id].text), mem_limit]}
		if not res.ok:
			# le jeu ne s'arrête pas : ce robot est simplement hors service (HS)
			if signaler:
				_log("[color=tomato]%s — %s : %s[/color]" % [_robot_name(id), _where(id, res.line), _esc(res.msg)])
				_mark_line(id, res.line, ERROR_LINE)
			compiled[id] = null
		else:
			compiled[id] = res.code
	return compiled


func _on_run() -> void:
	var lv: Dictionary = levels[cur]
	if dbg != null:
		_dbg_fermer()
	_close_modal()
	_save_editors()
	_save_progress()
	_clear_marks()
	console.clear()
	_reset_out_count()
	var compiled := _compiler(true)
	var list := _level_attacks()
	var attack: int
	var number: int
	run_replay = attack_choice >= 0 and attack_choice < list.size()
	if run_replay:
		attack = list[attack_choice]  # même numéro = exactement la même attaque
		number = attack_choice + 1
	else:
		attack = test_graine if test_graine >= 0 else _new_attack_id()  # (test : la journée où la mauvaise réponse perd)
		list.append(attack)
		number = list.size()
		_rebuild_attack_menu()
	derniere_graine = attack
	world = World.new(lv, compiled, attack)
	view.world = world
	view.alpha = 1.0
	_set_running(true)
	timer = 0.0
	view.queue_redraw()


## Bouton de lancement : « ▶ Ouverture » (ou « ▶ Lancer ») avant le premier essai, puis une flèche
## qui tourne (« ↻ ») : on recommence la journée depuis le début.
## Le bouton principal : Lancer (ou Ouverture…) avant la journée ; Pause / Reprendre pendant.
func _update_run_label(started: bool) -> void:
	var store_open := int(levels[cur].get("clients", {}).get("nombre", 0)) > 0
	if started and running:
		btn_run.text = "▶  Reprendre" if user_paused else "❚❚  Pause"
		_apply_colors(btn_run, GREEN if user_paused else Color(0.78, 0.55, 0.16))
	else:
		btn_run.text = "▶  %s" % levels[cur].get("bouton", "Ouverture" if store_open else "Lancer")
		_apply_colors(btn_run, GREEN)
	if btn_restart != null:
		btn_restart.visible = started and running


func _on_run_btn() -> void:
	if running:
		user_paused = not user_paused
		_update_run_label(true)
	else:
		_on_run()


func _set_running(r: bool) -> void:
	running = r
	user_paused = false
	_update_run_label(r)
	attack_btn.disabled = r
	for id in editors:
		editors[id].editable = true  # (modifier le programme arrête la journée)


## (Phase de test) Remplit les éditeurs avec la solution du niveau, ou avec une mauvaise réponse typique
## (clé « test_mauvaise » du niveau : la note qui dit l'erreur, les programmes faux, et parfois la journée
## où elle perd). Les robots repris tels quels ne changent pas. Le code du joueur est remplacé.
func _test_charger(mauvaise: bool) -> void:
	if running:
		_stop()
	var lv: Dictionary = levels[cur]
	var tm: Dictionary = lv.get("test_mauvaise", {}) if mauvaise else {}
	var rob: Dictionary = tm.get("robots", {})
	for id in editors:
		if fixed.get(id, false):  # un programme repris : sa version d'origine
			if fixed_src.has(id):
				editors[id].text = fixed_src[id]
			continue
		if id == COMMUNES:
			editors[id].text = String(tm.get("communes", lv.get("solution_communes", "")))
		elif lv.solutions.has(id):
			editors[id].text = String(rob.get(id, lv.solutions[id]))
	test_graine = int(tm.get("graine", -1))
	_save_editors()
	_close_modal()


func _on_stop() -> void:
	_stop()


func _stop() -> void:
	_set_running(false)
	_clear_marks()


func _process(delta: float) -> void:
	if world != null and world.store:  # les passants marchent toujours, même avant l'ouverture…
		var live := running and not sim_paused and not user_paused and modal_kind == ""
		var fige := dbg != null or (running and user_paused)  # … sauf en pause et en mode débogage (le temps est arrêté)
		if not fige:
			view.deco_t += delta * (float(tps) if live else 1.0)
			view.ev_t += delta  # (curiosités : en temps réel, quelle que soit la vitesse du jeu)
		if not live:
			view.queue_redraw()
	if dbg != null and dbg_glisse_cible >= 0 and dbg_glisse_cible != dbg_k and Time.get_ticks_msec() - dbg_glisse_t >= 60:
		_dbg_aller(dbg_glisse_cible)  # le magasin suit la poignée qu'on fait glisser
		dbg_glisse_t = Time.get_ticks_msec()
	if not running or world == null or sim_paused or user_paused or modal_kind != "":
		return
	var interval := 1.0 / float(tps)
	timer += delta
	var guard := 0
	while timer >= interval and running and guard < 60:
		timer -= interval
		guard += 1
		world.tick()
		_drain_prints()
		if world.status != "en_cours":
			_finish()
			break
		for rb in world.robots:
			if not rb.hs:
				_mark_line(rb.id, rb.vm.last_line)
	view.alpha = clampf(timer / interval, 0.0, 1.0) if running else 1.0
	view.queue_redraw()
	mec_gauge.queue_redraw()
	_update_clock()


## Échappe les crochets pour que le texte ne soit pas pris pour du BBCode.
func _esc(t: String) -> String:
	return t.replace("[", "[lb]")


func _drain_prints() -> void:
	for e in world.events:
		_log("[color=tomato]%s — %s : %s[/color]" % [e.nom, _where(e.id, e.line), _esc(str(e.msg))])
		_mark_line(e.id, e.line, ERROR_LINE)
	world.events.clear()
	for m in world.events_info:
		_log("[color=#f5c96b]%s[/color]" % _esc(str(m)))
	world.events_info.clear()
	for rb in world.robots:
		var vm = rb.vm
		for line in vm.printed:
			_log("[color=#9fd0ff]%s ›[/color] %s" % [rb.nom, _esc(str(line))])
		vm.printed.clear()


func _finish() -> void:
	_set_running(false)
	view.alpha = 1.0
	view.queue_redraw()
	if levels[cur].get("libre", false) and libre != null:
		_save_editors()
		if run_replay:  # une journée rejouée ne compte pas
			result_info = {"title": "Journée rejouée", "color": Color.ORANGE, "text": "Une journée rejouée ne compte pas dans les comptes du magasin.", "next": false}
			_show_modal("resultat")
			return
		libre_bilan = libre.fin_journee(world)
		libre_etat = libre.e
		_save_progress()
		_show_modal("libre_bilan")
		return
	var broken: Array = []
	for rb in world.robots:
		if rb.hs:
			broken.append(rb.nom)
	var info := {"text": world.message, "replay": run_replay, "next": false, "hs": ", ".join(broken)}
	var lv_e: Dictionary = levels[cur]
	if world.status == "victoire" and lv_e.has("nb_etapes") and int(lv_e.etape) + 1 < int(lv_e.nb_etapes):
		info["title"] = "Bravo !"
		info["color"] = Color.LIGHT_GREEN
		info["etape_suivante"] = true
		etape_max[String(lv_e.id)] = maxi(int(etape_max.get(String(lv_e.id), 0)), int(lv_e.etape) + 1)
		_save_progress()
	elif world.status == "victoire":
		info["title"] = "Victoire !"
		info["color"] = Color.LIGHT_GREEN
		if lv_e.has("nb_etapes"):  # le programme final du tuto, repris tel quel dans les niveaux suivants
			for rb in world.robots:
				if codes.has(_key(rb.id)):
					codes["%s#fin/%s" % [lv_e.id, rb.id]] = codes[_key(rb.id)]
		if not run_replay:
			if cur + 1 == unlocked and unlocked < levels.size():
				unlocked += 1
				info["unlocked"] = unlocked
			info["next"] = cur + 1 < levels.size() and not bool(levels[cur + 1].get("debug", false))
			_save_progress()
	else:
		info["title"] = "Échec"
		info["color"] = Color.ORANGE
	result_info = info
	_show_modal("resultat")


## Ajoute une ligne aux sorties. La fenêtre ne s'ouvre jamais toute seule : si elle est fermée,
## la pastille rouge du bouton « Sorties » compte les nouvelles lignes (erreurs comprises).
func _log(bb: String) -> void:
	console.append_text(bb + "\n")
	if not out_panel.visible:
		_count_out()


# ---------- surlignage de la ligne courante ----------

func _clear_marks() -> void:
	for id in marks:
		var e: CodeEdit = views.get(id)
		if e != null and marks[id] >= 0 and marks[id] < e.get_line_count():
			e.set_line_background_color(marks[id], Color(0, 0, 0, 0))
	marks.clear()


func _mark_line(rid: String, line_glob: int, color := Color(0.3, 0.5, 0.9, 0.25)) -> void:
	var lc := _locate(rid, line_glob)
	var id: String = lc[0]
	var line_1based: int = lc[1]
	# les fonctions communes sont partagées : on n'y suit que le dernier robot ouvert (ou une erreur)
	if id.ends_with("#com") and rid != last_robot and color != ERROR_LINE:
		return
	# une seule ligne surlignée par robot, quel que soit le morceau où elle se trouve
	for k in [rid, rid + "#lib", rid + "#com", rid + "#prog"]:
		if k != id and marks.has(k):
			var ek: CodeEdit = views.get(k)
			if ek != null and marks[k] >= 0 and marks[k] < ek.get_line_count():
				ek.set_line_background_color(marks[k], Color(0, 0, 0, 0))
			marks.erase(k)
	var e: CodeEdit = views.get(id)
	if e == null:
		return
	if marks.has(id) and marks[id] >= 0 and marks[id] < e.get_line_count():
		e.set_line_background_color(marks[id], Color(0, 0, 0, 0))
	var i := line_1based - 1
	if i >= 0 and i < e.get_line_count():
		e.set_line_background_color(i, color)
		marks[id] = i
