extends "res://tests/demo_test.gd"
## Jogo salvo e progressão de biomas: -- --salvar-teste shots=/tmp/x
##  - grava, mexe no estado, "Continuar" restaura tudo e volta ao mesmo ponto do mapa;
##  - vencer o chefe libera o próximo bioma ao lado (ordem_biomas), troca missões e chefe;
##  - o menu principal mostra "Continuar" com o resumo.


func _rodar() -> void:
	Game.autosalvar = true
	if Game.tem_salvo():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.ARQ_SALVO))
	Game.nova_aventura()
	Game.explorador_id = "gah"
	Game.definir_inicial("bullmor")
	Game.biomas_liberados = ["floresta"]
	Game.destino = "floresta"
	Game.visitou_mapa = true
	Game.tutorial_bioma_visto = true
	get_tree().change_scene_to_file("res://scenes/world.tscn")
	await esperar(2.0)
	var w = cena()
	await passar_dialogos(6.0)
	w.teleportar_bioma("floresta")
	await esperar(1.0)
	await passar_dialogos(4.0)
	Game.moedas = 777
	Game.dar_item("carta_verde", 5)
	Game.missoes["amizade"] = true
	var pos: Vector2 = w.jogador.position
	ok(w.pode_salvar(), "mapa livre permite salvar")
	ok(Game.salvar(), "jogo gravado")
	ok(Game.tem_salvo(), "arquivo do jogo salvo existe")
	# bagunça o estado e continua do salvo
	Game.nova_aventura()
	ok(Game.moedas != 777, "estado apagado antes de continuar")
	Game.continuar()
	await esperar(3.0)
	await passar_dialogos(4.0)
	w = cena()
	ok(Game.moedas == 777 and int(Game.itens.get("carta_verde", 0)) >= 5, "moedas e itens voltaram (%d moedas)" % Game.moedas)
	ok(Game.inicial_id == "bullmor" and Game.explorador_id == "gah", "explorador e parceiro voltaram")
	ok(Game.missoes.get("amizade", false), "missões voltaram")
	ok(w.jogador.position.distance_to(pos) < 80.0, "voltou ao mesmo ponto do mapa (%.0f px)" % w.jogador.position.distance_to(pos))
	ok(Game.zona_atual == "floresta", "na Floresta")
	await foto("continuou_na_floresta")

	# vencer o chefe libera o bioma ao lado
	ok(w.chefe != null and w.chefe.bid == "floresta", "chefe da Floresta no mapa")
	ok(not Game.liberado("penhascos"), "Penhascos ainda com névoa")
	Game.missoes["chefe"] = true
	w.vitoria_chefe()
	await passar_dialogos(12.0, "chefe_vencido")
	await esperar(3.0)
	await passar_dialogos(4.0)
	w = cena()
	ok(Game.biomas_liberados == ["floresta", "penhascos"], "Penhascos liberado (%s)" % str(Game.biomas_liberados))
	ok(Game.liberado("floresta") and Game.liberado("penhascos") and not Game.liberado("caldeira"), "Floresta continua aberta, Caldeira ainda não")
	ok(Game.missoes.is_empty() and Game.missoes_por_bioma.has("floresta"), "missões novas para Penhascos")
	ok(w.chefe != null and w.chefe.bid == "penhascos", "o chefe agora é o de Penhascos")
	var d := Game.ler_salvo()
	ok((d.get("biomas_liberados", []) as Array).has("penhascos"), "progresso gravado no jogo salvo")
	await foto("objetivo_penhascos")
	# entra andando em Penhascos pela passagem
	if w.g.relevo:
		var ip := WorldGen.BIOMAS.find("penhascos")
		for p in w.g.relevo.passagens:
			var bs: Array = (p["biomas"] as Array).map(func(x): return int(x))
			if not ip in bs or not WorldGen.BIOMAS.find("floresta") in bs:
				continue
			var de := Vector2i(p["de"][0], p["de"][1])
			var para := Vector2i(p["para"][0], p["para"][1])
			if bs[0] == ip:  # passagem listada no sentido contrário
				var tmp := de
				de = para
				para = tmp
			var dirv := para - de
			w.jogador.position = w._centro(de - dirv * 2) + Vector2(0, 8)
			await esperar(0.5)
			var acao := "mover_dir" if dirv.x > 0 else ("mover_esq" if dirv.x < 0 else ("mover_baixo" if dirv.y > 0 else "mover_cima"))
			Input.action_press(acao)
			await esperar(1.4)
			Input.action_release(acao)
			await passar_dialogos(3.0)
			ok(Game.zona_atual == "penhascos", "entrou em Penhascos depois do chefe (%s)" % Game.zona_atual)
			await foto("entrou_penhascos")
			break
	# menu principal com Continuar
	Game.ir("menu")
	await esperar(2.0)
	var bt = get_tree().current_scene.find_child("Continuar", true, false)
	ok(bt != null and bt.visible, "menu mostra Continuar")
	await foto("menu_continuar")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.ARQ_SALVO))  # não deixa jogo salvo de teste
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	get_tree().quit()
