class_name HudToqueBatalha
extends Control
## HUD de batalha para celular (toque, vários dedos ao mesmo tempo).
## - Botão grande de ATAQUE (toque = mira automática no inimigo; arrastar = mira manual).
## - Habilidades e especial em arco: segure o botão e arraste para mirar; solte para lançar.
##   Voltar o dedo para cima do botão cancela. Enquanto mira, o nome do golpe aparece no meio da tela
##   e a área do golpe é desenhada no chão.
## - Botão de ESQUIVA (a direção vem do joystick; sem joystick, para trás).
## - Itens e Fugir pequenos no alto à direita.
## O layout é calculado a partir do tamanho visível da tela e da área segura (entalhe), então se
## adapta a telas mais largas ou mais altas.

const ZONA_CANCELA := 30.0   # px: dedo de volta no botão = cancelar
const ARRASTO_MAX := 120.0   # px: alcance visual do pino de mira

var bt  # BatalhaCampo
var _botoes: Array = []      # [{tipo, i, c, r, rot}]
var _mira := {}              # {dedo, b, pos, saiu, dir}
var _pisca := {}             # botão -> tempo do brilho de toque
var _nome := ""              # nome do golpe no meio da tela
var _nome_t := 0.0
var _escala := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_montar)
	_montar()


func _tela() -> Vector2:
	return get_viewport_rect().size


## Margens da área segura (entalhe/bordas arredondadas), em coordenadas da tela do jogo.
func _seguro() -> Rect2:
	var t := _tela()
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


func _montar() -> void:
	size = _tela()
	var s := _seguro()
	_escala = clampf(minf(s.size.x / 1280.0, s.size.y / 720.0), 0.8, 1.4)
	var e := _escala
	var D := s.end - Vector2(16, 12) * e     # canto inferior direito útil
	var C := D - Vector2(150, 128) * e        # centro do botão de ataque
	_botoes.clear()
	_botoes.append({"tipo": "basico", "i": 0, "c": C, "r": 76.0 * e, "rot": "ATAQUE"})
	var habs: Array = bt.aliado.f.habilidades()
	var angs := [180.0, 225.0, 270.0]
	for i in mini(3, habs.size()):
		var a := deg_to_rad(angs[i])
		_botoes.append({"tipo": "hab", "i": i, "c": C + Vector2(cos(a), sin(a)) * 168.0 * e, "r": 48.0 * e, "rot": String(habs[i]["nome"])})
	_botoes.append({"tipo": "especial", "i": 0, "c": C + Vector2(108, -160) * e, "r": 50.0 * e, "rot": String(bt.aliado.f.especial()["nome"])})
	_botoes.append({"tipo": "esquiva", "i": 0, "c": C + Vector2(-120, 92) * e, "r": 48.0 * e, "rot": "ESQUIVA"})
	var topo := Vector2(s.end.x - 52 * e, s.position.y + 172 * e)
	_botoes.append({"tipo": "carta", "i": 0, "c": topo - Vector2(0, 10) * e, "r": 36.0 * e, "rot": "Carta"})
	_botoes.append({"tipo": "itens", "i": 0, "c": topo + Vector2(0, 72) * e, "r": 32.0 * e, "rot": "Itens"})
	_botoes.append({"tipo": "fugir", "i": 0, "c": topo + Vector2(0, 146) * e, "r": 30.0 * e, "rot": "Fugir"})
	queue_redraw()


## Recria os botões (troca de Faun na luta de chefe muda as habilidades).
func reconstruir() -> void:
	_mira = {}
	if bt:
		bt.mirando = {}
	_montar()


func _botao_em(p: Vector2) -> Dictionary:
	for b in _botoes:
		if p.distance_to(b["c"]) <= b["r"] + 10.0 * _escala:
			return b
	return {}


func _input(e: InputEvent) -> void:
	if bt == null or not bt.ativa or bt._fim or not visible:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			var b := _botao_em(e.position)
			if b.is_empty():
				return
			_pisca[b] = 0.25
			match b["tipo"]:
				"basico", "hab", "especial":
					if _mira.is_empty():
						_mira = {"dedo": e.index, "b": b, "pos": e.position, "saiu": false, "dir": Vector2.ZERO}
						bt.mirando = {"tipo": b["tipo"], "i": b["i"], "dir": Vector2.ZERO}
						if _rebate(b):
							bt.acao("hab", b["i"])
						_mostrar_nome(_nome_golpe(b))
				"esquiva":
					bt.acao("esquiva")
				"itens":
					bt.acao("itens")
				"carta":
					bt.acao("carta")
				"fugir":
					bt.acao("fugir")
			get_viewport().set_input_as_handled()
			queue_redraw()
		elif not _mira.is_empty() and e.index == _mira["dedo"]:
			_soltar(e.position)
			get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag and not _mira.is_empty() and e.index == _mira["dedo"]:
		_arrastar(e.position)
		get_viewport().set_input_as_handled()


func _arrastar(p: Vector2) -> void:
	_mira["pos"] = p
	var d: Vector2 = p - _mira["b"]["c"]
	if d.length() > ZONA_CANCELA * _escala:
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
	var cancelou: bool = _mira["saiu"] and d.length() <= ZONA_CANCELA * _escala
	var dir: Vector2 = _mira["dir"] if d.length() > ZONA_CANCELA * _escala else Vector2.ZERO
	_mira = {}
	bt.mirando = {}
	if _rebate(b):
		bt.mira_toque = dir
		bt._soltar_rebate()
		bt.mira_toque = Vector2.ZERO
	elif cancelou:
		_mostrar_nome("Cancelado")
	else:
		bt.acao_mirada(b["tipo"], b["i"], dir)
	queue_redraw()


func _rebate(b: Dictionary) -> bool:
	return bt.golpe_do_botao(b["tipo"], b["i"]).get("campo") == "rebate"


func _nome_golpe(b: Dictionary) -> String:
	if b["tipo"] == "basico":
		return "Ataque básico"
	var g: Dictionary = bt.golpe_do_botao(b["tipo"], b["i"])
	return ("★ " if b["tipo"] == "especial" else "") + String(g.get("nome", b["rot"]))


func _mostrar_nome(t: String) -> void:
	_nome = t
	_nome_t = 0.9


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
	var cor_elem: Color = bt._cor_elem(bt.aliado)
	for b in _botoes:
		_desenhar_botao(f, b, cor_elem)
	# mira: linha do botão até o dedo
	if not _mira.is_empty():
		var c: Vector2 = _mira["b"]["c"]
		var d: Vector2 = _mira["pos"] - c
		var cancela: bool = _mira["saiu"] and d.length() <= ZONA_CANCELA * _escala
		var lim := d.limit_length(ARRASTO_MAX * _escala)
		draw_circle(c, ARRASTO_MAX * _escala, Color(0.3, 0.85, 1.0, 0.10))
		draw_arc(c, ARRASTO_MAX * _escala, 0, TAU, 48, Color(0.3, 0.85, 1.0, 0.45), 2.0)
		draw_line(c, c + lim, Color(1, 1, 1, 0.7), 4.0)
		draw_circle(c + lim, 26.0 * _escala, Color(1, 0.35, 0.35, 0.9) if cancela else Color(0.85, 0.97, 1.0, 0.92))
	# nome do golpe no meio da tela
	if _nome_t > 0.0 or not _mira.is_empty():
		var t := _tela()
		var a := 1.0 if not _mira.is_empty() else clampf(_nome_t / 0.3, 0, 1)
		var txt := _nome
		var sub := ""
		if not _mira.is_empty():
			txt = _nome_golpe(_mira["b"])
			var d2: Vector2 = _mira["pos"] - _mira["b"]["c"]
			if _mira["saiu"] and d2.length() <= ZONA_CANCELA * _escala:
				sub = "Solte aqui para CANCELAR"
			elif _mira["dir"] == Vector2.ZERO:
				sub = "Arraste para mirar · solte para lançar no inimigo"
			else:
				sub = "Solte para lançar · volte ao botão para cancelar"
		var tam := int(34 * _escala)
		var y := _seguro().position.y + t.y * 0.06 + tam
		var w1 := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
		var ws := f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, int(17 * _escala)).x if sub != "" else 0.0
		var lc := maxf(w1, ws)
		var caixa := Rect2(Vector2(t.x / 2.0 - lc / 2.0 - 24, y - tam - 6), Vector2(lc + 48, tam + 20 + (28 * _escala if sub != "" else 0.0)))
		draw_style_box(UIKit.estilo(Color(0.03, 0.06, 0.12, 0.72 * a), Color(cor_elem, 0.9 * a), 16, 3), caixa)
		draw_string_outline(f, Vector2(t.x / 2.0 - w1 / 2.0, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 8, Color(0, 0, 0, 0.8 * a))
		draw_string(f, Vector2(t.x / 2.0 - w1 / 2.0, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color(1, 0.93, 0.62, a))
		if sub != "":
			var ts := int(17 * _escala)
			var w2 := f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
			draw_string(f, Vector2(t.x / 2.0 - w2 / 2.0, y + 30 * _escala), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, Color(0.85, 0.92, 1.0, a))


func _desenhar_botao(f: Font, b: Dictionary, cor_elem: Color) -> void:
	var c: Vector2 = b["c"]
	var r: float = b["r"]
	var tipo: String = b["tipo"]
	var borda := cor_elem
	var fundo := Color(0.04, 0.08, 0.16, 0.78)
	var pronto := true
	var frac := 0.0      # parte em recarga (0 = pronto)
	var txt_cd := ""
	match tipo:
		"basico", "hab":
			var cd: float = bt.aliado.cds.get(bt.chave_do_botao(tipo, b["i"]), 0.0)
			var total := float(bt.c("recarga_basico_s", 0.45)) if tipo == "basico" else float(bt.c("recarga_habilidade_s", 3.0))
			if cd > 0.05:
				pronto = false
				frac = clampf(cd / maxf(0.01, total), 0, 1)
				txt_cd = "%.1f" % cd if tipo == "hab" else ""
			var custo := float(bt.c("custo_basico", 8)) if tipo == "basico" else float(bt.c("custo_habilidade", 18))
			if bt.aliado.est < custo:
				borda = Color("ffb347")
		"especial":
			borda = UIKit.DOURADO
			pronto = bt.aliado.f.carga >= bt.aliado.f.carga_max
		"esquiva":
			borda = Color("8ff0ff")
			if bt.aliado.est < float(bt.c("custo_esquiva", 25)):
				borda = Color("ffb347")
		"itens":
			borda = Color("9fe39b")
		"carta":
			borda = UIKit.DOURADO
		"fugir":
			borda = Color("ff8d8d")
	var continuacao: bool = bt.golpe_em_continuacao(tipo, b["i"])
	if continuacao:
		pronto = true
		frac = 0.0
		borda = UIKit.DOURADO
	if _pisca.has(b) or (not _mira.is_empty() and _mira["b"] == b):
		fundo = Color(borda.r * 0.45, borda.g * 0.45, borda.b * 0.45, 0.92)
	draw_circle(c, r, fundo)
	if frac > 0.0:  # fatia escura da recarga
		var pts := PackedVector2Array([c])
		var n := 32
		for k in n + 1:
			var a := -PI / 2.0 + TAU * frac * float(k) / n
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, Color(0, 0, 0, 0.55))
	draw_arc(c, r, 0, TAU, 48, Color(borda, 1.0 if pronto else 0.45), 4.0 * _escala)
	if tipo == "especial":
		var fr := clampf(float(bt.aliado.f.carga) / maxf(1.0, bt.aliado.f.carga_max), 0, 1)
		draw_arc(c, r + 6 * _escala, -PI / 2.0, -PI / 2.0 + TAU * fr, 48, Color(UIKit.DOURADO, 0.95), 5.0 * _escala)
	# rótulo
	var a_txt := 1.0 if pronto else 0.55
	if tipo == "basico":
		_texto_centro(f, c + Vector2(0, -6) * _escala, "⚔", int(36 * _escala), Color(1, 1, 1, a_txt))
		_texto_centro(f, c + Vector2(0, 30) * _escala, "ATAQUE", int(17 * _escala), Color(1, 1, 1, a_txt))
	elif tipo == "esquiva":
		_texto_centro(f, c + Vector2(0, -4) * _escala, "»", int(30 * _escala), Color(1, 1, 1, a_txt))
		_texto_centro(f, c + Vector2(0, 22) * _escala, "ESQUIVA", int(13 * _escala), Color(1, 1, 1, a_txt))
	elif tipo == "carta":
		var tx := GameData.tex("res://assets/itens/carta_azul.png")
		if tx:
			var tam := Vector2(r * 0.9, r * 1.24)
			draw_texture_rect(tx, Rect2(c - tam / 2.0 - Vector2(0, 6 * _escala), tam), false)
		_texto_centro(f, c + Vector2(0, r * 0.78), "%d" % Game.total_cartas(), int(13 * _escala), Color.WHITE)
	elif tipo == "itens" or tipo == "fugir":
		_texto_centro(f, c + Vector2(0, 6) * _escala, b["rot"], int(14 * _escala), Color(1, 1, 1, 0.85))
	else:
		var nome: String = b["rot"]
		var linhas := _quebrar(f, nome, r * 1.7, int(13 * _escala))
		var y0 := c.y - (linhas.size() - 1) * 8.0 * _escala + 4 * _escala
		if tipo == "especial":
			_texto_centro(f, c + Vector2(0, -r * 0.42), "★", int(18 * _escala), Color(UIKit.DOURADO, a_txt))
			y0 += 8 * _escala
		for k in linhas.size():
			_texto_centro(f, Vector2(c.x, y0 + k * 16.0 * _escala), linhas[k], int(13 * _escala), Color(1, 1, 1, a_txt))
		if continuacao:
			_texto_centro(f, c + Vector2(0, r * 0.62), "↻", int(16 * _escala), UIKit.DOURADO)
		elif txt_cd != "":
			_texto_centro(f, c + Vector2(0, r * 0.62), txt_cd + "s", int(14 * _escala), Color("ffe9a8"))
		elif tipo == "especial" and not pronto:
			_texto_centro(f, c + Vector2(0, r * 0.66), "%d/%d" % [bt.aliado.f.carga, bt.aliado.f.carga_max], int(13 * _escala), Color("c9a7ff"))


func _texto_centro(f: Font, p: Vector2, t: String, tam: int, cor: Color) -> void:
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	draw_string_outline(f, Vector2(p.x - w / 2.0, p.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 4, Color(0, 0, 0, 0.85 * cor.a))
	draw_string(f, Vector2(p.x - w / 2.0, p.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, cor)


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
	return linhas.slice(0, 3)


## Destaca um botão (ex.: habilidade que recebeu o Fragmento Energizado).
func destacar(chave: String) -> void:
	for b in _botoes:
		if bt.chave_do_botao(b["tipo"], b["i"]) == chave and b["tipo"] == "hab":
			_pisca[b] = 1.2
