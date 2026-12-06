class_name SeletorItens
extends CanvasLayer
## Bandeja de escolha rápida no padrão do HUD (referência: .tray do Faun_World_HUD.html):
## painel marrom no alto à direita, embaixo dos botões Itens/Cartinhas, com título, × e opções
## (ícone + nome + detalhe à direita). Serve para cartas, itens de batalha, Maleta, Binóculos, Bússola.
## Uso: var s := SeletorItens.abrir(pai, "Cartinhas Faun", opcoes); var chave: String = await s.escolhido
## opcoes: [{chave, rotulo, sub, icone?, cor?, arte?, ativo?, fraco?}]. Fechar devolve "".

signal escolhido(chave: String)

var titulo := ""
var opcoes: Array = []
var lento := 1.0
var _feito := false


static func abrir(pai: Node, p_titulo: String, p_opcoes: Array, p_lento := 1.0) -> SeletorItens:
	var s := SeletorItens.new()
	s.titulo = p_titulo
	s.opcoes = p_opcoes
	s.lento = p_lento
	pai.add_child(s)
	return s


func _ready() -> void:
	layer = 12
	name = "SeletorItens"
	if lento < 1.0:
		Engine.time_scale = lento
	var raiz := Control.new()
	raiz.theme = get_tree().root.theme
	raiz.size = Vector2(1280, 720)
	add_child(raiz)
	# toque fora da bandeja fecha
	var fora := Control.new()
	fora.size = raiz.size
	fora.gui_input.connect(func(e): if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed): _fim(""))
	raiz.add_child(fora)
	var p := PanelContainer.new()
	p.name = "Bandeja"
	var st := HudFW.painel(Vector4(8, 8, 8, 8))
	st.set_content_margin_all(9)
	p.add_theme_stylebox_override("panel", st)
	p.draw.connect(func(): HudFW.filete(p, Rect2(Vector2.ZERO, p.size), 8))
	p.custom_minimum_size = Vector2(270, 0)
	raiz.add_child(p)
	var v := UIKit.vbox(5)
	p.add_child(v)
	var cab := UIKit.hbox(6)
	v.add_child(cab)
	var t := HudFW.label(titulo, 15, HudFW.CREME)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(200, 0)
	cab.add_child(t)
	var x := Button.new()
	x.text = "×"
	x.name = "Fechar"
	x.focus_mode = Control.FOCUS_NONE
	x.custom_minimum_size = Vector2(36, 30)
	HudFW.estilizar_botao(x, 5, 18)
	(x.get_theme_stylebox("normal") as StyleBoxFlat).bg_color = HudFW.PRESSIONADO
	(x.get_theme_stylebox("normal") as StyleBoxFlat).set_border_width_all(0)
	x.pressed.connect(_fim.bind(""))
	cab.add_child(x)
	if opcoes.is_empty():
		v.add_child(HudFW.label("Nada disponível.", 13, HudFW.SUAVE))
	var primeiro: Button = null
	for o in opcoes:
		var b := Button.new()
		b.name = "Op_" + String(o["chave"])
		b.custom_minimum_size = Vector2(252, 44)
		b.focus_mode = Control.FOCUS_ALL
		b.disabled = not o.get("ativo", true)
		HudFW.estilizar_botao(b, 8, 14)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var h := UIKit.hbox(7)
		h.position = Vector2(9, 0)
		h.size = Vector2(236, 44)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(h)
		var ic := TextureRect.new()
		ic.custom_minimum_size = Vector2(22, 22)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if o.has("icone"):
			ic.texture = HudFW.icone(o["icone"])
			ic.modulate = o.get("cor", HudFW.CREME)
		elif String(o.get("arte", "")) != "":
			ic.texture = GameData.tex(o["arte"])
		h.add_child(ic)
		var l := HudFW.label(String(o["rotulo"]), 14, HudFW.CREME if not b.disabled else HudFW.SUAVE)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.clip_text = true
		h.add_child(l)
		var sl := HudFW.label(String(o.get("sub", "")), 11, HudFW.PERIGO if o.get("fraco", false) else HudFW.SUAVE)
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(sl)
		b.pressed.connect(_fim.bind(String(o["chave"])))
		v.add_child(b)
		if primeiro == null and not b.disabled:
			primeiro = b
	p.reset_size()
	var em_luta := false
	var cena = get_tree().current_scene
	if cena and cena.get("batalha") != null and is_instance_valid(cena.batalha) and cena.batalha.ativa:
		em_luta = true
	p.position = Vector2(1280 - 33 - p.size.x, 202 if em_luta else 81)
	if primeiro and not Game.toque():
		primeiro.grab_focus()


func _fim(chave: String) -> void:
	if _feito:
		return
	_feito = true
	if lento < 1.0:
		Engine.time_scale = 1.0
	escolhido.emit(chave)
	queue_free()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("voltar"):
		get_viewport().set_input_as_handled()
		_fim("")
