extends Node
## Gera o mapa por código (semente de data/mundo.json) e salva como cena editável:
##   godot --path . -- --congelar-mapa [forcar]
## Cria scenes/mapa/mundo.tscn e os TileSets em scenes/mapa/. Sem "forcar", não sobrescreve
## uma cena que já exista (para não perder edições feitas à mão).

const T := 64
const DIR := "res://scenes/mapa/"


func _ready() -> void:
	await get_tree().process_frame
	var destino := DIR + "mundo.tscn"
	if ResourceLoader.exists(destino) and not "forcar" in OS.get_cmdline_user_args():
		print("CONGELAR: já existe ", destino, " (use 'forcar' para sobrescrever)")
		get_tree().quit()
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	var g := WorldGen.new()
	g.gerar(GameData.mundo)
	var ts_terreno := _tileset("terreno", "res://assets/editor/tiles_terreno.png", 6, 1)
	var ts_biomas := _tileset("biomas", "res://assets/editor/tiles_biomas.png", 8, 1)
	var ts_obj := _tileset("objetos", "res://assets/editor/tiles_objetos.png", 4, 1)
	var ts_cercas := _tileset("cercas", "res://assets/editor/tiles_cercas.png", 2, 2)

	var raiz := Node2D.new()
	raiz.name = "MapaMundo"
	raiz.set_script(load("res://scripts/world/mapa/mapa_mundo.gd"))
	raiz.set("largura", g.W)
	raiz.set("raio_cidade", g.r_cid)

	var terreno := _camada(raiz, "Terreno", ts_terreno, Vector2.ZERO)
	var biomas := _camada(raiz, "Biomas", ts_biomas, Vector2.ZERO)
	biomas.self_modulate = Color(1, 1, 1, 0.33)
	var objetos := _camada(raiz, "Objetos", ts_obj, Vector2.ZERO)
	var cv := _camada(raiz, "CercasV", ts_cercas, Vector2(-T / 2.0, 0))
	var chh := _camada(raiz, "CercasH", ts_cercas, Vector2(0, -T / 2.0))
	for y in g.H:
		for x in g.W:
			var c := g.ch(x, y)
			var b := g.bi(x, y)
			biomas.set_cell(Vector2i(x, y), 0, Vector2i(b, 0))
			var k := WorldGen.TERRENO_EDITOR.find(c)
			var ko := WorldGen.OBJETOS_EDITOR.find(c)
			if ko >= 0:
				objetos.set_cell(Vector2i(x, y), 0, Vector2i(ko, 0))
				k = WorldGen.TERRENO_EDITOR.find("g" if b == 0 else ".")
			elif k < 0:  # H: chão por baixo de prédios, objetos, NPCs e placas
				k = WorldGen.TERRENO_EDITOR.find("g" if b == 0 else ".")
			terreno.set_cell(Vector2i(x, y), 0, Vector2i(k, 0))
			var v := g.bv(x, y)
			if v > 0:
				cv.set_cell(Vector2i(x, y), 0, Vector2i(v - 1, 0))
			var hz := g.bh(x, y)
			if hz > 0:
				chh.set_cell(Vector2i(x, y), 0, Vector2i(hz - 1, 1))
	# o chão por baixo dos prédios: o que o gerador pôs antes de bloquear (gramado/terra)
	var item := load("res://scripts/world/mapa/item_mapa.gd")
	var predios := _grupo(raiz, "Predios")
	for p in g.predios:
		var s := Sprite2D.new()
		s.set_script(item)
		s.name = String(p["tipo"]).capitalize().replace(" ", "")
		s.set("categoria", "predio")
		s.set("larg", p["larg"])
		s.set("alt", p["alt"])
		s.set("tipo", p["tipo"])
		s.position = Vector2((p["x0"] + p["larg"] / 2.0) * T, (p["y0"] + p["alt"]) * T)
		_add(predios, s, raiz)
	var objc := _grupo(raiz, "ObjetosCidade")
	for o in g.objetos:
		var s2 := Sprite2D.new()
		s2.set_script(item)
		s2.name = String(o["tipo"])
		s2.set("categoria", "objeto")
		s2.set("bloqueia", o["bloqueia"])
		s2.set("no_chao", o.get("chao", false))
		s2.set("tipo", o["tipo"])
		s2.position = _centro(o["tile"])
		_add(objc, s2, raiz)
	var npcs := _grupo(raiz, "NPCs")
	for n in g.npcs:
		var s3 := Sprite2D.new()
		s3.set_script(item)
		s3.name = "npc_" + String(n["id"])
		s3.set("categoria", "npc")
		s3.set("tipo", n["id"])
		s3.position = _centro(n["tile"])
		_add(npcs, s3, raiz)
	var placas := _grupo(raiz, "Placas")
	for pl in g.placas:
		var s4 := Sprite2D.new()
		s4.set_script(item)
		s4.name = "placa_" + String(pl["bioma"])
		s4.set("categoria", "placa")
		s4.set("bioma", pl["bioma"])
		s4.set("tipo", "placa")
		s4.position = _centro(pl["tile"])
		_add(placas, s4, raiz)
	var pts := _grupo(raiz, "Pontos")
	_marcador(pts, "Inicio", _centro(g.inicio), raiz)
	_marcador(pts, "Centro", _centro(g.centro), raiz)
	var cs := Node2D.new()
	cs.name = "Centros"
	_add(pts, cs, raiz)
	for bid in g.centros:
		_marcador(cs, bid, _centro(g.centros[bid]), raiz)
	_grupo(raiz, "PontosFauns")
	# mapa desenhado: píer do porto e cais das ilhas (o barco leva de um ao outro)
	if g.porto.x >= 0:
		_marcador(pts, "Porto", _centro(g.porto), raiz)
	var ilhas := _grupo(raiz, "Ilhas")
	for il in g.ilhas:
		var c: Vector2i = il.get("cais", Vector2i(-1, -1))
		if c.x < 0:
			continue
		var m := Marker2D.new()
		m.name = String(il["id"])
		m.position = _centro(c)
		m.set_meta("nome", il["nome"])
		_add(ilhas, m, raiz)

	var cena := PackedScene.new()
	var err := cena.pack(raiz)
	if err == OK:
		err = ResourceSaver.save(cena, destino)
	print("CONGELAR: ", destino, " err=", err, " predios=", g.predios.size(), " objetos=", g.objetos.size())
	raiz.free()
	get_tree().quit()


func _centro(t: Vector2i) -> Vector2:
	return Vector2(t.x * T + T / 2.0, t.y * T + T / 2.0)


func _tileset(nome: String, img: String, cols: int, lins: int) -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	var src := TileSetAtlasSource.new()
	src.texture = load(img)
	src.texture_region_size = Vector2i(T, T)
	for y in lins:
		for x in cols:
			src.create_tile(Vector2i(x, y))
	ts.add_source(src, 0)
	var caminho := DIR + "tiles_%s.tres" % nome
	ResourceSaver.save(ts, caminho)
	return load(caminho)


func _camada(raiz: Node, nome: String, ts: TileSet, pos: Vector2) -> TileMapLayer:
	var l := TileMapLayer.new()
	l.name = nome
	l.tile_set = ts
	l.position = pos
	_add(raiz, l, raiz)
	return l


func _grupo(pai: Node, nome: String) -> Node2D:
	var n := Node2D.new()
	n.name = nome
	_add(pai, n, pai if pai.owner == null else pai.owner)
	return n


func _add(pai: Node, n: Node, dono: Node) -> void:
	pai.add_child(n, true)
	n.owner = dono


func _marcador(pai: Node, nome: String, p: Vector2, dono: Node) -> void:
	var m := Marker2D.new()
	m.name = nome
	m.position = p
	_add(pai, m, dono)
