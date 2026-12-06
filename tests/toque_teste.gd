extends "res://tests/demo_test.gd"
## Teste dos controles por toque (tela horizontal 1280×720): -- --toque-teste --toque shots=/tmp/x
## Joystick, Interagir, utilidades (Itens/Cartinhas) na exploração; Ataque, Esquiva, habilidade com mira,
## especial sem carga, bandejas de Itens e Cartinhas na luta — tudo por eventos de toque.

var _dedo := 0


func toque(p: Vector2, solta := true, idx := -1) -> int:
	var i := idx if idx >= 0 else _dedo
	_dedo += 1
	var t := InputEventScreenTouch.new()
	t.index = i
	t.position = p
	t.pressed = true
	Input.parse_input_event(t)
	await get_tree().process_frame
	# o Godot gera clique de mouse a partir do toque (emulate_mouse_from_touch): simula para os Buttons
	var m := InputEventMouseButton.new()
	m.button_index = MOUSE_BUTTON_LEFT
	m.position = p
	m.global_position = p
	m.pressed = true
	get_viewport().push_input(m)
	await get_tree().process_frame
	if solta:
		await esperar(0.08)
		t.pressed = false
		Input.parse_input_event(t)
		var m2 := m.duplicate()
		m2.pressed = false
		get_viewport().push_input(m2)
		await get_tree().process_frame
	return i


func arrastar(i: int, p: Vector2) -> void:
	var d := InputEventScreenDrag.new()
	d.index = i
	d.position = p
	Input.parse_input_event(d)
	await get_tree().process_frame


func soltar(i: int, p: Vector2) -> void:
	var t := InputEventScreenTouch.new()
	t.index = i
	t.position = p
	t.pressed = false
	Input.parse_input_event(t)
	await get_tree().process_frame


func _rodar() -> void:
	ok(get_viewport().get_visible_rect().size.x > get_viewport().get_visible_rect().size.y, "tela horizontal (%s)" % str(get_viewport().get_visible_rect().size))
	Game.nova_aventura()
	Game.explorador_id = "gah"
	Game.definir_inicial("bullmor")
	Game.biomas_liberados = ["canion"]
	Game.destino = "canion"
	Game.bioma_id = "canion"
	Game.visitou_mapa = true
	Game.tutorial_bioma_visto = true
	Game.lutas = 1
	for k in {"carta_verde": 4, "carta_vermelha": 3, "carta_azul": 3, "kit": 2, "fragmento": 1}:
		Game.dar_item(k, {"carta_verde": 4, "carta_vermelha": 3, "carta_azul": 3, "kit": 2, "fragmento": 1}[k])
	get_tree().change_scene_to_file("res://scenes/world.tscn")
	await esperar(2.0)
	var w = cena()
	await passar_dialogos(6.0)
	w.teleportar_bioma("canion")
	await esperar(1.0)
	await passar_dialogos(6.0)
	w.selvagens.set_process(false)
	for s in w.selvagens.lista:
		s["a"].queue_free()
	w.selvagens.lista.clear()
	ok(w.toque != null and w.toque.visible, "controles de toque visíveis")
	# --- joystick
	var c: Vector2 = w.toque._centro
	var p0: Vector2 = w.jogador.position
	var p_ini: Vector2 = p0
	var dj := await toque(c, false)
	await arrastar(dj, c + Vector2(0, -60))
	await esperar(0.7)
	await foto("01_joystick")
	await soltar(dj, c + Vector2(0, -60))
	ok(w.jogador.position.y < p0.y - 30, "joystick move o explorador para cima (%.0f → %.0f)" % [p0.y, w.jogador.position.y])
	w.jogador.position = p_ini   # volta ao ponto livre (o relevo pode ter um barranco acima)
	await esperar(0.2)
	p0 = w.jogador.position
	dj = await toque(c, false)
	await arrastar(dj, c + Vector2(60, 0))
	await esperar(0.5)
	await soltar(dj, c + Vector2(60, 0))
	ok(w.jogador.position.x > p0.x + 30, "joystick move para a direita")
	# --- Interagir com um Faun perto
	var s := _soltar_selvagem(w, "canion", "tranquilo", Vector2(90, 0))
	s["parado"] = true
	w.selvagens.set_process(true)
	await esperar(0.8)
	ok(w.toque._interagir["ativo"], "Interagir aceso perto do Faun (%s)" % w.toque._interagir["rotulo"])
	await toque(w.toque._interagir["c"])
	await esperar(0.5)
	var menu = _menu(w)
	ok(menu != null, "toque no Interagir abre a aproximação")
	if menu:
		var bf: Button = menu._botoes["frutinha"]
		var v0: float = s["vinculo"]
		await toque(bf.get_global_rect().get_center())
		await esperar(0.4)
		ok(s["vinculo"] > v0, "toque em Frutinha aumenta o vínculo (%d → %d)" % [int(v0), int(s["vinculo"])])
		await foto("02_aproximar_toque")
		menu._fechar()
		await esperar(0.4)
	# --- utilidade Cartinhas (bandeja) na exploração
	var bc: Button = w._util_mapa.get_node("BotaoCartinhas")
	await toque(bc.get_global_rect().get_center())
	await esperar(0.6)
	var sel = get_tree().root.find_child("SeletorItens", true, false)
	ok(sel != null, "toque em Cartinhas abre a bandeja")
	await foto("03_bandeja_cartinhas")
	if sel:
		await toque((sel.find_child("Fechar", true, false) as Control).get_global_rect().get_center())
		await esperar(0.4)
	ok(get_tree().root.find_child("SeletorItens", true, false) == null, "× fecha a bandeja")
	var bi: Button = w._util_mapa.get_node("BotaoMochila")
	await toque(bi.get_global_rect().get_center())
	await esperar(0.6)
	ok(get_tree().root.find_child("SeletorItens", true, false) != null, "toque em Itens abre a bandeja de Itens")
	await foto("04_bandeja_itens_mapa")
	var s2 = get_tree().root.find_child("SeletorItens", true, false)
	if s2:
		s2._fim("")
	await esperar(0.4)
	# --- luta
	s["parado"] = false
	s["agressivo"] = true
	w.iniciar_batalha(s["a"], s)
	await esperar(1.6)
	var bt = w.batalha
	if bt:
		bt.selvagem.f.vida = 400   # aguenta o teste inteiro (o teste é dos controles, não da luta)
	var hud = bt.hud_toque
	ok(hud != null and hud.visible, "HUD de combate visível")
	ok(not w.toque._desenho.is_visible_in_tree() or w.toque.em_batalha, "Interagir some na luta")
	var bts := {}
	for b in hud._botoes:
		bts[b["tipo"] + str(b["i"])] = b
	# ataque
	bt.aliado.cds.clear()
	await toque(bts["basico0"]["c"])
	await esperar(0.15)
	ok(bt.aliado.cds.get("basico", 0.0) > 0.0 or bt.aliado.estado != "livre", "toque em Ataque golpeia")
	await esperar(0.6)
	# esquiva
	bt.aliado.estado = "livre"
	var est0: float = bt.aliado.est
	await toque(bts["esquiva0"]["c"])
	await esperar(0.05)
	ok(bt.aliado.est < est0, "toque em Esquiva esquiva (fôlego %.0f → %.0f)" % [est0, bt.aliado.est])
	await esperar(0.6)
	# habilidade com mira: segura, arrasta, solta
	bt.aliado.estado = "livre"
	bt.aliado.est = bt.aliado.est_max
	var hc: Vector2 = bts["hab0"]["c"]
	var dh := await toque(hc, false)
	for k in 6:
		await arrastar(dh, hc + Vector2(-14, -10) * (k + 1))
	await esperar(0.15)
	await foto("05_mira_habilidade")
	ok(not bt.mirando.is_empty() and bt.mirando["dir"] != Vector2.ZERO, "arrastar a habilidade mira")
	await soltar(dh, hc + Vector2(-84, -60))
	await esperar(0.2)
	ok(bt.aliado.cds.get("hab_0", 0.0) > 0.0, "soltar lança a habilidade (recarga %.1fs)" % bt.aliado.cds.get("hab_0", 0.0))
	await esperar(0.4)
	await foto("06_recarga")
	# cancelar: arrasta e volta
	bt.aliado.estado = "livre"
	var h2: Vector2 = bts["hab1"]["c"]
	var cd1: float = bt.aliado.cds.get("hab_1", 0.0)
	var dc := await toque(h2, false)
	await arrastar(dc, h2 + Vector2(-90, -40))
	await arrastar(dc, h2 + Vector2(4, 2))
	await soltar(dc, h2 + Vector2(4, 2))
	await esperar(0.1)
	ok(bt.aliado.cds.get("hab_1", 0.0) == cd1, "voltar ao botão cancela a habilidade")
	# especial sem carga
	bt.aliado.f.carga = 0
	await toque(bts["especial0"]["c"])
	await esperar(0.1)
	ok(bt.aliado.cds.get("especial", 0.0) == 0.0, "especial sem carga não dispara")
	# joystick move o Faun na luta, ao mesmo tempo que outro dedo segura uma habilidade
	bt.aliado.estado = "livre"
	var pf: Vector2 = bt.aliado.a.position
	var dj2 := await toque(c, false)
	var dh2 := await toque(bts["hab2"]["c"], false)
	await arrastar(dj2, c + Vector2(-60, 0))
	await esperar(0.5)
	ok(bt.aliado.a.position.x < pf.x - 20 and not bt.mirando.is_empty(), "dois dedos: joystick move o Faun enquanto outra mão mira")
	await soltar(dj2, c + Vector2(-60, 0))
	await soltar(dh2, bts["hab2"]["c"])
	# bandeja de Itens na luta
	bt.aliado.f.vida = maxi(1, bt.aliado.f.vida - 3)
	var vi: int = bt.aliado.f.vida
	var bu: Button = hud._util.get_node("Util_itens")
	await toque(bu.get_global_rect().get_center())
	await esperar(0.3)
	var si = get_tree().root.find_child("SeletorItens", true, false)
	ok(si != null and Engine.time_scale < 1.0, "Itens abre a bandeja em câmera lenta")
	await foto("07_bandeja_itens_luta")
	if si:
		await toque((si.find_child("Op_kit", true, false) as Control).get_global_rect().get_center())
		await esperar(0.3)
	ok(bt.aliado.f.vida > vi, "toque no Kit cura (%d → %d)" % [vi, bt.aliado.f.vida])
	# bandeja de Cartinhas na luta
	var bcar: Button = hud._util.get_node("Util_carta")
	await toque(bcar.get_global_rect().get_center())
	await esperar(0.3)
	var sc = get_tree().root.find_child("SeletorItens", true, false)
	ok(sc != null and sc.find_child("Op_carta_azul", true, false) != null, "Cartinhas abre a bandeja com as cores")
	await foto("08_bandeja_cartinhas_luta")
	if sc:
		sc._fim("")
	await esperar(0.3)
	ok(Engine.time_scale == 1.0, "câmera volta ao normal")
	print("=== RESULTADO: %s (%d falhas)" % ["PASSOU" if falhas.is_empty() else "FALHOU", falhas.size()])
	for f in falhas:
		print("   - " + f)
	get_tree().quit(0 if falhas.is_empty() else 1)
