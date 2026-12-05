extends Node
## Robô de teste: joga a demo pelos controles normais (setas + E/Enter) e confere o fluxo.
## godot --path . -- --autoteste explorador=jux inicial=cotilim bioma=canion selvagem=monolisco cenario=vitoria shots=/tmp/shots
## cenarios: vitoria | derrota (perde, revanche, vence) | carga (só testa carga insuficiente e sai)

var args := {}
var shots := ""
var falhas: Array = []
var n_shot := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if "=" in a:
			var kv := a.split("=", true, 1)
			args[kv[0]] = kv[1]
	shots = args.get("shots", "")
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	if args.get("selvagem", "") != "":
		GameData.config["forcar_selvagem"] = args["selvagem"]
	_rodar.call_deferred()


func ok(cond: bool, msg: String) -> void:
	print(("  OK    " if cond else "  FALHA ") + msg)
	if not cond:
		falhas.append(msg)


func foto(nome: String) -> void:
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	n_shot += 1
	get_viewport().get_texture().get_image().save_png("%s/%02d_%s.png" % [shots, n_shot, nome])


func esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout


func cena_mapa() -> String:
	return "world" if Game.mundo_aberto() else "explore"


func cena() -> Node:
	return get_tree().current_scene


func ui_no(tipo) -> Node:
	var l := cena().get_node_or_null("UILayer/Raiz")
	if l == null:
		return null
	for c in l.get_children():
		if is_instance_of(c, tipo) and not c.is_queued_for_deletion():
			return c
	return null


func esperar_cena(nome: String, t: float = 6.0) -> void:
	var lim := Time.get_ticks_msec() + int(t * 1000)
	while (cena() == null or cena().name != nome or Game.get("_trocando")) and Time.get_ticks_msec() < lim:
		await get_tree().process_frame
	await esperar(0.3)
	ok(cena() != null and cena().name == nome, "cena atual é %s" % nome)


func tecla(acao: String) -> void:
	var ev := InputEventAction.new()
	ev.action = acao
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = acao
	ev2.pressed = false
	Input.parse_input_event(ev2)
	await get_tree().process_frame


## Toque real na tela (gera ScreenTouch; o Godot emula o clique do mouse como no celular).
func tocar(pos: Vector2) -> void:
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = pos
	t.pressed = true
	Input.parse_input_event(t)
	await get_tree().process_frame
	var t2 := InputEventScreenTouch.new()
	t2.index = 0
	t2.position = pos
	t2.pressed = false
	Input.parse_input_event(t2)
	await get_tree().process_frame
	await get_tree().process_frame


func tocar_no(c: Control) -> void:
	await tocar(c.get_global_rect().get_center())


## Avança todas as falas abertas pelo teclado (E). Retorna quantas falas passou.
func passar_dialogos(max_t: float = 30.0, foto_nome: String = "") -> int:
	var n := 0
	var lim := Time.get_ticks_msec() + int(max_t * 1000)
	await esperar(0.25)
	while Time.get_ticks_msec() < lim:
		var d := ui_no(DialogueBox)
		if d == null:
			await esperar(0.2)
			if ui_no(DialogueBox) == null:
				break
			continue
		if foto_nome != "" and n == 0:
			await esperar(0.9)
			await foto(foto_nome)
		await esperar(0.2)
		var antes: int = d.indice
		if Game.toque():
			# toque no centro da caixa de texto (onde o jogador toca de verdade)
			await tocar(d._moldura.get_global_rect().get_center())
			await esperar(0.15)
			if is_instance_valid(d) and not d.is_queued_for_deletion():
				await tocar(d._moldura.get_global_rect().get_center())
			await esperar(0.1)
			if is_instance_valid(d) and not d.is_queued_for_deletion() and d.indice == antes:
				ok(false, "toque na caixa de texto avança a fala")
				await tecla("interagir")
				await tecla("interagir")
		else:
			await tecla("interagir")  # revela a fala inteira
			await esperar(0.15)
			await tecla("interagir")  # próxima
		n += 1
	return n


func responder(sim: bool) -> void:
	var lim := Time.get_ticks_msec() + 5000
	while ui_no(ConfirmBox) == null and Time.get_ticks_msec() < lim:
		await get_tree().process_frame
	var c := ui_no(ConfirmBox)
	ok(c != null, "confirmação apareceu")
	if c:
		await esperar(0.3)
		if Game.toque():
			await tocar_no(c._sim if sim else c._nao)
		elif sim:
			c._sim.emit_signal("pressed")
		else:
			c._nao.emit_signal("pressed")
		await esperar(0.2)


## Caminha com as setas até o alvo (desvia de bloqueios tentando eixos).
func andar(alvo: Vector2, t: float = 8.0) -> bool:
	var w = cena()
	var lim := Time.get_ticks_msec() + int(t * 1000)
	var ult: Vector2 = w.jogador.position
	var parado := 0
	while Time.get_ticks_msec() < lim:
		var d: Vector2 = alvo - w.jogador.position
		if d.length() < 18.0:
			break
		_soltar()
		if absf(d.x) > 8: Input.action_press("mover_dir" if d.x > 0 else "mover_esq")
		if absf(d.y) > 8: Input.action_press("mover_baixo" if d.y > 0 else "mover_cima")
		await get_tree().physics_frame
		if w.jogador.position.distance_to(ult) < 0.5:
			parado += 1
			if parado > 40:
				break
		else:
			parado = 0
		ult = w.jogador.position
	_soltar()
	await esperar(0.1)
	return w.jogador.position.distance_to(alvo) < 30.0


func _soltar() -> void:
	for a in ["mover_dir", "mover_esq", "mover_cima", "mover_baixo"]:
		Input.action_release(a)


func _rodar() -> void:
	# Este roteiro cobre o fluxo antigo (encontro no capim + cena de batalha por turnos).
	# A batalha no mapa é testada em tests/mundo_previa.gd (luta=<bioma>).
	GameData.config["encontros_capim"] = true
	var ex: String = args.get("explorador", "gah")
	var ini: String = args.get("inicial", "piglek")
	var bio: String = args.get("bioma", "vale")
	var cen: String = args.get("cenario", "vitoria")
	print("=== AUTOTESTE explorador=%s inicial=%s bioma=%s selvagem=%s cenario=%s" % [ex, ini, bio, args.get("selvagem", "(sorteio)"), cen])
	await esperar_cena("main_menu")
	await foto("menu")
	await cena()._nova()
	await esperar_cena("explorer_select")
	var idx: int = GameData.exploradores["ordem"].find(ex)
	for i in idx:
		await tecla("mover_dir")
	await foto("explorador")
	await tecla("confirmar")
	await esperar(0.3)
	await foto("explorador_confirma")
	await esperar_cena("lab")
	ok(Game.explorador_id == ex, "explorador escolhido = %s" % ex)
	var w = cena()
	ok(w.jogador.sprite.texture.resource_path in [GameData.exploradores[ex]["arte"], GameData.exploradores[ex].get("folha", "")], "personagem controlado usa a arte de %s" % ex)
	await esperar(0.9)
	var d := ui_no(DialogueBox)
	ok(d != null and d.get_node_or_null("Licenca") != null, "licença exibida na entrega")
	if d:
		await esperar(1.6)
		await foto("lab_licenca")
	await passar_dialogos()
	await esperar(1.5)
	ok(w.etapa == "mesa", "controle devolvido após Felps (etapa mesa)")
	ok(await andar(Vector2(640, 470)), "andou até a mesa")
	await foto("lab_mesa_prompt")
	await tecla("interagir")
	await passar_dialogos()
	await esperar(0.3)
	var sel := ui_no(StarterSelect)
	ok(sel != null, "mesa dos seis abriu")
	var pos: int = StarterSelect.ORDEM.find(ini)
	for i in pos:
		await tecla("mover_dir") if (i % 3) != 2 else await tecla("mover_baixo")
	# chega no índice certo independentemente da navegação
	sel._focar(pos)
	await foto("lab_iniciais")
	# conferir os seis contra a tabela
	var tabela := {"piglek": [7, 5, 4, 5], "forjagro": [10, 4, 7, 3], "ponchetos": [8, 5, 5, 3], "cotilim": [12, 2, 8, 2], "bullmor": [11, 3, 8, 3], "hanabum": [8, 6, 3, 4]}
	for id in tabela:
		var f: Dictionary = GameData.faun(id)
		ok([int(f["vida"]), int(f["ataque"]), int(f["defesa"]), int(f["carga"])] == tabela[id] and f["habilidades"].size() == 3, "ficha %s confere (V/A/D/C + 3 habilidades)" % id)
	await tecla("confirmar")
	await esperar(0.3)
	ok(ui_no(ConfirmBox) == null, "escolha do parceiro sem janela de confirmação")
	await esperar(1.0)
	var lim_fp := Time.get_ticks_msec() + 20000
	var primeira_foto := true
	while ui_no(Faunpedia) == null and Time.get_ticks_msec() < lim_fp:
		if ui_no(DialogueBox) != null:
			await passar_dialogos(10.0, "lab_primeiro_contato" if primeira_foto else "")
			primeira_foto = false
		await esperar(0.2)
	var fp := ui_no(Faunpedia)
	ok(fp != null, "Faunpedia apresentada após a escolha")
	if fp:
		await esperar(0.4)
		await foto("faunpedia_parceiro")
		fp._habs_reveladas = true
		fp._mostrar(ini)
		await esperar(0.3)
		await foto("faunpedia_habilidades")
		await tecla("voltar")
	await esperar(0.4)
	ok(Game.inicial_id == ini and Game.equipe.size() == 1, "parceiro inicial na equipe")
	ok(w.etapa == "mapa", "etapa mapa")
	ok(await andar(Vector2(990, 505)), "andou até o mapa")
	await tecla("interagir")
	await passar_dialogos()
	var ms := ui_no(MapSelect)
	ok(ms != null, "mapa abriu")
	var bpos: int = GameData.biomas["ordem"].find(bio)
	for i in bpos:
		await tecla("mover_baixo")
	await esperar(0.2)
	await foto("mapa")
	await tecla("confirmar")
	await esperar(0.3)
	await foto("mapa_confirma")
	await passar_dialogos()
	if Game.modo_exploracao():
		await esperar_cena(cena_mapa(), 8.0)
		ok(Game.bioma_id == bio, "bioma = %s" % bio)
		await _explorar(true)
	else:
		await esperar_cena("trail", 8.0)
		ok(Game.bioma_id == bio, "bioma = %s" % bio)
		await _trilha()
	await _batalha(cen)
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	for f in falhas:
		print("   - " + f)
	get_tree().quit(0 if falhas.is_empty() else 1)


func _trilha() -> void:
	var w = cena()
	await esperar(2.6)
	if Game.toque():
		ok(w.toque != null and w.toque.visible, "controles de toque visíveis")
		var p0: Vector2 = w.jogador.position
		var t := InputEventScreenTouch.new()
		t.index = 0
		t.position = Vector2(150, 580)
		t.pressed = true
		Input.parse_input_event(t)
		await get_tree().process_frame
		var dr := InputEventScreenDrag.new()
		dr.index = 0
		dr.position = Vector2(150, 500)
		Input.parse_input_event(dr)
		await esperar(0.6)
		await foto("toque_joystick")
		t.pressed = false
		Input.parse_input_event(t)
		await esperar(0.2)
		ok(w.jogador.position.y < p0.y - 30, "joystick virtual move o explorador (%.0f → %.0f)" % [p0.y, w.jogador.position.y])
	await foto("trilha_entrada")
	var tr: Dictionary = GameData.bioma(Game.bioma_id)["trilha"]
	var pista := Vector2(tr["pista"][0], tr["pista"][1])
	await andar(pista + Vector2(0, 40))
	await tecla("interagir")
	await passar_dialogos(20.0, "trilha_pista")
	ok(Game.pista_vista, "pista examinada")
	var sv := Vector2(tr["selvagem"][0], tr["selvagem"][1])
	await andar(sv + Vector2(0, 90))
	await esperar(0.3)
	await foto("trilha_selvagem")
	await tecla("interagir")
	await passar_dialogos()
	await esperar(0.4)
	ok(Game.faunpedia.get(Game.selvagem_id, {}).get("status", "") == "Avistado", "Faunpedia: %s Avistado" % Game.selvagem_id)
	await foto("faunpedia_avistado")
	await tecla("voltar")
	await esperar_cena("battle", 8.0)


## Exploração livre: colisão, placa, pista, capim e encontro aleatório.
func _explorar(primeira_vez: bool) -> void:
	if Game.mundo_aberto():
		await _mundo(primeira_vez)
		return
	var w = cena()
	var lim_d := Time.get_ticks_msec() + 3000
	while ui_no(DialogueBox) == null and Time.get_ticks_msec() < lim_d:
		await esperar(0.1)
	await passar_dialogos(10.0)
	await esperar(0.4)
	if primeira_vez:
		await foto("mapa_inicio")
		w.cfg_mapa["chance_por_passo"] = 0.0
		if Game.toque():
			await _testar_joystick(w)
		# colisão: andar para a direita bate no paredão
		Input.action_press("mover_dir")
		await esperar(1.5)
		Input.action_release("mover_dir")
		ok(w._tile(w.jogador.position).x <= 22, "paredão bloqueia o explorador (coluna %d)" % w._tile(w.jogador.position).x)
		for p in [Vector2(1280, 1700), Vector2(1280, 900), Vector2(1280, 360), Vector2(1030, 360)]:
			await andar(p, 10.0)
		await foto("mapa_capim_e_pista")
		await tecla("interagir")
		await passar_dialogos(10.0)
		ok(Game.pista_vista, "pista examinada no mapa")
		for p in [Vector2(1280, 360), Vector2(1376, 290)]:
			await andar(p, 8.0)
		await tecla("interagir")
		var lida := ui_no(DialogueBox) != null
		await foto("mapa_placa")
		await passar_dialogos(8.0)
		ok(lida, "placa lida")
	# encontro aleatório: chance 100% e caminhar no capim do corredor norte
	w = cena()
	w.cfg_mapa["chance_por_passo"] = 1.0
	var lim := Time.get_ticks_msec() + 25000
	var ida := true
	while not w._encontrando and Time.get_ticks_msec() < lim:
		await andar(Vector2(1280, 780 if ida else 940), 3.0)
		ida = not ida
		if w._encontrando:
			break
		if w._tile(w.jogador.position).y > 15 or w._tile(w.jogador.position).y < 10:
			await andar(Vector2(1280, 860), 6.0)
	ok(w._encontrando, "encontro aleatório no capim (%s)" % Game.selvagem_id)
	await esperar(0.5)
	await foto("mapa_encontro")
	await passar_dialogos(10.0)
	await esperar_cena("battle", 8.0)


## Mundo aberto: cidade, colisão, laboratório, placa, minimapa e encontro no bioma de destino.
func _mundo(primeira_vez: bool) -> void:
	var w = cena()
	var lim_d := Time.get_ticks_msec() + 3000
	while ui_no(DialogueBox) == null and Time.get_ticks_msec() < lim_d:
		await esperar(0.1)
	await passar_dialogos(10.0)
	await esperar(0.4)
	if primeira_vez:
		ok(Game.zona_atual == "cidade", "chegada na Cidade Central")
		ok(w.minimapa != null and w.minimapa.is_visible_in_tree(), "minimapa visível")
		await foto("mundo_cidade")
		w.cfg_mapa["chance_por_passo"] = 0.0
		if Game.toque():
			await _testar_joystick(w)
		w.jogador.position = w._centro(w.g.porta_lab + Vector2i(0, 2))
		w._ultimo_tile = w._tile(w.jogador.position)
		Input.action_press("mover_cima")
		await esperar(1.5)
		Input.action_release("mover_cima")
		ok(w._tile(w.jogador.position).y >= w.g.porta_lab.y, "prédio do laboratório bloqueia o explorador")
		await tecla("interagir")
		var falou := ui_no(DialogueBox) != null
		await passar_dialogos(8.0)
		ok(falou, "porta do laboratório fala com o Dr. Felps")
		var pl: Dictionary = w.g.placas[0]
		var pp: Vector2 = w._centro(pl["tile"]) + Vector2(0, 50)
		w.jogador.position = pp
		w.parceiro.position = pp + Vector2(-30, 20)
		await esperar(0.4)
		await tecla("interagir")
		var lida := ui_no(DialogueBox) != null
		await foto("mundo_placa")
		await passar_dialogos(8.0)
		ok(lida, "placa da estrada lida")
	w = cena()
	if primeira_vez or Game.zona_atual == "cidade" or Game.zona_atual == "mar":
		w.teleportar_bioma(Game.destino if Game.destino != "" else Game.bioma_id)
	var bio: String = Game.zona_atual
	if primeira_vez:
		ok(bio == Game.destino, "chegou ao destino marcado (%s)" % Game.destino)
	ok(bio != "cidade" and bio != "mar", "explorando um bioma (%s)" % bio)
	w.cfg_mapa["chance_por_passo"] = 1.0
	w._graca = 0
	var base: Vector2 = w.jogador.position
	var lim := Time.get_ticks_msec() + 20000
	var k := 0
	while not w._encontrando and Time.get_ticks_msec() < lim:
		var alvo: Vector2 = base + [Vector2(70, 0), Vector2(-70, 0), Vector2(0, 70), Vector2(0, -70)][k % 4]
		k += 1
		await andar(alvo, 2.0)
		if w._encontrando:
			break
		if k % 8 == 0:
			base = w.teleportar_bioma(bio)
	ok(w._encontrando, "encontro no capim de %s (%s)" % [bio, Game.selvagem_id])
	ok(Game.bioma_id == bio and Game.selvagem_id in GameData.bioma(bio)["selvagens"], "Faun pertence ao bioma %s" % bio)
	await esperar(0.5)
	await foto("mundo_encontro")
	await passar_dialogos(10.0)
	await esperar_cena("battle", 8.0)


func _testar_joystick(w) -> void:
	ok(w.toque != null and w.toque.visible, "controles de toque visíveis")
	var p0: Vector2 = w.jogador.position
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = Vector2(150, 580)
	t.pressed = true
	Input.parse_input_event(t)
	await get_tree().process_frame
	var dr := InputEventScreenDrag.new()
	dr.index = 0
	dr.position = Vector2(150, 500)
	Input.parse_input_event(dr)
	await esperar(0.6)
	await foto("toque_joystick")
	t.pressed = false
	Input.parse_input_event(t)
	await esperar(0.2)
	ok(w.jogador.position.y < p0.y - 30, "joystick virtual move o explorador (%.0f → %.0f)" % [p0.y, w.jogador.position.y])


func _batalha(cen: String) -> void:
	var bt = cena()
	var primeira: bool = not Game.tutorial_bioma_visto
	await esperar(1.3)
	var tut := ui_no(DialogueBox)
	if primeira:
		ok(tut != null, "tutorial da Faunpedia antes do primeiro comando")
		if tut:
			await esperar(1.2)
			await foto("batalha_tutorial")
			print("  tutorial: ", tut.falas.map(func(x): return x["texto"]))
			await passar_dialogos()
	else:
		ok(tut == null, "tutorial não se repete")
	await esperar(0.5)
	var e: BattleEngine = bt.eng
	print("  aliado %s V%d A%d D%d bonus=%s | selvagem %s V%d A%d D%d bonus=%s" % [e.aliado.nome, e.aliado.vida_max, e.aliado.atq, e.aliado.defesa(), e.aliado.bonus, e.selvagem.nome, e.selvagem.vida_max, e.selvagem.atq, e.selvagem.defesa(), e.selvagem.bonus])
	await foto("batalha_hud")
	if Game.modo_exploracao() and not has_meta("fugiu"):
		set_meta("fugiu", true)
		var pos_antes: Vector2 = Game.pos_mapa
		ok(bt._btn_fugir != null, "botão Fugir no modo exploração")
		if Game.toque():
			await tocar_no(bt._btn_fugir)
		else:
			bt._btn_fugir.emit_signal("pressed")
		await esperar_cena(cena_mapa(), 8.0)
		ok(cena().jogador.position.distance_to(pos_antes) < 2.0, "fuga volta ao mesmo ponto do mapa")
		ok(Game.equipe.size() == 1, "fugir não captura nada")
		await _explorar(false)
		await _batalha(cen)
		return
	# captura antes de vencer: recusada
	bt._capturar()
	ok(Game.equipe.size() == 1, "convite antes da vitória é recusado")
	# carga insuficiente: preserva a ação
	var antes: int = e.acoes_restantes
	bt._focar(3)
	await tecla("confirmar")
	await esperar(0.4)
	ok(e.acoes_restantes == antes and e.turno_lado == "aliado" and "Carga insuficiente" in bt._det_texto.text, "especial sem carga explica o motivo e preserva a ação")
	await foto("batalha_carga_insuficiente")
	if cen == "carga":
		return
	if cen == "vitoria" and Game.tentativas == 0:
		# especial carregado pelo comando próprio (Enter na carta do especial)
		e.aliado.carga = e.aliado.carga_max
		if e.aliado.tem_guarda_punch(): e.aliado.marcadores = 2
		if e.aliado.id == "ponchetos": e.aliado.vida -= 2
		bt._atualizar_hud()
		bt._focar(3)
		await esperar(0.3)
		await foto("batalha_especial_pronto")
		var v0 := e.selvagem.vida
		await tecla("confirmar")
		await esperar(0.3)
		while bt._ocupado:
			await esperar(0.1)
		ok(e.aliado.carga < e.aliado.carga_max or e.terminou, "especial %s usado e carga zerada" % e.aliado.especial()["nome"])
		print("  especial: ", bt._hist_txt.text.split("\n").slice(-8))
	if cen == "derrota" and Game.tentativas == 0:
		e.aliado.vida = 1
		e.aliado.def_base = -20
		e.selvagem.vida_max = 99
		e.selvagem.vida = 99
	var lim := Time.get_ticks_msec() + 90000
	var usou_especial := false
	while not bt._fim and Time.get_ticks_msec() < lim:
		if not bt._ocupado and e.turno_lado == "aliado":
			var i := e.sugestao_aliado()
			if i == 3: usou_especial = true
			if Game.toque():
				await tocar_no(bt.cartas[i])  # 1º toque: mostra o efeito
				await esperar(0.15)
				if not bt._ocupado:
					await tocar_no(bt.cartas[i])  # 2º toque: usa
			else:
				bt._focar(i)
				await tecla("confirmar")
		await esperar(0.1)
	await esperar(1.6)
	await foto("batalha_fim")
	if e.vencedor == "selvagem":
		ok(cen == "derrota" or Game.tentativas < 3, "derrota do parceiro (%s)" % ("forçada" if cen == "derrota" else "natural, tentativa %d" % (Game.tentativas + 1)))
		var btn = bt.get_node_or_null("TentarDeNovo")
		ok(btn != null, "botão Tentar de novo")
		var sel_antes := Game.selvagem_id
		btn.emit_signal("pressed")
		if Game.modo_exploracao():
			await esperar_cena(cena_mapa(), 8.0)
			if Game.mundo_aberto():
				ok(Game.zona_atual == "cidade", "derrota volta à Cidade Central")
			else:
				ok(cena()._tile(cena().jogador.position).y >= 26, "derrota volta à entrada do cânion")
			ok(Game.inicial_id == args.get("inicial", "piglek") and Game.equipe.size() == 1, "revanche mantém explorador e parceiro")
			await _explorar(false)
		else:
			await esperar_cena("trail", 8.0)
			ok(Game.inicial_id == args.get("inicial", "piglek") and Game.equipe.size() == 1 and Game.bioma_id == args.get("bioma", "vale"), "revanche mantém explorador, parceiro e destino")
			await passar_dialogos()
			await _trilha()
		await _batalha("vitoria" if cen != "derrota" else "vitoria")
		return
	ok(e.vencedor == "aliado", "vitória (especial usado: %s)" % usou_especial)
	ok("Convide" in bt._det_texto.text, "mensagem 'Você venceu. Convide…'")
	# dois cliques rápidos no convite
	if Game.toque():
		await tocar_no(bt._btn_capturar)
		await tocar_no(bt._btn_capturar)
	else:
		bt._btn_capturar.emit_signal("pressed")
		bt._btn_capturar.emit_signal("pressed")
	await esperar(5.5)
	await foto("captura_carta")
	ok(Game.equipe.size() == 2 and Game.equipe[0]["id"] != Game.equipe[1]["id"], "exatamente dois Fauns distintos na equipe")
	ok(Game.faunpedia.get(Game.selvagem_id, {}).get("status", "") == "Capturado", "Faunpedia: Avistado → Capturado")
	var cont = Game.camada_ui().find_child("ContinuarCaptura", true, false)
	ok(cont != null, "carta revelada com Continuar")
	if cont:
		cont.emit_signal("pressed")
	await esperar(2.5)
	await passar_dialogos(30.0, "bot_peralum")
	await esperar_cena("end_screen", 8.0)
	ok(Game.registros.size() == 1 and Game.registros[0]["id"] == "bot_peralum", "registro do Bot Peralum")
	await esperar(0.6)
	await foto("final")
	var fp: Faunpedia = Game.abrir_faunpedia(Game.selvagem_id)
	await esperar(0.5)
	await foto("final_faunpedia")
	fp._fechar()
	if Game.modo_exploracao():
		await esperar(0.4)
		var ce = cena().find_child("ContinuarExplorando", true, false)
		ok(ce != null, "botão Continuar explorando")
		if Game.toque():
			await tocar_no(ce)
		else:
			ce.emit_signal("pressed")
		await esperar_cena(cena_mapa(), 8.0)
		await foto("mapa_pos_missao")
		await _explorar(false)
		var bt2 = cena()
		await esperar(1.5)
		var e2: BattleEngine = bt2.eng
		var lim2 := Time.get_ticks_msec() + 60000
		while not bt2._fim and Time.get_ticks_msec() < lim2:
			if not bt2._ocupado and e2.turno_lado == "aliado":
				bt2._focar(e2.sugestao_aliado())
				await tecla("confirmar")
			await esperar(0.1)
		await esperar(1.8)
		if e2.vencedor == "aliado":
			var antes_eq := Game.equipe.size()
			var ja := false
			for m in Game.equipe:
				if m["id"] == e2.selvagem.id: ja = true
			bt2._capturar()
			await esperar(5.5)
			var c2 = Game.camada_ui().find_child("ContinuarCaptura", true, false)
			if c2: c2.emit_signal("pressed")
			await esperar_cena(cena_mapa(), 8.0)
			ok(Game.equipe.size() == antes_eq + (0 if ja else 1), "captura após a missão (%s, já tinha: %s) volta ao mapa" % [e2.selvagem.nome, ja])
			await passar_dialogos(6.0, "mapa_aviso_equipe")
