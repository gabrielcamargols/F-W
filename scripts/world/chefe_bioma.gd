class_name ChefeBioma
extends Node
## Área do chefe do bioma inicial (demo):
##  - o chefe fica dentro de uma barreira (selo) perto do centro do bioma;
##  - três pedestais com símbolos (☾ ☀ ★) em volta; uma placa traz o enigma da ordem;
##  - o selo só responde depois das missões básicas (amizade + captura em combate)
##    e só à energia de um Faun nativo do bioma (do mesmo elemento) que esteja na equipe;
##  - ativando os pedestais na ordem certa, a barreira some e dá para desafiar o chefe.

const T := 64.0

var w
var bid := ""
var dados_chefe: Dictionary
var pos_chefe := Vector2.ZERO
var raio_barreira := 3.4 * T
var barreira := true
var chefe_ator: Actor
var pedestais: Array = []   # {a: Actor, simbolo, pos}
var placa_pos := Vector2.ZERO
var _decal: Node2D
var _rotulos: Array = []
var _t := 0.0
var alcancaveis: Dictionary = {}   # blocos que se alcança a pé desde a cidade
var _farol: MeshInstance3D
var selo_ativo := false     # puzzle do selo (desligado por enquanto: demo.selo.ativo)


func setup(p_w) -> void:
	w = p_w
	if Game.biomas_liberados.is_empty():
		return
	bid = Game.bioma_campanha()
	dados_chefe = GameData.cfg("demo", {}).get("chefes", {}).get(bid, {})
	if dados_chefe.is_empty() or not w.g.centros.has(bid):
		return
	# a área do chefe fica no fundo do bioma: do centro do bioma, mais longe da cidade
	var c_b := _px(w.g.centros[bid])
	var c_m := _px(w.g.centro)
	var fundo: Vector2 = c_b + (c_b - c_m).normalized() * 16.0 * T
	pos_chefe = _lugar_alcancavel(c_b, fundo)
	_limpar_arena()
	selo_ativo = bool(GameData.cfg("demo", {}).get("selo", {}).get("ativo", false))
	barreira = selo_ativo and not Game.missoes.get("selo", false)
	if not selo_ativo:
		placa_pos = Vector2.INF
		_criar_chefe()
		return
	# pedestais em volta
	var simbolos: Array = GameData.cfg("demo", {}).get("selo", {}).get("simbolos", ["☾", "☀", "★"])
	var embaralhado := [simbolos[1], simbolos[2], simbolos[0]]  # fora de ordem no mapa
	for i in 3:
		var ang := -PI / 2.0 + (i - 1) * 1.15
		var p := _livre_perto(pos_chefe + Vector2(cos(ang), sin(ang)) * (raio_barreira + 2.2 * T))
		var a := Actor.new()
		var tex_c := "res://assets/mundo/cristal_%s_0.png" % bid
		a.setup(load(tex_c) if ResourceLoader.exists(tex_c) else load("res://assets/cidade/totem.png"), 96.0)
		a.position = p
		a.name = "Pedestal_%d" % i
		w.mundo.add_child(a)
		a.definir_prof(w.escala_em(p.y))
		pedestais.append({"a": a, "simbolo": embaralhado[i], "pos": p})
	placa_pos = _livre_perto(pos_chefe + Vector2(0, raio_barreira + 3.6 * T))
	var pl := Actor.new()
	pl.setup(load("res://assets/mapa/placa.png") if ResourceLoader.exists("res://assets/mapa/placa.png") else load("res://assets/cidade/marcador.png"), 70.0)
	pl.position = placa_pos
	w.mundo.add_child(pl)
	pl.definir_prof(w.escala_em(placa_pos.y))
	_criar_chefe()


func _criar_chefe() -> void:
	if not Game.missoes.get("chefe", false):
		var alt: float = GameData.altura_faun(dados_chefe["base"], w.altura_parceiro, "Adulto") * float(GameData.cfg("demo", {}).get("chefe", {}).get("escala_visual", 3.4))
		chefe_ator = FaunSprites.ator(String(dados_chefe.get("sprites", "")), "chefe", alt)
		if chefe_ator == null:
			chefe_ator = Actor.new()
			chefe_ator.largura_max = alt * 1.6
			chefe_ator.espelhar_base = String(dados_chefe.get("olha", "esquerda")) != "direita"
			# no mapa, a arte simplificada (blocos de cor) quando existir; cartas usam a oficial
			chefe_ator.setup(load(String(dados_chefe.get("arte_mapa", dados_chefe["arte"]))), alt)
		chefe_ator.position = pos_chefe
		chefe_ator.name = "Chefe"
		w.mundo.add_child(chefe_ator)
		chefe_ator.definir_prof(w.escala_em(pos_chefe.y))
	_montar_farol()
	_decal = Node2D.new()
	_decal.z_index = 4
	_decal.draw.connect(_desenhar)
	w.call_deferred("_add_decal_chao", _decal)


## Escolhe o lugar do chefe só entre os blocos que o jogador consegue ALCANÇAR a pé a partir
## da cidade (busca em largura respeitando penhascos, água e cercas). Fica o mais perto possível
## do "fundo" do bioma, numa área aberta para a luta.
func _lugar_alcancavel(c_b: Vector2, fundo: Vector2) -> Vector2:
	var W: int = w.W
	var H: int = w.H
	var bloq: String = w.BLOQ
	var ini := Vector2i(w.g.centro)
	# semente: bloco livre mais perto do centro da cidade
	var achou := false
	for r in range(0, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t := ini + Vector2i(dx, dy)
				if not achou and t.x >= 0 and t.y >= 0 and t.x < W and t.y < H and not bloq.contains(w.ch(t.x, t.y)):
					ini = t
					achou = true
	var visto := {ini: true}
	var fila: Array[Vector2i] = [ini]
	# de barco também se chega: os cais das ilhas contam como ponto de partida
	for il in w.g.ilhas:
		var cs: Vector2i = il.get("cais", Vector2i(-1, -1))
		if cs.x >= 0 and not visto.has(cs):
			visto[cs] = true
			fila.append(cs)
	# chefe numa ilha específica (data/config.json → demo.chefe.ilha: {"lagoa": "domini"})
	var ilha_alvo := String(GameData.cfg("demo", {}).get("chefe", {}).get("ilha", {}).get(bid, ""))
	var cand: Array = []
	var i := 0
	while i < fila.size():
		var t: Vector2i = fila[i]
		i += 1
		if w._bid(t.x, t.y) == bid and (ilha_alvo == "" or String(w.g.ilha_em(t).get("id", "")) == ilha_alvo) and _longe_dos_cais(t):
			cand.append(t)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t + d
			if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H or visto.has(n):
				continue
			if bloq.contains(w.ch(n.x, n.y)) or not w.g.pode_passar(t, n):
				continue
			visto[n] = true
			fila.append(n)
	alcancaveis = visto
	if cand.is_empty():
		return c_b
	# mais perto do fundo do bioma primeiro; exige área aberta em volta
	cand.sort_custom(func(a, b): return _px(a).distance_squared_to(fundo) < _px(b).distance_squared_to(fundo))
	var melhor: Vector2i = cand[0]
	var nota := -1
	for k in mini(cand.size(), 2500):
		var q := _px(cand[k])
		var viz := _vizinhos_alcancaveis(cand[k], 4)
		if _area_livre(q) and viz >= 76:   # arena de 9×9 blocos quase toda andável
			return q
		if viz > nota:   # ilha pequena: fica no lugar mais aberto que houver
			nota = viz
			melhor = cand[k]
	return _px(melhor)


## Arena limpa: sem árvores 3D nem pedras, cristais e arbustos no meio da luta.
func _limpar_arena() -> void:
	var raio := raio_barreira + 1.5 * T
	var mudou := false
	var antes: int = w.g.arvores3d.size()
	w.g.arvores3d = w.g.arvores3d.filter(func(a): return _px(a["tile"]).distance_to(pos_chefe) > raio)
	mudou = w.g.arvores3d.size() != antes
	var c := Vector2i(pos_chefe / T)
	var rt := int(ceil(raio / T))
	for y in range(c.y - rt, c.y + rt + 1):
		for x in range(c.x - rt, c.x + rt + 1):
			if _px(Vector2i(x, y)).distance_to(pos_chefe) <= raio and w.ch(x, y) in "o*bT":
				w.g.por_(x, y, ".")
				mudou = true
	if not mudou:
		return
	if w.m3d:
		w.m3d._indexar_arvores()
	for k in w.chunks.keys():
		var centro_k: Vector2 = (Vector2(k) + Vector2(0.5, 0.5)) * w.CHUNK * T
		if centro_k.distance_to(pos_chefe) < (w.CHUNK * T) + raio:
			(w.chunks[k] as Node).queue_free()
			w.chunks.erase(k)
			if w.m3d:
				w.m3d.chunk_removido(k)
	if w.jogador:
		w._atualizar_chunks(true)


## A arena não fica em cima do cais (o barco chega e a luta começa sem querer).
func _longe_dos_cais(t: Vector2i) -> bool:
	var lista: Array = [w.g.porto]
	for il in w.g.ilhas:
		lista.append(il.get("cais", Vector2i(-999, -999)))
	for c in lista:
		if c.x >= 0 and Vector2(t).distance_to(Vector2(c)) < 8.0:
			return false
	return true


func _vizinhos_alcancaveis(t: Vector2i, r := 2) -> int:
	var n := 0
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if alcancaveis.has(t + Vector2i(dx, dy)):
				n += 1
	return n


func _px(t: Vector2i) -> Vector2:
	return Vector2(t.x * T + T / 2.0, t.y * T + T / 2.0)


func _area_livre(p: Vector2) -> bool:
	var n := 0
	for k in 16:
		if w.livre(p + Vector2(raio_barreira * 0.8, 0).rotated(k * TAU / 16.0)):
			n += 1
	return w.livre(p) and n >= 12


func _livre_perto(p: Vector2) -> Vector2:
	if w.livre(p):
		return p
	for r in range(1, 12):
		for k in 12:
			var q: Vector2 = p + Vector2(r * T * 0.5, 0).rotated(k * TAU / 12.0)
			if w.livre(q):
				return q
	return p


## Coluna de luz sobre a área do chefe: dá para ver de longe onde ele está.
func _montar_farol() -> void:
	if Game.missoes.get("chefe", false) or w.m3d == null or not bool(GameData.cfg("demo", {}).get("chefe", {}).get("farol", true)):
		return
	var m := CylinderMesh.new()
	m.top_radius = 0.35
	m.bottom_radius = 0.8
	m.height = 11.0
	m.cap_top = false
	m.cap_bottom = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.85, 0.5, 0.5)
	mat.disable_receive_shadows = true
	mat.no_depth_test = false
	m.material = mat
	_farol = MeshInstance3D.new()
	_farol.mesh = m
	_farol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var h: float = w.m3d._altura_px(pos_chefe)
	_farol.position = Mundo3D.p3(pos_chefe, h + 5.5)   # mais baixo que a câmera: nunca cobre a tela
	w.m3d.add_child(_farol)


## A barreira bloqueia a passagem (usado por world.livre).
func bloqueia(p: Vector2) -> bool:
	return barreira and p.distance_to(pos_chefe) < raio_barreira


func _process(dt: float) -> void:
	if is_instance_valid(_farol):
		if Game.missoes.get("chefe", false):
			_farol.queue_free()
		else:
			var mt := (_farol.mesh as CylinderMesh).material as StandardMaterial3D
			# de perto some (o chefe já está à vista e a luz não pode cobri-lo)
			var perto := clampf((w.jogador.position.distance_to(pos_chefe) / T - 6.0) / 8.0, 0.0, 1.0) if w.jogador else 1.0
			# atrás/embaixo da câmera a coluna ficaria enorme na tela: some (a seta guia)
			var cz: float = w.m3d.cam.global_position.z
			perto *= clampf((cz - 6.0 - pos_chefe.y / T) / 6.0, 0.0, 1.0)
			mt.albedo_color.a = (0.4 + 0.15 * sin(Time.get_ticks_msec() / 400.0)) * perto
			_farol.visible = perto > 0.01
	_t += dt
	if _decal:
		_decal.queue_redraw()
	_atualizar_rotulos()
	if chefe_ator and is_instance_valid(chefe_ator) and not (w.batalha and w.batalha.ativa):
		chefe_ator.direcao(w.jogador.position - chefe_ator.position)


func _desenhar() -> void:
	# arena do chefe marcada no chão (anéis dourados pulsando) enquanto ele não foi vencido
	if not barreira and not Game.missoes.get("chefe", false) and pos_chefe != Vector2.ZERO \
			and not (w.batalha and w.batalha.ativa):
		var pul := 0.5 + 0.5 * sin(_t * 2.5)
		_decal.draw_arc(pos_chefe, raio_barreira, 0, TAU, 96, Color(1, 0.82, 0.3, 0.55 + 0.3 * pul), 8)
		_decal.draw_arc(pos_chefe, raio_barreira - 18, 0, TAU, 96, Color(1, 0.4, 0.2, 0.45), 4)
		_decal.draw_arc(pos_chefe, raio_barreira + 14 + pul * 14, 0, TAU, 96, Color(1, 0.82, 0.3, 0.35 * (1.0 - pul)), 4)
	if barreira:
		var a := 0.35 + 0.15 * sin(_t * 2.0)
		_decal.draw_circle(pos_chefe, raio_barreira, Color(0.75, 0.45, 1.0, a * 0.35))
		_decal.draw_arc(pos_chefe, raio_barreira, 0, TAU, 96, Color(0.85, 0.6, 1.0, 0.9), 7)
		_decal.draw_arc(pos_chefe, raio_barreira - 14, 0, TAU, 96, Color(1, 0.9, 0.5, 0.6), 3)
	for i in pedestais.size():
		var pd: Dictionary = pedestais[i]
		var ativo: bool = pd["simbolo"] in Game.selo_ordem or not barreira
		_decal.draw_circle(pd["pos"], 46, Color(1, 0.85, 0.3, 0.55) if ativo else Color(0.3, 0.3, 0.4, 0.4))
		_decal.draw_arc(pd["pos"], 46, 0, TAU, 32, Color(1, 0.9, 0.5, 0.9) if ativo else Color(0.8, 0.8, 0.9, 0.6), 3)


func _atualizar_rotulos() -> void:
	if w._hud == null or not w.projetar.is_valid():
		return
	if _rotulos.is_empty():
		for i in pedestais.size():
			var l := UIKit.label(pedestais[i]["simbolo"], 34, Color("ffe27a"), true)
			l.add_theme_constant_override("outline_size", 8)
			l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
			w._hud.add_child(l)
			_rotulos.append(l)
	var longe: bool = w.jogador.position.distance_to(pos_chefe) > 1100.0 or (w.batalha and w.batalha.ativa) or Game.bloqueado()
	for i in _rotulos.size():
		var l: Label = _rotulos[i]
		l.visible = not longe
		l.position = w.projetar.call(pedestais[i]["pos"], 2.0) - Vector2(14, 30)


# ---------------- interação ----------------
func interativo() -> Dictionary:
	if bid == "":
		return {}
	var pj: Vector2 = w.jogador.position
	for i in pedestais.size():
		var pd: Dictionary = pedestais[i]
		if pj.distance_to(pd["pos"]) < 110.0 and barreira:
			return {"id": "pedestal_%d" % i, "pos": pd["pos"], "raio": 9999.0,
				"rotulo": "Tocar o pedestal %s" % pd["simbolo"], "acao": _tocar.bind(i)}
	if placa_pos != Vector2.INF and pj.distance_to(placa_pos) < 100.0:
		return {"id": "placa_selo", "pos": placa_pos, "raio": 9999.0, "rotulo": "Ler a placa", "acao": _ler_placa}
	if chefe_ator and is_instance_valid(chefe_ator) and not barreira and pj.distance_to(pos_chefe) < 260.0:
		return {"id": "chefe", "pos": pos_chefe, "raio": 9999.0, "rotulo": "Desafiar %s" % dados_chefe["nome"], "acao": _desafiar}
	if chefe_ator and barreira and pj.distance_to(pos_chefe) < raio_barreira + 90.0:
		return {"id": "barreira", "pos": pos_chefe, "raio": 9999.0, "rotulo": "Examinar o selo", "acao": _examinar}
	return {}


func _ler_placa() -> void:
	var enigma: String = GameData.cfg("demo", {}).get("selo", {}).get("enigma", "")
	DialogueBox.falar([{"quem": "narrador", "texto": "A placa diz: \"%s\"" % enigma},
		{"quem": "narrador", "texto": "Embaixo, alguém riscou: \"O selo só responde à energia de um Faun nascido neste bioma.\""}])


func _examinar() -> void:
	DialogueBox.falar([{"quem": "narrador", "texto": "Uma barreira de energia protege %s. Três pedestais em volta parecem controlar o selo." % dados_chefe["nome"]}])


func _nativo_na_equipe() -> String:
	var el: String = GameData.bioma(bid).get("elemento", "")
	for e in Game.equipe:
		if GameData.faun(e["id"]).get("elemento", "") == el:
			return e["id"]
	return ""


func _tocar(i: int) -> void:
	var pd: Dictionary = pedestais[i]
	if not (Game.missoes.get("amizade", false) and Game.missoes.get("captura_combate", false)):
		DialogueBox.falar([{"quem": "narrador", "texto": "O pedestal está frio. Termine as missões do bioma primeiro: recrutar um Faun pela amizade e capturar um pelo combate."}])
		return
	var nativo := _nativo_na_equipe()
	if nativo == "":
		DialogueBox.falar([{"quem": "narrador", "texto": "O pedestal não reage. Só a energia de um Faun nativo do %s (elemento %s) desperta o selo." % [GameData.bioma(bid).get("nome", ""), GameData.elemento(GameData.bioma(bid).get("elemento", "")).get("nome", "")]}])
		return
	if pd["simbolo"] in Game.selo_ordem:
		return
	var certo: Array = GameData.cfg("demo", {}).get("selo", {}).get("simbolos", ["☾", "☀", "★"])
	Game.selo_ordem.append(pd["simbolo"])
	pd["a"].pular()
	var n := Game.selo_ordem.size()
	if Game.selo_ordem[n - 1] != certo[n - 1]:
		Game.selo_ordem.clear()
		w.tremer(0.3)
		DialogueBox.falar([{"quem": "narrador", "texto": "%s toca o pedestal %s... a luz se apaga em todos. Ordem errada!" % [GameData.faun(nativo)["nome"], pd["simbolo"]]}])
		return
	if n < certo.size():
		DialogueBox.falar([{"quem": "narrador", "texto": "%s encosta no pedestal %s e ele acende." % [GameData.faun(nativo)["nome"], pd["simbolo"]]}])
		return
	barreira = false
	Game.missoes["selo"] = true
	w.tremer(0.6)
	DialogueBox.falar([{"quem": "narrador", "texto": "Os três pedestais brilham juntos e o selo se desfaz! %s espera por você." % dados_chefe["nome"]}])
	w.atualizar_missoes()


## Ícone do chefe deste bioma: "chefe_final" se ele for o chefe final (demo.chefe.final = id do bioma).
func icone() -> String:
	var fin := String(GameData.cfg("demo", {}).get("chefe", {}).get("final", ""))
	return "chefe_final" if fin != "" and fin == bid else "chefe"


func id_chefe() -> String:
	return "chefe_" + bid


func nivel_chefe() -> int:
	var lv := 1
	for e in Game.equipe:
		lv = maxi(lv, int(e["nivel"]))
	return lv + int(GameData.cfg("demo", {}).get("chefe", {}).get("niveis_acima", 2))


## Pode receber uma Cartinha no mapa (selo aberto, ainda não vencido).
func alvo_de_carta() -> bool:
	return chefe_ator != null and is_instance_valid(chefe_ator) and not barreira and not Game.missoes.get("chefe", false)


func _desafiar() -> void:
	if not selo_ativo and not (Game.missoes.get("amizade", false) and Game.missoes.get("captura_combate", false)):
		DialogueBox.falar([{"quem": "narrador", "texto": "%s ainda não leva você a sério. Termine as missões do bioma primeiro: recrutar um Faun pela amizade e capturar um pelo combate." % dados_chefe["nome"]}])
		return
	var lv := nivel_chefe()
	var d := {"id": id_chefe(), "nivel": lv, "bioma": bid, "chefe": true, "nome_chefe": dados_chefe["nome"],
		"pers": "hostil", "vinculo": 0.0}
	await DialogueBox.falar([{"quem": "narrador", "texto": "%s ruge! Na luta contra o chefe, seus Fauns entram um de cada vez: se um cair, escolha o próximo." % dados_chefe["nome"]}]).terminou
	var lim := Time.get_ticks_msec() + 3000
	while Game.bloqueado() and Time.get_ticks_msec() < lim:
		await get_tree().process_frame
	w.iniciar_batalha(chefe_ator, d)
