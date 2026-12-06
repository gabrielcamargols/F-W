extends Control
## Menu principal: logo de Faun World e "Nova aventura".


func _ready() -> void:
	var bg := UIKit.imagem(GameData.tex("res://assets/lab/laboratorio.jpg"), Vector2(1280, 720), true)
	bg.modulate = Color(0.82, 0.84, 0.9)
	add_child(bg)
	var veu := ColorRect.new()
	veu.color = Color(0.03, 0.06, 0.12, 0.25)
	veu.size = Vector2(1280, 720)
	veu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veu)
	var logo := UIKit.imagem(GameData.tex("res://assets/logo.png"), Vector2(500, 300))
	logo.position = Vector2(390, 26)
	logo.pivot_offset = Vector2(250, 150)
	add_child(logo)
	var tw := logo.create_tween().set_loops()
	tw.tween_property(logo, "scale", Vector2(1.02, 1.02), 1.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(logo, "scale", Vector2.ONE, 1.6).set_trans(Tween.TRANS_SINE)
	var sub := UIKit.label("Primeira Expedição", 34, Color.WHITE, true)
	sub.position = Vector2(0, 318)
	sub.size = Vector2(1280, 44)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(sub)
	# versão no canto: mostra qual build está rodando (navegador/APK/PC)
	var ver := UIKit.label("versão %s" % str(GameData.cfg("versao_build", "?")), 14, Color(1, 1, 1, 0.75))
	ver.position = Vector2(12, 8)
	add_child(ver)

	var v := UIKit.vbox(18)
	v.position = Vector2(460, 392)
	v.custom_minimum_size = Vector2(360, 0)
	add_child(v)
	var cont: Button = null
	if Game.tem_salvo():
		v.position.y = 372
		cont = UIKit.botao("Continuar", 30, Vector2(360, 66))
		cont.name = "Continuar"
		v.add_child(cont)
		var res := UIKit.label(Game.resumo_salvo(), 16, Color.WHITE, true)
		res.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(res)
		cont.pressed.connect(func(): Game.continuar())
	var novo := UIKit.botao("Nova aventura", 30 if cont == null else 24, Vector2(360, 66 if cont == null else 54))
	novo.name = "NovaAventura"
	v.add_child(novo)
	var linha := HBoxContainer.new()
	linha.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(linha)
	var sair := UIKit.botao("Sair", 22, Vector2(240, 50))
	linha.add_child(sair)
	novo.pressed.connect(_nova)
	sair.pressed.connect(func(): get_tree().quit())
	sair.visible = not OS.has_feature("web")  # no navegador "sair" travaria a página
	(cont if cont else novo).grab_focus()

	var rod := UIKit.label("Joystick à esquerda para andar · botão à direita para interagir · toque para avançar as falas" if Game.toque() else "Setas/WASD mover · E interagir · Enter confirmar · Esc voltar · F Faunpedia", 15, UIKit.TEXTO_SUAVE, true)
	rod.position = Vector2(0, 688)
	rod.size = Vector2(1280, 24)
	rod.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(rod)


func _nova() -> void:
	if Game.tem_salvo() and Game.autosalvar:  # (testes automáticos não perguntam)
		var c := ConfirmBox.perguntar("Nova aventura", "Começar do zero? O jogo salvo será substituído quando você avançar na nova aventura.", null, "Começar", "Voltar", UIKit.COR_VERMELHO)
		if not await c.respondeu:
			return
	Game.nova_aventura()
	Game.ir("explorador")
