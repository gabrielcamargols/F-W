extends "res://tests/demo_test.gd"
## Mapa do desenho do Gah: -- --mapa-desenho-teste shots=/tmp/x
## porto com barco, viagem até as ilhas, chefe da Lagoa na Ilha Domini, baú da Ilhota, cachoeira.


func _rodar() -> void:
	Game.nova_aventura()
	Game.explorador_id = "gah"
	Game.definir_inicial("bullmor")
	Game.biomas_liberados = ["floresta", "penhascos", "caldeira", "vale", "canion", "lagoa"]
	Game.destino = "lagoa"
	Game.visitou_mapa = true
	Game.tutorial_bioma_visto = true
	Game.lutas = 1
	get_tree().change_scene_to_file("res://scenes/world.tscn")
	await esperar(2.5)
	var w = cena()
	await passar_dialogos(6.0)
	var g = w.g
	ok(g.porto.x >= 0, "porto no mapa (%s)" % g.porto)
	var ids: Array = []
	for il in g.ilhas:
		ids.append(il["id"])
	ok("domini" in ids and "lagoa" in ids and "ilhota" in ids, "ilhas: %s" % [ids])
	ok(w.chefe != null and String(g.ilha_em(Vector2i(w.chefe.pos_chefe / 64.0)).get("id", "")) == "domini", "chefe da Lagoa na Ilha Domini")
	var tem_bau := false
	for b in w.itens_mapa.baus:
		if b["chave"] == "ilhota_segredo":
			tem_bau = true
	ok(tem_bau, "baú secreto na Ilhota")
	# visão geral: o minimapa com o desenho
	await foto("cidade_minimapa")
	# porto
	w.jogador.position = w._centro(g.porto) + Vector2(0, -40)
	w.parceiro.position = w.jogador.position + Vector2(-40, 10)
	w._ultimo_tile = Vector2i(-99, -99)
	await esperar(1.2)
	await foto("porto_barco")
	# viagem: Domini
	for c in w._cais_lista():
		if c["id"] == "domini":
			await w.viajar_barco(c)
	await esperar(1.5)
	await passar_dialogos(3.0)
	ok(String(g.ilha_em(w._tile(w.jogador.position)).get("id", "")) == "domini", "barco levou à Ilha Domini")
	await foto("ilha_domini")
	# cachoeira do cânion
	var cx: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/mapa_desenho.json"))["cachoeira"]
	w.jogador.position = Vector2(cx[0] * 64 - 300, cx[1] * 64 - 200)
	w.parceiro.position = w.jogador.position + Vector2(-40, 10)
	w._ultimo_tile = Vector2i(-99, -99)
	await esperar(1.5)
	await foto("cachoeira")
	# Mapa das Regiões (laboratório) com a ilustração do desenho
	var cl := CanvasLayer.new()
	cl.layer = 60
	get_tree().root.add_child(cl)
	var ms := MapSelect.new()
	cl.add_child(ms)
	await esperar(1.0)
	await foto("mapa_regioes")
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	get_tree().quit()
