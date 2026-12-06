class_name CartaFaun
extends RefCounted
## Componente ÚNICO da carta de um Faun (frente; sem verso, sem virar).
## Busca tudo pelo cadastro (data/fauns.json): se o Faun tem a carta oficial ("carta"), usa a arte
## oficial; senão monta uma frente provisória com a arte oficial da forma ("arte"), o ícone e a
## moldura do elemento na área da ilustração. A carta física no cenário e a prévia grande usam esta
## mesma função, então apontam para o mesmo registro.

const PROPORCAO := 0.718   # largura / altura das cartas oficiais (645 × 898)


static func textura(id: String) -> Texture2D:
	var d: Dictionary = GameData.faun(id)
	var c := String(d.get("carta", ""))
	if c != "" and ResourceLoader.exists(c):
		return GameData.tex(c)
	return null


## Frente da carta com a altura pedida (a largura segue a proporção oficial).
static func frente(id: String, altura: float) -> Control:
	var tam := Vector2(altura * PROPORCAO, altura)
	var t := textura(id)
	if t != null:
		var img := UIKit.imagem(t, tam)
		img.name = "Carta_" + id
		return img
	# frente provisória (Faun sem carta oficial no checkout): avisa no console
	push_warning("CartaFaun: %s sem carta oficial (data/fauns.json → carta); usando frente provisória" % id)
	var d: Dictionary = GameData.faun(id)
	var el: Dictionary = GameData.elemento(d["elemento"])
	var p := PanelContainer.new()
	p.name = "Carta_" + id
	p.custom_minimum_size = tam
	p.add_theme_stylebox_override("panel", UIKit.estilo(HudFW.PAINEL, HudFW.TINTA, 10, 3))
	var v := UIKit.vbox(4)
	p.add_child(v)
	var topo := UIKit.hbox(6)
	v.add_child(topo)
	topo.add_child(UIKit.imagem(GameData.tex(el["icone"]), Vector2(altura * 0.07, altura * 0.07)))
	topo.add_child(HudFW.label(String(d["nome"]).to_upper(), int(altura * 0.055), HudFW.CREME))
	var mold := PanelContainer.new()
	mold.add_theme_stylebox_override("panel", UIKit.estilo((el["cor"] as Color).darkened(0.5), el["cor"], 8, 3))
	v.add_child(mold)
	mold.add_child(UIKit.imagem(GameData.tex(d["arte"]), Vector2(tam.x - 24, tam.y * 0.6)))
	return p
