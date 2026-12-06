class_name WorldBase
extends Node2D
## Base das cenas exploráveis: movimento com área caminhável e colisões, parceiro que segue,
## interações com E, objetivo no canto, Faunpedia (F) e menu (Esc).

var area := PackedVector2Array()
var bloqueios: Array = []      # [{pos: Vector2, raio: float}]
var interativos: Array = []    # [{id, pos, raio, rotulo, acao: Callable, ativo: Callable}]
var mundo: Node2D
var jogador: Actor
var parceiro: Actor
var velocidade := 240.0
var y_longe := 400.0
var y_perto := 720.0
var e_longe := 0.8
var e_perto := 1.0
var altura_jogador := 170.0
var altura_parceiro := 80.0

var _rastro: Array = []
var _prompt: Label
var _obj_painel: PanelContainer
var _util_mapa: HBoxContainer
var _tab: PanelContainer
var _tab_nome: Label
var _tab_icone: TextureRect
var _obj_label: Label
var _hud: CanvasLayer
var debug_area := false
var toque: TouchControls
var captura    # CapturaMapa (mapa aberto)
var itens_mapa # ItensMapa (mapa aberto)
var projetar: Callable   # mundo 2,5D: ponto do mundo → tela
var batalha: BatalhaCampo        # luta no mapa em andamento (ou null)
var selvagens: SelvagensMapa     # Fauns selvagens andando pelos biomas
var chefe: ChefeBioma            # área do chefe do bioma inicial (selo + pedestais)
var foco_camera := Vector2.INF   # durante a luta a câmera olha entre os lutadores


func _preparar_mundo(fundo: Texture2D) -> void:
	if fundo:
		var bg := Sprite2D.new()
		bg.texture = fundo
		bg.centered = false
		bg.scale = Vector2(1280.0 / fundo.get_width(), 720.0 / fundo.get_height())
		add_child(bg)
	mundo = Node2D.new()
	mundo.y_sort_enabled = true
	add_child(mundo)
	_hud = CanvasLayer.new()
	_hud.layer = 5
	add_child(_hud)
	_prompt = HudFW.label("", 15, HudFW.CREME)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.size = Vector2(320, 30)
	var sp := StyleBoxFlat.new()  # aviso (.notice da referência)
	sp.bg_color = HudFW.PAINEL
	sp.border_color = HudFW.FILETE
	sp.set_border_width_all(1)
	sp.set_corner_radius_all(7)
	sp.content_margin_left = 10
	sp.content_margin_right = 10
	sp.content_margin_top = 4
	sp.content_margin_bottom = 5
	_prompt.add_theme_stylebox_override("normal", sp)
	_prompt.visible = false
	add_child(_prompt)
	_prompt.z_index = 50
	var hud_raiz := Control.new()
	hud_raiz.theme = get_tree().root.theme
	hud_raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_raiz.size = Vector2(1280, 720)
	_hud.add_child(hud_raiz)
	# leitura da área (ícone do elemento + nome) e objetivo, no padrão do HUD (referência HTML)
	_tab = PanelContainer.new()
	_tab.name = "Area"
	var st := HudFW.painel()
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	_tab.add_theme_stylebox_override("panel", st)
	_tab.draw.connect(func(): HudFW.filete(_tab, Rect2(Vector2.ZERO, _tab.size), 14))
	_tab.position = Vector2(33, 33)
	_tab.visible = false
	hud_raiz.add_child(_tab)
	var th := UIKit.hbox(8)
	_tab.add_child(th)
	_tab_icone = UIKit.imagem(HudFW.icone("compass"), Vector2(26, 26))
	_tab_icone.modulate = HudFW.CARGA
	th.add_child(_tab_icone)
	_tab_nome = HudFW.label("", 17, HudFW.CREME)
	th.add_child(_tab_nome)
	_obj_painel = PanelContainer.new()
	var so := HudFW.painel(Vector4(10, 10, 10, 10))
	so.bg_color = Color(HudFW.PAINEL, 0.92)
	so.content_margin_top = 6
	so.content_margin_bottom = 7
	_obj_painel.add_theme_stylebox_override("panel", so)
	_obj_painel.draw.connect(func(): HudFW.filete(_obj_painel, Rect2(Vector2.ZERO, _obj_painel.size), 10))
	_obj_painel.position = Vector2(33, 88)
	_obj_painel.mouse_filter = Control.MOUSE_FILTER_STOP
	_obj_painel.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			alternar_detalhes())
	hud_raiz.add_child(_obj_painel)
	var oh := UIKit.hbox(8)
	_obj_painel.add_child(oh)
	var los := UIKit.imagem(HudFW.icone("missoes"), Vector2(22, 22))
	los.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	oh.add_child(los)
	_obj_label = HudFW.label("", 15, HudFW.CREME)
	oh.add_child(_obj_label)
	# utilidades (Itens, Cartinhas, Faunpedia, Menu) no alto à direita, como na referência
	_util_mapa = HBoxContainer.new()
	_util_mapa.name = "UtilidadesMapa"
	_util_mapa.add_theme_constant_override("separation", 7)
	_util_mapa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_raiz.add_child(_util_mapa)
	var bmo := HudFW.botao_util("Itens", "bag")
	bmo.name = "BotaoMochila"
	bmo.pressed.connect(func(): if not Game.bloqueado() and not _em_cena: _bandeja_itens())
	_util_mapa.add_child(bmo)
	var bc := HudFW.botao_util("Cartinhas", "card")
	bc.name = "BotaoCartinhas"
	bc.pressed.connect(func(): if not Game.bloqueado() and not _em_cena and captura: captura.lancar())
	_util_mapa.add_child(bc)
	var bmp := HudFW.botao_util("", "mapa")
	bmp.name = "BotaoMapa"
	bmp.tooltip_text = "Mapa e missões (M)"
	bmp.pressed.connect(func(): if not Game.bloqueado() and not _em_cena: alternar_detalhes())
	_util_mapa.add_child(bmp)
	var bl := HudFW.botao_util("", "book")
	bl.name = "BotaoFaunpedia"
	bl.tooltip_text = "Faunpedia"
	bl.pressed.connect(func(): if not Game.bloqueado() and not _em_cena: Game.abrir_faunpedia(Game.inicial_id))
	_util_mapa.add_child(bl)
	var bm := HudFW.botao_util("", "menu")
	bm.name = "BotaoMenu"
	bm.pressed.connect(func(): if not Game.bloqueado() and not _em_cena: _menu_pausa())
	_util_mapa.add_child(bm)
	_posicionar_util.call_deferred()
	if Game.toque():
		_criar_toque()
	else:
		Game.toque_detectado.connect(_criar_toque)


## Controles de toque (joystick + interagir). Também nascem no 1º toque, se o aparelho não se
## anunciou como celular (iPad no Safari, por exemplo).
func _criar_toque() -> void:
	if toque != null:
		return
	toque = TouchControls.new()
	toque.name = "Toque"
	add_child(toque)
	if batalha != null and batalha.ativa:
		toque.em_batalha = true


func titulo_area(nome: String, elemento: String = "") -> void:
	_tab_nome.text = nome
	_tab_icone.texture = HudFW.icone_elemento(elemento) if elemento != "" else HudFW.icone("mapa")
	_tab_icone.modulate = Color.WHITE
	_tab.visible = nome != ""
	_obj_painel.position.y = 88 if nome != "" else 33


func _posicionar_util() -> void:
	var bc: Control = _util_mapa.get_node("BotaoCartinhas")
	bc.visible = captura != null
	_util_mapa.reset_size()
	_util_mapa.position = Vector2(1280 - 33 - _util_mapa.size.x, 33)


## Bandeja de Itens da exploração (ferramentas de uso rápido + Mochila completa).
func _bandeja_itens() -> void:
	var ops: Array = []
	if itens_mapa and Game.qtd("binoculos") > 0:
		ops.append({"chave": "binoculos", "rotulo": "Binóculos", "sub": "observar", "icone": "lens"})
	if itens_mapa and Game.qtd("bussola") > 0:
		ops.append({"chave": "bussola", "rotulo": "Bússola", "sub": "apontar", "icone": "compass", "cor": HudFW.CARGA})
	var perto: Dictionary = selvagens._perto if selvagens else {}
	ops.append({"chave": "frutinha", "rotulo": "Frutinha (%d)" % Game.qtd("frutinha"), "sub": "dar ao Faun" if not perto.is_empty() else "chegue perto", "icone": "fruit", "cor": Color.WHITE, "ativo": not perto.is_empty() and Game.qtd("frutinha") > 0})
	ops.append({"chave": "mochila", "rotulo": "Abrir a Mochila", "sub": "Pasta · Itens", "icone": "bag"})
	Game.abrir_modal()
	var sel := SeletorItens.abrir(self, "Itens", ops)
	var k: String = await sel.escolhido
	Game.fechar_modal()
	match k:
		"mochila":
			Game.abrir_mochila("itens")
		"binoculos", "bussola":
			usar_item(k)
		"frutinha":
			if selvagens and not selvagens._perto.is_empty():
				var m := MenuAproximacao.abrir(self, selvagens._perto)
				await get_tree().process_frame
				m._acao("frutinha")


## Objetivo: na exploração mostra só a missão atual em UMA linha. A lista completa e o mapa
## aparecem sob demanda (toque/clique no objetivo, botão Mapa ou tecla M).
var _obj_completo := ""
var detalhes_mapa := false


func objetivo(txt: String) -> void:
	_obj_completo = txt
	_render_objetivo()


func _render_objetivo() -> void:
	var linhas := _obj_completo.split("\n", false)
	var txt := _obj_completo
	if not detalhes_mapa and linhas.size() > 1:
		txt = linhas[0]
		for l in linhas:
			if l.begins_with("• "):
				txt = l.trim_prefix("• ")
				break
		txt += "   ▸" if Game.toque() else "   ▸ M"
	_obj_label.text = txt
	_obj_painel.visible = txt != ""
	_obj_painel.reset_size()


func alternar_detalhes() -> void:
	detalhes_mapa = not detalhes_mapa
	_render_objetivo()


func escala_em(y: float) -> float:
	return lerpf(e_longe, e_perto, clampf((y - y_longe) / maxf(1.0, y_perto - y_longe), 0.0, 1.0))


func criar_jogador(pos: Vector2) -> void:
	var ex: Dictionary = Game.explorador()
	if ex.get("folha", "") != "" and GameData.tex(ex["folha"]) != null:
		jogador = Actor.new().setup_folha(
			GameData.tex(ex["folha"]), altura_jogador * 1.12, ex.get("folha_oito_direcoes", false)
		)
	else:
		jogador = Actor.new().setup(GameData.tex(ex["arte"]), altura_jogador)
	jogador.position = pos
	jogador.name = "Jogador"
	# animações extras do explorador (chiclete parado, lançar carta, vitória)
	var an: Dictionary = ex.get("anims", {})
	for nome in an:
		var dd: Dictionary = an[nome]
		var gg: Array = dd.get("grade", [4, 4])
		jogador.adicionar_anim(nome, GameData.tex(dd["folha"]), int(gg[0]), int(gg[1]), float(dd.get("fps", 10)), bool(dd.get("por_dir", false)))
		if nome == "transicao":
			jogador.transicao_comecar = bool(dd.get("ao_comecar", true))
			jogador.transicao_parar = bool(dd.get("ao_parar", false))
	if ResourceLoader.exists("res://assets/modelos3d/%s.glb" % Game.explorador_id):
		jogador.set_meta("modelo3d", Game.explorador_id)
	mundo.add_child(jogador)
	jogador.definir_prof(escala_em(pos.y))


func criar_parceiro(pos: Vector2) -> void:
	var d: Dictionary = GameData.faun(Game.inicial_id)
	var forma := Game.forma_de(Game.inicial_id)
	parceiro = FaunSprites.ator(Game.inicial_id, forma, GameData.altura_faun(Game.inicial_id, altura_parceiro, forma))
	if parceiro == null:
		parceiro = Actor.new()
		parceiro.largura_max = GameData.altura_faun(Game.inicial_id, altura_parceiro) * 1.45
		parceiro.espelhar_base = GameData.olha_esquerda(Game.inicial_id)
		parceiro.setup(GameData.tex(d["arte"]), GameData.altura_faun(Game.inicial_id, altura_parceiro))
	parceiro.position = pos
	parceiro.name = "Parceiro"
	parceiro.set_meta("faun_id", Game.inicial_id)
	mundo.add_child(parceiro)
	parceiro.definir_prof(escala_em(pos.y))
	_rastro.clear()


func livre(p: Vector2) -> bool:
	var atual: Vector2 = jogador.position if jogador else p
	if area.size() > 2 and not Geometry2D.is_point_in_polygon(p, area) and Geometry2D.is_point_in_polygon(atual, area):
		return false
	for b in bloqueios:
		var dn: float = p.distance_to(b["pos"])
		# bloqueia entrar no círculo, mas sempre permite se afastar dele
		if dn < b["raio"] and dn < atual.distance_to(b["pos"]):
			return false
	return true


func _physics_process(dt: float) -> void:
	if jogador == null:
		return
	if batalha != null and batalha.ativa:
		jogador.andando = false
		_atualizar_prompt()
		return
	var dir := Vector2.ZERO
	if not Game.bloqueado() and not _em_cena:
		dir = Input.get_vector("mover_esq", "mover_dir", "mover_cima", "mover_baixo")
	jogador.andando = dir.length() > 0.1
	if jogador.andando:
		var passo := dir * velocidade * dt * (0.6 + 0.4 * jogador.escala_prof)
		var alvo := jogador.position + passo
		if livre(alvo):
			jogador.position = alvo
		elif livre(jogador.position + Vector2(passo.x, 0)):
			jogador.position.x += passo.x
		elif livre(jogador.position + Vector2(0, passo.y)):
			jogador.position.y += passo.y
		jogador.direcao(dir)
		jogador.definir_prof(escala_em(jogador.position.y))
		_rastro.append(jogador.position)
		if _rastro.size() > 60:
			_rastro.pop_front()
	_seguir(dt)
	_atualizar_prompt()


var _em_cena := false  # cena roteirizada controla os atores


func _seguir(dt: float) -> void:
	if parceiro == null or _em_cena or not parceiro.get_meta("segue", true):
		if parceiro:
			parceiro.andando = false
		return
	var alvo: Vector2 = _rastro[maxi(0, _rastro.size() - 22)] if _rastro.size() >= 22 else jogador.position + Vector2(-60, 10)
	var d := alvo - parceiro.position
	if d.length() > 40.0:
		var mv := d.normalized() * velocidade * 1.05 * dt
		parceiro.position += mv
		parceiro.andando = true
		parceiro.direcao(mv)
	else:
		parceiro.andando = false
	parceiro.definir_prof(escala_em(parceiro.position.y))


func _interativo_proximo() -> Dictionary:
	var melhor := {}
	var md := INF
	if chefe:
		var cv := chefe.interativo()
		if not cv.is_empty():
			return cv
	if selvagens:
		var sv := selvagens.interativo()
		if not sv.is_empty():
			melhor = sv
			md = jogador.position.distance_to(sv["pos"])
	for it in interativos:
		var ativo: bool = it["ativo"].call() if it.has("ativo") else true
		if not ativo:
			continue
		var dd: float = jogador.position.distance_to(it["pos"])
		if dd < it["raio"] and dd < md:
			md = dd
			melhor = it
	return melhor


func _atualizar_prompt() -> void:
	var sem_ui := Game.camada_ui().get_child_count() == 0
	var em_luta := batalha != null and batalha.ativa
	_obj_painel.visible = _obj_label.text != "" and sem_ui and not em_luta
	_tab.visible = _tab_nome.text != "" and sem_ui
	var mm := _hud.get_child(0).get_node_or_null("Minimapa")
	if mm:
		mm.visible = detalhes_mapa and not em_luta
	if Game.bloqueado() or _em_cena or (batalha != null and batalha.ativa):
		_prompt.visible = false
		if toque: toque.definir_acao("")
		return
	var it := _interativo_proximo()
	if toque:
		toque.definir_acao("" if it.is_empty() else it["rotulo"])
	if it.is_empty():
		_prompt.visible = false
		return
	_prompt.visible = true
	_prompt.text = it["rotulo"] if toque else "E — %s" % it["rotulo"]
	_prompt.reset_size()
	var p: Vector2 = it.get("prompt_pos", it["pos"] + Vector2(0, -90))
	if projetar.is_valid():
		p = projetar.call(it["pos"])
	_prompt.position = p - Vector2(_prompt.size.x / 2.0, 0)


func _unhandled_input(e: InputEvent) -> void:
	if Game.bloqueado() or _em_cena or jogador == null or (batalha != null and batalha.ativa):
		return
	if (e.is_action_pressed("interagir") or e.is_action_pressed("confirmar")) and not Game.recem_fechado():
		var it := _interativo_proximo()
		if not it.is_empty():
			get_viewport().set_input_as_handled()
			jogador.andando = false
			it["acao"].call()
	elif e.is_action_pressed("faunpedia"):
		get_viewport().set_input_as_handled()
		Game.abrir_faunpedia(Game.inicial_id)
	elif e.is_action_pressed("mochila"):
		get_viewport().set_input_as_handled()
		Game.abrir_mochila("pasta")
	elif e.is_action_pressed("mapa_missoes"):
		get_viewport().set_input_as_handled()
		alternar_detalhes()
	elif e.is_action_pressed("voltar"):
		get_viewport().set_input_as_handled()
		_menu_pausa()


func _menu_pausa() -> void:
	var salvo := Game.salvar() if has_method("pode_salvar") else false
	var c := ConfirmBox.perguntar("Pausa", "Licença de %s · Parceiro: %s%s" % [Game.explorador().get("nome", ""), Game.nome_inicial() if Game.inicial_id != "" else "-", "\nJogo salvo." if salvo else ""], null, "Continuar", "Menu principal", UIKit.COR_VERMELHO)
	var sim: bool = await c.respondeu
	if not sim:
		Game.ir("menu")


## Move um ator até um ponto (cena roteirizada).
func andar_ate(a: Actor, alvo: Vector2, vel: float = 220.0) -> void:
	var dist := a.position.distance_to(alvo)
	if dist < 2.0:
		return
	a.andando = true
	a.direcao(alvo - a.position)
	var tw := create_tween()
	tw.tween_method(func(p: Vector2):
		a.position = p
		a.definir_prof(escala_em(p.y)), a.position, alvo, dist / vel)
	await tw.finished
	a.andando = false


func mostrar_debug() -> void:
	var pl := Polygon2D.new()
	pl.polygon = area
	pl.color = Color(0, 1, 0, 0.18)
	add_child(pl)
	var ln := Line2D.new()
	ln.points = area + PackedVector2Array([area[0]])
	ln.width = 2
	ln.default_color = Color.LIME
	add_child(ln)
	for b in bloqueios:
		var c := Polygon2D.new()
		var pts := PackedVector2Array()
		for k in 16:
			pts.append(b["pos"] + Vector2(cos(TAU * k / 16.0), sin(TAU * k / 16.0)) * b["raio"])
		c.polygon = pts
		c.color = Color(1, 0, 0, 0.3)
		add_child(c)


# ---------------- batalha no mapa ----------------
func iniciar_batalha(a: Actor, dados: Dictionary) -> void:
	if (batalha != null and batalha.ativa) or Game.bloqueado() or _em_cena or not is_instance_valid(a):
		return
	jogador.andando = false
	batalha = BatalhaCampo.new()
	batalha.name = "BatalhaCampo"
	add_child(batalha)
	batalha.iniciar(self, a, dados)
	_hud_mapa(false)
	if toque:
		toque.em_batalha = true


func fim_batalha() -> void:
	batalha = null
	_hud_mapa(true)
	if toque:
		toque.em_batalha = false


## Esconde o HUD da exploração (objetivo, aba do bioma, minimapa) durante a luta.
func _hud_mapa(v: bool) -> void:
	var mm = get("minimapa")
	for n in [_obj_painel, _tab, _util_mapa, mm.get_parent() if mm else null]:
		if n:
			var ctl: CanvasItem = n
			ctl.modulate.a = 1.0 if v else 0.0


func tremer(v: float) -> void:
	var m = get("m3d")
	if m:
		m.tremor = maxf(m.tremor, v)


## Depois da ascensão o parceiro troca de arte no mapa.
func trocar_forma_parceiro(forma: String) -> void:
	if parceiro == null:
		return
	var tex := GameData.tex(AscensaoFX.arte_da_forma(Game.inicial_id, forma))
	parceiro.espelhar_base = GameData.olha_esquerda(Game.inicial_id, forma)
	parceiro.setup(tex, GameData.altura_faun(Game.inicial_id, altura_parceiro, forma))


func aviso(txt: String) -> void:
	DialogueBox.falar([{"quem": "narrador", "texto": txt}])


## Usa uma ferramenta de exploração vinda da Mochila.
func usar_item(item: String) -> void:
	if itens_mapa:
		itens_mapa.usar(item)
	else:
		aviso("Use isso no mapa aberto.")


## Gah lança a Cartinha: vira para o alvo, toca a animação e espera o quadro em que a carta sai.
func animar_lancamento(alvo: Vector2) -> void:
	if jogador == null:
		return
	jogador.direcao(alvo - jogador.position)
	if jogador.tocar("lancar_carta"):
		await get_tree().create_timer(0.2).timeout
