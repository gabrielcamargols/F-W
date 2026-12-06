class_name LicenseCard
extends PanelContainer
## Licença de explorador com nome e retrato de quem está sob controle.

var regiao := ""


func _ready() -> void:
	var ex: Dictionary = Game.explorador()
	add_theme_stylebox_override("panel", UIKit.estilo(UIKit.MARFIM, Color("c9781e"), 16, 5))
	custom_minimum_size = Vector2(470, 250)
	var v := UIKit.vbox(6)
	add_child(v)
	var topo := UIKit.hbox(10)
	v.add_child(topo)
	var ic := UIKit.imagem(HudFW.icone("explorador"), Vector2(34, 34))
	topo.add_child(ic)
	var t := UIKit.label("LICENÇA DE EXPLORADOR · FAUN WORLD", 18, Color("5a2d82"))
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	topo.add_child(t)
	var h := UIKit.hbox(14)
	v.add_child(h)
	var fot := PanelContainer.new()
	fot.add_theme_stylebox_override("panel", UIKit.estilo(Color("1b3354"), Color("5a2d82"), 8, 3))
	h.add_child(fot)
	fot.add_child(UIKit.imagem(GameData.tex(ex.get("retrato", "")), Vector2(150, 150), true))
	var d := UIKit.vbox(4)
	h.add_child(d)
	d.add_child(_campo("Nome", ex.get("nome", "")))
	d.add_child(_campo("Origem", ex.get("origem", "")))
	d.add_child(_campo("Mentor", "Dr. Felps"))
	d.add_child(_campo("Registro", "FW-%04d" % (1 + GameData.exploradores["ordem"].find(Game.explorador_id))))
	if regiao != "":
		d.add_child(_campo("Primeira expedição", regiao))
	var ass := UIKit.label("Emitida pelo laboratório do Dr. Felps", 13, Color("7a6a50"))
	v.add_child(ass)


func _campo(rot: String, val: String) -> Control:
	var v := UIKit.vbox(0)
	v.add_child(UIKit.label(rot.to_upper(), 12, Color("9a6a2a")))
	v.add_child(UIKit.label(val, 22, Color("1b2540")))
	return v
