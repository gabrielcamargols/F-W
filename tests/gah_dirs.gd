extends "res://tests/demo_test.gd"
## Fotos do Gah andando nas 8 direções: -- --gah-dirs shots=/tmp/x


func _rodar() -> void:
	Game.nova_aventura()
	Game.explorador_id = "gah"
	Game.definir_inicial("bullmor")
	Game.biomas_liberados = ["canion"]
	Game.destino = "canion"
	Game.visitou_mapa = true
	Game.tutorial_bioma_visto = true
	get_tree().change_scene_to_file("res://scenes/world.tscn")
	await esperar(2.0)
	var w = cena()
	await passar_dialogos(6.0)
	w.teleportar_bioma("canion")
	await esperar(1.0)
	await passar_dialogos(6.0)
	var nomes := {"S": "mover_baixo", "L": "mover_dir", "N": "mover_cima", "O": "mover_esq"}
	var dirs := [["S", ["mover_baixo"]], ["SE", ["mover_baixo", "mover_dir"]], ["L", ["mover_dir"]], ["NE", ["mover_cima", "mover_dir"]],
		["N", ["mover_cima"]], ["NO", ["mover_cima", "mover_esq"]], ["O", ["mover_esq"]], ["SO", ["mover_baixo", "mover_esq"]]]
	for d in dirs:
		for a in d[1]:
			Input.action_press(a)
		await esperar(0.45)
		await foto("andando_" + d[0])
		ok(w.jogador.dir_linha == dirs.find(d), "%s → linha %d" % [d[0], w.jogador.dir_linha])
		for a in d[1]:
			Input.action_release(a)
		await esperar(0.15)
	await esperar(0.5)
	await foto("parado")
	ok(w.jogador.extras.has("parado") and w.jogador.extras.has("lancar_carta") and w.jogador.extras.has("vitoria"), "animações extras carregadas")
	w.jogador.tocar("parado")
	await esperar(1.9)
	await foto("chiclete")
	ok(w.jogador.tocando() == "parado", "chiclete tocando")
	Input.action_press("mover_dir")
	await esperar(0.2)
	Input.action_release("mover_dir")
	ok(w.jogador.tocando() == "", "andar interrompe o chiclete")
	w.jogador.direcao(Vector2(1, 0))
	w.jogador.tocar("lancar_carta")
	await esperar(0.2)
	await foto("lancar_L")
	await esperar(0.6)
	w.jogador.direcao(Vector2(-1, -1))
	w.jogador.tocar("lancar_carta")
	await esperar(0.2)
	await foto("lancar_NO")
	await esperar(0.6)
	w.jogador.tocar("vitoria")
	await esperar(0.35)
	await foto("vitoria")
	await esperar(1.0)
	ok(w.jogador.tocando() == "", "animação extra termina e volta à folha normal (%s)" % w.jogador.sprite.texture.resource_path)
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	get_tree().quit()
