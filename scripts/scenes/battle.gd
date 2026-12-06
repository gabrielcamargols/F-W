extends Control
## Primeira batalha e primeira captura.

var eng := BattleEngine.new()
var b: Dictionary
var arena: Node2D
var spr_aliado: Actor
var spr_selvagem: Actor
var explorador_spr: Actor
var hud := {}            # "aliado"/"selvagem" -> {painel, vida, barra, atq, def, carga, estados, ...}
var cartas: Array = []   # PanelContainers dos 4 comandos
var foco := 0
var _det_nome: Label
var _det_texto: RichTextLabel
var _det_painel: PanelContainer
var _turno_lbl: RichTextLabel
var _btn_capturar: Button
var _btn_hist: Button
var _btn_fp: Button
var _hist_painel: PanelContainer
var _hist_txt: RichTextLabel
var _barra_cmd: Control
var _ocupado := true
var _capturando := false
var _fim := false
var _tutorial_aberto := false
var _liberado_ms := 0
var _btn_fugir: Button
var vfx: BattleVFX

const POS_ALIADO := Vector2(360, 470)
const POS_SELVAGEM := Vector2(925, 455)


func _ready() -> void:
	b = GameData.bioma(Game.bioma_id)
	eng.setup(Game.inicial_id, Game.selvagem_id, b, GameData.fauns, GameData.config, -1, Game.nivel_de(Game.inicial_id), Game.selvagem_nivel)
	var fundo_bat: String = b.get("fundo_batalha", b["fundo"])
	var bg := UIKit.imagem(GameData.tex(fundo_bat), Vector2(1280, 720), true)
	add_child(bg)
	arena = Node2D.new()
	add_child(arena)
	# sombras suaves sob os Fauns
	for p in [POS_ALIADO, POS_SELVAGEM]:
		var el := Polygon2D.new()
		var pts := PackedVector2Array()
		for i in 28:
			var a := TAU * i / 28.0
			pts.append(p + Vector2(cos(a) * 85, sin(a) * 15))
		el.polygon = pts
		el.color = Color(0.1, 0.05, 0.02, 0.38)
		arena.add_child(el)
	var base_b := float(GameData.cfg("batalha_altura_base", 165))
	var max_b := float(GameData.cfg("batalha_altura_max", 330))
	var est_sel := ""
	var arte_sel: String = eng.selvagem.data["arte"]
	# forma pelo nível (usa a arte da ascensão quando existir)
	var est_ali := ""
	var arte_ali: String = eng.aliado.data["arte"]
	for s in eng.aliado.data.get("estagios", []):
		if s["estagio"] == Progressao.forma(eng.aliado.nivel):
			est_ali = s["estagio"]
			arte_ali = s["arte"]
	for s in eng.selvagem.data.get("estagios", []):
		if s["estagio"] == Progressao.forma(eng.selvagem.nivel):
			est_sel = s["estagio"]
			arte_sel = s["arte"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--previa-estagio="):  # prévia visual de jovem/adulto (só aparência)
			est_sel = a.split("=")[1]
			for s in eng.selvagem.data.get("estagios", []):
				if s["estagio"] == est_sel:
					arte_sel = s["arte"]
	var alt_sel := GameData.altura_faun(eng.selvagem.id, base_b, est_sel, max_b)
	var alt_ali := GameData.altura_faun(eng.aliado.id, base_b, est_ali, max_b)
	spr_selvagem = Actor.new()
	spr_selvagem.largura_max = alt_sel * 1.45
	spr_selvagem.espelhar_base = GameData.olha_esquerda(eng.selvagem.id, est_sel)
	spr_selvagem.setup(GameData.tex(arte_sel), alt_sel)
	spr_selvagem.olhar(-1)  # encara o parceiro (à esquerda)
	spr_selvagem.position = POS_SELVAGEM
	arena.add_child(spr_selvagem)
	spr_aliado = Actor.new()
	spr_aliado.largura_max = alt_ali * 1.45
	spr_aliado.espelhar_base = GameData.olha_esquerda(eng.aliado.id, est_ali)
	spr_aliado.setup(GameData.tex(arte_ali), alt_ali)
	spr_aliado.olhar(1)  # encara o selvagem (à direita)
	spr_aliado.position = POS_ALIADO
	arena.add_child(spr_aliado)
	# arte desenhada de frente: vira 3/4 na direção do oponente
	_virar_se_de_frente(spr_aliado, eng.aliado.id, est_ali)
	_virar_se_de_frente(spr_selvagem, eng.selvagem.id, est_sel)
	spr_aliado.sombra.visible = false
	spr_selvagem.sombra.visible = false

	vfx = BattleVFX.new()
	vfx.name = "VFX"
	vfx.arena = arena
	add_child(vfx)
	hud["aliado"] = _painel_faun(eng.aliado, false)
	hud["selvagem"] = _painel_faun(eng.selvagem, true)
	var tp := PanelContainer.new()
	tp.add_theme_stylebox_override("panel", UIKit.inclinado(Color(0.11, 0.12, 0.14, 0.94), UIKit.DOURADO, 3))
	tp.position = Vector2(462, 20)
	tp.custom_minimum_size = Vector2(356, 70)
	add_child(tp)
	_turno_lbl = UIKit.rich("", 24)
	_turno_lbl.custom_minimum_size = Vector2(330, 0)
	tp.add_child(_turno_lbl)
	_montar_comandos()
	_montar_historico()
	_atualizar_hud()
	_focar(0)
	_iniciar()


# ---------------- HUD (mockup de batalha) ----------------
func _painel_faun(f: Fighter, direita: bool) -> Dictionary:
	var cor: Color = GameData.elemento(f.elemento)["cor"]
	var x0 := 846.0 if direita else 15.0
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.inclinado(Color(0.11, 0.12, 0.14, 0.93), cor, 4))
	p.position = Vector2(x0, 32)
	p.custom_minimum_size = Vector2(420, 112)
	add_child(p)
	var v := UIKit.vbox(6)
	p.add_child(v)
	var espaco := Control.new()
	espaco.custom_minimum_size = Vector2(0, 14)
	v.add_child(espaco)
	# barra de Vida larga com o número dentro
	var barra := ProgressBar.new()
	barra.show_percentage = false
	barra.custom_minimum_size = Vector2(380, 30)
	var bgb := StyleBoxFlat.new()
	bgb.bg_color = Color(0.05, 0.06, 0.07)
	bgb.set_corner_radius_all(8)
	bgb.set_border_width_all(2)
	bgb.border_color = Color(0, 0, 0, 0.6)
	barra.add_theme_stylebox_override("background", bgb)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("2fd04a")
	fill.set_corner_radius_all(8)
	barra.add_theme_stylebox_override("fill", fill)
	barra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(barra)
	var vida := UIKit.label("", 22, Color.WHITE, true)
	vida.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vida.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vida.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	barra.add_child(vida)
	var linha := UIKit.hbox(10)
	linha.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(linha)
	var atq := _stat_box(linha)
	linha.add_child(_separador())
	var def := _stat_box(linha)
	linha.add_child(_separador())
	var carga := _stat_box(linha)
	var est := UIKit.rich("", 13)
	est.custom_minimum_size = Vector2(380, 0)
	v.add_child(est)
	# aba do nome na cor do elemento
	var aba := PanelContainer.new()
	var sa := UIKit.inclinado(cor, cor.darkened(0.25), 0)
	sa.content_margin_top = 2
	sa.content_margin_bottom = 2
	aba.add_theme_stylebox_override("panel", sa)
	aba.position = Vector2(x0 + 12.0, 8)
	add_child(aba)
	var h := UIKit.hbox(6)
	aba.add_child(h)
	h.add_child(UIKit.imagem(GameData.tex(GameData.elemento(f.elemento)["icone"]), Vector2(26, 26)))
	var n := UIKit.label(f.nome, 26, Color("111418"))
	n.add_theme_constant_override("outline_size", 0)
	h.add_child(n)
	var nv := UIKit.label("Nv %d" % f.nivel, 20, Color("111418"))
	nv.add_theme_constant_override("outline_size", 0)
	nv.name = "Nivel"
	h.add_child(nv)
	return {"painel": p, "barra": barra, "vida": vida, "atq": atq, "def": def, "carga": carga, "estados": est, "aba": aba}


func _separador() -> Control:
	var s := ColorRect.new()
	s.color = Color(1, 1, 1, 0.35)
	s.custom_minimum_size = Vector2(2, 24)
	return s


func _stat_box(pai: Control) -> RichTextLabel:
	var pc := PanelContainer.new()
	var st := StyleBoxEmpty.new()
	pc.add_theme_stylebox_override("panel", st)
	pai.add_child(pc)
	var r := UIKit.rich("", 19)
	r.autowrap_mode = TextServer.AUTOWRAP_OFF
	pc.add_child(r)
	return r


func _pilula(v: int) -> String:
	return " [bgcolor=#24461c][color=#c8f05a][font_size=14] +%d bioma [/font_size][/color][/bgcolor]" % v if v > 0 else ""


func _atualizar_hud() -> void:
	for lado in ["aliado", "selvagem"]:
		var f := eng.lutador(lado)
		var h: Dictionary = hud[lado]
		var bar: ProgressBar = h["barra"]
		bar.max_value = f.vida_max
		bar.value = f.vida
		var fill: StyleBoxFlat = bar.get_theme_stylebox("fill")
		fill.bg_color = Color("2fd04a") if f.vida * 2 > f.vida_max else (Color("f2c230") if f.vida * 4 > f.vida_max else Color("e5483a"))
		var vb := int(f.bonus.get("vida", 0))
		h["vida"].text = "%d/%d%s" % [f.vida, f.vida_max, "  (+%d bioma)" % vb if vb > 0 else ""]
		h["atq"].text = "[color=#cfd6e0]ATQ[/color] [b]%d[/b]%s" % [f.ataque_atual(), _pilula(int(f.bonus.get("ataque", 0)))]
		h["def"].text = "[color=#cfd6e0]DEF[/color] [b]%d[/b]%s" % [f.defesa(), _pilula(int(f.bonus.get("defesa", 0)))]
		var cheia := f.carga >= f.carga_max
		h["carga"].text = "[color=#cfd6e0]Carga[/color] [b]%s%d/%d%s[/b]" % ["[color=#f2c230]" if cheia else "", f.carga, f.carga_max, "[/color]" if cheia else ""]
		var est := f.estados_texto()
		h["estados"].text = "[center][color=#a9b8d6]%s[/color][/center]" % " · ".join(est)
		h["estados"].visible = not est.is_empty()
	if _fim:
		_turno_lbl.text = "[center][b]Fim do confronto[/b][/center]"
	elif eng.turno_lado == "aliado":
		_turno_lbl.text = "[center][b]Turno %d · [color=#f2c230]Sua vez[/color][/b]\n[font_size=20]%d %s[/font_size][/center]" % [eng.numero_turno, eng.acoes_restantes, "ação" if eng.acoes_restantes == 1 else "ações"]
	else:
		_turno_lbl.text = "[center][b]Turno %d · [color=#ff8d8d]Vez do selvagem[/color][/b]\n[font_size=20]%d %s[/font_size][/center]" % [eng.numero_turno, eng.acoes_restantes, "ação" if eng.acoes_restantes == 1 else "ações"]
	_atualizar_cartas()


# ---------------- Comandos ----------------
const CMD_X := [20.0, 230.0, 440.0, 650.0]
const CMD_W := [190.0, 190.0, 190.0, 236.0]


func _montar_comandos() -> void:
	_barra_cmd = Control.new()
	_barra_cmd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_barra_cmd)
	# faixa de informação: Nome | efeito | +1 carga
	_det_painel = PanelContainer.new()
	_det_painel.add_theme_stylebox_override("panel", UIKit.inclinado(Color(0.11, 0.12, 0.14, 0.93), Color(0.5, 0.53, 0.58), 2))
	_det_painel.position = Vector2(19, 542)
	_det_painel.custom_minimum_size = Vector2(1242, 46)
	_det_painel.size = Vector2(1242, 46)
	_det_painel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_det_painel)
	var dh := UIKit.hbox(14)
	_det_painel.add_child(dh)
	_det_nome = UIKit.label("", 22, Color("33d6f0"))
	_det_nome.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dh.add_child(_det_nome)
	_det_texto = UIKit.rich("", 18)
	_det_texto.custom_minimum_size = Vector2(1000, 0)
	_det_texto.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dh.add_child(_det_texto)
	_det_painel.resized.connect(_ajustar_info)

	var cmds := eng.comandos_aliado()
	for i in cmds.size():
		var c := PanelContainer.new()
		c.position = Vector2(CMD_X[i], 606)
		c.custom_minimum_size = Vector2(CMD_W[i], 88)
		c.size = Vector2(CMD_W[i], 88)
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		c.name = "Cmd%d" % i
		_barra_cmd.add_child(c)
		var esp: bool = cmds[i].get("especial", false)
		var h := UIKit.hbox(8)
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		c.add_child(h)
		if esp:
			var cad := Control.new()
			cad.name = "Cadeado"
			cad.custom_minimum_size = Vector2(26, 32)
			cad.draw.connect(_desenhar_cadeado.bind(cad))
			h.add_child(cad)
		var n := UIKit.label(cmds[i]["nome"], 22, Color.WHITE)
		n.name = "Nome"
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		n.custom_minimum_size = Vector2(CMD_W[i] - (100 if esp else 34), 0)
		h.add_child(n)
		if esp:
			var cg := UIKit.label("", 18, Color("c9a7ff"))
			cg.custom_minimum_size = Vector2(36, 0)
			cg.name = "Carga"
			cg.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			cg.size_flags_vertical = Control.SIZE_SHRINK_END
			h.add_child(cg)
		c.mouse_entered.connect(func(): if not _ocupado and not Game.toque(): _focar(i))
		c.gui_input.connect(_clique_carta.bind(i))
		UIKit.ignorar_filhos(c)
		cartas.append(c)

	var explorando := Game.modo_exploracao()
	_btn_capturar = _botao_inclinado("Convidar", 22, Vector2(904, 606), Vector2(166, 88))
	_btn_capturar.name = "Capturar"
	_btn_capturar.pressed.connect(_capturar)
	_btn_capturar.mouse_entered.connect(_explicar_captura)
	var alt_b := 27.0 if explorando else 40.0
	var passo := 31.0 if explorando else 47.0
	_btn_hist = _botao_inclinado("Histórico", 17 if not explorando else 15, Vector2(1088, 606), Vector2(172, alt_b))
	_btn_hist.pressed.connect(_alternar_hist)
	_btn_fp = _botao_inclinado("Faunpedia", 17 if not explorando else 15, Vector2(1088, 606 + passo), Vector2(172, alt_b))
	_btn_fp.pressed.connect(func(): if not Game.bloqueado(): Game.abrir_faunpedia(Game.selvagem_id))
	if explorando:
		_btn_fugir = _botao_inclinado("Fugir", 15, Vector2(1088, 606 + passo * 2), Vector2(172, alt_b))
		_btn_fugir.name = "Fugir"
		_btn_fugir.pressed.connect(_fugir)


func _botao_inclinado(txt: String, tam: int, pos: Vector2, sz: Vector2) -> Button:
	var bt := Button.new()
	bt.text = txt
	bt.add_theme_font_size_override("font_size", tam)
	bt.position = pos
	bt.custom_minimum_size = sz
	bt.size = sz
	bt.focus_mode = Control.FOCUS_NONE
	var cinza := Color(0.11, 0.12, 0.14, 0.93)
	var n := UIKit.inclinado(cinza, Color(0.55, 0.58, 0.63), 2)
	n.content_margin_top = 0
	n.content_margin_bottom = 0
	var hv := UIKit.inclinado(Color(0.16, 0.18, 0.21, 0.96), Color("33d6f0"), 3)
	hv.content_margin_top = 0
	hv.content_margin_bottom = 0
	var ds := UIKit.inclinado(Color(0.09, 0.1, 0.11, 0.85), Color(0.3, 0.32, 0.35), 2)
	ds.content_margin_top = 0
	ds.content_margin_bottom = 0
	bt.add_theme_stylebox_override("normal", n)
	bt.add_theme_stylebox_override("hover", hv)
	bt.add_theme_stylebox_override("pressed", hv)
	bt.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	bt.add_theme_stylebox_override("disabled", ds)
	bt.add_theme_color_override("font_color", Color.WHITE)
	add_child(bt)
	return bt


func _desenhar_cadeado(c: Control) -> void:
	if eng.aliado.carga >= eng.aliado.carga_max:
		return
	var cor := Color("c9a7ff")
	c.draw_arc(Vector2(13, 13), 7, PI, TAU, 16, cor, 3.0)
	c.draw_line(Vector2(6, 13), Vector2(6, 16), cor, 3.0)
	c.draw_line(Vector2(20, 13), Vector2(20, 16), cor, 3.0)
	c.draw_rect(Rect2(3, 15, 20, 15), cor)
	c.draw_circle(Vector2(13, 22), 2.5, Color(0.11, 0.12, 0.14))


func _atualizar_cartas() -> void:
	var cmds := eng.comandos_aliado()
	for i in cartas.size():
		var c: PanelContainer = cartas[i]
		var chk := eng.pode_usar(eng.aliado, cmds[i]) if eng.turno_lado == "aliado" else {"ok": false}
		var sel := i == foco
		var esp: bool = cmds[i].get("especial", false)
		var pronto := eng.aliado.carga >= eng.aliado.carga_max
		var borda: Color
		if sel:
			borda = Color("33d6f0")
		elif esp:
			borda = Color("a77bff")
		else:
			borda = Color(0.55, 0.58, 0.63)
		var fundo := Color(0.11, 0.12, 0.14, 0.94)
		if esp and not pronto:
			fundo = Color(0.16, 0.14, 0.22, 0.94)
		c.add_theme_stylebox_override("panel", UIKit.inclinado(fundo, borda, 5 if sel else 3))
		c.position.y = 600 if sel else 606
		c.modulate = Color.WHITE if chk["ok"] or sel else Color(0.82, 0.82, 0.86)
		var nome: Label = c.find_child("Nome", true, false)
		if esp:
			nome.add_theme_color_override("font_color", Color.WHITE if pronto else Color("c9a7ff"))
			var cg: Label = c.find_child("Carga", true, false)
			cg.text = "%d/%d" % [eng.aliado.carga, eng.aliado.carga_max]
			cg.add_theme_color_override("font_color", Color("f2c230") if pronto else Color("c9a7ff"))
			var cad: Control = c.find_child("Cadeado", true, false)
			cad.visible = not pronto
			cad.queue_redraw()


func _carga_extra(c: Dictionary) -> int:
	var n := 0
	for p in c["passos"]:
		if p["t"] == "carga_extra":
			n += int(p.get("valor", 1))
	return n


## A faixa de informação cresce para cima quando o texto ocupa mais de uma linha.
func _ajustar_info() -> void:
	_det_painel.position.y = 588 - _det_painel.size.y


func _info(nome: String, texto: String) -> void:
	_det_nome.text = nome
	_det_nome.visible = nome != ""
	_det_texto.text = texto
	_det_painel.reset_size()
	_ajustar_info.call_deferred()


func _focar(i: int) -> void:
	foco = clampi(i, 0, cartas.size() - 1)
	var c: Dictionary = eng.comandos_aliado()[foco]
	var sep := "  [color=#6b7380]|[/color]  "
	var t: String = sep + c["texto"]
	if c.get("especial", false):
		t += sep + "[color=#c9a7ff]especial · carga %d[/color]" % eng.aliado.carga_max
	else:
		t += sep + "[color=#f2c230]+%d carga[/color]" % (eng.carga_por_hab + _carga_extra(c))
	var chk := eng.pode_usar(eng.aliado, c)
	if not chk["ok"] and not _fim and eng.turno_lado == "aliado":
		t += "\n[color=#ff8d8d]%s[/color]" % chk["motivo"]
	elif not _ocupado and not _fim:
		t += sep + "[color=#8a9bbb][font_size=15]%s[/font_size][/color]" % ("toque de novo para usar" if Game.toque() else "Enter / clique para usar")
	_info(c["nome"], t)
	_atualizar_cartas()


func _clique_carta(e: InputEvent, i: int) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if _ocupado:
			return
		if Game.toque() and i != foco:
			_focar(i)  # primeiro toque revela o efeito; o segundo confirma
			return
		_focar(i)
		_usar(i)


func _mensagem(txt: String, cor: Color = UIKit.TEXTO) -> void:
	_info("", "[color=#%s]%s[/color]" % [cor.to_html(false), txt])


# ---------------- Fluxo ----------------
func _iniciar() -> void:
	_ocupado = true
	_mensagem("Um %s selvagem de nível %d aceita o desafio!" % [eng.selvagem.nome, eng.selvagem.nivel], UIKit.DOURADO)
	spr_selvagem.pular()
	await get_tree().create_timer(0.9).timeout
	if not Game.tutorial_bioma_visto:
		await _tutorial()
		Game.tutorial_bioma_visto = true
	_liberado_ms = Time.get_ticks_msec()
	_ocupado = false
	_focar(0)


func _tutorial() -> void:
	_tutorial_aberto = true
	var falas: Array = []
	var destaques: Array = []
	var bnome: String = b["nome"]
	var el_nome: String = GameData.elemento(b["elemento"])["nome"]
	for lado in ["selvagem", "aliado"]:
		var f := eng.lutador(lado)
		if f.bonus.is_empty():
			continue
		var partes: Array = []
		for k in ["ataque", "defesa", "vida"]:
			if f.bonus.has(k):
				var base: int = {"ataque": f.atq_ficha, "defesa": f.def_ficha, "vida": f.vida_ficha}[k]
				var nome_k: String = {"ataque": "Ataque", "defesa": "Defesa", "vida": "Vida"}[k]
				partes.append("%s %s de %d para %d" % ["seu" if k == "ataque" else "sua", nome_k, base, base + int(f.bonus[k])])
		var txt := ""
		if lado == "selvagem":
			txt = "%s está no próprio bioma! Aqui, %s." % [f.nome, _juntar(partes, "sobe")]
		else:
			var outro_local := not eng.selvagem.bonus.is_empty()
			txt = ("O %s também é daqui!" % f.nome if outro_local else "%s está em casa!" % f.nome) + " Olha: " + _juntar(partes, "passou") + "."
		falas.append({"quem": "faunpedia", "texto": txt})
		destaques.append(lado)
	if falas.is_empty():
		falas.append({"quem": "faunpedia", "texto": "Nenhum dos dois é de %s. Aqui em %s, só Fauns de %s ganham bônus. Então %s e %s lutam com os atributos da ficha." % [el_nome, bnome, el_nome, eng.aliado.nome, eng.selvagem.nome]})
		destaques.append("")
	falas.append({"quem": "faunpedia", "texto": "Não existe vantagem entre elementos: só o habitat conta. Cada turno tem duas ações. Ataque = 1D6 + Ataque contra 1D6 + Defesa."})
	destaques.append("")
	var d := DialogueBox.falar(falas)
	d.name = "Tutorial"
	d._moldura.position = Vector2(330, 175)
	d._moldura.size = Vector2(620, 0)
	d._moldura.custom_minimum_size = Vector2(620, 140)
	d._texto.custom_minimum_size = Vector2(440, 0)
	d._moldura.set_deferred("size", Vector2(620, 0))
	d._dica.position = Vector2(860, 320)
	d.fala_mostrada.connect(func(i):
		_destacar(destaques[i] if i < destaques.size() else ""))
	_destacar(destaques[0])
	await d.terminou
	_destacar("")
	_tutorial_aberto = false


func _juntar(partes: Array, verbo: String) -> String:
	# "seu Ataque sobe de 4 para 7" / "sua Defesa sobe de 6 para 8 e sua Vida, de 6 para 7"
	if partes.is_empty():
		return ""
	var s: String = partes[0].replace(" de ", " %s de " % verbo)
	for i in range(1, partes.size()):
		s += (" e " if i == partes.size() - 1 else ", ") + (partes[i] as String).replace(" de ", ", de ")
	return s


var _tw_destaque: Tween


func _destacar(lado: String) -> void:
	if _tw_destaque:
		_tw_destaque.kill()
	for l in ["aliado", "selvagem"]:
		var f := eng.lutador(l)
		for k in ["atq", "def", "vida"]:
			var node: Control = hud[l][k]
			var alvo: Control = node.get_parent() if k != "vida" else node
			alvo.modulate = Color.WHITE
		hud[l]["painel"].modulate = Color.WHITE
	if lado == "":
		return
	var f2 := eng.lutador(lado)
	var nodes: Array = []
	if f2.bonus.has("ataque"): nodes.append(hud[lado]["atq"].get_parent())
	if f2.bonus.has("defesa"): nodes.append(hud[lado]["def"].get_parent())
	if f2.bonus.has("vida"): nodes.append(hud[lado]["vida"])
	if nodes.is_empty():
		return
	_tw_destaque = create_tween().set_loops()
	for n in nodes:
		_tw_destaque.parallel().tween_property(n, "modulate", Color(1.6, 1.5, 0.5), 0.35)
	_tw_destaque.chain()
	for n in nodes:
		_tw_destaque.parallel().tween_property(n, "modulate", Color.WHITE, 0.35)


func _usar(i: int) -> void:
	if _ocupado or _fim or Game.bloqueado():
		return
	var cmd: Dictionary = eng.comandos_aliado()[i]
	var chk := eng.pode_usar(eng.aliado, cmd)
	if not chk["ok"]:
		# técnica indisponível: explica e preserva a ação
		_focar(i)
		var c: Control = cartas[i]
		var tw := create_tween()
		var x0 := c.position.x
		for k in 3:
			tw.tween_property(c, "position:x", x0 + 8, 0.04)
			tw.tween_property(c, "position:x", x0 - 8, 0.04)
		tw.tween_property(c, "position:x", x0, 0.04)
		return
	_ocupado = true
	var evs := eng.agir("aliado", cmd)
	await _tocar(evs, BattleVFX.descritor(cmd, eng.aliado.elemento))
	if eng.terminou:
		await _encerrar()
		return
	while eng.turno_lado == "selvagem" and not eng.terminou:
		_atualizar_hud()
		await get_tree().create_timer(0.75).timeout
		var a := eng.acao_selvagem()
		await _tocar(eng.agir("selvagem", a), BattleVFX.descritor(a, eng.selvagem.elemento))
	if eng.terminou:
		await _encerrar()
		return
	_ocupado = false
	_focar(foco)


func _tocar(evs: Array, golpe: Dictionary = {}) -> void:
	for ev in evs:
		_hist_txt.text += "\n" + ev["msg"]
		var cor := UIKit.TEXTO
		match ev["tipo"]:
			"acao": cor = UIKit.DOURADO
			"dano": cor = Color("ff9a8a")
			"cura": cor = UIKit.VERDE_BONUS
			"esquiva", "buff": cor = Color("9fd8ff")
			"aviso": cor = Color("ff8d8d")
		_mensagem(ev["msg"], cor)
		var spr: Actor = spr_aliado if ev["alvo"] == "aliado" else (spr_selvagem if ev["alvo"] == "selvagem" else null)
		var pausa := 0.6
		match ev["tipo"]:
			"acao":
				var atacante: Actor = spr_aliado if ev["alvo"] == "aliado" else spr_selvagem
				var oponente: Actor = spr_selvagem if atacante == spr_aliado else spr_aliado
				if not golpe.is_empty():
					await get_tree().create_timer(0.25).timeout
					await vfx.tocar(golpe, atacante, oponente)
				pausa = 0.2
			"debuff":
				if spr:
					vfx.quebra(spr, "terra")
			"rolagem":
				pausa = 0.95
			"dano":
				if spr:
					var tw2 := create_tween()
					tw2.tween_property(spr, "modulate", Color(1.8, 0.5, 0.5), 0.08)
					tw2.tween_property(spr, "modulate", Color.WHITE, 0.25)
					var x0 := spr.position.x
					var tw3 := create_tween()
					for k in 3:
						tw3.tween_property(spr, "position:x", x0 + 6, 0.04)
						tw3.tween_property(spr, "position:x", x0 - 6, 0.04)
					tw3.tween_property(spr, "position:x", x0, 0.04)
			"cura", "buff":
				if spr:
					var tw4 := create_tween()
					tw4.tween_property(spr, "modulate", Color(0.7, 1.6, 0.9), 0.12)
					tw4.tween_property(spr, "modulate", Color.WHITE, 0.3)
			"esquiva":
				if spr:
					spr.pular()
			"turno":
				pausa = 0.5
		if ev["flutuante"] != "" and spr:
			_flutuante(ev["flutuante"], spr.position + Vector2(0, -spr.altura - 20), cor)
		_atualizar_hud()
		await get_tree().create_timer(pausa).timeout


func _flutuante(txt: String, pos: Vector2, cor: Color) -> void:
	var l := UIKit.label(txt, 34, cor, true)
	l.position = pos - Vector2(100, 0)
	l.size = Vector2(200, 40)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.z_index = 20
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "position:y", pos.y - 60, 0.9)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.4)
	tw.tween_callback(l.queue_free)


# ---------------- Fim, captura e revanche ----------------
func _encerrar() -> void:
	_fim = true
	_atualizar_hud()
	_barra_cmd.visible = false
	var res := Game.resultado_batalha(eng.vencedor == "aliado", Game.inicial_id, eng.selvagem.nivel)
	if res["forma"] != res["forma_antes"]:
		await get_tree().create_timer(0.8).timeout
		var asc := AscensaoFX.tocar(Game.inicial_id, res["forma_antes"], res["forma"])
		await asc.terminou
		_trocar_forma_aliado(res["forma"])
	_mostrar_progresso(res)
	if eng.vencedor == "aliado":
		var nome := eng.selvagem.nome
		var tw := create_tween()
		tw.tween_property(spr_selvagem, "rotation", -0.35, 0.3)
		tw.tween_interval(0.5)
		tw.tween_property(spr_selvagem, "rotation", 0.0, 0.4)
		await tw.finished
		eng.selvagem.vida = eng.selvagem.vida_max  # o selvagem recupera o fôlego
		_atualizar_hud()
		_flutuante("Recuperou o fôlego", spr_selvagem.position + Vector2(0, -250), Color("9fd8ff"))
		_info("Vitória!", "[color=#f2c230][b]Você venceu. Convide %s para a equipe.[/b][/color]  O selvagem recupera o fôlego e espera." % nome)
		_turno_lbl.text = "[center][color=#f2c230][b]Sua vez: convite[/b][/color]\nAções: ●● (o selvagem não ataca)[/center]"
		_btn_capturar.text = "Convidar\n%s" % nome
		_btn_capturar.add_theme_font_size_override("font_size", 19)
		var p := _btn_capturar.create_tween().set_loops()
		p.tween_property(_btn_capturar, "modulate", Color(1.4, 1.3, 0.6), 0.5)
		p.tween_property(_btn_capturar, "modulate", Color.WHITE, 0.5)
		_btn_capturar.set_meta("pulso", p)
		_ocupado = false
	else:
		var tw2 := create_tween()
		tw2.tween_property(spr_aliado, "rotation", 0.4, 0.4)
		tw2.parallel().tween_property(spr_aliado, "modulate:a", 0.5, 0.4)
		await tw2.finished
		_info("%s precisa descansar." % eng.aliado.nome, (("Não foi dessa vez. Vocês voltam à Cidade Central com %s recuperado." if Game.mundo_aberto() else "Não foi dessa vez. Vocês voltam à entrada do cânion com %s recuperado.") if Game.modo_exploracao() else "Não foi dessa vez. Vocês voltam à entrada da trilha com %s recuperado, o mesmo destino e um novo encontro.") % eng.aliado.nome)
		_btn_capturar.visible = false
		if _btn_fugir:
			_btn_fugir.visible = false
		var bt := UIKit.botao(("Voltar à Cidade Central" if Game.mundo_aberto() else "Voltar à entrada do cânion") if Game.modo_exploracao() else "Tentar de novo", 22, Vector2(340 if Game.modo_exploracao() else 300, 60))
		bt.name = "TentarDeNovo"
		bt.position = Vector2(490, 600)
		add_child(bt)
		bt.grab_focus()
		bt.pressed.connect(_revanche)
		_ocupado = false


## Depois da ascensão o parceiro aparece na arena com a forma nova.
func _trocar_forma_aliado(forma: String) -> void:
	var tex := GameData.tex(AscensaoFX.arte_da_forma(eng.aliado.id, forma))
	spr_aliado.sprite.texture = tex
	spr_aliado.sombra_proj.texture = tex
	spr_aliado.altura = GameData.altura_faun(eng.aliado.id, float(GameData.cfg("batalha_altura_base", 165)), forma, float(GameData.cfg("batalha_altura_max", 330)))
	spr_aliado.largura_max = spr_aliado.altura * 1.45
	spr_aliado.espelhar_base = GameData.olha_esquerda(eng.aliado.id, forma)
	spr_aliado.sprite.material = Actor.material_volume()
	_virar_se_de_frente(spr_aliado, eng.aliado.id, forma)
	spr_aliado._aplicar_escala()


func _virar_se_de_frente(a: Actor, id: String, estagio: String) -> void:
	var f: Dictionary = GameData.faun(id)
	var o: String = f.get("olha", "frente")
	for s in f.get("estagios", []):
		if s["estagio"] == estagio:
			o = s.get("olha", o)
	if o != "frente" or not (a.sprite.material is ShaderMaterial):
		return
	var m := (a.sprite.material as ShaderMaterial).duplicate() as ShaderMaterial
	m.set_shader_parameter("giro", float(GameData.cfg("giro_de_frente", 0.45)))
	a.sprite.material = m


## XP, nível e ascensão depois da batalha (painel que aparece sobre o parceiro).
func _mostrar_progresso(res: Dictionary) -> void:
	var nome := eng.aliado.nome
	var linhas: Array = []
	if int(res["xp"]) > 0:
		linhas.append(HudFW.bb_icone("xp", 26) + " [color=#7fe0ff]+%d XP[/color]" % int(res["xp"]))
	if int(res["nivel"]) > int(res["nivel_antes"]):
		linhas.append("[color=#ffd23f]%s subiu para o nível %d![/color]" % [nome, int(res["nivel"])])
		var nv: Label = hud["aliado"]["aba"].find_child("Nivel", true, false)
		if nv:
			nv.text = "Nv %d" % int(res["nivel"])
	if res["forma"] != res["forma_antes"]:
		linhas.append("[color=#ff9cf2]%s ascendeu para a forma %s![/color]" % [nome, res["forma"]])
	linhas.append(HudFW.bb_icone("vinculo", 26) + " [color=#9fe39b]Vínculo +%s[/color]" % String.num(float(res["vinculo"]), 1))
	var p := PanelContainer.new()
	p.name = "Progresso"
	var st := UIKit.painel_jogo(UIKit.COR_AZUL)
	st.content_margin_top = 10
	st.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", st)
	p.position = Vector2(150, 160)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)
	var r := UIKit.rich("[center]" + "\n".join(linhas) + "[/center]", 22)
	r.custom_minimum_size = Vector2(420, 0)
	p.add_child(r)
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.3)
	tw.tween_interval(3.2)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


func _revanche() -> void:
	if Game.bloqueado():
		return
	Game.tentativas += 1
	Game.novo_encontro()
	if Game.modo_exploracao():
		Game.pos_mapa = Vector2.INF  # volta à entrada do cânion
		Game.aviso_mapa = ("%s descansou na Cidade Central e está recuperado. Os biomas continuam cheios de Fauns." if Game.mundo_aberto() else "%s descansou e está recuperado. De volta à entrada do cânion. O capim seco continua cheio de Fauns.") % eng.aliado.nome
	Game.ir(Game.cena_bioma())


## Ação do explorador: recuar em segurança e voltar ao ponto do mapa.
func _fugir() -> void:
	if _ocupado or _fim or Game.bloqueado():
		return
	_ocupado = true
	_barra_cmd.visible = false
	_mensagem("Vocês recuam em segurança. %s volta para o capim." % eng.selvagem.nome, Color("9fd8ff"))
	var tw := create_tween()
	tw.tween_property(spr_selvagem, "modulate:a", 0.0, 0.5)
	await get_tree().create_timer(0.9).timeout
	Game.ir(Game.cena_bioma())


func _explicar_captura() -> void:
	if _fim and eng.vencedor == "aliado" or _ocupado:
		return
	_info("Convidar", "  [color=#6b7380]|[/color]  ação do explorador  [color=#6b7380]|[/color]  [color=#ff8d8d]vença o confronto antes de convidar o selvagem[/color]")


func _capturar() -> void:
	if _capturando:
		return  # proteção contra cliques repetidos
	if not (_fim and eng.vencedor == "aliado"):
		_explicar_captura()
		var tw := create_tween()
		tw.tween_property(_btn_capturar, "modulate", Color(1.6, 0.6, 0.6), 0.1)
		tw.tween_property(_btn_capturar, "modulate", Color.WHITE, 0.25)
		return
	_capturando = true
	_btn_capturar.disabled = true
	if _btn_capturar.has_meta("pulso"):
		(_btn_capturar.get_meta("pulso") as Tween).kill()
	_btn_capturar.modulate = Color.WHITE
	_ocupado = true
	for n in [_btn_capturar, _btn_hist, _btn_fp, _btn_fugir]:
		if n:
			n.visible = false
	var id := eng.selvagem.id
	var nome := eng.selvagem.nome
	_info("", "%s se abaixa e espera, de mão estendida…" % Game.explorador()["nome"])
	# O explorador entra e se abaixa
	explorador_spr = Actor.new().setup(GameData.tex(Game.explorador()["arte"]), 300.0)
	explorador_spr.position = Vector2(-120, 600)
	arena.add_child(explorador_spr)
	explorador_spr.andando = true
	var tw := create_tween()
	tw.tween_property(explorador_spr, "position", Vector2(560, 600), 0.9)
	await tw.finished
	explorador_spr.andando = false
	var tw2 := create_tween()
	tw2.tween_property(explorador_spr, "altura", 230.0, 0.35)
	await tw2.finished
	await get_tree().create_timer(0.6).timeout
	# O selvagem dá o último passo por conta própria
	spr_selvagem.andando = true
	spr_selvagem.olhar(-1)
	var tw3 := create_tween()
	tw3.tween_property(spr_selvagem, "position", Vector2(760, 590), 1.4).set_trans(Tween.TRANS_SINE)
	await tw3.finished
	spr_selvagem.andando = false
	spr_selvagem.pular()
	await get_tree().create_timer(0.5).timeout
	# Registro na equipe e conclusão da missão juntos
	var primeira := not Game.missao_concluida
	var novo := Game.capturar(id)
	await _revelar_carta(id, nome, novo, primeira)


func _revelar_carta(id: String, nome: String, novo: bool, primeira: bool = true) -> void:
	var d: Dictionary = GameData.faun(id)
	var veu := UIKit.veu(0.35)
	veu.name = "VeuCaptura"
	Game.camada_ui().add_child(veu)
	# raios de luz girando atrás das cartas
	var raios := Node2D.new()
	raios.position = Vector2(640, 330)
	veu.add_child(raios)
	for k in 14:
		var r := Polygon2D.new()
		var a := TAU * k / 14.0
		r.polygon = PackedVector2Array([Vector2.ZERO, Vector2(cos(a - 0.09), sin(a - 0.09)) * 900, Vector2(cos(a + 0.09), sin(a + 0.09)) * 900])
		r.color = Color(1, 0.86, 0.4, 0.22)
		raios.add_child(r)
	var brilho := Polygon2D.new()
	var pts := PackedVector2Array()
	for k in 32:
		pts.append(Vector2(cos(TAU * k / 32.0), sin(TAU * k / 32.0)) * 260)
	brilho.polygon = pts
	brilho.color = Color(1, 0.92, 0.6, 0.35)
	raios.add_child(brilho)
	raios.create_tween().set_loops().tween_property(raios, "rotation", TAU, 30.0).from(0.0)
	var cor: Color = GameData.elemento(d["elemento"])["cor"]
	var moldura := PanelContainer.new()
	moldura.add_theme_stylebox_override("panel", UIKit.estilo(Color(0.04, 0.07, 0.13, 0.0), cor, 0, 0))
	moldura.name = "CartaCaptura"
	veu.add_child(moldura)
	var h := UIKit.hbox(40)
	moldura.add_child(h)
	var frente := PanelContainer.new()
	frente.add_theme_stylebox_override("panel", UIKit.estilo(Color("0b1628"), UIKit.DOURADO, 16, 6))
	h.add_child(frente)
	if d.get("carta", "") != "":
		frente.add_child(UIKit.imagem(GameData.tex(d["carta"]), Vector2(300, 418)))
	else:
		# Nimbaru: carta provisória montada na engine
		var c := UIKit.vbox(6)
		frente.add_child(c)
		c.add_child(UIKit.selo_elemento(d["elemento"], 30))
		c.add_child(UIKit.imagem(GameData.tex(d["arte"]), Vector2(300, 270)))
		c.add_child(UIKit.label("%s · Bebê" % d["nome"], 24, UIKit.MARFIM))
		c.add_child(UIKit.label("Vida %d · Ataque %d · Defesa %d · Carga %d" % [d["vida"], d["ataque"], d["defesa"], d["carga"]], 15))
		c.add_child(UIKit.label("%s (carta provisória)" % d["especial"]["nome"], 15, Color("c9a7ff")))
	var verso := UIKit.imagem(GameData.tex("res://assets/cartas/verso.png"), Vector2(300, 420))
	verso.pivot_offset = Vector2(150, 210)
	verso.rotation = 0.12
	h.add_child(verso)
	# faixa com a mensagem
	var faixa := PanelContainer.new()
	var sf := UIKit.inclinado(Color("0f2340"), UIKit.DOURADO, 3, 0.0)
	sf.content_margin_left = 60
	sf.content_margin_right = 60
	sf.expand_margin_left = 30
	sf.expand_margin_right = 30
	faixa.add_theme_stylebox_override("panel", sf)
	var msg := UIKit.label("%s entrou para a equipe!" % nome if novo else "Vocês já têm um %s. Ele se despede e volta para o capim." % nome, 32 if novo else 22, Color.WHITE, true)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	faixa.add_child(msg)
	veu.add_child(faixa)
	var sub := UIKit.label("Faunpedia: %s · Avistado → Capturado (%s)" % [nome, b["nome"]] if novo else "Faunpedia: %s já registrado" % nome, 16, Color("7fe8ff"), true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.size = Vector2(1280, 24)
	sub.position = Vector2(0, 618)
	veu.add_child(sub)
	var bt := UIKit.botao("Continuar", 26, Vector2(260, 56))
	bt.name = "ContinuarCaptura"
	bt.position = Vector2(510, 650)
	veu.add_child(bt)
	await get_tree().process_frame
	moldura.position = Vector2((1280 - moldura.size.x) / 2.0, 70)
	moldura.pivot_offset = moldura.size / 2.0
	moldura.scale = Vector2(0.1, 0.1)
	create_tween().tween_property(moldura, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK)
	faixa.reset_size()
	faixa.position = Vector2((1280 - faixa.size.x) / 2.0, 540)
	bt.grab_focus()
	await bt.pressed
	veu.queue_free()
	_det_painel.visible = false
	if primeira:
		await _bot_peralum()
		Game.ir("final")
	else:
		if novo:
			Game.aviso_mapa = "%s entrou para a equipe! Agora vocês são %d." % [nome, Game.equipe.size()]
		Game.ir(Game.cena_bioma())


func _bot_peralum() -> void:
	# Aparição narrativa provisória do Bot Peralum após a primeira captura.
	var reg := {"id": "bot_peralum", "titulo": "Bot Peralum", "imagem": "res://assets/bots/bot_peralum.png", "fundo": "res://assets/biomas/lagoa_carta.jpg",
		"texto": "Concha robótica rosa e roxa com uma pérola holográfica no centro. É um dos Bots do Dr. Van Krieg, inspirado num Faun real. Pairou sobre a Lagoa Cristalina, escaneou a margem e sumiu. Ficha de combate ainda não registrada."}
	if Game.bioma_id == "lagoa":
		reg["sub"] = "Avistado na Lagoa Cristalina"
		var bot := Actor.new().setup(GameData.tex(reg["imagem"]), 170.0)
		bot.position = Vector2(1400, 300)
		bot.sombra.visible = false
		arena.add_child(bot)
		var brilho := bot.create_tween().set_loops()
		brilho.tween_property(bot, "modulate", Color(1.3, 1.1, 1.5), 0.5)
		brilho.tween_property(bot, "modulate", Color.WHITE, 0.5)
		var tw := create_tween()
		tw.tween_property(bot, "position", Vector2(760, 330), 1.6).set_trans(Tween.TRANS_SINE)
		await tw.finished
		spr_selvagem.pular()
		var d := DialogueBox.falar([
			{"quem": "narrador", "texto": "Um zumbido corta o som da cachoeira. Sobre a água, uma concha robótica rosa e roxa se abre, e a pérola no centro brilha como um holograma."},
			{"quem": "faunpedia", "texto": "Isso não é um Faun… é um Bot! Registrando: Bot Peralum. Ele está escaneando a gente!"},
			{"quem": "narrador", "texto": "A concha se fecha de repente e o Bot dispara por cima das cascatas, até sumir."},
		])
		await d.terminou
		var tw2 := create_tween()
		tw2.tween_property(bot, "position", Vector2(1450, 120), 1.0).set_trans(Tween.TRANS_QUAD)
		await tw2.finished
		brilho.kill()
		bot.queue_free()
	else:
		reg["sub"] = "Registro remoto · Lagoa Cristalina"
		var d2 := DialogueBox.falar([
			{"quem": "faunpedia", "texto": "Bip! Chegou um registro breve da Lagoa Cristalina: uma concha robótica com uma pérola holográfica foi vista sobre a água."},
			{"quem": "faunpedia", "texto": "Não é um Faun… é um Bot! Guardei como Bot Peralum. Vale contar isso ao Dr. Felps."},
		])
		var extra := UIKit.painel(Color("0b1628"), Color("e8a0ff"), 4, 14)
		var h := UIKit.hbox(10)
		extra.add_child(h)
		h.add_child(UIKit.imagem(GameData.tex(reg["imagem"]), Vector2(220, 220)))
		h.add_child(UIKit.imagem(GameData.tex(reg["fundo"]), Vector2(300, 220), true))
		extra.position = Vector2(370, 200)
		extra.name = "RegistroBot"
		d2.definir_extra(extra)
		await d2.terminou
	Game.registrar(reg)


# ---------------- Histórico e entrada ----------------
func _montar_historico() -> void:
	_hist_painel = UIKit.painel(Color(0.03, 0.07, 0.14, 0.96), Color("3d5f8f"), 2, 10)
	_hist_painel.position = Vector2(760, 130)
	_hist_painel.custom_minimum_size = Vector2(500, 330)
	_hist_painel.size = Vector2(500, 330)
	_hist_painel.visible = false
	add_child(_hist_painel)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(476, 310)
	_hist_painel.add_child(sc)
	_hist_txt = UIKit.rich("[b]Histórico (parcelas das rolagens)[/b]", 14)
	_hist_txt.custom_minimum_size = Vector2(460, 0)
	sc.add_child(_hist_txt)


func _alternar_hist() -> void:
	_hist_painel.visible = not _hist_painel.visible
	if _hist_painel.visible:
		await get_tree().process_frame
		var sc: ScrollContainer = _hist_painel.get_child(0)
		sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)


func _unhandled_input(e: InputEvent) -> void:
	if Game.bloqueado():
		return
	if e.is_action_pressed("historico"):
		_alternar_hist()
		return
	if e.is_action_pressed("faunpedia"):
		Game.abrir_faunpedia(Game.selvagem_id)
		return
	if Time.get_ticks_msec() - _liberado_ms < 400 or Game.recem_fechado():
		return  # evita que o E que fechou uma fala dispare um comando
	if _ocupado or _fim:
		if _fim and eng.vencedor == "aliado" and (e.is_action_pressed("confirmar") or e.is_action_pressed("interagir")):
			_capturar()
		return
	if e.is_action_pressed("mover_esq"):
		_focar((foco + 3) % 4)
	elif e.is_action_pressed("mover_dir"):
		_focar((foco + 1) % 4)
	elif e.is_action_pressed("confirmar") or e.is_action_pressed("interagir"):
		_usar(foco)
	elif e.is_action_pressed("voltar"):
		_focar(foco)  # cancelar seleção é gratuito
	else:
		return
	get_viewport().set_input_as_handled()
