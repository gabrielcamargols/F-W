extends WorldBase
## Laboratório do Dr. Felps: licença, mesa dos seis iniciais, Faunpedia e mapa das regiões.

const PADS := {
	"hanabum": Vector2(528, 254), "forjagro": Vector2(645, 254), "cotilim": Vector2(762, 254),
	"piglek": Vector2(517, 300), "bullmor": Vector2(645, 300), "ponchetos": Vector2(776, 300),
}
const POS_FELPS_INICIO := Vector2(640, 470)
const POS_FELPS_LADO := Vector2(370, 505)

var felps: Actor
var faunpedia_bot: Actor
var iniciais: Dictionary = {}
var etapa := "licenca"


func _ready() -> void:
	_preparar_mundo(GameData.tex("res://assets/lab/laboratorio.jpg"))
	area = PackedVector2Array([Vector2(140, 455), Vector2(380, 430), Vector2(415, 400), Vector2(875, 400), Vector2(975, 440), Vector2(975, 468), Vector2(1225, 472), Vector2(1225, 540), Vector2(1120, 600), Vector2(900, 615), Vector2(800, 650), Vector2(790, 715), Vector2(470, 715), Vector2(460, 650), Vector2(330, 625), Vector2(160, 600), Vector2(120, 520)])
	y_longe = 400.0
	y_perto = 720.0
	e_longe = 0.82
	e_perto = 1.0
	altura_jogador = 175.0
	altura_parceiro = 78.0

	for id in PADS:
		var a := FaunSprites.ator(id, String(GameData.faun(id).get("estagio", "Bebê")), GameData.altura_faun(id, 68.0))
		if a == null:
			a = Actor.new()
			a.largura_max = 64.0 * 1.45
			a.espelhar_base = GameData.olha_esquerda(id)
			a.setup(GameData.tex(GameData.faun(id)["arte"]), GameData.altura_faun(id, 68.0))
		a.position = PADS[id]
		a.name = "Pad_" + id
		add_child(a)  # sobre a mesa (fora da ordenação do piso)
		iniciais[id] = a

	felps = Actor.new().setup(GameData.tex("res://assets/personagens/felps.png"), 185.0)
	felps.position = POS_FELPS_INICIO
	felps.name = "Felps"
	mundo.add_child(felps)
	felps.definir_prof(escala_em(felps.position.y))
	bloqueios.append({"pos": felps.position, "raio": 36.0})

	criar_jogador(Vector2(640, 600))

	interativos = [
		{"id": "felps", "pos": POS_FELPS_INICIO, "raio": 120.0, "rotulo": "Falar com o Dr. Felps", "acao": _falar_felps, "ativo": func(): return etapa != "licenca"},
		{"id": "mesa", "pos": Vector2(645, 430), "raio": 150.0, "rotulo": "Conhecer os seis Fauns", "acao": _abrir_mesa, "ativo": func(): return etapa == "mesa", "prompt_pos": Vector2(645, 330)},
		{"id": "mapa", "pos": Vector2(1000, 500), "raio": 120.0, "rotulo": "Abrir o mapa das regiões", "acao": _abrir_mapa, "ativo": func(): return etapa == "mapa", "prompt_pos": Vector2(1090, 320)},
		{"id": "bancada", "pos": Vector2(280, 470), "raio": 110.0, "rotulo": "Examinar a bancada de pesquisa", "acao": _bancada, "prompt_pos": Vector2(250, 330)},
	]
	if "--debug-area" in OS.get_cmdline_user_args():
		mostrar_debug()
	titulo_area("Laboratório do Dr. Felps")
	objetivo("")
	_intro()


func _atualizar_felps(pos: Vector2) -> void:
	bloqueios[0]["pos"] = pos
	interativos[0]["pos"] = pos


func _intro() -> void:
	_em_cena = true
	await get_tree().create_timer(0.6).timeout
	jogador.direcao(Vector2(0, -1))
	var d := DialogueBox.falar([
		{"quem": "felps", "texto": "Aqui está. Dá uma olhada no nome e na foto… Tudo certo? Então é oficial. Parabéns pela sua licença de explorador!"},
		{"quem": "felps", "texto": "Agora vem a parte que eu mais gosto. Esses seis já estão acostumados a sair comigo. Hoje, um deles vai fazer a primeira viagem com você. Vem conhecer a turma."},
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
	objetivo("Aproxime-se da mesa e conheça os seis Fauns")
	# Felps abre espaço ao lado da mesa
	await andar_ate(felps, POS_FELPS_LADO, 160.0)
	felps.olhar(-1)
	_atualizar_felps(POS_FELPS_LADO)


func _falar_felps() -> void:
	var t := ""
	match etapa:
		"mesa": t = "Vem conhecer a turma! Eles estão na mesa."
		"mapa": t = "O mapa das regiões está na parede, à direita. Escolha por onde começar."
		_: t = "Boa viagem!"
	DialogueBox.falar([{"quem": "felps", "texto": t}])


func _bancada() -> void:
	DialogueBox.falar([{"quem": "narrador", "texto": "Bancada de pesquisa: microscópio, frascos de amostras, cristais e o caderno de campo do Dr. Felps, cheio de esboços de Fauns."}])


func _abrir_mesa() -> void:
	_em_cena = true
	var d := DialogueBox.falar([{"quem": "felps", "texto": "Pode olhar com calma. Cada um já conhece três habilidades. Qual deles você quer ao seu lado quando encontrar um Faun selvagem?"}])
	await d.terminou
	var sel := StarterSelect.new()
	Game.camada_ui().add_child(sel)
	sel.escolhido.connect(_inicial_escolhido)
	sel.cancelado.connect(func(): _em_cena = false)


func _inicial_escolhido(id: String) -> void:
	Game.definir_inicial(id)
	var nome: String = GameData.faun(id)["nome"]
	# O escolhido sai do lado de Felps e passa a acompanhar o explorador
	var pad: Actor = iniciais[id]
	pad.pular()
	await get_tree().create_timer(0.35).timeout
	pad.queue_free()
	iniciais.erase(id)
	criar_parceiro(Vector2(645, 410))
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


func _process(_dt: float) -> void:
	# Fauns da mesa reagem quando o jogador chega perto
	if jogador and etapa == "mesa":
		for id in iniciais:
			var a: Actor = iniciais[id]
			a.direcao(jogador.position - a.position)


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
