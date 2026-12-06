class_name HudToqueBatalha
extends Control
## Controles de combate no padrão do HUD (referência Faun_World_HUD.html), para toque e mouse:
## - fileira de habilidades (3 redondas + especial de cantos assimétricos) com rótulo embaixo;
##   segure e arraste para mirar, solte para lançar; voltar ao botão cancela; toque rápido = mira automática;
## - Esquiva (turquesa, com o fôlego no aro) e Ataque grandes embaixo à direita;
## - recarga mostrada como arco âmbar + segundos; especial mostra a Carga.
## Itens, Cartinhas e Fugir são botões de utilidade (Controls) no alto à direita.

const ZONA_CANCELA := 30.0
const ARRASTO_MAX := 120.0
const INDICE_MOUSE := -100

var bt  # BatalhaCampo
var _botoes: Array = []      # [{tipo, i, c, r, rot, ic}]
var _mira := {}              # {dedo, b, pos, saiu, dir}
var _pisca := {}
var _nome := ""
var _nome_t := 0.0
var _util: HBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_montar)
	_montar_utilidades()
	_montar()


func _seguro() -> Rect2:
	var t := get_viewport_rect().size
	var sa := DisplayServer.get_display_safe_area()
	var ws := DisplayServer.window_get_size()
	if ws.x <= 0 or ws.y <= 0 or sa.size.x <= 0:
		return Rect2(Vector2.ZERO, t)
	var k := Vector2(t.x / ws.x, t.y / ws.y)
	var ini := Vector2(maxf(0, sa.position.x * k.x), maxf(0, sa.position.y * k.y))
	var fim := Vector2(minf(t.x, sa.end.x * k.x), minf(t.y, sa.end.y * k.y))
	if fim.x - ini.x < t.x * 0.7 or fim.y - ini.y < t.y * 0.7:
		return Rect2(Vector2.ZERO, t)
	return Rect2(ini, fim - ini)


## Medidas da referência (1 cqw = 12,8 px): controles a 38 px da direita e 36 px de baixo.
func _montar() -> void:
	size = get_viewport_rect().size
	var s := _seguro()
	# toque: tamanho de dedo; PC: os mesmos controles, menores (os atalhos de teclado continuam)
	var e := 1.0 if Game.toque() else float(GameData.cfg("batalha_campo", {}).get("hud_pc_escala", 0.72))
	pivot_offset = s.end - Vector2(20, 20)
	scale = Vector2(e, e)
	var D := s.end - Vector2(38, 36)
	var c_atq := D - Vector2(8 + 56.5, 56.5)
	var c_esq := Vector2(c_atq.x - 56.5 - 11 - 45, D.y - 45)
	var y_hab := D.y - 113 - 8 - 103 + 35
	_botoes.clear()
	_botoes.append({"tipo": "basico", "i": 0, "c": c_atq, "r": 56.5, "rot": "Ataque", "ic": "attack"})
	_botoes.append({"tipo": "esquiva", "i": 0, "c": c_esq, "r": 45.0, "rot": "Esquiva", "ic": "dodge"})
	# aparar (parry): à esquerda da esquiva
	_botoes.append({"tipo": "aparar", "i": 0, "c": c_esq + Vector2(-96, 22), "r": 34.0, "rot": "Aparar", "ic": "shield"})
	var habs: Array = bt.aliado.f.habilidades()
	var n := mini(3, habs.size())
	var x0 := D.x - (4 * 77 + 3 * 9) + 38.5
	for i in n:
		var g: Dictionary = habs[i]
		_botoes.append({"tipo": "hab", "i": i, "c": Vector2(x0 + (i + 3 - n) * 86, y_hab), "r": 35.0, "rot": String(g["nome"]), "ic": HudFW.icone_golpe(bt._tipo(g))})
	_botoes.append({"tipo": "especial", "i": 0, "c": Vector2(x0 + 3 * 86, y_hab), "r": 35.0, "rot": String(bt.aliado.f.especial()["nome"]), "ic": "especial"})
	if _util:
		_util.reset_size()
		_util.position = Vector2(s.end.x - 33 - _util.size.x, s.position.y + 128)
	queue_redraw()


func _montar_utilidades() -> void:
	_util = HBoxContainer.new()
	_util.name = "Utilidades"
	_util.add_theme_constant_override("separation", 7)
	_util.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_parent().add_child.call_deferred(_util)   # fora da escala dos controles de luta
	for d in [["Itens", "bag", "itens", "R"], ["Cartinhas", "card", "carta", "C"], ["Fugir", "door", "fugir", "X"]]:
		# só o ícone: não disputa espaço com os comandos; o nome aparece na dica (e no atalho do PC)
		var b := HudFW.botao_util("", d[1], 44.0 if Game.toque() else 36.0)
		b.tooltip_text = d[0] if Game.toque() else "%s (%s)" % [d[0], d[3]]
		b.name = "Util_" + d[2]
		b.pressed.connect(func(): bt.acao(d[2]))
		_util.add_child(b)


func reconstruir() -> void:
	_mira = {}
	if bt:
		bt.mirando = {}
	_montar()


## O ponto está sobre algum controle do HUD? (para o clique no mapa não virar ataque)
func ocupa(p: Vector2) -> bool:
	if not _botao_em(_local(p)).is_empty():
		return true
	return _util != null and _util.get_global_rect().has_point(p)


## Tela → coordenadas do desenho (no PC os controles ficam menores: escala em volta do canto).
func _local(p: Vector2) -> Vector2:
	return (p - pivot_offset) / scale.x + pivot_offset


func _botao_em(p: Vector2) -> Dictionary:
	for b in _botoes:
		if p.distance_to(b["c"]) <= b["r"] + 8.0:
			return b
	return {}


func _input(e: InputEvent) -> void:
	if bt == null or not bt.ativa or bt._fim or not visible:
		return
	var idx := -999
	var pressed := false
	var pos := Vector2.ZERO
	if e is InputEventScreenTouch:
		idx = e.index
		pos = _local(e.position)
		pressed = e.pressed
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not Game.toque():
		idx = INDICE_MOUSE
		pos = _local(e.position)
		pressed = e.pressed
	elif e is InputEventScreenDrag and not _mira.is_empty() and e.index == _mira["dedo"]:
		_arrastar(_local(e.position))
		get_viewport().set_input_as_handled()
		return
	elif e is InputEventMouseMotion and not _mira.is_empty() and _mira["dedo"] == INDICE_MOUSE:
		_arrastar(_local(e.position))
		return
	else:
		return
	if pressed:
		var b := _botao_em(pos)
		if b.is_empty():
			return
		_pisca[b] = 0.18
		match b["tipo"]:
			"basico", "hab", "especial":
				if _mira.is_empty():
					_mira = {"dedo": idx, "b": b, "pos": pos, "saiu": false, "dir": Vector2.ZERO, "t0": Time.get_ticks_msec()}
					if b["tipo"] == "basico":
						bt._carga_ini()   # segurar o Ataque = golpe pesado
					bt.mirando = {"tipo": b["tipo"], "i": b["i"], "dir": Vector2.ZERO}
					if _rebate(b):
						bt.acao("hab", b["i"])
					_mostrar_nome(_nome_golpe(b))
			"esquiva":
				bt.acao("esquiva")
			"aparar":
				bt.acao("aparar")
		get_viewport().set_input_as_handled()
		queue_redraw()
	elif not _mira.is_empty() and idx == _mira["dedo"]:
		_soltar(pos)
		get_viewport().set_input_as_handled()


func _arrastar(p: Vector2) -> void:
	_mira["pos"] = p
	var d: Vector2 = p - _mira["b"]["c"]
	if d.length() > ZONA_CANCELA:
		_mira["saiu"] = true
		_mira["dir"] = bt.dir_da_tela(d)
	else:
		_mira["dir"] = Vector2.ZERO
	bt.mirando["dir"] = _mira["dir"]
	_nome_t = 0.6
	queue_redraw()


func _soltar(p: Vector2) -> void:
	var b: Dictionary = _mira["b"]
	var d: Vector2 = p - b["c"]
	var cancelou: bool = _mira["saiu"] and d.length() <= ZONA_CANCELA
	var dir: Vector2 = _mira["dir"] if d.length() > ZONA_CANCELA else Vector2.ZERO
	var segurou: float = (Time.get_ticks_msec() - int(_mira.get("t0", Time.get_ticks_msec()))) / 1000.0
	_mira = {}
	bt.mirando = {}
	if b["tipo"] == "basico":
		bt._carga_t = -1.0
	if b["tipo"] == "basico" and not cancelou and segurou >= float(bt.nc.get("pesado_segurar_s", 0.35)):
		bt.acao_mirada("pesado", 0, dir)
	elif _rebate(b):
		# golpe de segurar (campo "rebate"): soltar dispara na direção mirada
		bt.mira_toque = dir
		bt._soltar_rebate()
		bt.mira_toque = Vector2.ZERO
	elif cancelou:
		_mostrar_nome("Cancelado")
	else:
		var cd: float = bt.aliado.cds.get(bt.chave_do_botao(b["tipo"], b["i"]), 0.0)
		if b["tipo"] == "especial" and bt.aliado.f.carga < bt.aliado.f.carga_max:
			_mostrar_nome("Carga %d/%d" % [bt.aliado.f.carga, bt.aliado.f.carga_max])
		elif cd > 0.05 and b["tipo"] == "hab":
			_mostrar_nome("Habilidade recarregando")
		bt.acao_mirada(b["tipo"], b["i"], dir)
	queue_redraw()


func _rebate(b: Dictionary) -> bool:
	return b["tipo"] == "hab" and bt.golpe_do_botao(b["tipo"], b["i"]).get("campo") == "rebate"


func _nome_golpe(b: Dictionary) -> String:
	if b["tipo"] == "basico":
		return "Ataque"
	var g: Dictionary = bt.golpe_do_botao(b["tipo"], b["i"])
	return ("★ " if b["tipo"] == "especial" else "") + String(g.get("nome", b["rot"]))


func _mostrar_nome(t: String) -> void:
	_nome = t
	_nome_t = 0.9


func destacar(chave: String) -> void:
	for b in _botoes:
		if b["tipo"] == "hab" and bt.chave_do_botao(b["tipo"], b["i"]) == chave:
			_pisca[b] = 1.2


func _process(dt: float) -> void:
	if _nome_t > 0.0 and _mira.is_empty():
		_nome_t -= dt
	for b in _pisca.keys():
		_pisca[b] -= dt
		if _pisca[b] <= 0.0:
			_pisca.erase(b)
	visible = bt != null and bt.ativa and not bt._fim
	queue_redraw()


# ---------------------------------------------------------------- desenho
func _draw() -> void:
	if bt == null:
		return
	var f := get_theme_default_font()
	for b in _botoes:
		_desenhar_botao(f, b)
	if not _mira.is_empty():
		var c: Vector2 = _mira["b"]["c"]
		var d: Vector2 = _mira["pos"] - c
		var cancela: bool = _mira["saiu"] and d.length() <= ZONA_CANCELA
		var lim := d.limit_length(ARRASTO_MAX)
		draw_circle(c, ARRASTO_MAX, Color(HudFW.ESQUIVA, 0.08))
		draw_arc(c, ARRASTO_MAX, 0, TAU, 64, Color(HudFW.FILETE, 0.7), 2.0, true)
		draw_line(c, c + lim, Color(HudFW.CREME, 0.8), 4.0)
		draw_circle(c + lim, 22.0, HudFW.TINTA)
		draw_circle(c + lim, 19.0, HudFW.PERIGO if cancela else HudFW.FOCO)
	if _nome_t > 0.0 or not _mira.is_empty():
		_desenhar_nome(f)


func _desenhar_nome(f: Font) -> void:
	var a := 1.0 if not _mira.is_empty() else clampf(_nome_t / 0.3, 0, 1)
	var txt := _nome
	var sub := ""
	if not _mira.is_empty():
		txt = _nome_golpe(_mira["b"])
		var d2: Vector2 = _mira["pos"] - _mira["b"]["c"]
		if _mira["saiu"] and d2.length() <= ZONA_CANCELA:
			sub = "Solte aqui para cancelar"
		elif _mira["dir"] == Vector2.ZERO:
			sub = "Arraste para mirar · solte para lançar no inimigo"
		else:
			sub = "Solte para lançar · volte ao botão para cancelar"
	var tam := 28
	var w1 := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	var w2 := f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var lc := maxf(w1, w2)
	var cx := size.x / 2.0
	var y := 150.0
	var caixa := Rect2(Vector2(cx - lc / 2.0 - 20, y - tam - 4), Vector2(lc + 40, tam + 16 + (22.0 if sub != "" else 0.0)))
	var st := HudFW.painel(Vector4(10, 10, 10, 10))
	st.bg_color = Color(HudFW.PAINEL, 0.94 * a)
	st.border_color = Color(HudFW.TINTA, a)
	draw_style_box(st, caixa)
	HudFW.filete(self, caixa, 10, Color(HudFW.FILETE, a))
	HudFW.texto(self, f, Vector2(cx, y), txt, tam, Color(HudFW.CREME, a))
	if sub != "":
		HudFW.texto(self, f, Vector2(cx, y + 22), sub, 14, Color(HudFW.SUAVE, a), false)


func _desenhar_botao(f: Font, b: Dictionary) -> void:
	var c: Vector2 = b["c"]
	var r: float = b["r"]
	var tipo: String = b["tipo"]
	var fundo := HudFW.PAINEL
	var aro := HudFW.FILETE
	var cor_ic := HudFW.CREME
	var pronto := true
	var frac := 0.0
	var txt_cd := ""
	match tipo:
		"basico", "hab":
			var cd: float = bt.aliado.cds.get(bt.chave_do_botao(tipo, b["i"]), 0.0)
			var total := float(bt.c("recarga_basico_s", 0.45)) if tipo == "basico" else float(bt.c("recarga_habilidade_s", 3.0))
			if cd > 0.05:
				pronto = false
				frac = clampf(cd / maxf(0.01, total), 0, 1)
				if tipo == "hab":
					txt_cd = String.num(cd, 1).replace(".", ",") + " s"
			var custo := float(bt.c("custo_basico", 8)) if tipo == "basico" else float(bt.c("custo_habilidade", 18))
			if bt.aliado.est < custo:
				aro = HudFW.PERIGO
		"especial":
			pronto = bt.aliado.f.carga >= bt.aliado.f.carga_max
			fundo = HudFW.SUPERFICIE
			cor_ic = HudFW.CARGA
		"esquiva":
			fundo = Color("1c4a4e")
			aro = HudFW.ESQUIVA
	var continuacao: bool = tipo in ["basico", "hab", "especial"] and bt.golpe_em_continuacao(tipo, b["i"])
	if continuacao:  # golpe em sequência: pronto para continuar
		pronto = true
		frac = 0.0
		txt_cd = ""
		aro = HudFW.CARGA
	var press: bool = _pisca.has(b) or (not _mira.is_empty() and _mira["b"] == b)
	if press:
		fundo = HudFW.PRESSIONADO
	if not pronto and tipo == "hab":
		fundo = HudFW.DESATIVADO
		cor_ic = HudFW.SUAVE
	var dy := 2.0 if press else 0.0
	if tipo == "especial":
		_desenhar_especial(c + Vector2(0, dy), r, fundo, aro, press)
	else:
		HudFW.circulo_acao(self, c, r, fundo, aro, press)
	var cc := c + Vector2(0, dy)
	if frac > 0.0 and tipo == "hab":
		draw_arc(cc, r + 1.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 48, HudFW.CARGA, 3.0, true)
	elif frac > 0.0 and tipo == "basico":
		draw_arc(cc, r - 6.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 48, Color(HudFW.CARGA, 0.7), 3.0, true)
	if tipo == "esquiva":
		var fe := clampf(bt.aliado.est / maxf(1.0, bt.aliado.est_max), 0, 1)
		draw_arc(cc, r - 7.0, PI * 0.5 + 0.35, PI * 0.5 + 0.35 + (TAU - 0.7) * fe, 48, Color(HudFW.ESQUIVA, 0.9), 3.0, true)
	if tipo == "especial":
		var fr := clampf(float(bt.aliado.f.carga) / maxf(1.0, bt.aliado.f.carga_max), 0, 1)
		if fr > 0.0 and not pronto:
			draw_arc(cc, r + 3.0, -PI / 2.0, -PI / 2.0 + TAU * fr, 48, HudFW.CARGA, 3.0, true)
	# ícone e textos
	var tam_ic: float = {"basico": 42.0, "esquiva": 33.0, "especial": 44.0}.get(tipo, 34.0)
	var oy := -9.0 if tipo in ["basico", "esquiva", "aparar"] else (-4.0 if (txt_cd != "" or tipo == "especial") else 0.0)
	HudFW.desenhar_icone(self, b["ic"], cc + Vector2(0, oy), tam_ic, Color(cor_ic, 0.64 if (not pronto and tipo == "hab") else 1.0))
	if tipo == "basico":
		HudFW.texto(self, f, cc + Vector2(0, 30), "Ataque", 15)
	elif tipo == "esquiva":
		HudFW.texto(self, f, cc + Vector2(0, 26), "Esquiva", 14)
	elif tipo == "aparar":
		HudFW.texto(self, f, cc + Vector2(0, 20), "Aparar", 12)
	elif continuacao:
		HudFW.texto(self, f, cc + Vector2(0, r - 8), "↻", 14, HudFW.CARGA)
	elif txt_cd != "":
		HudFW.texto(self, f, cc + Vector2(0, r - 8), txt_cd, 11, HudFW.CARGA)
	elif tipo == "especial" and not pronto:
		HudFW.texto(self, f, cc + Vector2(0, r - 8), "%d/%d" % [bt.aliado.f.carga, bt.aliado.f.carga_max], 11, HudFW.CARGA)
	if tipo in ["hab", "especial"]:
		var linhas := _quebrar(f, b["rot"], 82.0, 12)
		for k in linhas.size():
			HudFW.texto(self, f, Vector2(c.x, c.y + r + 17 + k * 14), linhas[k], 12)
		if not Game.toque():
			var tecla: String = str(b["i"] + 1) if tipo == "hab" else "Q"
			HudFW.texto(self, f, c + Vector2(r * 0.72, -r * 0.62), tecla, 11, HudFW.SUAVE)
	elif not Game.toque():
		HudFW.texto(self, f, c + Vector2(r * 0.7, -r * 0.6), "J" if tipo == "basico" else ("Shift" if tipo == "aparar" else "K"), 11, HudFW.SUAVE)


## Especial: quadrado de cantos assimétricos como na referência.
func _desenhar_especial(c: Vector2, r: float, fundo: Color, aro: Color, press: bool) -> void:
	var rect := Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
	var s := StyleBoxFlat.new()
	s.bg_color = fundo
	s.border_color = HudFW.TINTA
	s.set_border_width_all(2)
	s.corner_radius_top_left = 15
	s.corner_radius_bottom_right = 15
	s.corner_radius_top_right = 5
	s.corner_radius_bottom_left = 5
	if not press:
		s.shadow_color = HudFW.SOMBRA
		s.shadow_offset = Vector2(0, 3)
		s.shadow_size = 1
	draw_style_box(s, rect)
	var s2 := StyleBoxFlat.new()
	s2.draw_center = false
	s2.border_color = aro
	s2.set_border_width_all(1)
	s2.corner_radius_top_left = 13
	s2.corner_radius_bottom_right = 13
	s2.corner_radius_top_right = 3
	s2.corner_radius_bottom_left = 3
	draw_style_box(s2, rect.grow(-2))


func _quebrar(f: Font, t: String, larg: float, tam: int) -> Array:
	var linhas: Array = []
	var atual := ""
	for p in t.split(" "):
		var teste := p if atual == "" else atual + " " + p
		if atual != "" and f.get_string_size(teste, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x > larg:
			linhas.append(atual)
			atual = p
		else:
			atual = teste
	if atual != "":
		linhas.append(atual)
	return linhas.slice(0, 2)
