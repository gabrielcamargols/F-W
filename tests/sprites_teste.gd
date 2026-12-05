extends "res://tests/demo_test.gd"
## Sprites dos Fauns (folhas do Drive): -- --sprites-teste shots=/tmp/x
##  - parceiro andando nas 8 direções; galeria de todos os Fauns/formas com folha;
##  - golpes, esquiva, dano e derrota; luta de verdade com o selvagem; chefe Tyrex.


func _rodar() -> void:
	Game.nova_aventura()
	Game.explorador_id = "gah"
	Game.definir_inicial("bullmor")
	Game.biomas_liberados = ["lagoa"]
	Game.destino = "lagoa"
	Game.visitou_mapa = true
	Game.tutorial_bioma_visto = true
	Game.lutas = 1
	get_tree().change_scene_to_file("res://scenes/world.tscn")
	await esperar(2.0)
	var w = cena()
	await passar_dialogos(6.0)
	w.teleportar_bioma("lagoa")
	await esperar(1.0)
	await passar_dialogos(6.0)
	w.selvagens.set_process(false)
	for s in w.selvagens.lista:
		s["a"].queue_free()
	w.selvagens.lista.clear()
	var pa: Actor = w.parceiro
	ok(pa.folha and pa.extras.has("especial"), "parceiro Bullmor usa a folha nova (8 direções + golpes)")
	# andar nas 8 direções (o parceiro segue o Gah)
	var dirs := [["S", ["mover_baixo"]], ["L", ["mover_dir"]], ["N", ["mover_cima"]], ["O", ["mover_esq"]]]
	for d in dirs:
		for a in d[1]:
			Input.action_press(a)
		await esperar(0.9)
		await foto("andando_" + d[0])
		for a in d[1]:
			Input.action_release(a)
		await esperar(0.2)
	# galeria
	var base: Vector2 = w.jogador.position
	var galeria: Array = []
	var x := -460.0
	for chave in FaunSprites.dados():
		if chave.begins_with("_") or chave == "direcoes":
			continue
		for forma in FaunSprites.dados()[chave]:
			var alt := 150.0 if forma == "chefe" else (GameData.altura_faun(chave, w.altura_parceiro, forma) if GameData.fauns.has(chave) else 90.0)
			var a := FaunSprites.ator(chave, forma, alt)
			ok(a != null, "folha %s %s" % [chave, forma])
			if a == null:
				continue
			a.position = base + Vector2(x, 150)
			x += 115.0
			w.mundo.add_child(a)
			a.definir_prof(w.escala_em(a.position.y))
			a.direcao(Vector2(0, 1))
			galeria.append(a)
	w.jogador.position = base + Vector2(0, -60)
	await esperar(1.2)
	await foto("galeria_parados")
	for a in galeria:
		a.direcao(Vector2(1, 0.4))
		a.andando = true
	await esperar(0.6)
	await foto("galeria_andando_SE")
	for a in galeria:
		a.andando = false
		a.direcao(Vector2(-1, 0))
	for nome in ["hab_0", "especial", "esquiva", "dano", "derrota"]:
		var n := 0
		for a in galeria:
			if (nome == "derrota" and a.tocar(nome, true)) or (nome != "derrota" and a.tocar(nome)):
				n += 1
		await esperar(0.28)
		await foto("galeria_" + nome)
		ok(n > 0, "%s: %d Fauns tocaram" % [nome, n])
		await esperar(0.6)
	for a in galeria:
		a.parar_anim()
		a.queue_free()
	await esperar(0.3)
	# luta de verdade
	var sh := _soltar_selvagem(w, "lagoa", "hostil", Vector2(240, 0))
	w.iniciar_batalha(sh["a"], sh)
	await esperar(1.2)
	var bt = w.batalha
	ok(bt != null and bt.ativa, "luta começou")
	bt.acao("hab", 0)
	await esperar(0.22)
	ok(bt.aliado.a.tocando() == "hab_0", "golpe toca a animação da habilidade (%s)" % bt.aliado.a.tocando())
	await foto("luta_golpe")
	await esperar(0.8)
	bt.acao("esquiva")
	await esperar(0.08)
	ok(bt.aliado.a.tocando() == "esquiva", "esquiva tem animação própria")
	await foto("luta_esquiva")
	await esperar(1.0)
	bt.selvagem.f.vida = 1
	await _lutar(w, false)
	await esperar(0.5)
	await foto("luta_fim")
	# chefe Tyrex
	var tyrex := FaunSprites.ator(String(GameData.cfg("demo", {}).get("chefes", {}).get("vale", {}).get("sprites", "")), "chefe", 150.0)
	ok(tyrex != null and tyrex.extras.has("derrota"), "chefe Tyrex (Vale) tem folha de sprites")
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	get_tree().quit()
