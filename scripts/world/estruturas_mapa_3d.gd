class_name EstruturasMapa3D
extends RefCounted
## Geometria para os objetos que precisam acompanhar os eixos do chão no modo 2,5D.

const TELHADOS := {
	"casa_ameixa": Color("865173"),
	"casa_azul": Color("547697"),
	"casa_terracota": Color("ac573c"),
	"casa_turquesa": Color("45877f"),
	"casa_verde_folha": Color("738c4b"),
}
const MATERIAIS_CERCA := {
	"carvalho": Color("b37c47"),
	"cedro": Color("a26342"),
	"nogueira": Color("795336"),
	"pedra": Color("8f8876"),
}
const DIRECOES := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
const UV_FOLHAS := Rect2(2.0 / 64, 20.0 / 64, 60.0 / 64, 24.0 / 64)
const UV_INTEIRO := Rect2(0, 0, 1, 1)


static func cerca(st: SurfaceTool, base: Vector3, mascara: int, material: String, cor: Color) -> void:
	if material == "cerca_viva":
		_arbusto(st, base, Vector2(0.34, 0.34), cor)
		for i in DIRECOES.size():
			if mascara & (1 << i):
				var dir: Vector3 = DIRECOES[i]
				var tamanho := Vector2(0.34, 0.34) - Vector2(absf(dir.x), absf(dir.z)) * 0.01
				_arbusto(st, base + dir * 0.335, tamanho, cor)
		return

	var pedra := material == "pedra"
	var cor_base: Color = MATERIAIS_CERCA.get(material, MATERIAIS_CERCA["carvalho"])
	cor_base *= cor
	var alturas := [0.24] if pedra else [0.28, 0.56]
	var espessura := 0.24 if pedra else 0.085
	var altura_travessa := 0.48 if pedra else 0.095
	for i in DIRECOES.size():
		if not (mascara & (1 << i)):
			continue
		var dir: Vector3 = DIRECOES[i]
		var largura := Vector3(espessura if dir.x == 0 else 0.5, altura_travessa, espessura if dir.z == 0 else 0.5)
		for altura in alturas:
			_caixa(st, base + dir * 0.25 + Vector3.UP * altura, largura, cor_base)
	var altura_poste := 0.61 if pedra else 0.78
	var largura_poste := 0.29 if pedra else 0.155
	_caixa(st, base + Vector3.UP * altura_poste * 0.5, Vector3(largura_poste, altura_poste, largura_poste), cor_base.darkened(0.12))
	_caixa(st, base + Vector3.UP * (altura_poste - 0.03), Vector3(largura_poste + 0.035, 0.06, largura_poste + 0.035), cor_base.lightened(0.08))


static func canteiro(st: SurfaceTool, base: Vector3, cor: Color) -> void:
	# A base de um Sprite2D está no sul do bloco. O volume fica atrás dessa linha.
	_arbusto(st, base + Vector3.FORWARD * 0.28, Vector2(2.0, 0.54), cor)


static func _arbusto(st: SurfaceTool, base: Vector3, tamanho: Vector2, cor: Color) -> void:
	var dimensao := Vector3(tamanho.x, 0.43, tamanho.y)
	_caixa(st, base + Vector3.UP * 0.215, dimensao, cor.darkened(0.12), UV_FOLHAS)
	var copa := Vector3(maxf(tamanho.x - 0.025, 0.05), 0.15, maxf(tamanho.y - 0.055, 0.05))
	_caixa(st, base + Vector3.UP * 0.505, copa, cor, UV_FOLHAS)


static func casa(st: SurfaceTool, fachada: SurfaceTool, frente: Vector3, lote: Vector2, tipo: String, cor: Color) -> void:
	var largura := lote.x - 0.50
	var fundo := lote.y - 0.25
	var centro := frente + Vector3.FORWARD * (fundo / 2.0 + 0.08)
	var parede := Color("dfc19a") * cor
	var madeira := Color("87603e") * cor
	var telhado: Color = TELHADOS[tipo] * cor
	var beiral := 1.72
	var cumeeira := 2.98
	var x0 := centro.x - largura / 2.0
	var x1 := centro.x + largura / 2.0
	var z0 := centro.z - fundo / 2.0
	var z1 := centro.z + fundo / 2.0
	var y := centro.y

	_caixa(st, centro + Vector3.UP * beiral * 0.5, Vector3(largura, beiral, fundo), parede)
	_caixa(st, centro + Vector3.UP * 0.09, Vector3(largura + 0.035, 0.18, fundo + 0.035), Color("9c8b76") * cor)
	for x in [x0 + 0.055, x1 - 0.055]:
		for z in [z0 + 0.055, z1 - 0.055]:
			_caixa(st, Vector3(x, y + beiral / 2.0, z), Vector3(0.11, beiral, 0.11), madeira)
	for z in [z0, z1]:
		_poligono(st, [Vector3(x0, y + beiral, z), Vector3(centro.x, y + cumeeira, z), Vector3(x1, y + beiral, z)], parede.darkened(0.11))

	# Telhado em duas águas; a cumeeira corre no eixo de profundidade do mapa.
	for lado in [-1.0, 1.0]:
		var crista := Vector2(centro.x, y + cumeeira)
		var aba := Vector2(centro.x + lado * (largura / 2.0 + 0.18), y + beiral - 0.09)
		for i in 8:
			var a := crista.lerp(aba, i / 8.0)
			var b := crista.lerp(aba, (i + 1) / 8.0)
			var tom := telhado.lightened(0.13) if lado < 0 else telhado.darkened(0.10)
			tom = tom.lightened(0.055) if i % 2 == 0 else tom
			_poligono(st, [Vector3(a.x, a.y, z0 - 0.17), Vector3(b.x, b.y, z0 - 0.17),
				Vector3(b.x, b.y, z1 + 0.17), Vector3(a.x, a.y, z1 + 0.17)], tom)
			if i < 7:
				_caixa(st, Vector3(b.x, b.y + 0.015, centro.z), Vector3(0.037, 0.041, fundo + 0.34), telhado.darkened(0.19))
		_caixa(st, Vector3(aba.x, aba.y - 0.035, centro.z), Vector3(0.09, 0.085, fundo + 0.34), madeira)
	_caixa(st, Vector3(centro.x, y + cumeeira, centro.z), Vector3(0.12, 0.13, fundo + 0.39), telhado.lightened(0.04))
	var chamine := Vector3(centro.x - largura * 0.28, y + 2.61, centro.z - fundo * 0.2)
	var tijolo := Color("a88869") * cor
	_caixa(st, chamine, Vector3(0.29, 0.90, 0.31), tijolo)
	_caixa(st, chamine + Vector3.UP * 0.45, Vector3(0.37, 0.12, 0.39), tijolo.lightened(0.13))

	# Reaproveita o painel pintado de portas, janelas e vigas da casa original.
	var z_fachada := z1 + 0.007
	var uv := Rect2(81.0 / 312, 188.0 / 303, 211.0 / 312, 96.0 / 303)
	_quad(fachada, Vector3(x0 + 0.025, y + beiral, z_fachada), Vector3(x1 - 0.025, y + beiral, z_fachada),
		Vector3(x1 - 0.025, y + 0.11, z_fachada), Vector3(x0 + 0.025, y + 0.11, z_fachada), cor, uv)
	_poligono(fachada, [Vector3(x0 + 0.028, y + beiral, z_fachada), Vector3(centro.x, y + cumeeira - 0.02, z_fachada),
		Vector3(x1 - 0.028, y + beiral, z_fachada)], cor,
		[Vector2(81.0 / 312, 188.0 / 303), Vector2(186.0 / 312, 70.0 / 303), Vector2(292.0 / 312, 188.0 / 303)])


static func _caixa(st: SurfaceTool, centro: Vector3, tamanho: Vector3, cor: Color, uv := UV_INTEIRO) -> void:
	var a := centro - tamanho / 2.0
	var b := centro + tamanho / 2.0
	var s0 := Vector3(a.x, b.y, b.z)
	var s1 := Vector3(b.x, b.y, b.z)
	var n0 := Vector3(a.x, b.y, a.z)
	var n1 := Vector3(b.x, b.y, a.z)
	var s2 := Vector3(a.x, a.y, b.z)
	var s3 := Vector3(b.x, a.y, b.z)
	var n2 := Vector3(a.x, a.y, a.z)
	var n3 := Vector3(b.x, a.y, a.z)
	_quad(st, n0, n1, s1, s0, cor.lightened(0.13), uv)
	_quad(st, s0, s1, s3, s2, cor, uv)
	_quad(st, n0, s0, s2, n2, cor.darkened(0.10), uv)
	_quad(st, s1, n1, n3, s3, cor.darkened(0.2), uv)
	_quad(st, n1, n0, n2, n3, cor.darkened(0.2), uv)
	_quad(st, s2, s3, n3, n2, cor.darkened(0.24), uv)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, cor: Color, uv: Rect2) -> void:
	var v := uv.position
	var u := uv.end
	_poligono(st, [a, b, c, d], cor, [v, Vector2(u.x, v.y), u, Vector2(v.x, u.y)])


static func _poligono(st: SurfaceTool, vertices: Array, cor: Color, uvs: Array = []) -> void:
	var cores := PackedColorArray()
	cores.resize(vertices.size())
	cores.fill(cor)
	var coordenadas := PackedVector2Array(uvs)
	if coordenadas.is_empty():
		coordenadas.resize(vertices.size())
	st.add_triangle_fan(PackedVector3Array(vertices), coordenadas, cores)
