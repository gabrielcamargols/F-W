class_name Faunpedia
extends Control
## Mochila do explorador, com três abas:
##  - Pasta: as cartas dos Fauns recrutados (e quantas cartas em branco restam);
##  - Itens: o inventário simples (petiscos, frutas, presentes, cartas...);
##  - Faunpedia: fichas da equipe e dos Fauns avistados, mais registros especiais.
## A Faunpedia só mostra as formas que o jogador JÁ VIU (Game.formas_vistas): as próximas
## ascensões são surpresa. Atributos mostrados são os BASE da ficha (bônus de bioma só na batalha).

signal fechada

var foco := ""
var so_ficha := false      # abre direto numa ficha (ex.: apresentação no laboratório)
var _lista: VBoxContainer
var _det: VBoxContainer
var _ids: Array = []
var _botoes := {}
var _habs_reveladas := false
var _ver_carta := false
var aba := "faunpedia"     # pasta, itens ou faunpedia
var _fp_raiz: Control      # conteúdo da aba Faunpedia
var _outra: VBoxContainer  # conteúdo das abas Pasta/Itens
var _outra_raiz: Control
var _abas := {}


func _ready() -> void:
	Game.abrir_modal()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UIKit.veu(0.7))
	var area := UIKit.tela(self, "Faunpedia" if so_ficha else "Mochila", Rect2(20, 22, 1240, 676), UIKit.COR_AMARELO, _fechar)
	var topo_abas := 0.0
	if not so_ficha:
		var barra := UIKit.hbox(10)
		barra.position = area.position + Vector2(4, 0)
		add_child(barra)
		for a in [["pasta", "Pasta"], ["itens", "Itens"], ["faunpedia", "Faunpedia"]]:
			var b := UIKit.botao(a[1], 18, Vector2(170, 42))
			b.name = "Aba_" + a[0]
			b.focus_mode = Control.FOCUS_NONE
			b.pressed.connect(_trocar_aba.bind(a[0]))
			barra.add_child(b)
			_abas[a[0]] = b
		topo_abas = 54.0
	var area_r := Rect2(area.position + Vector2(0, topo_abas), area.size - Vector2(0, topo_abas))
	_fp_raiz = Control.new()
	_fp_raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fp_raiz)
	_outra_raiz = PanelContainer.new()
	_outra_raiz.add_theme_stylebox_override("panel", UIKit.estilo(Color("0b1a30"), Color("2f78b8"), 14, 3))
	_outra_raiz.position = area_r.position
	_outra_raiz.size = area_r.size
	add_child(_outra_raiz)
	var sc_o := ScrollContainer.new()
	sc_o.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_outra_raiz.add_child(sc_o)
	_outra = UIKit.vbox(12)
	_outra.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc_o.add_child(_outra)
	var sc_l := ScrollContainer.new()
	sc_l.position = area_r.position + Vector2(4, 4)
	sc_l.size = Vector2(300, area_r.size.y - 8)
	sc_l.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_fp_raiz.add_child(sc_l)
	_lista = UIKit.vbox(8)
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc_l.add_child(_lista)
	var det_p := PanelContainer.new()
	det_p.add_theme_stylebox_override("panel", UIKit.estilo(Color("0b1a30"), Color("2f78b8"), 14, 3))
	det_p.position = area_r.position + Vector2(320, 0)
	det_p.size = Vector2(area_r.size.x - 320, area_r.size.y)
	_fp_raiz.add_child(det_p)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	det_p.add_child(sc)
	_det = UIKit.vbox(8)
	_det.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_det)
	_montar_lista()
	if foco == "" and not _ids.is_empty():
		foco = _ids[0]
	_habs_reveladas = not so_ficha
	_mostrar(foco)
	_trocar_aba("faunpedia" if so_ficha else aba)


func _trocar_aba(nova: String) -> void:
	aba = nova
	_fp_raiz.visible = aba == "faunpedia"
	_outra_raiz.visible = aba != "faunpedia"
	for k in _abas:
		var b: Button = _abas[k]
		var sel: bool = k == aba
		b.add_theme_stylebox_override("normal", UIKit.estilo(Color("1d3d66") if sel else Color("0b1a30"), UIKit.DOURADO if sel else Color("2f5d8f"), 10, 4 if sel else 2))
		b.add_theme_color_override("font_color", UIKit.DOURADO if sel else Color.WHITE)
	if aba == "pasta":
		_montar_pasta()
	elif aba == "itens":
		_montar_itens()


func _limpar_outra() -> void:
	for ch in _outra.get_children():
		ch.queue_free()


# ---------------------------------------------------------------- Pasta (cartas)
func _montar_pasta() -> void:
	_limpar_outra()
	var cartas: Array = []
	for e in Game.equipe:
		cartas.append(e["id"])
	match Game.pasta_ordem:
		"nome":
			cartas.sort_custom(func(a, b): return String(GameData.faun(a)["nome"]) < String(GameData.faun(b)["nome"]))
		"elemento":
			cartas.sort_custom(func(a, b): return String(GameData.faun(a)["elemento"]) < String(GameData.faun(b)["elemento"]))
		"nivel":
			cartas.sort_custom(func(a, b): return Game.nivel_de(a) > Game.nivel_de(b))
	var cab := UIKit.hbox(16)
	_outra.add_child(cab)
	cab.add_child(UIKit.label("Pasta de cartas", 28, UIKit.MARFIM))
	cab.add_child(UIKit.pilula("%d %s" % [cartas.size(), "carta" if cartas.size() == 1 else "cartas"]))
	cab.add_child(UIKit.pilula("Cartinhas Faun: %d" % Game.total_cartas()))
	var ord := UIKit.hbox(6)
	_outra.add_child(ord)
	ord.add_child(UIKit.label("Organizar por:", 15, UIKit.TEXTO_SUAVE))
	for o in [["chegada", "Chegada"], ["nome", "Nome"], ["elemento", "Elemento"], ["nivel", "Nível"]]:
		var bo := UIKit.botao(o[1], 14, Vector2(110, 34))
		bo.name = "Ordem_" + o[0]
		bo.modulate = Color(1.25, 1.15, 0.7) if Game.pasta_ordem == o[0] else Color.WHITE
		bo.pressed.connect(func(): Game.pasta_ordem = o[0]; _montar_pasta())
		ord.add_child(bo)
	if cartas.is_empty():
		_outra.add_child(UIKit.label("Nenhuma carta ainda. Recrute um Faun para guardar a carta dele aqui.", 18, UIKit.TEXTO_SUAVE))
		return
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 14)
	_outra.add_child(g)
	for id in cartas:
		var d: Dictionary = GameData.faun(id)
		var v := UIKit.vbox(4)
		g.add_child(v)
		var b := Button.new()
		b.name = "Carta_" + id
		b.custom_minimum_size = Vector2(208, 290)
		b.focus_mode = Control.FOCUS_NONE
		var cor: Color = GameData.elemento(d["elemento"])["cor"]
		b.add_theme_stylebox_override("normal", UIKit.estilo(Color("0b1a30"), cor, 10, 3))
		b.add_theme_stylebox_override("hover", UIKit.estilo(Color("13263f"), UIKit.DOURADO, 10, 4))
		b.add_theme_stylebox_override("pressed", UIKit.estilo(Color("13263f"), UIKit.DOURADO, 10, 4))
		var tex: String = d.get("carta", "")
		var img := UIKit.imagem(GameData.tex(tex if tex != "" else d["arte"]), Vector2(196, 278))
		img.position = Vector2(6, 6)
		b.add_child(img)
		UIKit.ignorar_filhos(b)
		b.pressed.connect(func():
			_ver_carta = tex != ""
			_habs_reveladas = true
			_trocar_aba("faunpedia")
			_mostrar(id))
		v.add_child(b)
		var m: Dictionary = Game.membro(id)
		var rot := UIKit.label("%s · Nv %d" % [d["nome"], int(m.get("nivel", 1))], 15, Color.WHITE)
		rot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rot.custom_minimum_size = Vector2(208, 0)
		v.add_child(rot)


# ---------------------------------------------------------------- Itens
const ORDEM_ITENS := ["carta_verde", "carta_vermelha", "carta_azul", "carta_amarela", "frutinha", "petisco", "presente",
	"brinquedo", "diario", "binoculos", "bussola", "kit", "maleta", "fragmento", "protetor", "capa", "pasta", "faunpedia", "joia_suprema"]


func _desc_item(chave: String) -> String:
	var it: Dictionary = GameData.cfg("itens", {}).get(chave, {})
	var d := String(it.get("descricao", ""))
	match chave:
		"frutinha", "petisco", "presente":
			d += " (+%d de vínculo, varia com o temperamento)" % int(GameData.cfg("demo", {}).get("ganho", {}).get(chave, 0))
		"maleta":
			d += "  Suprimentos: %d/%d." % [Game.maleta_cargas, int(Game.regra("maleta_cargas", 3))]
		"carta_amarela":
			d += "  Obtidas na campanha: %d/%d." % [Game.amarelas_obtidas, int(Game.regra("amarela_teto_campanha", 4))]
	return d


func _montar_itens() -> void:
	_limpar_outra()
	var cab := UIKit.hbox(14)
	_outra.add_child(cab)
	cab.add_child(UIKit.label("Itens", 28, UIKit.MARFIM))
	cab.add_child(UIKit.pilula("Moedas: %d" % Game.moedas))
	cab.add_child(UIKit.pilula("Cartinhas: %d" % Game.total_cartas()))
	var catalogo: Dictionary = GameData.cfg("itens", {})
	var ordem: Array = ORDEM_ITENS.duplicate()
	for k in Game.itens.keys():
		if not ordem.has(k):
			ordem.append(k)
	var algum := false
	for k in ordem:
		var qtd := Game.qtd(k)
		if qtd <= 0:
			continue
		algum = true
		var it: Dictionary = catalogo.get(k, {})
		var p := UIKit.painel(Color("102038"), Color("2f4a72"), 2, 10)
		p.name = "Item_" + k
		_outra.add_child(p)
		var h := UIKit.hbox(18)
		p.add_child(h)
		h.add_child(_icone_item(k, String(it.get("arte", ""))))
		var v := UIKit.vbox(4)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		var linha := UIKit.hbox(12)
		v.add_child(linha)
		linha.add_child(UIKit.label(String(it.get("nome", k.capitalize())), 22, Color.WHITE))
		var tipo := String(it.get("tipo", ""))
		if tipo in ["consumivel", "carta"]:
			linha.add_child(UIKit.pilula("× %d" % qtd))
		else:
			linha.add_child(UIKit.pilula({"ferramenta": "Ferramenta", "equipamento": "Equipamento", "padrao": "Padrão", "progressao": "Progressão"}.get(tipo, ""), Color("7fe0ff"), 15))
		var ds := UIKit.label(_desc_item(k), 15, UIKit.TEXTO)
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ds.custom_minimum_size = Vector2(760, 0)
		v.add_child(ds)
		# ações
		if k in ["binoculos", "bussola"]:
			var bu := UIKit.botao("Usar", 16, Vector2(130, 42))
			bu.name = "Usar_" + k
			bu.pressed.connect(_usar_ferramenta.bind(k))
			h.add_child(bu)
		elif tipo == "equipamento":
			var quem := Game.equipado_em(k)
			var be := UIKit.botao("Em: %s" % (GameData.faun(quem)["nome"] if quem != "" else "ninguém"), 15, Vector2(170, 42))
			be.name = "Equipar_" + k
			be.pressed.connect(_trocar_equipamento.bind(k))
			h.add_child(be)
	if not algum:
		_outra.add_child(UIKit.label("A mochila está vazia.", 18, UIKit.TEXTO_SUAVE))


## Equipamento passa para o próximo Faun da equipe (ou para ninguém).
func _trocar_equipamento(item: String) -> void:
	var ids: Array = [""]
	for e in Game.equipe:
		ids.append(e["id"])
	var atual := Game.equipado_em(item)
	var prox: String = ids[(ids.find(atual) + 1) % ids.size()]
	if prox == "":
		Game.equipamentos.erase(item)
	else:
		Game.equipamentos[item] = prox
	_montar_itens()


func _usar_ferramenta(item: String) -> void:
	var cena = get_tree().current_scene
	_fechar()
	if cena and cena.has_method("usar_item"):
		cena.usar_item(item)


func _icone_item(chave: String, arte: String) -> Control:
	var tam := Vector2(96, 96)
	if arte != "" and GameData.tex(arte) != null:
		return UIKit.imagem(GameData.tex(arte), tam)
	# sem arte ainda: ícone simples desenhado
	var c := Control.new()
	c.custom_minimum_size = tam
	c.draw.connect(_desenhar_icone_item.bind(c, chave))
	return c


func _exit_tree() -> void:
	Game.fechar_modal()


func _montar_lista() -> void:
	_ids.clear()
	for e in Game.equipe:
		_ids.append(e["id"])
	for id in Game.faunpedia.keys():
		if not _ids.has(id):
			_ids.append(id)
	var na_equipe := Game.equipe.size()
	if na_equipe > 0:
		_lista.add_child(UIKit.label("EQUIPE", 14, UIKit.DOURADO))
		_lista.add_child(_grade(_ids.slice(0, na_equipe)))
	var avist: Array = []
	var chefes: Array = []
	for id in _ids.slice(na_equipe):
		(chefes if GameData.faun(id).get("chefe", false) else avist).append(id)
	if not avist.is_empty():
		_lista.add_child(UIKit.label("AVISTADOS", 14, UIKit.DOURADO))
		_lista.add_child(_grade(avist))
	if not chefes.is_empty():
		_lista.add_child(UIKit.label("CHEFES", 14, UIKit.DOURADO))
		_lista.add_child(_grade(chefes))
	if not Game.registros.is_empty():
		_lista.add_child(UIKit.label("REGISTROS", 14, UIKit.DOURADO))
		for r in Game.registros:
			var b := UIKit.botao(r["titulo"], 16, Vector2(260, 44))
			b.pressed.connect(_mostrar_registro.bind(r))
			_lista.add_child(b)
	if _ids.is_empty() and Game.registros.is_empty():
		_lista.add_child(UIKit.label("Nenhum registro ainda.", 16, UIKit.TEXTO_SUAVE))


func _grade(lista: Array) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	for id in lista:
		g.add_child(_item(id))
	return g


func _item(id: String) -> Control:
	var d: Dictionary = GameData.faun(id)
	var b := Button.new()
	b.custom_minimum_size = Vector2(128, 128)
	b.name = "item_" + id
	b.tooltip_text = d["nome"]
	b.focus_mode = Control.FOCUS_NONE
	var cor: Color = GameData.elemento(d["elemento"])["cor"]
	b.add_theme_stylebox_override("normal", UIKit.estilo(cor.darkened(0.6), Color("3a5f8f"), 10, 3))
	b.add_theme_stylebox_override("hover", UIKit.estilo(cor.darkened(0.5), UIKit.DOURADO, 10, 4))
	b.add_theme_stylebox_override("pressed", UIKit.estilo(cor.darkened(0.5), UIKit.DOURADO, 10, 4))
	var ic := UIKit.imagem(GameData.tex(d["arte"]), Vector2(116, 116))
	ic.position = Vector2(6, 6)
	b.add_child(ic)
	b.pressed.connect(func(): _habs_reveladas = true; _ver_carta = false; _mostrar(id))
	_botoes[id] = b
	return b


func _status_txt(id: String) -> String:
	var s: Dictionary = Game.faunpedia.get(id, {})
	var st: String = s.get("status", "")
	if s.get("bioma", "") != "":
		st += " · " + GameData.bioma(s["bioma"])["nome"]
	return st


func _mostrar(id: String) -> void:
	for ch in _det.get_children():
		ch.queue_free()
	if id == "" or not GameData.fauns.has(id):
		return
	foco = id
	var d: Dictionary = GameData.faun(id)
	var capturado: bool = (Game.faunpedia.get(id, {}).get("status", "") in ["Capturado", "Parceiro inicial"])
	var topo := UIKit.hbox(18)
	_det.add_child(topo)
	var ret := PanelContainer.new()
	ret.add_theme_stylebox_override("panel", UIKit.estilo(Color("13263f"), GameData.elemento(d["elemento"])["cor"], 14, 4))
	ret.mouse_filter = Control.MOUSE_FILTER_STOP
	ret.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	ret.name = "Retrato"
	topo.add_child(ret)
	var arte_atual: String = d["arte"]
	if not Game.membro(id).is_empty():
		arte_atual = AscensaoFX.arte_da_forma(id, Game.forma_de(id))
	var tex_path: String = d["carta"] if (_ver_carta and capturado and d.get("carta", "") != "") else arte_atual
	ret.add_child(UIKit.imagem(GameData.tex(tex_path), Vector2(260, 260 if not _ver_carta else 340)))
	UIKit.ignorar_filhos(ret)
	ret.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_habs_reveladas = true
			_mostrar(id))
	var info := UIKit.vbox(8)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	topo.add_child(info)
	info.add_child(UIKit.label(d["nome"], 40, Color.WHITE))
	var lin := UIKit.hbox(10)
	info.add_child(lin)
	var st := UIKit.pilula(_status_txt(id))
	st.name = "Status"
	lin.add_child(st)
	info.add_child(UIKit.selo_elemento(d["elemento"], 34))
	var m: Dictionary = Game.membro(id)
	if not m.is_empty():
		# Faun da equipe: nível, forma, XP e vínculo; atributos já escalados pelo nível
		var nv: int = int(m.get("nivel", 6))
		lin.add_child(UIKit.pilula("Nv %d · %s" % [nv, Progressao.forma(nv)]))
		for k in ["vida", "ataque", "defesa"]:
			info.add_child(UIKit.stat_linha(k, Progressao.atributo(int(d[k]), nv), 320, 22))
		var prox := Progressao.xp_para_subir(nv)
		var bx := ProgressBar.new()
		bx.custom_minimum_size = Vector2(320, 14)
		bx.show_percentage = false
		bx.max_value = prox
		bx.value = float(m.get("xp", 0.0))
		var fx := StyleBoxFlat.new()
		fx.bg_color = Color("3fb6e8")
		fx.set_corner_radius_all(6)
		bx.add_theme_stylebox_override("fill", fx)
		var hx := UIKit.hbox(10)
		hx.add_child(UIKit.imagem(HudFW.icone("xp"), Vector2(26, 26)))
		hx.add_child(UIKit.label("XP", 16, Color("7fe0ff")))
		hx.add_child(bx)
		hx.add_child(UIKit.label("%d/%d" % [int(m.get("xp", 0.0)), prox], 15, UIKit.TEXTO_SUAVE))
		info.add_child(hx)
		info.add_child(UIKit.rich((HudFW.bb_icone("especial", 22) + " [color=#c9a7ff]Carga do especial[/color] [b]%d[/b]   " + HudFW.bb_icone("vinculo", 22) + " [color=#9fe39b]Vínculo[/color] [b]%s[/b]%s") % [d["carga"], String.num(float(m.get("vinculo", 0.0)), 1), "   [color=#8a9bbb][font_size=13](anda com você: +10%)[/font_size][/color]" if Game.equipe[0]["id"] == id else ""], 17))
	else:
		for k in ["vida", "ataque", "defesa"]:
			info.add_child(UIKit.stat_linha(k, d[k], 320, 22))
		info.add_child(UIKit.rich("[color=#c9a7ff]Carga do especial[/color] [b]%d[/b]   [color=#8a9bbb][font_size=13]Atributos da ficha (nível 6) · forma Bebê[/font_size][/color]" % d["carga"], 17))
	var desc := UIKit.label(d.get("descricao", ""), 16, UIKit.TEXTO)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(500, 0)
	_det.add_child(desc)
	var acoes := UIKit.hbox(10)
	_det.add_child(acoes)
	if capturado and d.get("carta", "") != "":
		var bc := UIKit.botao("Ver ilustração" if _ver_carta else "Ver carta", 15, Vector2(170, 36))
		bc.pressed.connect(func(): _ver_carta = not _ver_carta; _mostrar(id))
		acoes.add_child(bc)
	if not Game.membro(id).is_empty() and id != Game.inicial_id and not so_ficha:
		var bl := UIKit.botao("Liberar", 15, Vector2(140, 36))
		bl.name = "Liberar"
		bl.pressed.connect(_liberar.bind(id))
		acoes.add_child(bl)
	for k in _botoes:
		var sel: bool = k == id
		var cor: Color = GameData.elemento(GameData.faun(k)["elemento"])["cor"]
		_botoes[k].add_theme_stylebox_override("normal", UIKit.estilo(cor.darkened(0.6), UIKit.DOURADO if sel else Color("3a5f8f"), 10, 5 if sel else 3))

	var e: Dictionary = d["especial"]
	_det.add_child(UIKit.rich("[color=#c9a7ff]Especial carregado · carga %d[/color]\n[b]%s[/b]: %s" % [d["carga"], e["nome"], e["texto"]], 18))
	if e.get("leitura", "") != "":
		_det.add_child(UIKit.rich("[color=#8a9bbb][font_size=14]Leitura na demo: %s[/font_size][/color]" % e["leitura"], 14))
	if d.has("habilidades"):
		if _habs_reveladas:
			var hb := "[color=#f2c230]Três habilidades[/color]"
			if d.get("provisorio", false):
				hb += " [color=#8a9bbb][font_size=13](provisórias)[/font_size][/color]"
			_det.add_child(UIKit.rich(hb, 19))
			for h in d["habilidades"]:
				_det.add_child(UIKit.rich("• [b]%s[/b]: %s" % [h["nome"], h["texto"]], 17))
		else:
			var dica := UIKit.label("Toque no retrato de %s pra conhecer as três habilidades." % d["nome"], 18, UIKit.DOURADO)
			dica.name = "DicaRetrato"
			_det.add_child(dica)
	# progressão: só as formas que o jogador já viu (as próximas ascensões são surpresa)
	var vistas: Array = Game.formas_vistas_de(id)
	var estagios_vistos: Array = []
	for s0 in d.get("estagios", []):
		if vistas.has(s0["estagio"]):
			estagios_vistos.append(s0)
	if not estagios_vistos.is_empty():
		_det.add_child(UIKit.rich("[color=#f2c230]Formas vistas[/color]", 19))
		var hs := UIKit.hbox(14)
		_det.add_child(hs)
		for s in estagios_vistos:
			var p := UIKit.painel(Color("102038"), Color("2f4a72"), 2, 10)
			p.custom_minimum_size = Vector2(395, 0)
			hs.add_child(p)
			var v := UIKit.vbox(4)
			p.add_child(v)
			var hh := UIKit.hbox(8)
			v.add_child(hh)
			hh.add_child(UIKit.imagem(GameData.tex(s["arte"]), Vector2(110, 110)))
			var vv := UIKit.vbox(2)
			hh.add_child(vv)
			vv.add_child(UIKit.label("%s %s" % [d["nome"], s["estagio"]], 18, UIKit.MARFIM))
			var nv_asc: int = int(Progressao.cfg("ascensoes").get(s["estagio"], 0))
			if nv_asc > 0:
				vv.add_child(UIKit.label("Ascende no nível %d" % nv_asc, 14, UIKit.TEXTO_SUAVE))
			if s.has("vida"):
				vv.add_child(UIKit.label("Vida %d · Atq %d · Def %d · Carga %d" % [s["vida"], s["ataque"], s["defesa"], s["carga"]], 14))
			if s.has("especial"):
				var tx := UIKit.rich("[b]%s[/b]: %s" % [s["especial"], s["texto"]], 14)
				tx.custom_minimum_size = Vector2(370, 0)
				v.add_child(tx)
	if d.get("arte_provisoria", "") != "":
		_det.add_child(UIKit.label("Arte na demo: " + d["arte_provisoria"], 13, UIKit.TEXTO_SUAVE))


func _mostrar_registro(r: Dictionary) -> void:
	for ch in _det.get_children():
		ch.queue_free()
	_det.add_child(UIKit.label(r["titulo"], 32, UIKit.MARFIM))
	_det.add_child(UIKit.label(r.get("sub", ""), 18, Color("7fe8ff")))
	var h := UIKit.hbox(14)
	_det.add_child(h)
	h.add_child(UIKit.imagem(GameData.tex(r["imagem"]), Vector2(300, 300)))
	if r.has("fundo"):
		h.add_child(UIKit.imagem(GameData.tex(r["fundo"]), Vector2(480, 300), true))
	var tx := UIKit.label(r["texto"], 18)
	tx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tx.custom_minimum_size = Vector2(800, 0)
	_det.add_child(tx)


func _fechar() -> void:
	if is_queued_for_deletion():
		return
	fechada.emit()
	queue_free()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("voltar") or e.is_action_pressed("faunpedia") or e.is_action_pressed("mochila"):
		get_viewport().set_input_as_handled()
		_fechar()


func _desenhar_icone_item(c: Control, chave: String) -> void:
	var m := c.custom_minimum_size / 2.0
	match chave:
		"frutinha":
			c.draw_circle(m + Vector2(0, 6), 30, Color("e8453c"))
			c.draw_circle(m + Vector2(-10, -4), 8, Color(1, 1, 1, 0.35))
			c.draw_line(m + Vector2(0, -22), m + Vector2(4, -36), Color("6b3e1f"), 4)
			c.draw_colored_polygon(PackedVector2Array([m + Vector2(4, -32), m + Vector2(22, -40), m + Vector2(14, -26)]), Color("4cbf4a"))
		"presente":
			c.draw_rect(Rect2(m + Vector2(-30, -16), Vector2(60, 46)), Color("8a5cd6"))
			c.draw_rect(Rect2(m + Vector2(-34, -26), Vector2(68, 14)), Color("a77ef0"))
			c.draw_rect(Rect2(m + Vector2(-5, -26), Vector2(10, 56)), UIKit.DOURADO)
			c.draw_circle(m + Vector2(-9, -30), 8, UIKit.DOURADO)
			c.draw_circle(m + Vector2(9, -30), 8, UIKit.DOURADO)
		_:
			c.draw_circle(m, 32, Color("2f4a72"))


## A Faunpedia devolve o Faun à natureza (pede confirmação com um 2º toque).
var _confirmar_liberar := ""


func _liberar(id: String) -> void:
	if _confirmar_liberar != id:
		_confirmar_liberar = id
		var b: Button = _det.find_child("Liberar", true, false)
		if b:
			b.text = "Confirmar?"
			b.modulate = Color(1.4, 0.8, 0.8)
		return
	_confirmar_liberar = ""
	if Game.liberar(id):
		for ch in _lista.get_children():
			ch.queue_free()
		_botoes.clear()
		_montar_lista()
		_mostrar(Game.inicial_id)
