extends "res://tests/demo_test.gd"
## Núcleo do combate (Doc. de Design §2–3): -- --nucleo-teste shots=/tmp/x
## ataque pesado (segurar), postura e atordoamento, aparar (parry), hitstop, flash, partículas.


func _rodar() -> void:
	Game.nova_aventura()
	Game.explorador_id = "gah"
	Game.definir_inicial("bullmor")
	Game.biomas_liberados = ["vale"]
	Game.destino = "vale"
	Game.visitou_mapa = true
	Game.tutorial_bioma_visto = true
	Game.lutas = 1
	get_tree().change_scene_to_file("res://scenes/world.tscn")
	await esperar(2.0)
	var w = cena()
	await passar_dialogos(6.0)
	w.teleportar_bioma("vale")
	await esperar(1.0)
	await passar_dialogos(6.0)
	var sh := _soltar_selvagem(w, "vale", "hostil", Vector2(200, 0))
	w.iniciar_batalha(sh["a"], sh)
	await esperar(1.2)
	var bt = w.batalha
	ok(bt != null and bt.ativa, "luta começou")
	var al = bt.aliado
	var sv = bt.selvagem
	sv.cds["pensar"] = 99.0   # o selvagem espera (teste controlado)
	sv.f.vida = 400           # aguenta o teste inteiro
	bt.mira_mouse = false     # mira pela direção do Faun (o mouse do teste fica em qualquer lugar)
	ok(sv.postura_max > 0 and al.postura_max > 0, "barras de postura (%d / %d)" % [al.postura_max, sv.postura_max])
	# 1) ataque pesado: segurar e soltar
	sv.a.position = al.a.position + Vector2(80, 0)
	await esperar(0.3)
	var p0: float = sv.postura
	al.olhar = Vector2.RIGHT
	bt._carga_ini()
	await esperar(0.45)
	await foto("carregando_pesado")
	bt._carga_soltar()
	ok(al.chave_golpe == "pesado", "segurar o ataque solta o golpe pesado")
	await esperar(0.3)
	await foto("golpe_pesado")
	ok(sv.postura <= p0 - 25.0, "pesado tira muita postura (%.0f → %.0f)" % [p0, sv.postura])
	# 2) postura zerada: atordoado
	await esperar(1.0)
	sv.postura = 4.0
	sv.a.position = al.a.position + Vector2(80, 0)
	al.cds.clear()
	al.olhar = Vector2.RIGHT
	bt.acao("basico")
	await esperar(0.35)
	ok(sv.estado == "atordoado", "postura zerada deixa o selvagem atordoado (%s)" % sv.estado)
	await foto("postura_quebrada")
	var vida_antes: int = sv.f.vida
	al.cds.clear()
	sv.a.position = al.a.position + Vector2(80, 0)
	al.olhar = Vector2.RIGHT
	bt.acao("basico")
	await esperar(0.35)
	ok(sv.f.vida < vida_antes, "dano maior no atordoado (%d → %d)" % [vida_antes, sv.f.vida])
	await esperar(2.6)
	ok(sv.estado != "atordoado" and sv.postura > 0, "volta do atordoamento com metade da postura (%.0f)" % sv.postura)
	# 3) aparar
	sv.cds["pensar"] = 99.0
	sv.estado = "livre"
	al.estado = "livre"
	al.cds.clear()
	al.est = al.est_max
	bt.acao("aparar")
	ok(al.estado == "aparando" and al.parry_t > 0.0, "aparar abre a janela")
	var vida_al: int = al.f.vida
	var ps: float = sv.postura
	sv.golpe = BattleEngine.ATAQUE_BASICO
	var acertou: bool = bt._acertar(sv, al)
	ok(not acertou and al.f.vida == vida_al, "golpe aparado não dá dano")
	ok(sv.estado == "recupera" and sv.t > 0.5, "atacante fica aberto para contra-ataque")
	ok(sv.postura < ps, "aparar tira postura do atacante (%.0f → %.0f)" % [ps, sv.postura])
	ok(sv.cong_t > 0.0 and al.cong_t > 0.0, "hitstop nos dois no aparar")
	await esperar(0.02)
	await foto("aparou")
	# 4) aparar fora do tempo: fica exposto
	await esperar(1.0)
	al.estado = "livre"
	al.cds.clear()
	bt.acao("aparar")
	await esperar(0.25)
	ok(al.estado == "aparando" and al.parry_t <= 0.0, "errar o tempo deixa exposto um instante")
	await esperar(0.5)
	await foto("hud_postura")
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	get_tree().quit()
