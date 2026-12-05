extends "res://tests/demo_test.gd"
## Relevo 2,5D (Terrain3D): confere se todo bioma é alcançável a pé a partir da cidade, se as passagens
## entre biomas são atravessáveis andando de verdade e tira fotos de cachoeiras, praias, montanhas e pontes.
##   godot --path . -- --relevo-teste shots=/tmp/relevo


func _rodar() -> void:
	Game.nova_aventura()
	Game.explorador_id = "gah"
	Game.definir_inicial("bullmor")
	Game.biomas_liberados = ["floresta", "vale", "lagoa", "penhascos", "caldeira", "canion"]
	Game.visitou_mapa = true
	Game.tutorial_bioma_visto = true
	get_tree().change_scene_to_file("res://scenes/world.tscn")
	await esperar(2.0)
	var w = cena()
	await passar_dialogos(6.0)
	var g = w.g
	ok(g.relevo != null, "relevo Terrain3D carregado")
	if g.relevo == null:
		_fim()
		return
	var rel = g.relevo

	# 1) alcance a pé (mesma regra de bloqueio do jogo) a partir da cidade
	var alc := {}
	var fila: Array = [g.inicio]
	alc[g.inicio] = true
	while not fila.is_empty():
		var t: Vector2i = fila.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = t + d
			if alc.has(q) or q.x < 0 or q.y < 0 or q.x >= g.W or q.y >= g.H:
				continue
			if w.BLOQ.contains(g.ch(q.x, q.y)):
				continue
			alc[q] = true
			fila.append(q)
	var por_bioma := {}
	for t in alc:
		var b: int = g.bi(t.x, t.y)
		por_bioma[b] = por_bioma.get(b, 0) + 1
	for i in range(1, 7):
		ok(por_bioma.get(i, 0) > 500, "%s alcançável a pé (%d blocos)" % [WorldGen.BIOMAS[i], por_bioma.get(i, 0)])
	var pass_ok := 0
	for p in rel.passagens:
		if alc.has(Vector2i(p["de"][0], p["de"][1])) and alc.has(Vector2i(p["para"][0], p["para"][1])):
			pass_ok += 1
	ok(pass_ok == rel.passagens.size(), "passagens entre biomas abertas (%d/%d)" % [pass_ok, rel.passagens.size()])

	# 2) atravessar uma passagem de cada bioma andando
	var feitos := {}
	for p in rel.passagens:
		var para_b: int = p["biomas"][1]
		var de_b: int = p["biomas"][0]
		if de_b == 0 or feitos.has(para_b):
			continue
		feitos[para_b] = true
		var de := Vector2i(p["de"][0], p["de"][1])
		var dirv := Vector2i(p["para"][0], p["para"][1]) - de
		var inicio_t := de - dirv * 2
		w.jogador.position = w._centro(inicio_t) + Vector2(0, 8)
		w.parceiro.position = w.jogador.position - Vector2(dirv) * 30.0
		await esperar(0.4)
		var acao := "mover_dir" if dirv.x > 0 else ("mover_esq" if dirv.x < 0 else ("mover_baixo" if dirv.y > 0 else "mover_cima"))
		Input.action_press(acao)
		await esperar(1.4)
		Input.action_release(acao)
		await passar_dialogos(3.0)
		var agora: String = w._bid(w._tile(w.jogador.position).x, w._tile(w.jogador.position).y)
		ok(agora == WorldGen.BIOMAS[para_b], "entrou andando em %s pela passagem (está em %s)" % [WorldGen.BIOMAS[para_b], agora])
		if feitos.size() == 1:
			await foto("passagem_" + WorldGen.BIOMAS[para_b])

	# 2a) árvores 3D: explorador logo atrás (ao norte) de uma árvore — a copa fica em xadrez
	ok(g.arvores3d.size() > 50, "árvores 3D no mapa (%d)" % g.arvores3d.size())
	for a in g.arvores3d:
		if g.bi(a["tile"].x, a["tile"].y) == WorldGen.BIOMAS.find("floresta") and g.ch(a["tile"].x, a["tile"].y - 1) != "#":
			await _ir(w, a["tile"] + Vector2i(0, -1))
			await foto("arvore_na_frente")
			break
	# 2b) câmera normal no alto dos Penhascos: o explorador continua no meio da tela
	await _ir(w, _mais_alto(g, rel, WorldGen.BIOMAS.find("penhascos")))
	await esperar(1.0)
	var tela: Vector2 = w.projetar.call(w.jogador.position, 0.0) if w.projetar.is_valid() else Vector2(640, 360)
	ok(tela.y > 150 and tela.y < 600 and tela.x > 300 and tela.x < 980, "no alto dos Penhascos o explorador aparece no meio da tela (%s)" % str(tela.round()))
	await foto("penhascos_alto_camera_normal")
	# 3) fotos com a câmera mais afastada
	GameData.config["camera_relevo_recuo"] = 1.9
	var n := 0
	for c in rel.cachoeiras:
		var t := Vector2i(c["para"][0], c["para"][1]) + Vector2i(0, 3)
		await _ir(w, t)
		await foto("cachoeira_%d" % n)
		n += 1
		if n >= 3:
			break
	if not rel.pontes.is_empty():
		var pt: Array = rel.pontes[rel.pontes.size() / 2]
		await _ir(w, Vector2i(pt[0], pt[1]) + Vector2i(0, 2))
		await foto("ponte")
	for nome in ["lagoa", "floresta"]:
		var praia := _praia(g, WorldGen.BIOMAS.find(nome))
		if praia != Vector2i(-1, -1):
			await _ir(w, praia)
			await foto("praia_" + nome)
	for nome in ["penhascos", "canion", "caldeira"]:
		await _ir(w, _mais_alto(g, rel, WorldGen.BIOMAS.find(nome)))
		await foto("relevo_" + nome)
	GameData.config["camera_relevo_recuo"] = 3.2
	await _ir(w, g.centros.get("penhascos", g.inicio))
	await foto("panorama_penhascos")
	await _ir(w, g.centros.get("lagoa", g.inicio))
	await foto("panorama_lagoa")
	GameData.config.erase("camera_relevo_recuo")
	_fim()


func _fim() -> void:
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	get_tree().quit()


func _ir(w, t: Vector2i) -> void:
	w.jogador.position = w._centro(t) + Vector2(0, 8)
	w.parceiro.position = w.jogador.position + Vector2(-30, 10)
	await esperar(1.2)


## Chão andável na beira do mar, no bioma pedido.
func _praia(g, b: int) -> Vector2i:
	var c: Vector2i = g.centros.get(WorldGen.BIOMAS[b], g.inicio)
	var melhor := Vector2i(-1, -1)
	var md := INF
	for y in range(2, g.H - 2):
		for x in range(2, g.W - 2):
			if g.bi(x, y) != b or g.ch(x, y) != "." and g.ch(x, y) != "\"":
				continue
			if g.bi(x, y + 3) != WorldGen.MAR and g.bi(x + 3, y) != WorldGen.MAR and g.bi(x - 3, y) != WorldGen.MAR:
				continue
			var dd := Vector2(x - c.x, y - c.y).length()
			if dd < md:
				md = dd
				melhor = Vector2i(x, y - 2)
	return melhor


func _mais_alto(g, rel, b: int) -> Vector2i:
	var melhor: Vector2i = g.inicio
	var mh := -INF
	for y in range(0, g.H, 2):
		for x in range(0, g.W, 2):
			if g.bi(x, y) != b or g.ch(x, y) != ".":
				continue
			var h: float = rel.altura_bloco(x, y)
			if h > mh:
				mh = h
				melhor = Vector2i(x, y + 4)
	return melhor
