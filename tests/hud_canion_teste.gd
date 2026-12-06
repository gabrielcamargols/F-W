extends "res://tests/demo_test.gd"
## HUD universal e Cânion (briefing): -- --hud-canion-teste shots=/tmp/x [--toque]
## exploração e luta Cotilim × Taturocha no Cânion; depois a mesma HUD no Vale.


func _rodar() -> void:
	for bio in ["canion", "vale"]:
		Game.nova_aventura()
		Game.explorador_id = "gah"
		Game.definir_inicial("cotilim")
		Game.biomas_liberados = ["floresta", bio] if bio != "floresta" else [bio]
		Game.destino = bio
		Game.visitou_mapa = true
		Game.tutorial_bioma_visto = true
		Game.lutas = 1
		get_tree().change_scene_to_file("res://scenes/world.tscn")
		await esperar(2.5)
		var w = cena()
		await passar_dialogos(6.0)
		w.teleportar_bioma(bio)
		await esperar(1.0)
		await passar_dialogos(6.0)
		w.selvagens.set_process(false)
		for sv in w.selvagens.lista:
			sv["a"].queue_free()
		w.selvagens.lista.clear()
		await esperar(1.0)
		await foto(bio + "_exploracao")
		var sh: Dictionary = {}
		for k in 60:
			sh = _soltar_selvagem(w, bio, "hostil", Vector2(230, -40))
			if sh["id"] == "taturocha" or bio != "canion":
				break
			w.selvagens.remover(sh["a"])
		w.iniciar_batalha(sh["a"], sh)
		await esperar(1.5)
		var bt = w.batalha
		ok(bt != null and bt.ativa, "%s: luta começou (%s × %s)" % [bio, Game.inicial_id, sh["id"]])
		if bt:
			bt.selvagem.cds["pensar"] = 0.0
			bt.selvagem.a.position = bt.aliado.a.position + Vector2(120, -30)
			await esperar(1.2)
			await foto(bio + "_batalha")
			# aviso de ataque chegando
			var lim := Time.get_ticks_msec() + 6000
			while Time.get_ticks_msec() < lim and bt.selvagem.estado != "preparo":
				await esperar(0.1)
			await foto(bio + "_batalha_aviso")
			bt._fim = true
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	get_tree().quit()
