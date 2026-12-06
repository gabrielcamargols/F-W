extends "res://tests/demo_test.gd"
## Um jogo salvo ANTES do núcleo do combate continua e já luta com postura/aparar.

func _rodar() -> void:
	# save no formato antigo (sem nada de combate), como o do jogador
	Game.nova_aventura()
	Game.explorador_id = "gah"
	Game.definir_inicial("bullmor")
	Game.biomas_liberados = ["lagoa"]
	Game.destino = "lagoa"
	Game.bioma_id = "lagoa"
	Game.autosalvar = true
	Game.salvar()
	Game.nova_aventura()
	ok(Game.continuar(), "continuou do salvo")
	await esperar(3.0)
	await passar_dialogos(6.0)
	var w = cena()
	var sh := _soltar_selvagem(w, "lagoa", "hostil", Vector2(200, 0))
	w.iniciar_batalha(sh["a"], sh)
	await esperar(1.2)
	var bt = w.batalha
	ok(bt != null and bt.aliado.postura_max > 0, "luta do save tem postura")
	bt._carga_ini()
	await esperar(0.45)
	await foto("save_carregando_pesado")
	bt._carga_soltar()
	ok(bt.aliado.chave_golpe == "pesado", "golpe pesado funciona no save")
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	get_tree().quit()
