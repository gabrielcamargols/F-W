extends WorldBase
## Laboratório do Dr. Felps: licença → escolha da CARTA inicial na bancada → Faunpedia → mapa.
## A carta guarda o Faun: na bancada ficam seis cartas (frente oficial), não seis criaturas soltas.

const Y_CARTAS := 300.0              # linha das cartas em pé sobre a bancada (na frente dos antigos suportes)
const X_CARTAS := [478.0, 545.0, 612.0, 679.0, 746.0, 813.0]
const ALT_CARTA := 66.0
const POS_FELPS_INICIO := Vector2(640, 470)
const POS_FELPS_LADO := Vector2(370, 505)

var felps: Actor
var faunpedia_bot: Actor
var iniciais: Dictionary = {}   # id -> carta (TextureRect/Control) sobre a bancada
var etapa := "licenca"
var _marca: Node2D
var _bancada_aberta: BancadaCartas


func _ready() -> void:
	_preparar_mundo(GameData.tex("res://assets/lab/laboratorio.jpg"))
	area = PackedVector2Array([Vector2(140, 455), Vector2(380, 430), Vector2(415, 400), Vector2(875, 400), Vector2(975, 440), Vector2(975, 468), Vector2(1225, 472), Vector2(1225, 540), Vector2(1120, 600), Vector2(900, 615), Vector2(800, 650), Vector2(790, 715), Vector2(470, 715), Vector2(460, 650), Vector2(330, 625), Vector2(160, 600), Vector2(120, 520)])
	y_longe = 400.0
	y_perto = 720.0
	e_longe = 0.82
	e_perto = 1.0
	altura_jogador = 175.0
	altura_parceiro = 78.0

	# seis cartas em pé na bancada (mesmo componente da prévia grande)
	for i in BancadaCartas.ORDEM.size():
		var id: String = BancadaCartas.ORDEM[i]
		var c := CartaFaun.frente(id, ALT_CARTA)
		c.position = Vector2(X_CARTAS[i] - ALT_CARTA * CartaFaun.PROPORCAO / 2.0, Y_CARTAS - ALT_CARTA)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sombra := ColorRect.new()
		sombra.color = Color(0, 0, 0, 0.22)
		sombra.size = Vector2(ALT_CARTA * CartaFaun.PROPORCAO + 6, 6)
		sombra.position = c.position + Vector2(-3, ALT_CARTA - 2)
		add_child(sombra)
		add_child(c)  # sobre a bancada (fora da ordenação do piso)
		iniciais[id] = c
	_marca = Node2D.new()
	_marca.visible = false
	var losango := Polygon2D.new()
	losango.polygon = PackedVector2Array([Vector2(0, -9), Vector2(8, 0), Vector2(0, 9), Vector2(-8, 0)])
	losango.color = HudFW.FOCO
	_marca.add_child(losango)
	add_child(_marca)
	var tw := _marca.create_tween().set_loops()
	tw.tween_property(_marca, "scale", Vector2(1.2, 1.2), 0.4)
	tw.tween_property(_marca, "scale", Vector2.ONE, 0.4)

	felps = Actor.new().setup(GameData.tex("res://assets/personagens/felps.png"), 185.0)
	felps.position = POS_FELPS_INICIO
	felps.name = "Felps"
	mundo.add_child(felps)
	felps.definir_prof(escala_em(felps.position.y))
	bloqueios.append({"pos": felps.position, "raio": 36.0})

	criar_jogador(Vector2(640, 600))

	interativos = [
		{"id": "felps", "pos": POS_FELPS_INICIO, "raio": 130.0, "rotulo": "Falar com o Dr. Felps", "acao": _falar_felps},
		{"id": "mesa", "pos": Vector2(645, 430), "raio": 150.0, "rotulo": "Escolher sua carta inicial", "acao": _abrir_mesa, "ativo": func(): return etapa == "mesa", "prompt_pos": Vector2(645, 330)},
		{"id": "mapa", "pos": Vector2(1000, 500), "raio": 120.0, "rotulo": "Abrir o mapa das regiões", "acao": _abrir_mapa, "ativo": func(): return etapa == "mapa", "prompt_pos": Vector2(1090, 320)},
		{"id": "bancada", "pos": Vector2(280, 470), "raio": 110.0, "rotulo": "Examinar a bancada de pesquisa", "acao": _bancada, "prompt_pos": Vector2(250, 330)},
	]
	if "--debug-area" in OS.get_cmdline_user_args():
		mostrar_debug()
	titulo_area("Laboratório do Dr. Felps")
	objetivo("Fale com o Dr. Felps")


func _atualizar_felps(pos: Vector2) -> void:
	bloqueios[0]["pos"] = pos
	interativos[0]["pos"] = pos


## 1. Licença: entregue pelo Felps quando o explorador fala com ele (a bancada ainda não escolhe nada).
func _entregar_licenca() -> void:
	_em_cena = true
	jogador.direcao(felps.position - jogador.position)
	var d := DialogueBox.falar([
		{"quem": "felps", "texto": "Aqui está. Dá uma olhada no nome e na foto… Tudo certo? Então é oficial. Parabéns pela sua licença de explorador!"},
		{"quem": "felps", "texto": "Sua licença está pronta. Agora escolha uma carta na bancada: o Faun guardado nela vai ser seu primeiro parceiro."},
	])
	var lic := LicenseCard.new()
	lic.name = "Licenca"
	lic.position = Vector2(405, 120)
	d.definir_extra(lic)
	lic.scale = Vector2(0.2, 0.2)
	lic.pivot_offset = Vector2(235, 125)
	create_tween().tween_property(lic, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK)
	d.fala_mostrada.connect(func(i):
		if i == 1:
			d.definir_extra(null))
	await d.terminou
	_em_cena = false
	etapa = "mesa"
	objetivo("Escolha sua carta inicial")
	# Felps abre espaço ao lado da mesa
	await andar_ate(felps, POS_FELPS_LADO, 160.0)
	felps.olhar(-1)
	_atualizar_felps(POS_FELPS_LADO)


func _falar_felps() -> void:
	if etapa == "licenca":
		_entregar_licenca()
		return
	var t := ""
	match etapa:
		"mesa": t = "As cartas estão na bancada. Cada uma guarda um Faun: olhe com calma antes de escolher."
		"mapa": t = "O mapa das regiões está na parede, à direita. Escolha por onde começar."
		_: t = "Boa viagem!"
	DialogueBox.falar([{"quem": "felps", "texto": t}])


func _bancada() -> void:
	DialogueBox.falar([{"quem": "narrador", "texto": "Bancada de pesquisa: microscópio, frascos de amostras, cristais e o caderno de campo do Dr. Felps, cheio de esboços de Fauns."}])


## 2. Escolha: a bancada abre a prévia da carta (frente). Dá para ver outra ou voltar sem escolher.
func _abrir_mesa(id_foco := "") -> void:
	if etapa != "mesa" or _bancada_aberta != null:
		return
	_em_cena = true
	_bancada_aberta = BancadaCartas.abrir(Game.camada_ui(), id_foco)
	_bancada_aberta.foco_mudou.connect(_marcar_carta)
	_marcar_carta(BancadaCartas.ORDEM[_bancada_aberta.foco])
	_bancada_aberta.escolhido.connect(func(id):
		_bancada_aberta = null
		_marca.visible = false
		_inicial_escolhido(id))
	_bancada_aberta.cancelado.connect(func():
		_bancada_aberta = null
		_marca.visible = false
		_em_cena = false)


## A carta física em foco ganha o losango turquesa (mesmo registro da prévia grande).
func _marcar_carta(id: String) -> void:
	if not iniciais.has(id):
		return
	var c: Control = iniciais[id]
	_marca.position = c.position + Vector2(c.size.x / 2.0, -14)
	_marca.visible = true
	for k in iniciais:
		var ck: Control = iniciais[k]
		ck.modulate = Color(1.15, 1.15, 1.15) if k == id else Color(0.82, 0.82, 0.82)


## Clique/toque direto numa carta da bancada abre a prévia dela.
func _input(e: InputEvent) -> void:
	if etapa != "mesa" or _bancada_aberta != null or _em_cena or Game.bloqueado():
		return
	var p := Vector2(-1, -1)
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		p = e.position
	elif e is InputEventScreenTouch and e.pressed:
		p = e.position
	if p.x < 0:
		return
	for id in iniciais:
		var c: Control = iniciais[id]
		if Rect2(c.position, c.size).grow(6).has_point(p):
			get_viewport().set_input_as_handled()
			_abrir_mesa(id)
			return


func _inicial_escolhido(id: String) -> void:
	if etapa != "mesa":
		return   # já escolhido: nunca dá dois iniciais
	etapa = "escolhido"
	objetivo("")
	Game.definir_inicial(id)
	var nome: String = GameData.faun(id)["nome"]
	# a carta escolhida brilha e o Faun guardado nela sai para o lado do explorador
	var carta: Control = iniciais[id]
	for k in iniciais:
		(iniciais[k] as Control).modulate = Color.WHITE
	carta.pivot_offset = carta.size / 2.0
	var tc := carta.create_tween()
	tc.tween_property(carta, "modulate", Color(2.2, 2.2, 1.8), 0.25)
	tc.parallel().tween_property(carta, "position:y", carta.position.y - 16, 0.25)
	tc.tween_property(carta, "modulate", Color(1.2, 1.2, 1.1), 0.3)
	await get_tree().create_timer(0.4).timeout
	criar_parceiro(Vector2(carta.position.x + carta.size.x / 2.0, 410))
	parceiro.set_meta("segue", false)
	parceiro.pular()
	await andar_ate(parceiro, jogador.position + Vector2(-70, 8), 200.0)
	var d := DialogueBox.falar([{"quem": "felps", "texto": "Olha só, %s já veio pro seu lado. Acho que podemos abrir o mapa." % nome}])
	await d.terminou
	parceiro.set_meta("segue", true)
	# A Faunpedia se aproxima
	faunpedia_bot = Actor.new().setup(GameData.tex("res://assets/personagens/faunpedia.png"), 70.0)
	faunpedia_bot.position = Vector2(150, 560)
	faunpedia_bot.name = "FaunpediaBot"
	mundo.add_child(faunpedia_bot)
	await andar_ate(faunpedia_bot, jogador.position + Vector2(80, 20), 180.0)
	faunpedia_bot.pular()
	var d2 := DialogueBox.falar([{"quem": "felps", "texto": "Essa é a Faunpedia. Olha só quem ela já registrou! Toque no retrato de %s pra conhecer as três habilidades dele." % nome}])
	await d2.terminou
	var fp: Faunpedia = Game.abrir_faunpedia(id, true)
	await fp.fechada
	_em_cena = false
	etapa = "mapa"
	objetivo("Abra o mapa das regiões na parede")


func _abrir_mapa() -> void:
	_em_cena = true
	var d := DialogueBox.falar([{"quem": "felps", "texto": "Por onde você quer começar? Escolha um lugar que te dê vontade de descobrir o que tem depois da primeira curva."}])
	await d.terminou
	var m := MapSelect.new()
	Game.camada_ui().add_child(m)
	m.escolhido.connect(_destino_escolhido)
	m.cancelado.connect(func(): _em_cena = false)


func _destino_escolhido(bid: String) -> void:
	Game.bioma_id = bid
	Game.destino = bid
	if Game.biomas_liberados.is_empty():  # bioma inicial: os outros ficam bloqueados
		Game.biomas_liberados.append(bid)
	var nome: String = Game.nome_inicial()
	var d := DialogueBox.falar([{"quem": "felps", "texto": "Quando achar um Faun, observe antes de se aproximar. Se ele topar o desafio, conte com %s. Depois da batalha, dê ao selvagem a chance de vir com vocês." % nome}])
	await d.terminou
	await entregar_cartinhas()
	if Game.mundo_aberto():
		var d2 := DialogueBox.falar([{"quem": "felps", "texto": "Marquei %s no seu mapa. Saindo do laboratório você estará na Cidade Central, bem no meio do mundo. Siga as estradas: cada uma leva a um bioma." % GameData.bioma(bid)["nome"]}])
		await d2.terminou
	objetivo("Encontre seu primeiro Faun selvagem")
	etapa = "pronto"
	await get_tree().create_timer(0.6).timeout
	Game.pista_vista = false
	Game.pos_mapa = Vector2.INF
	Game.novo_encontro()
	Game.ir(Game.cena_bioma())


## Dr. Felps entrega a Pasta de Cartinhas e as 10 Cartinhas Faun iniciais (composição em config → itens_regras).
func entregar_cartinhas() -> void:
	var ini: Dictionary = Game.regra("cartas_iniciais", {})
	Game.dar_item("pasta", 1)
	Game.dar_item("faunpedia", 1)
	var partes: Array = []
	var total := 0
	for k in ini:
		Game.dar_item(k, int(ini[k]))
		total += int(ini[k])
		partes.append("%d %s" % [int(ini[k]), Game.nome_item(k).trim_prefix("Cartinha Faun ").to_lower() + ("s" if int(ini[k]) > 1 else "")])
	var d := DialogueBox.falar([
		{"quem": "felps", "texto": "Ia esquecendo! Tome a sua Pasta de Cartinhas e %d Cartinhas Faun: %s." % [total, ", ".join(partes)]},
		{"quem": "felps", "texto": "Verde captura quando o Faun confia totalmente em você. Vermelha funciona bem depois de vencê-lo. Azul é uma aposta a qualquer hora. E se um dia achar uma Amarela, guarde bem: elas são raríssimas."},
	])
	await d.terminou
