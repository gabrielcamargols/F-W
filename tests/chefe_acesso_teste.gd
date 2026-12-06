extends "res://tests/demo_test.gd"
## Área do chefe sempre alcançável a pé e fácil de achar: -- --chefe-acesso-teste shots=/tmp/x

func _rodar() -> void:
	for b in ["canion", "floresta", "penhascos", "caldeira", "vale", "lagoa"]:
		Game.nova_aventura()
		Game.explorador_id = "gah"
		Game.definir_inicial("bullmor")
		Game.biomas_liberados = [b] if b == "floresta" else ["floresta", b]
		Game.destino = b
		Game.visitou_mapa = true
		Game.tutorial_bioma_visto = true
		Game.lutas = 1
		get_tree().change_scene_to_file("res://scenes/world.tscn")
		await esperar(2.0)
		var w = cena()
		await passar_dialogos(6.0)
		var ch = w.chefe
		var t := Vector2i(ch.pos_chefe / 64.0)
		ok(ch.alcancaveis.has(t) and w._bid(t.x, t.y) == b, "%s: chefe num bloco alcançável a pé (%s)" % [b, t])
		if b == "canion":
			w.teleportar_bioma("canion")
			await esperar(1.0)
			await passar_dialogos(6.0)
			await esperar(0.5)
			await foto("canion_seta_chefe")
			# de longe: coluna de luz visível
			w.jogador.position = ch.pos_chefe + Vector2(0, 900)
			w.parceiro.position = w.jogador.position + Vector2(-40, 10)
			w._ultimo_tile = Vector2i(-99, -99)
			await esperar(1.5)
			await foto("canion_farol_de_longe")
			# perto do chefe
			w.jogador.position = ch.pos_chefe + Vector2(0, 260)
			w.parceiro.position = w.jogador.position + Vector2(-40, 10)
			w._ultimo_tile = Vector2i(-99, -99)
			await esperar(1.5)
			await passar_dialogos(3.0)
			await foto("canion_chefe_perto")
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	get_tree().quit()
