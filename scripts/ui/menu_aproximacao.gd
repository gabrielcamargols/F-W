class_name MenuAproximacao
extends CanvasLayer
## Menu ao se aproximar de um Faun selvagem: carinho, Frutinha, Petisco Favorito, presente, Brinquedo,
## Diário de Jux, lançar Cartinha Faun ou lutar. O ganho de vínculo depende da personalidade
## (hostis são mais difíceis de agradar e podem atacar). Cartinhas: regras por cor em Captura.

var w
var s: Dictionary
var _barra: ColorRect
var _txt_vinc: Label
var _msg: RichTextLabel
var _botoes := {}
var _rng := RandomNumberGenerator.new()


static func abrir(p_w, p_s: Dictionary) -> MenuAproximacao:
	var m := MenuAproximacao.new()
	m.w = p_w
	m.s = p_s
	p_w.add_child(m)
	return m


func _ready() -> void:
	layer = 9
	_rng.randomize()
	Game.abrir_modal()
	s["parado"] = true
	var a: Actor = s["a"]
	a.direcao(w.jogador.position - a.position)
	var dcfg: Dictionary = GameData.cfg("demo", {})
	var ds: Dictionary = GameData.faun(s["id"])
	var inf := SelvagensMapa.info_pers(s["pers"])
	var raiz := Control.new()
	raiz.theme = get_tree().root.theme
	raiz.size = Vector2(1280, 720)
	add_child(raiz)
	var painel := PanelContainer.new()
	var st := HudFW.painel(Vector4(14, 6, 14, 14))
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 12
	st.content_margin_bottom = 14
	painel.add_theme_stylebox_override("panel", st)
	painel.draw.connect(func(): HudFW.filete(painel, Rect2(Vector2.ZERO, painel.size), 14))
	painel.position = Vector2(780, 150)
	painel.custom_minimum_size = Vector2(460, 0)
	raiz.add_child(painel)
	var v := UIKit.vbox(10)
	painel.add_child(v)
	var topo := UIKit.hbox(14)
	v.add_child(topo)
	var img := TextureRect.new()
	img.texture = GameData.tex(ds["arte"])
	img.custom_minimum_size = Vector2(110, 96)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	topo.add_child(img)
	var col := UIKit.vbox(4)
	topo.add_child(col)
	col.add_child(HudFW.label("%s  Nv %d" % [ds["nome"], int(s["nivel"])], 22, HudFW.CREME))
	col.add_child(UIKit.label(inf["nome"], 18, Color(inf["cor"])))
	var hv := UIKit.hbox(5)
	col.add_child(hv)
	hv.add_child(UIKit.imagem(HudFW.icone("vinculo"), Vector2(18, 18)))
	_txt_vinc = HudFW.label("", 13, HudFW.SUAVE)
	hv.add_child(_txt_vinc)
	var fundo := ColorRect.new()
	fundo.color = HudFW.TRILHO
	fundo.custom_minimum_size = Vector2(230, 12)
	col.add_child(fundo)
	_barra = ColorRect.new()
	_barra.color = HudFW.PERIGO
	_barra.position = Vector2(2, 2)
	_barra.size = Vector2(0, 8)
	fundo.add_child(_barra)
	_msg = UIKit.rich("", 17)
	_msg.custom_minimum_size = Vector2(416, 48)
	v.add_child(_msg)
	var grade := GridContainer.new()
	grade.columns = 2
	grade.add_theme_constant_override("h_separation", 10)
	grade.add_theme_constant_override("v_separation", 8)
	v.add_child(grade)
	for d in [["carinho", "Carinho"], ["frutinha", "Frutinha"], ["petisco", "Petisco"], ["presente", "Presente"], ["brinquedo", "Brinquedo"], ["diario", "Diário de Jux"], ["carta", "Lançar Cartinha"], ["lutar", "Lutar"]]:
		var b := Button.new()
		b.text = d[1]
		b.custom_minimum_size = Vector2(204, 44)
		HudFW.estilizar_botao(b, 8, 15)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var ic: String = {"carinho": "heart", "frutinha": "fruit", "carta": "card", "lutar": "attack", "diario": "book"}.get(d[0], "")
		if ic != "":
			b.icon = HudFW.icone(ic)
			var cor_ic: Color = {"carinho": HudFW.PERIGO, "frutinha": Color.WHITE, "carta": HudFW.CARGA}.get(d[0], HudFW.CREME)
			for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
				b.add_theme_color_override(k, cor_ic)
		else:
			var arte: String = GameData.cfg("itens", {}).get(d[0], {}).get("arte", "")
			if arte != "":
				b.icon = GameData.tex(arte)
				b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 22)
		b.pressed.connect(_acao.bind(d[0]))
		grade.add_child(b)
		_botoes[d[0]] = b
	var sair := HudFW.botao_util("Sair", "door", 38)
	sair.custom_minimum_size = Vector2(418, 38)
	sair.pressed.connect(_fechar)
	v.add_child(sair)
	_botoes["carinho"].grab_focus()
	_msg.text = _dica_pers()
	_atualizar()


func _dica_pers() -> String:
	match s["pers"]:
		"hostil":
			return "[color=#ff9a8a]Rosna para você. Agradar um Faun hostil é difícil e ele pode atacar.[/color]"
		"arisco":
			return "[color=#ffd27a]Desconfiado. Vai devagar.[/color]"
		"curioso":
			return "[color=#8fd0ff]Curioso, chega perto para cheirar sua mochila.[/color]"
	return "[color=#9fe39b]Tranquilo, nem liga muito para você.[/color]"


func _atualizar() -> void:
	var vinc: float = s["vinculo"]
	_barra.size.x = 226.0 * clampf(vinc / 100.0, 0, 1)
	_txt_vinc.text = "Vínculo %d/100" % int(vinc)
	var rot := {"frutinha": "Frutinha", "petisco": "Petisco", "presente": "Presente"}
	for k in rot:
		var n := Game.qtd(k)
		_botoes[k].text = "%s (%d)" % [rot[k], n]
		_botoes[k].disabled = n <= 0
	_botoes["carinho"].disabled = s["carinho_cd"] > 0.0
	_botoes["brinquedo"].disabled = Game.qtd("brinquedo") <= 0 or _brinquedo_espera() > 0.0
	_botoes["brinquedo"].text = "Brinquedo" if _brinquedo_espera() <= 0.0 else "Brinquedo %ds" % int(ceil(_brinquedo_espera()))
	_botoes["diario"].disabled = Game.qtd("diario") <= 0
	var nc := Game.total_cartas()
	_botoes["carta"].text = "Lançar Cartinha (%d)" % nc
	_botoes["carta"].disabled = nc <= 0
	_botoes["carta"].modulate = Color(1.3, 1.2, 0.7) if vinc >= 100.0 else Color.WHITE


func _process(_dt: float) -> void:
	if is_instance_valid(_botoes.get("carinho")):
		_atualizar()


func _brinquedo_espera() -> float:
	return maxf(0.0, float(s.get("brinquedo_ate", 0.0)) - Time.get_ticks_msec() / 1000.0)


## Diário de Jux: a dica de aproximação depende do temperamento do Faun.
const DICAS := {"hostil": ["presente", "Ele rosna, mas não resiste a um presente. Dê espaço e ofereça um Presente."],
	"arisco": ["frutinha", "Pegadas leves e espaçadas: ele foge de movimentos bruscos. Uma Frutinha, devagar."],
	"curioso": ["brinquedo", "Pegadas em círculos: adora investigar coisas novas. Use o Brinquedo."],
	"tranquilo": ["petisco", "Pegadas calmas perto da comida: depois de um carinho, ofereça o Petisco Favorito."]}


func _acao(tipo: String) -> void:
	var dcfg: Dictionary = GameData.cfg("demo", {})
	var inf := SelvagensMapa.info_pers(s["pers"])
	var a: Actor = s["a"]
	match tipo:
		"lutar":
			_fechar()
			w.iniciar_batalha(a, s)
			return
		"carta":
			var sel := SeletorItens.abrir(self, "Cartinhas Faun", Captura.opcoes(float(s["vinculo"]), false))
			var esc: String = await sel.escolhido
			if esc != "":
				_lancar(esc)
			return
		"carta_verde", "carta_vermelha", "carta_azul", "carta_amarela":
			_lancar(tipo)
			return
		"diario":
			var dc: Array = DICAS.get(s["pers"], DICAS["tranquilo"])
			s["dica_item"] = dc[0]
			_msg.text = "[color=#ffe27a]Diário de Jux:[/color] %s\n[color=#9fe39b]Seguir a dica aumenta o vínculo da próxima interação.[/color]" % dc[1]
			return
	if tipo in ["frutinha", "petisco", "presente"]:
		if not Game.gastar_item(tipo):
			return
	elif tipo == "brinquedo":
		if Game.qtd("brinquedo") <= 0 or _brinquedo_espera() > 0.0:
			return
		s["brinquedo_ate"] = Time.get_ticks_msec() / 1000.0 + float(Game.regra("brinquedo_intervalo_s", 45.0))
		s["calmo"] = maxf(float(s.get("calmo", 0.0)), 10.0)
	else:
		s["carinho_cd"] = 2.5
	# hostis (e às vezes ariscos) podem se irritar e atacar (brincando, ele fica calmo)
	var irrita: float = float(inf["irrita"]) * (1.0 - float(s["vinculo"]) / 120.0)
	if tipo != "brinquedo" and _rng.randf() < irrita:
		_msg.text = "[color=#ff7a6a]%s se irritou e ataca![/color]" % GameData.faun(s["id"])["nome"]
		a.pular()
		await get_tree().create_timer(0.8).timeout
		_fechar()
		w.iniciar_batalha(a, s)
		return
	var base_g := float(Game.regra("brinquedo_ganho", 15)) if tipo == "brinquedo" else float(dcfg.get("ganho", {}).get(tipo, 10))
	var ganho := base_g * float(inf["mult"])
	var extra := ""
	if tipo == "petisco" and s.get("positivo", false):
		ganho *= float(Game.regra("petisco_bonus_apos_positivo", 1.5))
		extra = " (favorito depois do carinho!)"
	if s.get("dica_item", "") == tipo:
		ganho *= float(Game.regra("diario_bonus", 1.5))
		s["dica_item"] = ""
		extra += " (dica do Diário!)"
	s["positivo"] = true
	s["vinculo"] = minf(100.0, s["vinculo"] + ganho)
	a.pular()
	var frases := {"carinho": "Você faz carinho.", "petisco": "Ele aceita o Petisco Favorito.", "frutinha": "Ele adora a Frutinha!", "presente": "O presente o deixa radiante!", "brinquedo": "Vocês brincam com a argola de cristal; ele fica calmo."}
	_msg.text = "%s%s %s [color=#ffb3dc]Vínculo +%d[/color]%s" % [frases[tipo], extra, HudFW.bb_icone("vinculo", 20), int(ganho),
		"\n[color=#ffe27a]Vínculo máximo! Lance a Cartinha Verde para recrutá-lo.[/color]" if s["vinculo"] >= 100.0 else ""]
	_coracao(a)
	_atualizar()


func _coracao(a: Actor) -> void:
	var l := UIKit.label("♥", 40, Color("ff6fb0"), true)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	add_child(l)
	var p: Vector2 = w.projetar.call(a.position, 1.6) if w.projetar.is_valid() else Vector2(640, 300)
	l.position = p - Vector2(12, 40)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 50, 0.8)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)


## Lança a Cartinha no Faun (à queima-roupa). O resultado segue as regras da cor (Captura).
func _lancar(item: String) -> void:
	if Game.qtd(item) <= 0:
		return
	var av := Captura.avaliar(item, float(s["vinculo"]), false)
	if not av["pode"]:
		_msg.text = "[color=#ffb3dc]%s A carta voltou para a pasta.[/color]" % av["motivo"]
		return
	var alvo := {"tipo": "selvagem", "s": s, "a": s["a"]}
	visible = false
	Game.fechar_modal()
	_fechado = true
	s["parado"] = false
	await w.captura.lancar(item, alvo)
	queue_free()


var _fechado := false


func _fechar() -> void:
	if is_queued_for_deletion() or _fechado:
		return
	s["parado"] = false
	Game.fechar_modal()
	queue_free()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("voltar"):
		_fechar()
		get_viewport().set_input_as_handled()
