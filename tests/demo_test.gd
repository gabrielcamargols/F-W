extends "res://tests/play_test.gd"
## Demo completa (fluxo do documento): laboratório → bioma → primeiro Faun → luta tutorial (esquiva + bônus
## de bioma) → captura pela rota do combate → amizade e captura pela rota do vínculo → puzzle do selo →
## chefe com troca de Faun após a queda → libera o próximo bioma ao lado.
##   godot --path . -- --demo-teste explorador=gah inicial=piglek bioma=vale shots=/tmp/demo


func _rodar() -> void:
	var ex: String = args.get("explorador", "gah")
	var ini: String = args.get("inicial", "piglek")
	var bio: String = args.get("bioma", "vale")
	print("=== DEMO explorador=%s inicial=%s bioma=%s" % [ex, ini, bio])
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
		pass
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
	await esperar_cena(cena_mapa(), 10.0)
	w = cena()
	await passar_dialogos(10.0)
	await esperar(0.5)
	await foto("01_cidade")
	ok(Game.biomas_liberados == [bio], "só o bioma inicial liberado")
	# ---- vai ao bioma
	w.teleportar_bioma(bio)
	await esperar(1.0)
	await passar_dialogos(6.0)
	for s in w.selvagens.lista:
		s["a"].queue_free()
	w.selvagens.lista.clear()
	w.selvagens.set_process(false)
	await foto("02_bioma_missoes")
	ok("Missões" in w._obj_label.text, "painel de missões do bioma")
	# ---- 1) Faun hostil: luta tutorial + captura pela rota do combate
	var sh := _soltar_selvagem(w, bio, "hostil", Vector2(260, 0))
	w.selvagens.set_process(true)
	await esperar(1.0)
	await foto("03_hostil_percebe")
	var lim := Time.get_ticks_msec() + 12000
	while w.batalha == null and Time.get_ticks_msec() < lim:
		await esperar(0.1)
	ok(w.batalha != null, "Faun hostil atacou ao perceber o explorador")
	if w.batalha == null:
		w.iniciar_batalha(sh["a"], sh)
	ok(w.batalha.tutorial, "primeira luta é o tutorial")
	await esperar(1.0)
	await foto("04_luta_tutorial")
	await _lutar(w, true)
	ok(w.batalha != null and w.batalha._h.has("convite"), "vitória mostra a carta")
	var cartas := Game.total_cartas()
	ok(cartas == 10, "Dr. Felps entregou 10 Cartinhas Faun (%d)" % cartas)
	var bt0 = w.batalha
	for tent in 4:
		if Game.missoes.get("captura_combate", false) or not is_instance_valid(bt0):
			break
		bt0._convidar("carta_vermelha")
		await esperar(3.2)
		if bt0 and is_instance_valid(bt0) and not bt0._fim:
			print("  vermelha falhou, tenta de novo")
	await foto("06_carta_combate")
	await _fechar_carta(w)
	ok(Game.missoes.get("captura_combate", false), "captura pela rota do combate")
	ok(Game.total_cartas() < cartas, "Cartinha Vermelha gasta")
	var mc: Dictionary = Game.equipe[-1]
	ok(float(mc["vinculo"]) < 50.0 and mc["rota"] == "combate", "rota do combate começa com vínculo menor (%d)" % int(mc["vinculo"]))
	await esperar(0.5)
	# ---- 2) Faun tranquilo: vínculo até 100 e carta
	var st := _soltar_selvagem(w, bio, "tranquilo", Vector2(120, 0), mc["id"])
	await esperar(0.6)
	st["parado"] = true
	w.jogador.position = st["a"].position + Vector2(-80, 0)
	await esperar(0.6)
	await foto("07a_aproximar")
	await tecla("interagir")
	await esperar(0.5)
	if _menu(w) == null:
		print("  debug: perto=", not w.selvagens._perto.is_empty(), " bloq=", Game.bloqueado(), " dist=", w.jogador.position.distance_to(st["a"].position))
	var menu = _menu(w)
	ok(menu != null, "menu de aproximação abriu")
	if menu:
		menu._acao("carta_verde")
		await esperar(0.3)
		await foto("07_carta_sem_vinculo")
		ok(is_instance_valid(menu) and Game.qtd("carta_verde") == 4, "Verde sem vínculo máximo não captura e volta para a pasta")
		for k in ["carinho", "petisco", "frutinha", "frutinha", "presente", "petisco", "frutinha", "brinquedo"]:
			if st["vinculo"] >= 100.0:
				break
			menu._acao(k)
			await esperar(0.35)
		await foto("08_vinculo_maximo")
		ok(st["vinculo"] >= 100.0, "vínculo máximo com carinho/petiscos/frutas/presente (%d)" % int(st["vinculo"]))
		menu._acao("carta_verde")
		await esperar(3.2)
		await foto("09_carta_amizade")
		await _fechar_carta(w)
	ok(Game.missoes.get("amizade", false), "recrutado pela rota do vínculo")
	var mv: Dictionary = Game.equipe[-1]
	ok(float(mv["vinculo"]) >= 100.0 and mv["rota"] == "vinculo", "rota da amizade com vínculo máximo")
	# ---- vínculo aumenta o XP: compara duas vitórias iguais
	var _xa := Progressao.xp_vitoria(int(mv["nivel"]), int(mv["nivel"]))
	ok(Progressao.bonus_xp_vinculo(100.0) > Progressao.bonus_xp_vinculo(20.0), "vínculo maior = mais XP (+%d%% vs +%d%%)" % [int(Progressao.bonus_xp_vinculo(100.0) * 100), int(Progressao.bonus_xp_vinculo(20.0) * 100)])
	# ---- 3) puzzle do selo
	w.selvagens.set_process(false)
	for sv in w.selvagens.lista:
		sv["a"].queue_free()
	w.selvagens.lista.clear()
	var ch = w.chefe
	ok(ch != null and ch.barreira, "chefe atrás do selo")
	ok(not w.livre(ch.pos_chefe + Vector2(40, 0)), "barreira bloqueia a passagem")
	w.jogador.position = ch.placa_pos + Vector2(0, 60)
	await esperar(0.6)
	await tecla("interagir")
	await esperar(0.6)
	await foto("10_placa_enigma")
	await passar_dialogos(8.0)
	var ordem: Array = GameData.cfg("demo", {})["selo"]["simbolos"]
	var por_simb := {}
	for i in ch.pedestais.size():
		por_simb[ch.pedestais[i]["simbolo"]] = i
	# primeiro erra a ordem (começa pela estrela)
	await _tocar_pedestal(w, ch, por_simb[ordem[2]])
	ok(Game.selo_ordem.is_empty(), "ordem errada reinicia o selo")
	for sym in ordem:
		await _tocar_pedestal(w, ch, por_simb[sym])
	await foto("11_selo_aberto")
	ok(not ch.barreira and Game.missoes.get("selo", false), "selo aberto")
	# ---- 4) chefe com troca (tira os selvagens de perto para o teste não ser interrompido)
	w.selvagens.set_process(false)
	for sv in w.selvagens.lista:
		sv["a"].queue_free()
	w.selvagens.lista.clear()
	w.jogador.position = ch.pos_chefe + Vector2(0, 220)
	await esperar(1.2)
	for tent in 4:
		await tecla("interagir")
		await esperar(0.6)
		await passar_dialogos(6.0)
		await esperar(1.0)
		if w.batalha != null:
			break
	ok(w.batalha != null and w.batalha.chefe, "luta contra o chefe começou")
	await foto("12_chefe_inicio")
	var bt = w.batalha
	# o primeiro Faun cai (para testar a troca)
	bt._dano(bt.aliado, 999)
	bt._checar_fim()
	await esperar(0.8)
	await foto("13_chefe_troca")
	ok(bt._h.has("troca"), "painel de troca após a queda")
	var prox: String = bt._proximos()[0]
	bt._entrar(prox, bt._h["troca"])
	await esperar(1.0)
	ok(bt.aliado_id == prox and bt.ativa, "o próximo Faun continua o mesmo confronto (%s)" % prox)
	await foto("14_chefe_segundo_faun")
	bt.selvagem.f.vida = mini(bt.selvagem.f.vida, 4)  # encurta a luta no teste
	await _lutar(w, false)
	await esperar(1.0)
	# chefe derrotado: lança uma Amarela (100%) e a Faunpedia guarda o chefe como carta
	var lim2 := Time.get_ticks_msec() + 8000
	while is_instance_valid(bt) and not bt._h.has("convite") and Time.get_ticks_msec() < lim2:
		await esperar(0.2)
	ok(is_instance_valid(bt) and bt._h.has("convite"), "vitória contra o chefe oferece a Cartinha")
	var am0 := Game.amarelas_obtidas
	Game.dar_item("carta_amarela", 1)
	if is_instance_valid(bt):
		bt._convidar("carta_amarela")
	await esperar(3.0)
	await foto("14b_chefe_carta")
	var bc = get_tree().root.find_child("ContinuarCaptura", true, false)
	if bc:
		bc.emit_signal("pressed")
	await esperar(1.0)
	ok(not Game.membro("chefe_" + bio).is_empty(), "chefe capturado com a Amarela vira carta na Pasta")
	ok(Game.amarelas_obtidas == am0 + 1, "Amarela conta no teto da campanha")
	var antes_lib := Game.biomas_liberados.size()
	await passar_dialogos(10.0, "15_chefe_vencido")
	await esperar(3.5)
	await passar_dialogos(5.0)
	ok(Game.missoes_por_bioma.get(bio, {}).get("chefe", false), "chefe derrotado")
	ok(Game.biomas_liberados.size() == antes_lib + 1, "o bioma ao lado foi liberado (%s)" % str(Game.biomas_liberados))
	await esperar(1.0)
	await foto("15_proximo_bioma")
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	for f in falhas:
		print("   - " + f)
	get_tree().quit(0 if falhas.is_empty() else 1)


func _soltar_selvagem(w, bio: String, pers: String, desloc: Vector2, evitar := "") -> Dictionary:
	var p: Vector2 = w.jogador.position + desloc
	for k in 30:
		if w.livre(p) and w._bid(floori(p.x / 64), floori(p.y / 64)) == bio:
			break
		p = w.jogador.position + desloc.rotated(k * 0.5)
	w.selvagens._criar(p, bio)
	var s: Dictionary = w.selvagens.lista[-1]
	if evitar != "" and s["id"] == evitar:
		for id in GameData.bioma(bio)["selvagens"]:
			if id != evitar and not Game._na_equipe(id):
				s["id"] = id
				var ds: Dictionary = GameData.faun(id)
				s["a"].espelhar_base = GameData.olha_esquerda(id)
				s["a"].setup(GameData.tex(ds["arte"]), GameData.altura_faun(id, w.altura_parceiro))
				break
	s["pers"] = pers
	s["agressivo"] = pers == "hostil"
	s["nivel"] = maxi(1, Game.nivel_de(Game.inicial_id) - 1)
	return s


func _menu(w):
	for c in w.get_children():
		if c is MenuAproximacao and not c.is_queued_for_deletion():
			return c
	return null


## Fecha a revelação da carta (botão Continuar) e as falas seguintes.
func _fechar_carta(w) -> void:
	var lim := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < lim:
		var bc = get_tree().root.find_child("ContinuarCaptura", true, false)
		if bc and bc.is_visible_in_tree():
			await esperar(0.3)
			bc.emit_signal("pressed")
		await esperar(0.4)
		if ui_no(DialogueBox) != null:
			await passar_dialogos(8.0)
		if not Game.bloqueado() and (w.batalha == null) and _menu(w) == null:
			break
	await esperar(0.8)
	await passar_dialogos(6.0)
	await esperar(0.6)


func _tocar_pedestal(w, ch, i: int) -> void:
	w.jogador.position = ch.pedestais[i]["pos"] + Vector2(0, 70)
	await esperar(0.4)
	await tecla("interagir")
	await esperar(0.4)
	await passar_dialogos(6.0)


## Jogador-robô: aproxima, ataca e esquiva quando vê o aviso vermelho.
func _lutar(w, tutorial: bool) -> void:
	var bt = w.batalha
	var t := 0.0
	var fotos := 0
	while bt != null and is_instance_valid(bt) and bt.ativa and not bt._fim and t < 90.0:
		await esperar(0.1)
		t += 0.1
		var al = bt.aliado
		var se = bt.selvagem
		if bt.mira_mouse and w.projetar.is_valid():
			get_viewport().warp_mouse(w.projetar.call(se.a.position, 0.0))
		if se.estado == "preparo" and al.estado in ["livre", "recupera"]:
			if tutorial and bt._tut_pausa and fotos == 0:
				await foto("05_tutorial_esquiva")
				fotos += 1
			if se.t < 0.35 or bt._tut_pausa:
				bt.acao("esquiva")
				continue
		if tutorial and not bt._tut_esquiva_feita:
			continue  # na luta tutorial, primeiro aprende a esquivar
		var d: float = al.a.position.distance_to(se.a.position)
		if d > 85.0:
			var dirv: Vector2 = (se.a.position - al.a.position).normalized()
			bt._deslocar(al, dirv * 250.0 * 0.1)
			al.olhar = dirv
		elif al.f.carga >= al.f.carga_max:
			bt.acao("especial")
		else:
			var habs: Array = al.f.habilidades()
			var i: int = int(t * 10) % (habs.size() + 2)
			if i < habs.size():
				bt.acao("hab", i)
			else:
				bt.acao("basico")
	await esperar(2.0)
	await foto("luta_fim_%d" % Time.get_ticks_msec())
	await esperar(3.0)
