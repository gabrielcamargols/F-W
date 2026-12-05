class_name TouchControls
extends CanvasLayer
## Controles de toque no padrão do HUD (referência Faun_World_HUD.html):
## joystick fixo embaixo à esquerda (base marrom com 4 marcas, pino creme com "pegador")
## e botão redondo Interagir (pata) embaixo à direita. Usam as mesmas ações do teclado.
## Na batalha o Interagir some (o lado direito é do HUD de combate); o joystick continua.

const DIAM_BASE := 163.0   # 12,7 cqw
const DIAM_PINO := 66.0    # 5,12 cqw
const CURSO := 0.29        # o pino anda até 29% do diâmetro

var em_batalha := false
var _centro := Vector2.ZERO
var _vetor := Vector2.ZERO
var _dedo := -1
var _desenho: Control
var _interagir := {"c": Vector2.ZERO, "r": 56.5, "ativo": false, "rotulo": ""}
var _dedo_int := -1
var _pisca := 0.0


func _ready() -> void:
	layer = 6
	_desenho = Control.new()
	_desenho.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desenho.size = Vector2(1280, 720)
	_desenho.draw.connect(_desenhar)
	add_child(_desenho)
	_montar()
	get_viewport().size_changed.connect(_montar)


func _seguro() -> Rect2:
	var t := Vector2(1280, 720)
	var sa := DisplayServer.get_display_safe_area()
	var ws := DisplayServer.window_get_size()
	if ws.x <= 0 or ws.y <= 0 or sa.size.x <= 0:
		return Rect2(Vector2.ZERO, t)
	var k := Vector2(t.x / ws.x, t.y / ws.y)
	var ini := Vector2(maxf(0, sa.position.x * k.x), maxf(0, sa.position.y * k.y))
	var fim := Vector2(minf(t.x, sa.end.x * k.x), minf(t.y, sa.end.y * k.y))
	if fim.x - ini.x < t.x * 0.7 or fim.y - ini.y < t.y * 0.7:
		return Rect2(Vector2.ZERO, t)
	return Rect2(ini, fim - ini)


## Posições da referência: joystick a 52 px da esquerda e 49 px de baixo; Interagir a 38/45 px.
func _montar() -> void:
	var s := _seguro()
	_centro = Vector2(s.position.x + 52 + DIAM_BASE / 2.0, s.end.y - 49 - DIAM_BASE / 2.0)
	_interagir["c"] = Vector2(s.end.x - 38 - 56.5, s.end.y - 45 - 56.5)
	_desenho.queue_redraw()


func definir_acao(rotulo: String) -> void:
	_interagir["ativo"] = rotulo != ""
	_interagir["rotulo"] = rotulo
	_desenho.queue_redraw()


func _process(dt: float) -> void:
	var livre := not Game.bloqueado()
	visible = livre
	if not livre and _dedo != -1:
		_soltar()
	_pisca = maxf(0.0, _pisca - dt)
	_desenho.queue_redraw()


func _enviar(acao: String) -> void:
	var ev := InputEventAction.new()
	ev.action = acao
	ev.pressed = true
	Input.parse_input_event(ev)
	var ev2 := InputEventAction.new()
	ev2.action = acao
	ev2.pressed = false
	Input.parse_input_event(ev2)


func _input(e: InputEvent) -> void:
	if not visible:
		return
	var vp := get_viewport()
	if e is InputEventScreenTouch:
		var p: Vector2 = e.position
		if e.pressed:
			# zona do joystick: a base inteira e um pouco em volta (canto inferior esquerdo)
			if _dedo == -1 and p.distance_to(_centro) < DIAM_BASE * 0.8:
				_dedo = e.index
				_atualizar(p)
				vp.set_input_as_handled()
			elif not em_batalha and _interagir["ativo"] and p.distance_to(_interagir["c"]) <= float(_interagir["r"]) + 8.0:
				_dedo_int = e.index
				_pisca = 0.15
				vp.set_input_as_handled()
		else:
			if e.index == _dedo:
				_soltar()
				vp.set_input_as_handled()
			elif e.index == _dedo_int:
				_dedo_int = -1
				if p.distance_to(_interagir["c"]) <= float(_interagir["r"]) + 30.0:
					_enviar("interagir")
				vp.set_input_as_handled()
	elif e is InputEventScreenDrag and e.index == _dedo:
		_atualizar(e.position)
		vp.set_input_as_handled()


func _atualizar(p: Vector2) -> void:
	var lim := DIAM_BASE * CURSO
	var d := (p - _centro).limit_length(lim)
	_vetor = d / lim
	_aplicar("mover_dir", maxf(0.0, _vetor.x))
	_aplicar("mover_esq", maxf(0.0, -_vetor.x))
	_aplicar("mover_baixo", maxf(0.0, _vetor.y))
	_aplicar("mover_cima", maxf(0.0, -_vetor.y))


func _aplicar(acao: String, forca: float) -> void:
	if forca > 0.15:
		Input.action_press(acao, minf(1.0, forca * 1.2))
	else:
		Input.action_release(acao)


func _soltar() -> void:
	_dedo = -1
	_vetor = Vector2.ZERO
	for a in ["mover_dir", "mover_esq", "mover_cima", "mover_baixo"]:
		Input.action_release(a)


func _desenhar() -> void:
	var c := _centro
	var r := DIAM_BASE / 2.0
	var segurando := _dedo != -1
	# base
	_desenho.draw_circle(c + Vector2(0, 3), r, Color(0.2, 0.13, 0.1, 0.6))
	_desenho.draw_circle(c, r, HudFW.BORDA)
	_desenho.draw_circle(c, r - 2.5, Color("4a342bea") if segurando else Color("342722c7"))
	_desenho.draw_arc(c, r - 3.5, 0, TAU, 72, HudFW.FILETE, 1.3, true)
	_desenho.draw_arc(c, r - 10.0, 0, TAU, 72, Color("38291c32"), 14.0, true)
	for k in 4:
		var ang := TAU * k / 4.0 - PI / 2.0
		var d := Vector2(cos(ang), sin(ang))
		var q := c + d * 62.5
		var lado := Vector2(-d.y, d.x)
		var pts := PackedVector2Array([q - d * 5.5 - lado * 3.0, q + d * 5.5 - lado * 3.0, q + d * 5.5 + lado * 3.0, q - d * 5.5 + lado * 3.0])
		_desenho.draw_colored_polygon(pts, HudFW.CREME if segurando else HudFW.FILETE)
	# pino
	var p := c + _vetor * DIAM_BASE * CURSO
	var rp := DIAM_PINO / 2.0
	_desenho.draw_circle(p + Vector2(0, 3.5), rp, Color(0.13, 0.1, 0.09, 0.63))
	_desenho.draw_circle(p, rp, HudFW.TINTA)
	_desenho.draw_circle(p, rp - 2.3, Color("efc799"))
	_desenho.draw_arc(p, rp - 3.5, PI * 1.15, PI * 1.85, 24, Color("ffe4b8"), 2.0, true)
	HudFW.desenhar_icone(_desenho, "grip", p, 22.0, HudFW.PAINEL)
	# Interagir (exploração)
	if em_batalha:
		return
	var ci: Vector2 = _interagir["c"]
	var ativo: bool = _interagir["ativo"]
	var press := _pisca > 0.0 or _dedo_int != -1
	var a := 1.0 if ativo else 0.5
	HudFW.circulo_acao(_desenho, ci, 56.5, Color(HudFW.PRESSIONADO if press else HudFW.PAINEL, 0.96 * a + 0.04), Color(HudFW.FILETE, a), press)
	var dy := 2.0 if press else 0.0
	HudFW.desenhar_icone(_desenho, "paw", ci + Vector2(0, -9 + dy), 40.0, Color(HudFW.CREME, a))
	HudFW.texto(_desenho, _desenho.get_theme_default_font(), ci + Vector2(0, 30 + dy), "Interagir", 13, Color(HudFW.CREME, a))
