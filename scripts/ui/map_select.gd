class_name MapSelect
extends Control
## Mapa das regiões ilustrado: tocar numa região foca o destino (nome, símbolo e paisagem).
## "Partir" confirma. Os bônus de bioma ficam reservados para a batalha.

signal escolhido(id: String)
signal cancelado

## Centro de cada etiqueta no mapa (pixels de assets/mapa_mundi.jpg, 1280x720).
const ETIQUETAS := {
	"penhascos": Vector2(253, 191), "caldeira": Vector2(1034, 253),
	"floresta": Vector2(220, 335), "lagoa": Vector2(712, 398),
	"vale": Vector2(1034, 490), "canion": Vector2(320, 500),
}
const QUEBRA := {"vale": "Vale dos\nTrovões", "lagoa": "Lagoa\nCristalina", "penhascos": "Penhascos\ndo Vendaval", "floresta": "Floresta\nPrimordial", "canion": "Cânion\nAncestral", "caldeira": "Caldeira\nEscarlate"}
const MAPA_POS := Vector2(40, 130)
const MAPA_ESC := 0.6

var ids: Array = []
var foco := 0
var _itens: Array = []
var _prev: TextureRect
var _nome: Label
var _el_box: HBoxContainer
var _pino: Node2D
var _confirmando := false


func _ready() -> void:
	Game.abrir_modal()
	ids = GameData.biomas["ordem"]
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UIKit.veu(0.7))
	UIKit.tela(self, "Mapa das regiões", Rect2(20, 22, 1240, 676), UIKit.COR_VERDE, func(): cancelado.emit(); queue_free())
	# mapa desenhado (tools/render_mapa_regioes.py) com etiquetas no miolo de cada bioma
	var etiq := ETIQUETAS
	var arte := "res://assets/mapa_mundi.jpg"
	if String(GameData.mundo.get("desenho", "")) != "" and ResourceLoader.exists("res://assets/mapa_regioes.png"):
		arte = "res://assets/mapa_regioes.png"
		var pj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(String(GameData.mundo.get("desenho_pontos", ""))))
		etiq = {}
		for k in pj.get("etiquetas", {}):
			etiq[k] = Vector2(pj["etiquetas"][k][0], pj["etiquetas"][k][1])
	var mapa := UIKit.imagem(GameData.tex(arte), Vector2(1280, 720) * MAPA_ESC)
	mapa.position = MAPA_POS
	add_child(mapa)
	for i in ids.size():
		var bid: String = ids[i]
		var b: Dictionary = GameData.bioma(bid)
		var c := PanelContainer.new()
		c.set_meta("centro", MAPA_POS + etiq.get(bid, ETIQUETAS[bid]) * MAPA_ESC)
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(c)
		var h := UIKit.hbox(6)
		c.add_child(h)
		h.add_child(UIKit.imagem(GameData.tex(GameData.elemento(b["elemento"])["icone"]), Vector2(30, 30)))
		var n := UIKit.label(QUEBRA.get(bid, b["nome"]), 15, Color.WHITE)
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(n)
		c.gui_input.connect(_clique.bind(i))
		UIKit.ignorar_filhos(c)
		_itens.append(c)
	_pino = Node2D.new()
	var gota := Polygon2D.new()
	var pts := PackedVector2Array()
	for k in 20:
		var a := PI + TAU * k / 20.0 * 0.75 - PI * 0.125
		pts.append(Vector2(cos(a), sin(a)) * 18)
	pts.append(Vector2(0, 30))
	gota.polygon = pts
	gota.color = UIKit.DOURADO
	_pino.add_child(gota)
	var miolo := Polygon2D.new()
	var pm := PackedVector2Array()
	for k in 16:
		pm.append(Vector2(cos(TAU * k / 16.0), sin(TAU * k / 16.0)) * 7)
	miolo.polygon = pm
	miolo.color = Color("4a2f05")
	_pino.add_child(miolo)
	add_child(_pino)
	var tw := _pino.create_tween().set_loops()
	tw.tween_property(_pino, "scale", Vector2(1.1, 1.1), 0.5)
	tw.tween_property(_pino, "scale", Vector2.ONE, 0.5)

	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.estilo(Color("0b1a30"), Color("2f78b8"), 14, 3))
	p.position = Vector2(818, 76)
	p.custom_minimum_size = Vector2(420, 590)
	add_child(p)
	var v2 := UIKit.vbox(12)
	p.add_child(v2)
	var hn := UIKit.hbox(10)
	v2.add_child(hn)
	var icm := UIKit.imagem(HudFW.icone("mapa"), Vector2(40, 40))
	icm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hn.add_child(icm)
	_nome = UIKit.label("", 36, Color.WHITE)
	_nome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_nome.custom_minimum_size = Vector2(340, 0)
	hn.add_child(_nome)
	_el_box = UIKit.hbox(0)
	v2.add_child(_el_box)
	var mold := PanelContainer.new()
	mold.add_theme_stylebox_override("panel", UIKit.estilo(Color("0b1a30"), Color("2f78b8"), 10, 3))
	v2.add_child(mold)
	_prev = UIKit.imagem(null, Vector2(380, 250), true)
	mold.add_child(_prev)
	var esp := Control.new()
	esp.custom_minimum_size = Vector2(0, 30)
	v2.add_child(esp)
	var bt := UIKit.botao("Partir", 30, Vector2(300, 62))
	bt.name = "Partir"
	bt.focus_mode = Control.FOCUS_NONE
	bt.pressed.connect(_confirmar)
	var hb := UIKit.hbox(0)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(bt)
	v2.add_child(hb)
	var dica := UIKit.label("Toque numa região e depois em “Partir”" if Game.toque() else "Setas ou mouse escolhem a região · Enter / “Partir” confirma · Esc volta", 14, UIKit.TEXTO_SUAVE)
	dica.position = Vector2(60, 694)
	add_child(dica)
	await get_tree().process_frame
	for c in _itens:
		c.position = c.get_meta("centro") - c.size / 2.0
	_focar(foco)


func _exit_tree() -> void:
	Game.fechar_modal()


func _focar(i: int) -> void:
	foco = i
	for j in _itens.size():
		var sel := j == i
		var st := UIKit.estilo(Color(0.06, 0.1, 0.18, 1.0), UIKit.DOURADO if sel else Color("3a4a66"), 12, 4 if sel else 2)
		st.content_margin_left = 8
		st.content_margin_right = 10
		st.content_margin_top = 3
		st.content_margin_bottom = 3
		if sel:
			st.shadow_color = Color(1, 0.8, 0.2, 0.45)
			st.shadow_size = 8
		_itens[j].add_theme_stylebox_override("panel", st)
	var b: Dictionary = GameData.bioma(ids[i])
	_nome.text = b["nome"]
	for ch in _el_box.get_children():
		ch.queue_free()
	_el_box.add_child(UIKit.selo_elemento(b["elemento"], 36))
	_prev.texture = GameData.tex(b["carta"])
	var c: Control = _itens[i]
	_pino.position = c.position + Vector2(c.size.x / 2.0, -36)


func _clique(e: InputEvent, i: int) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var duplo: bool = e.double_click and i == foco
		_focar(i)
		if duplo:
			_confirmar()


func _confirmar() -> void:
	if _confirmando:
		return
	_confirmando = true
	escolhido.emit(ids[foco])
	queue_free()


func _unhandled_input(e: InputEvent) -> void:
	if _confirmando:
		return
	if e.is_action_pressed("mover_cima") or e.is_action_pressed("mover_esq"):
		_focar((foco + ids.size() - 1) % ids.size())
	elif e.is_action_pressed("mover_baixo") or e.is_action_pressed("mover_dir"):
		_focar((foco + 1) % ids.size())
	elif e.is_action_pressed("confirmar"):
		_confirmar()
	elif e.is_action_pressed("voltar"):
		cancelado.emit()
		queue_free()
	else:
		return
	get_viewport().set_input_as_handled()
