class_name BancadaCartas
extends Control
## Escolha da carta inicial na bancada do Dr. Felps (briefing "Laboratório e carta inicial").
## Painel compacto no tema único da HUD: a carta em foco em tamanho grande (frente oficial),
## miniaturas das seis para trocar, "Escolher esta carta" e "Voltar" (sai sem escolher).
## A escolha só vale depois de confirmar, e só uma vez (sem dar dois iniciais).

signal escolhido(id: String)
signal cancelado
signal foco_mudou(id: String)

const ORDEM := ["piglek", "forjagro", "ponchetos", "cotilim", "bullmor", "hanabum"]

var foco := 0
var _carta_grande: Control
var _caixa_carta: Control
var _nome: Label
var _el_icone: TextureRect
var _el_nome: Label
var _minis: Array = []
var _btn_ok: Button
var _confirmado := false


static func abrir(pai: Node, id_inicial := "") -> BancadaCartas:
	var b := BancadaCartas.new()
	if id_inicial in ORDEM:
		b.foco = ORDEM.find(id_inicial)
	pai.add_child(b)
	return b


func _ready() -> void:
	Game.abrir_modal()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var toque := Game.toque()
	var painel := PanelContainer.new()
	painel.name = "PainelCarta"
	painel.add_theme_stylebox_override("panel", HudFW.painel(Vector4(14, 14, 14, 14)))
	painel.draw.connect(func(): HudFW.filete(painel, Rect2(Vector2.ZERO, painel.size), 14))
	painel.position = Vector2(850, 40)
	painel.custom_minimum_size = Vector2(396, 0)
	add_child(painel)
	var v := UIKit.vbox(8)
	painel.add_child(v)
	var tit := HudFW.label("Escolha sua carta inicial", 18, HudFW.CREME)
	tit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tit)
	# carta em foco (frente, tamanho grande)
	_caixa_carta = CenterContainer.new()
	_caixa_carta.custom_minimum_size = Vector2(370, 382)
	v.add_child(_caixa_carta)
	var hn := UIKit.hbox(8)
	hn.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(hn)
	_el_icone = UIKit.imagem(null, Vector2(24, 24))
	hn.add_child(_el_icone)
	_nome = HudFW.label("", 20, HudFW.CREME)
	hn.add_child(_nome)
	_el_nome = HudFW.label("", 14, HudFW.SUAVE)
	hn.add_child(_el_nome)
	# miniaturas + setas (trocar de carta sem confirmar)
	var hm := UIKit.hbox(5)
	hm.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(hm)
	var ant := HudFW.botao_util("◀", "", 44.0 if toque else 34.0)
	ant.custom_minimum_size.x = 44.0 if toque else 34.0
	ant.name = "Anterior"
	ant.pressed.connect(func(): _focar(posmod(foco - 1, ORDEM.size())))
	hm.add_child(ant)
	for i in ORDEM.size():
		var m := Button.new()
		m.name = "Mini_" + ORDEM[i]
		m.focus_mode = Control.FOCUS_NONE
		m.custom_minimum_size = Vector2(44, 58) if toque else Vector2(38, 52)
		m.icon = CartaFaun.textura(ORDEM[i])
		m.expand_icon = true
		HudFW.estilizar_botao(m, 6, 12)
		m.pressed.connect(_focar.bind(i))
		hm.add_child(m)
		_minis.append(m)
	var prox := HudFW.botao_util("▶", "", 44.0 if toque else 34.0)
	prox.custom_minimum_size.x = 44.0 if toque else 34.0
	prox.name = "Proxima"
	prox.pressed.connect(func(): _focar(posmod(foco + 1, ORDEM.size())))
	hm.add_child(prox)
	var hb := UIKit.hbox(8)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(hb)
	var volta := HudFW.botao_util("Voltar", "door", 46.0 if toque else 38.0)
	volta.name = "Voltar"
	volta.pressed.connect(_voltar)
	hb.add_child(volta)
	_btn_ok = HudFW.botao_util("Escolher esta carta", "card", 46.0 if toque else 38.0)
	_btn_ok.name = "Escolher"
	var sok := _btn_ok.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	sok.border_color = HudFW.CARGA
	sok.set_border_width_all(2)
	_btn_ok.add_theme_stylebox_override("normal", sok)
	_btn_ok.pressed.connect(_confirmar)
	hb.add_child(_btn_ok)
	if not toque:
		var dica := HudFW.label("←/→ troca · Enter escolhe · Esc volta", 12, HudFW.SUAVE)
		dica.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(dica)
	_focar(foco)


func _focar(i: int) -> void:
	if _confirmado:
		return
	foco = clampi(i, 0, ORDEM.size() - 1)
	var id: String = ORDEM[foco]
	var d: Dictionary = GameData.faun(id)
	var el: Dictionary = GameData.elemento(d["elemento"])
	if _carta_grande:
		_carta_grande.queue_free()
	_carta_grande = CartaFaun.frente(id, 380.0)
	_caixa_carta.add_child(_carta_grande)
	_carta_grande.pivot_offset = Vector2(380.0 * CartaFaun.PROPORCAO, 380.0) / 2.0
	_carta_grande.scale = Vector2(0.94, 0.94)
	_carta_grande.create_tween().tween_property(_carta_grande, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK)
	_nome.text = String(d["nome"])
	_el_icone.texture = GameData.tex(el["icone"])
	_el_nome.text = "· %s · %s" % [el.get("nome", ""), String(d.get("estagio", "Bebê"))]
	for k in _minis.size():
		var m: Button = _minis[k]
		var s := m.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		s.border_color = HudFW.FOCO if k == foco else HudFW.TINTA
		s.set_border_width_all(3 if k == foco else 2)
		m.add_theme_stylebox_override("normal", s)
	foco_mudou.emit(id)


func _confirmar() -> void:
	if _confirmado:
		return   # sem confirmação dupla
	_confirmado = true
	_btn_ok.disabled = true
	var id: String = ORDEM[foco]
	Game.fechar_modal()
	escolhido.emit(id)
	queue_free()


func _voltar() -> void:
	if _confirmado:
		return
	Game.fechar_modal()
	cancelado.emit()
	queue_free()


func _unhandled_input(e: InputEvent) -> void:
	if _confirmado:
		return
	if e.is_action_pressed("mover_dir"):
		_focar(posmod(foco + 1, ORDEM.size()))
	elif e.is_action_pressed("mover_esq"):
		_focar(posmod(foco - 1, ORDEM.size()))
	elif e.is_action_pressed("confirmar"):
		_confirmar()
	elif e.is_action_pressed("voltar"):
		_voltar()
	else:
		return
	get_viewport().set_input_as_handled()
