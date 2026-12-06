extends "res://tests/demo_test.gd"
## Em cada bioma, o parceiro consegue chegar perto do chefe na arena: -- --arena-chefe-teste shots=/tmp/x

func _rodar() -> void:
	for bio in ["vale", "lagoa", "canion", "floresta", "penhascos", "caldeira"]:
		Game.nova_aventura()
		Game.explorador_id = "gah"
		Game.definir_inicial("bullmor")
		Game.biomas_liberados = [bio] if bio == "floresta" else ["floresta", bio]
		Game.destino = bio
		Game.visitou_mapa = true
		Game.tutorial_bioma_visto = true
		Game.lutas = 1
		Game.missoes = {"amizade": true, "captura_combate": true}
		get_tree().change_scene_to_file("res://scenes/world.tscn")
		await esperar(2.0)
		var w = cena()
		await passar_dialogos(6.0)
		w.selvagens.set_process(false)
		for sv in w.selvagens.lista:
			sv["a"].queue_free()
		w.selvagens.lista.clear()
		var ch = w.chefe
		w.jogador.position = ch.pos_chefe + Vector2(0, 220)
		w.parceiro.position = w.jogador.position + Vector2(-40, 10)
		await esperar(0.8)
		ch._desafiar()
		await esperar(0.5)
		await passar_dialogos(4.0)
		await esperar(1.0)
		var bt = w.batalha
		if bt == null:
			ok(false, "%s: luta começou" % bio)
			continue
		bt.selvagem.cds["pensar"] = 999.0
		var al = bt.aliado
		var dmin := 99999.0
		for k in 200:
			var dirv: Vector2 = (bt.selvagem.a.position - al.a.position).normalized()
			bt._deslocar(al, dirv * 20.0)
			dmin = minf(dmin, al.a.position.distance_to(bt.selvagem.a.position))
		ok(dmin < 90.0, "%s: parceiro chega no chefe (%.0f px)" % [bio, dmin])
		if dmin >= 90.0:
			await foto("preso_" + bio)
			var a0: Vector2 = al.a.position
			var b0: Vector2 = bt.selvagem.a.position
			print("aliado ", a0 / 64.0, " chefe ", b0 / 64.0, " centro arena ", bt.centro / 64.0)
			for k in 12:
				var q: Vector2 = a0.lerp(b0, k / 11.0)
				print("  ", q / 64.0, " livre=", w.livre(q), " ch=", w.ch(int(q.x / 64), int(q.y / 64)), " dist_centro=", q.distance_to(bt.centro))
		bt._fim = true
		w.get_tree().change_scene_to_file("res://scenes/world.tscn")
		await esperar(0.5)
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	get_tree().quit()
