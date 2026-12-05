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
	_prompt = UIKit.label("", 17, Color.WHITE, true)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.size = Vector2(320, 30)
	_prompt.add_theme_stylebox_override("normal", UIKit.estilo(Color(0.05, 0.1, 0.2, 0.85), UIKit.DOURADO, 8, 2))
	_prompt.visible = false
	add_child(_prompt)
	_prompt.z_index = 50
	var hud_raiz := Control.new()
	hud_raiz.theme = get_tree().root.theme
	hud_raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_raiz.size = Vector2(1280, 720)
	_hud.add_child(hud_raiz)
	# aba com o nome da área (ícone do elemento) e objetivo em pílula
	_tab = PanelContainer.new()
	var st := (UIKit.aba("", 26).get_theme_stylebox("panel") as StyleBoxFlat).duplicate()
	st.content_margin_left = 16
	st.content_margin_right = 30
	_tab.add_theme_stylebox_override("panel", st)
	_tab.position = Vector2(16, 12)
	_tab.visible = false
	hud_raiz.add_child(_tab)
	var th := UIKit.hbox(10)
	_tab.add_child(th)
	_tab_icone = UIKit.imagem(null, Vector2(34, 34))
	th.add_child(_tab_icone)
	_tab_nome = UIKit.label("", 26, Color.WHITE, true)
	_tab_nome.uppercase = true
	_tab_nome.add_theme_constant_override("outline_size", 8)
	th.add_child(_tab_nome)
	_obj_painel = PanelContainer.new()
	var so := UIKit.estilo(Color(0.05, 0.12, 0.24, 0.9), Color("2f78b8"), 12, 2)
	so.content_margin_left = 14
	so.content_margin_top = 4
	so.content_margin_bottom = 4
	_obj_painel.add_theme_stylebox_override("panel", so)
	_obj_painel.position = Vector2(30, 66)
	hud_raiz.add_child(_obj_painel)
	var oh := UIKit.hbox(10)
	_obj_painel.add_child(oh)
	var los := Control.new()
	los.custom_minimum_size = Vector2(16, 24)
	los.draw.connect(func(): los.draw_colored_polygon(PackedVector2Array([Vector2(8, 4), Vector2(15, 12), Vector2(8, 20), Vector2(1, 12)]), UIKit.DOURADO))
	oh.add_child(los)
	_obj_label = UIKit.label("", 19)
	oh.add_child(_obj_label)
	# livro (Faunpedia) e menu
	var bl := UIKit.botao_icone("livro")
	bl.name = "BotaoFaunpedia"
	bl.position = Vector2(1132, 12)
	bl.pressed.connect(func(): if not Game.bloqueado() and not _em_cena: Game.abrir_faunpedia(Game.inicial_id))
	hud_raiz.add_child(bl)
	var bmo := UIKit.botao_icone("mochila")
	bmo.name = "BotaoMochila"
	bmo.position = Vector2(1060, 12)
	bmo.pressed.connect(func(): if not Game.bloqueado() and not _em_cena: Game.abrir_mochila("pasta"))
	hud_raiz.add_child(bmo)
	var bm := UIKit.botao_icone("menu")
	bm.name = "BotaoMenu"
	bm.position = Vector2(1204, 12)
	bm.pressed.connect(func(): if not Game.bloqueado() and not _em_cena: _menu_pausa())
	hud_raiz.add_child(bm)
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
	_tab_icone.texture = GameData.tex(GameData.elemento(elemento)["icone"]) if elemento != "" else null
	_tab_icone.visible = elemento != ""
	_tab.visible = nome != ""
	var sta := _tab.get_theme_stylebox("panel") as StyleBoxFlat
	sta.bg_color = (GameData.elemento(elemento)["cor"] as Color).darkened(0.05) if elemento != "" else UIKit.COR_AZUL
	_obj_painel.position.y = 66 if nome != "" else 14


func objetivo(txt: String) -> void:
	_obj_label.text = txt
	_obj_painel.visible = txt != ""
	_obj_painel.reset_size()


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
	if ResourceLoader.exists("res://assets/modelos3d/%s.glb" % Game.explorador_id):
		jogador.set_meta("modelo3d", Game.explorador_id)
	mundo.add_child(jogador)
	jogador.definir_prof(escala_em(pos.y))


func criar_parceiro(pos: Vector2) -> void:
	var d: Dictionary = GameData.faun(Game.inicial_id)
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
		parceiro.olhar(mv.x)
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
	_obj_painel.visible = _obj_label.text != "" and sem_ui
	_tab.visible = _tab_nome.text != "" and sem_ui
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
	elif e.is_action_pressed("voltar"):
		get_viewport().set_input_as_handled()
		_menu_pausa()


func _menu_pausa() -> void:
	var c := ConfirmBox.perguntar("Pausa", "Licença de %s · Parceiro: %s" % [Game.explorador().get("nome", ""), Game.nome_inicial() if Game.inicial_id != "" else "-"], null, "Continuar", "Menu principal", UIKit.COR_VERMELHO)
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
	for n in [_obj_painel, _tab, mm.get_parent() if mm else null]:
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
