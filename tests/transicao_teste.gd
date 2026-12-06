extends "res://tests/demo_test.gd"
## Transição parado ↔ andando do Gah: -- --transicao-teste shots=/tmp/x

func _rodar() -> void:
	Game.nova_aventura()
	Game.explorador_id = "gah"
	Game.definir_inicial("bullmor")
	Game.biomas_liberados = ["floresta"]
	Game.visitou_mapa = true
	Game.tutorial_bioma_visto = true
	Game.lutas = 1
	get_tree().change_scene_to_file("res://scenes/world.tscn")
	await esperar(2.5)
	var w = cena()
	await passar_dialogos(6.0)
	await esperar(1.0)
	var j: Actor = w.jogador
	ok(j.extras.has("transicao"), "folha de transição carregada")
	Input.action_press("mover_dir")
	await get_tree().process_frame
	await get_tree().process_frame
	ok(j.tocando() == "transicao", "começar a andar toca a transição (%s)" % j.tocando())
	await foto("comecando")
	await esperar(0.5)
	ok(j.tocando() == "", "depois da transição, caminhada normal")
	await foto("andando")
	Input.action_release("mover_dir")
	await get_tree().process_frame
	await get_tree().process_frame
	ok(j.tocando() == "transicao", "parar toca a transição")
	await foto("parando")
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	get_tree().quit()
