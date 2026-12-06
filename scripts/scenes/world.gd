extends "res://scripts/scenes/explore.gd"
## Mundo aberto procedural: Cidade Central no meio e os seis biomas em anel.
## O terreno vem do WorldGen (data/mundo.json). Cada bioma tem seu capim e seus Fauns;
## o encontro usa o bioma do bloco onde o explorador está.

const CHUNK := 16
## Material da cerca em volta de cada bioma (a cerca fica do lado do bioma); a cidade usa cerca viva.
const MATERIAL_CERCA := {"lagoa": "carvalho", "canion": "cedro", "penhascos": "nogueira", "caldeira": "pedra", "vale": "carvalho", "floresta": "nogueira"}
const LINHA := {"chao": 0, "trilha": 1, "capim": 2, "topo": 3, "face": 4, "especial": 5}
const BLOQ := "#~ToH*bFVQ"

var g: WorldGen
var src_mundo := 0
var src_canion := -1
var src_cidade := -1
var src_bioma := {}
var modo_3d := false
var m3d: Mundo3D
var agua: TileMapLayer
var lava: TileMapLayer
var _mat_espuma: ShaderMaterial
var _mat_chao: ShaderMaterial
var _grade: ShaderMaterial
var _grade_tw: Tween
var _pilares := {}    # canto -> bioma do estandarte   # índice do bioma -> fonte da grade desenhada (assets/mundo/grade_<bioma>.png, 4×6)
var _perguntando := false
var _pos_segura := Vector2.ZERO
var _zona_segura := ""

const NPCS := {
	"loja": {"nome": "Atendente da Loja", "arte": "npc_loja", "falas": ["Bem-vindo à Loja de Cartas! As prateleiras ainda estão sendo montadas.", "Quando a expedição trouxer cartas novas, é aqui que elas chegam primeiro."]},
	"trocas": {"nome": "Atendente da Casa de Trocas", "arte": "npc_trocas", "falas": ["Na Casa de Trocas, exploradores trocam cartas e registros de Fauns.", "O balcão abre logo. Guarda as suas cartas repetidas!"]},
	"arena": {"nome": "Recepcionista da Arena", "arte": "npc_arena", "falas": ["A Arena Faun recebe duelos entre exploradores.", "As inscrições abrem depois da Primeira Expedição. Treine nos biomas até lá!"]},
	"jardineira": {"nome": "Jardineira", "arte": "npc_jardineira", "falas": ["Os biomas não se ligam entre si: toda trilha sai daqui da cidade. Os rios separam um do outro.", "Para as ilhas da Lagoa, pegue o barco no porto, ao sul da praça."]},
	"exploradora": {"nome": "Exploradora", "arte": "npc_exploradora", "falas": ["Vai para a Caldeira? Lá os Fauns de fogo ficam mais fortes, com bônus de habitat.", "Se o seu parceiro não aguentar o calor, volte e tente outro bioma primeiro."]},
}
var chunks := {}            # Vector2i -> Node2D (decoração)
var _chunk_atual := Vector2i(-999, -999)
var _zona := -1
var minimapa: Control
var _mini_tex: ImageTexture
var _banner: Label


func _ready() -> void:
	var _t0 := Time.get_ticks_msec()
	g = Game.mundo()
	modo_3d = bool(GameData.cfg("mundo_3d", true))
	print("CARGA gerar_mundo ms=", Time.get_ticks_msec() - _t0)
	W = g.W
	H = g.H
	cfg_mapa = {"chance_por_passo": float(GameData.mundo.get("chance_encontro_capim", 0.1)), "passos_de_graca": int(GameData.mundo.get("passos_de_graca", 3))}
	_preparar_mundo(null)
	var fundo_mar := ColorRect.new()  # além da borda do mapa
	fundo_mar.name = "FundoMar"
	fundo_mar.color = Color("2a7fc4")
	fundo_mar.position = Vector2(-2000, -2000)
	fundo_mar.size = Vector2(W * T + 4000, H * T + 4000)
	add_child(fundo_mar)
	move_child(fundo_mar, 0)
	for pl in g.pilares:
		_pilares[pl["canto"]] = pl["bioma"]
	_montar_tiles()
	_montar_bordas()
	_montar_cidade()
	if g.relevo:
		_montar_passagens()
	y_longe = 0.0
	y_perto = 1.0
	e_longe = 1.0
	e_perto = 1.0
	altura_jogador = 140.0
	altura_parceiro = 66.0
	velocidade = 260.0
	var chegando := Game.pos_mapa == Vector2.INF
	var inicio: Vector2 = _centro(g.inicio) + Vector2(0, 20) if chegando else Game.pos_mapa
	_pos_segura = inicio
	criar_jogador(inicio)
	criar_parceiro(inicio + Vector2(-34, 24))
	var cam := Camera2D.new()
	cam.name = "Camera"
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = W * T
	cam.limit_bottom = H * T
	cam.position = Vector2(0, -40)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 7.0
	jogador.add_child(cam)
	cam.make_current()
	_graca = 0 if chegando else int(cfg_mapa["passos_de_graca"])
	_ultimo_tile = _tile(jogador.position)
	_atualizar_chunks(true)
	_montar_interativos()
	_montar_nevoa()
	_montar_minimapa()
	_montar_grade_cor()
	if modo_3d:
		m3d = Mundo3D.new()
		add_child(m3d)
		m3d.setup(self)
	if Game.mundo_aberto():
		selvagens = SelvagensMapa.new()
		selvagens.name = "Selvagens"
		add_child(selvagens)
		selvagens.setup(self)
		chefe = ChefeBioma.new()
		chefe.name = "ChefeBioma"
		add_child(chefe)
		chefe.setup(self)
	captura = CapturaMapa.new()
	captura.name = "CapturaMapa"
	captura.w = self
	add_child(captura)
	itens_mapa = ItensMapa.new()
	itens_mapa.name = "ItensMapa"
	add_child(itens_mapa)
	itens_mapa.setup(self)
	_posicionar_util()
	set_meta("tempo_carga", Time.get_ticks_msec() - _t0)
	print("CARGA total ms=", Time.get_ticks_msec() - _t0)
	if "--debug-area" in OS.get_cmdline_user_args():
		_debug_grade()
	_atualizar_zona(true)

	if Game.aviso_mapa != "":
		var av := Game.aviso_mapa
		Game.aviso_mapa = ""
		_em_cena = true
		await get_tree().create_timer(0.5).timeout
		var d := DialogueBox.falar([{"quem": "narrador", "texto": av}])
		await d.terminou
		_em_cena = false
	elif not Game.visitou_mapa:
		Game.visitou_mapa = true
		_em_cena = true
		await get_tree().create_timer(1.0).timeout
		var falas: Array = [{"quem": "narrador", "texto": "A Cidade Central fica no coração do mundo. Seis estradas saem da praça, cada uma rumo a um bioma diferente."}]
		falas.append({"quem": "faunpedia", "texto": "Cada bioma tem seus próprios Fauns, escondidos no capim alto. Use o mapa no canto para se orientar!"})
		var d2 := DialogueBox.falar(falas)
		await d2.terminou
		_em_cena = false


# ---------------- terreno ----------------
func ch(x: int, y: int) -> String:
	return g.ch(x, y)


func _bid(x: int, y: int) -> String:
	var i := g.bi(x, y)
	return "mar" if i == WorldGen.MAR else WorldGen.BIOMAS[i]


func _linha(i: int, nome: String) -> int:
	return clampi(i, 0, 6) * 6 + LINHA[nome]


func _montar_tiles() -> void:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	var src := TileSetAtlasSource.new()
	src.texture = GameData.tex("res://assets/mundo/atlas_mundo.png")
	src.texture_region_size = Vector2i(T, T)
	for r in 42:
		for c in 4:
			src.create_tile(Vector2i(c, r))
	src_mundo = ts.add_source(src)
	var tc := GameData.tex("res://assets/mapa/canion_grade.png")
	if tc:  # o Cânion usa os blocos desenhados pelo Gah
		var s2 := TileSetAtlasSource.new()
		s2.texture = tc
		s2.texture_region_size = Vector2i(T, T)
		for r in 5:
			for c in 4:
				s2.create_tile(Vector2i(c, r))
		src_canion = ts.add_source(s2)
	for k in range(1, WorldGen.BIOMAS.size()):
		var caminho := "res://assets/mundo/grade_%s.png" % WorldGen.BIOMAS[k]
		if not ResourceLoader.exists(caminho):
			continue
		var sb := TileSetAtlasSource.new()
		sb.texture = GameData.tex(caminho)
		sb.texture_region_size = Vector2i(T, T)
		for r in 6:
			for c in 4:
				sb.create_tile(Vector2i(c, r))
		src_bioma[k] = ts.add_source(sb)
	var s3 := TileSetAtlasSource.new()  # chão da Cidade Central (kit do Gah)
	s3.texture = GameData.tex("res://assets/cidade/grade_cidade.png")
	s3.texture_region_size = Vector2i(T, T)
	for r in 2:
		for c in 4:
			s3.create_tile(Vector2i(c, r))
	src_cidade = ts.add_source(s3)
	tilemap = TileMapLayer.new()
	tilemap.name = "Blocos"
	tilemap.tile_set = ts
	add_child(tilemap)
	move_child(tilemap, 1)
	agua = TileMapLayer.new()  # água e lava animadas por shader
	agua.name = "Agua"
	agua.tile_set = ts
	agua.material = _material_agua("agua")
	add_child(agua)
	move_child(agua, 2)
	lava = TileMapLayer.new()
	lava.name = "Lava"
	lava.tile_set = ts
	lava.material = _material_agua("lava")
	add_child(lava)
	move_child(lava, 3)
	var platos := TileMapLayer.new()
	platos.name = "Platos"
	platos.tile_set = ts
	add_child(platos)
	move_child(platos, 4)
	var canion := WorldGen.BIOMAS.find("canion")
	var lagoa := WorldGen.BIOMAS.find("lagoa")
	for y in H:
		for x in W:
			var c := ch(x, y)
			var i := g.bi(x, y)
			var v := (x * 7 + y * 13 + (x * y) % 5) % 4
			var cell := Vector2i(x, y)
			if c == "~":
				var bi_agua := i if (i == WorldGen.BIOMAS.find("caldeira") or src_bioma.has(i)) else lagoa
				# gelo dos Penhascos fica parado; lava e água se mexem
				var camada_a: TileMapLayer = tilemap
				if bi_agua == WorldGen.BIOMAS.find("caldeira"):
					camada_a = lava
				elif bi_agua != WorldGen.BIOMAS.find("penhascos"):
					camada_a = agua
				if camada_a == tilemap:
					if src_bioma.has(bi_agua):
						camada_a.set_cell(cell, src_bioma[bi_agua], Vector2i(v, 5))
					else:
						camada_a.set_cell(cell, src_mundo, Vector2i(v, _linha(bi_agua, "especial")))
				else:
					camada_a.set_cell(cell, _fonte_agua(ts, bi_agua), Vector2i(0, 0))
				continue
			if i == 0:
				tilemap.set_cell(cell, src_cidade, Vector2i(v, 0 if c == "g" or c == "V" else 1))
				continue
			var nome := "chao"
			if c == "#":
				nome = "topo" if modo_3d else ("face" if _face(x, y) else "topo")
			elif c == "," or c == "P":
				nome = "trilha"
			elif c == "\"" or c == "g":
				nome = "capim"
			var camada := platos if nome == "topo" else tilemap
			if src_bioma.has(i):
				camada.set_cell(cell, src_bioma[i], Vector2i(x % 4 if nome == "face" else v, LINHA[nome]))
			elif i == canion and src_canion >= 0:
				var lc: int = ATLAS_LINHA[nome]
				camada.set_cell(cell, src_canion, Vector2i(x % 4 if nome == "face" else v, lc))
				if nome == "topo":
					pass
			else:
				camada.set_cell(cell, src_mundo, Vector2i(x % 4 if nome == "face" else v, _linha(i, nome)))
	platos.modulate = Color(0.9, 0.88, 0.86)
	_mat_chao = ShaderMaterial.new()
	_mat_chao.shader = load("res://shaders/chao_variacao.gdshader")
	tilemap.material = _mat_chao
	platos.material = _mat_chao


var _src_agua := {}


## Fonte só com a faixa de água/lava do bioma (256×64): o shader lê a textura sem tocar as outras linhas.
func _fonte_agua(ts: TileSet, k: int) -> int:
	if _src_agua.has(k):
		return _src_agua[k]
	var img: Image
	if src_bioma.has(k):
		img = (ts.get_source(src_bioma[k]) as TileSetAtlasSource).texture.get_image().get_region(Rect2i(0, 5 * T, 4 * T, T))
	else:
		img = (ts.get_source(src_mundo) as TileSetAtlasSource).texture.get_image().get_region(Rect2i(0, _linha(k, "especial") * T, 4 * T, T))
	var sa := TileSetAtlasSource.new()
	sa.texture = ImageTexture.create_from_image(img)
	sa.texture_region_size = Vector2i(T, T)
	sa.create_tile(Vector2i(0, 0))
	_src_agua[k] = ts.add_source(sa)
	return _src_agua[k]


func _material_agua(tipo: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/agua.gdshader")
	if tipo == "lava":
		m.set_shader_parameter("ondas", 1.6)
		m.set_shader_parameter("velocidade", 0.45)
		m.set_shader_parameter("brilho", 0.35)
		m.set_shader_parameter("cor_brilho", Color(1.0, 0.92, 0.45))
		m.set_shader_parameter("pulso", 0.35)
		m.set_shader_parameter("cor_pulso", Color(1.0, 0.75, 0.4))
	return m


## Textura da parede de paredão do bioma i (para os blocos 3D): [textura, coordenada no atlas].
func celula_face(i: int, x: int) -> Array:
	var ts: TileSet = tilemap.tile_set
	if src_bioma.has(i):
		return [(ts.get_source(src_bioma[i]) as TileSetAtlasSource).texture, Vector2i(x % 4, LINHA["face"])]
	if i == WorldGen.BIOMAS.find("canion") and src_canion >= 0:
		return [(ts.get_source(src_canion) as TileSetAtlasSource).texture, Vector2i(x % 4, ATLAS_LINHA["face"])]
	return [(ts.get_source(src_mundo) as TileSetAtlasSource).texture, Vector2i(x % 4, _linha(clampi(i, 0, 6), "face"))]


func _face(x: int, y: int) -> bool:
	if ch(x, y) != "#":
		return false
	if ch(x, y + 1) != "#":
		return true
	return ch(x, y + 2) != "#" and ch(x, y - 1) == "#" and ch(x, y - 2) == "#"


## Contornos, sombras e espuma — um nó por pedaço do mapa para o desenho ser recortado fora da tela.
## As transições (faixas entre terrenos, sombras, espuma) são desenhadas só nos pedaços perto do
## jogador e liberadas ao se afastar: desenhar o mapa inteiro de uma vez usava ~450 MB de memória
## e fechava o jogo no celular.
var _bordas := {}      # Vector2i -> [Node2D faixas, Node2D espuma]
var _raiz_bordas: Node2D
const RAIO_BORDAS := 2


func _montar_bordas() -> void:
	_mat_espuma = ShaderMaterial.new()
	_mat_espuma.shader = load("res://shaders/espuma.gdshader")
	_raiz_bordas = Node2D.new()
	_raiz_bordas.name = "Bordas"
	add_child(_raiz_bordas)
	move_child(_raiz_bordas, 5)


func _atualizar_bordas(cc: Vector2i) -> void:
	if _raiz_bordas == null:
		return
	for dy in range(-RAIO_BORDAS, RAIO_BORDAS + 1):
		for dx in range(-RAIO_BORDAS, RAIO_BORDAS + 1):
			var k := cc + Vector2i(dx, dy)
			if _bordas.has(k) or k.x < 0 or k.y < 0 or k.x * CHUNK >= W or k.y * CHUNK >= H:
				continue
			var n := Node2D.new()
			n.material = _mat_chao  # as faixas de transição recebem a mesma variação do chão
			_raiz_bordas.add_child(n)
			n.draw.connect(_desenhar_bordas.bind(n, k.x, k.y))
			var e := Node2D.new()
			e.material = _mat_espuma
			_raiz_bordas.add_child(e)
			e.draw.connect(_desenhar_espumas.bind(e, k.x, k.y))
			_bordas[k] = [n, e]
	for k in _bordas.keys():
		if absi(k.x - cc.x) > RAIO_BORDAS + 1 or absi(k.y - cc.y) > RAIO_BORDAS + 1:
			for nd in _bordas[k]:
				nd.queue_free()
			_bordas.erase(k)


# Lote de polígonos: em vez de um draw_polygon por faixa (milhares de chamadas de desenho),
# junta tudo de cada textura numa malha só por pedaço do mapa.
var _lote := {}


func _poli(_n: Node2D, pts: PackedVector2Array, cores: PackedColorArray, uvs: PackedVector2Array = PackedVector2Array(), tex: Texture2D = null) -> void:
	var idx := Geometry2D.triangulate_polygon(pts)
	if idx.is_empty():
		return
	if not _lote.has(tex):
		_lote[tex] = [PackedVector2Array(), PackedColorArray(), PackedVector2Array(), PackedInt32Array()]
	var L: Array = _lote[tex]
	var base: int = L[0].size()
	L[0].append_array(pts)
	L[1].append_array(cores)
	if uvs.is_empty():
		uvs.resize(pts.size())
	L[2].append_array(uvs)
	for i in idx:
		L[3].append(base + i)


func _ret(n: Node2D, r: Rect2, cor: Color) -> void:
	_poli(n, PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)]), PackedColorArray([cor, cor, cor, cor]))


func _descarregar_lote(n: Node2D) -> void:
	var sem_tex: Variant = _lote.get(null)
	for tex in _lote.keys():
		if tex != null:
			_malha_lote(n, _lote[tex], tex)
	if sem_tex != null:
		_malha_lote(n, sem_tex, null)
	_lote = {}


func _malha_lote(n: Node2D, L: Array, tex: Texture2D) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = L[0]
	arr[Mesh.ARRAY_COLOR] = L[1]
	arr[Mesh.ARRAY_TEX_UV] = L[2]
	arr[Mesh.ARRAY_INDEX] = L[3]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if not n.has_meta("malhas"):
		n.set_meta("malhas", [])
	n.get_meta("malhas").append(m)  # mantém a malha viva enquanto o nó existir
	n.draw_mesh(m, tex)


func _desenhar_bordas(n: Node2D, cx: int, cy: int) -> void:
	_lote = {}
	n.set_meta("malhas", [])
	_desenhar_bordas_tiles(n, cx, cy)
	_descarregar_lote(n)


func _desenhar_bordas_tiles(n: Node2D, cx: int, cy: int) -> void:
	var escuro := Color(0.12, 0.08, 0.06, 0.8)
	for y in range(cy * CHUNK, mini(H, (cy + 1) * CHUNK)):
		for x in range(cx * CHUNK, mini(W, (cx + 1) * CHUNK)):
			var c := ch(x, y)
			var o := Vector2(x * T, y * T)
			if c == "#":
				if _face(x, y):
					if not _face(x, y - 1) and ch(x, y - 1) == "#":
						_ret(n, Rect2(o, Vector2(T, 4)), Color(1, 0.95, 0.8, 0.5))
					continue
				if ch(x - 1, y) != "#": _ret(n, Rect2(o, Vector2(4, T)), escuro)
				if ch(x + 1, y) != "#": _ret(n, Rect2(o + Vector2(T - 4, 0), Vector2(4, T)), escuro)
				if ch(x, y - 1) != "#" and y > 0: _ret(n, Rect2(o, Vector2(T, 4)), escuro)
				continue
			_mesclar(n, x, y)
			if c == "~":
				continue
			if ch(x, y - 1) == "#":
				for k in 6:
					_ret(n, Rect2(o + Vector2(0, k * 3), Vector2(T, 3)), Color(0.08, 0.05, 0.03, 0.3 - k * 0.05))
			if ch(x - 1, y) == "#":
				for k in 4:
					_ret(n, Rect2(o + Vector2(k * 3, 0), Vector2(3, T)), Color(0.08, 0.05, 0.03, 0.2 - k * 0.05))
			if ch(x + 1, y) == "#":
				for k in 4:
					_ret(n, Rect2(o + Vector2(T - 3 - k * 3, 0), Vector2(3, T)), Color(0.08, 0.05, 0.03, 0.2 - k * 0.05))


# ---------------- transições suaves entre blocos ----------------
# Cada bloco recebe, nas bordas, uma faixa ondulada com a textura do vizinho "mais forte",
# esmaecendo para dentro (alfa por vértice). Como os blocos emendam, a textura do vizinho
# continua sem costura. Ordem: água < trilha < chão < capim; entre biomas, o de índice maior.
const LADOS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
var _fontes_tex := {}


func _prio(x: int, y: int) -> int:
	var c := ch(x, y)
	if c == "#":
		return -1
	if c == "~":
		return 0
	if c == ",":
		return 1
	if g.bi(x, y) == 0:
		return 3 if c == "g" else 1
	if c == "\"":
		return 3
	return 2


func _chave(x: int, y: int) -> int:
	var p := _prio(x, y)
	return -1 if p < 0 else p * 8 + g.bi(x, y)


func _tex_bloco(x: int, y: int) -> Array:
	var cell := Vector2i(x, y)
	var sid := tilemap.get_cell_source_id(cell)
	if sid < 0:
		return []
	if not _fontes_tex.has(sid):
		_fontes_tex[sid] = (tilemap.tile_set.get_source(sid) as TileSetAtlasSource).texture
	var tex: Texture2D = _fontes_tex[sid]
	return [tex, Vector2(tilemap.get_cell_atlas_coords(cell) * T), tex.get_size()]


func _ondula(s: float, linha: float, prof: float) -> float:
	return prof * (0.72 + 0.3 * sin(s * 0.07 + linha * 1.37) + 0.18 * sin(s * 0.19 + linha * 0.61) + 0.08 * sin(s * 0.53 + linha * 2.1))


func _mesclar(n: Node2D, x: int, y: int) -> void:
	var k0 := _chave(x, y)
	if k0 < 0:
		return
	var o := Vector2(x * T, y * T)
	var lados_ok := {}
	for d in LADOS:
		var nx: int = x + d.x
		var ny: int = y + d.y
		if nx < 0 or ny < 0 or nx >= W or ny >= H:
			continue
		var k1 := _chave(nx, ny)
		if k1 <= k0:
			continue
		var tb := _tex_bloco(nx, ny)
		if tb.is_empty():
			continue
		lados_ok[d] = true
		var prof := 44.0 if _prio(nx, ny) != _prio(x, y) else 48.0
		_faixa(n, o, d, tb, prof, x, y)
	# cantos: vizinho diagonal mais forte quando os dois lados do canto não cobriram
	for dx in [-1, 1]:
		for dy in [-1, 1]:
			if lados_ok.has(Vector2i(dx, 0)) or lados_ok.has(Vector2i(0, dy)):
				continue
			var nx2: int = x + dx
			var ny2: int = y + dy
			if nx2 < 0 or ny2 < 0 or nx2 >= W or ny2 >= H or _chave(nx2, ny2) <= k0:
				continue
			var tb2 := _tex_bloco(nx2, ny2)
			if tb2.is_empty():
				continue
			_canto(n, o, Vector2(1 if dx > 0 else 0, 1 if dy > 0 else 0), tb2, 40.0)


func _uv(tb: Array, local: Vector2) -> Vector2:
	return (tb[1] + local) / tb[2]


const ANEIS := [[0.0, 1.0], [0.22, 0.93], [0.42, 0.74], [0.6, 0.48], [0.78, 0.22], [1.0, 0.0]]


func _faixa(n: Node2D, o: Vector2, d: Vector2i, tb: Array, prof: float, x: int, y: int) -> void:
	# faixa larga e ondulada com vários anéis de transparência (queda suave, sem degrau)
	var seg := 10
	var aneis: Array = []
	for r in ANEIS.size():
		aneis.append([])
	for i in seg + 1:
		var t := float(i) / seg
		var e: Vector2
		var s: float
		var linha: float
		if d.x != 0:
			e = Vector2(T if d.x > 0 else 0, t * T)
			s = y * T + t * T
			linha = float(x + (1 if d.x > 0 else 0))
		else:
			e = Vector2(t * T, T if d.y > 0 else 0)
			s = x * T + t * T
			linha = float(y + (1 if d.y > 0 else 0)) + 0.5
		var lp := _ondula(s, linha, prof)
		var ant := -1.0
		for r in ANEIS.size():
			var f: float = ANEIS[r][0]
			# cada anel ondula um pouco diferente: a borda fica irregular, como tinta espalhada
			var extra := 0.0 if r == 0 else 5.0 * sin(s * 0.17 + linha * 3.1 + r * 1.9)
			var prof_r := clampf(lp * f + extra * f, 0.0, T * 0.95)
			if r > 0:
				prof_r = maxf(prof_r, ant + 1.5)  # anéis sempre em ordem: polígono nunca se cruza
			ant = prof_r
			aneis[r].append(e - Vector2(d) * prof_r)
	for r in ANEIS.size() - 1:
		var pts := PackedVector2Array()
		var cores := PackedColorArray()
		var uvs := PackedVector2Array()
		var a0: float = ANEIS[r][1]
		var a1: float = ANEIS[r + 1][1]
		for i in seg + 1:
			var p: Vector2 = aneis[r][i]
			pts.append(o + p); cores.append(Color(1, 1, 1, a0)); uvs.append(_uv(tb, p))
		for i in range(seg, -1, -1):
			var p2: Vector2 = aneis[r + 1][i]
			pts.append(o + p2); cores.append(Color(1, 1, 1, a1)); uvs.append(_uv(tb, p2))
		_poli(n, pts, cores, uvs, tb[0])


func _canto(n: Node2D, o: Vector2, c: Vector2, tb: Array, r: float) -> void:
	# quarto de círculo esmaecido no canto (dois anéis)
	var cp := c * T
	var sx := -1.0 if c.x > 0 else 1.0
	var sy := -1.0 if c.y > 0 else 1.0
	var passos := 6
	for anel in [[0.0, 0.55, 0.95, 0.45], [0.55, 1.0, 0.45, 0.0]]:
		var pts := PackedVector2Array()
		var cores := PackedColorArray()
		var uvs := PackedVector2Array()
		for i in passos + 1:
			var ang := PI * 0.5 * float(i) / passos
			var l: Vector2 = cp + Vector2(sx * cos(ang), sy * sin(ang)) * r * anel[0]
			pts.append(o + l); cores.append(Color(1, 1, 1, anel[2])); uvs.append(_uv(tb, l))
		for i in range(passos, -1, -1):
			var ang2 := PI * 0.5 * float(i) / passos
			var l2: Vector2 = cp + Vector2(sx * cos(ang2), sy * sin(ang2)) * r * anel[1]
			pts.append(o + l2); cores.append(Color(1, 1, 1, anel[3])); uvs.append(_uv(tb, l2))
		if anel[0] == 0.0:  # o primeiro anel começa num ponto: vira leque
			pts = PackedVector2Array([o + cp]); cores = PackedColorArray([Color(1, 1, 1, anel[2])]); uvs = PackedVector2Array([_uv(tb, cp)])
			for i in passos + 1:
				var ang3 := PI * 0.5 * float(i) / passos
				var l3: Vector2 = cp + Vector2(sx * cos(ang3), sy * sin(ang3)) * r * anel[1]
				pts.append(o + l3); cores.append(Color(1, 1, 1, anel[3])); uvs.append(_uv(tb, l3))
		_poli(n, pts, cores, uvs, tb[0])


func _desenhar_espumas(n: Node2D, cx: int, cy: int) -> void:
	_lote = {}
	n.set_meta("malhas", [])
	_desenhar_espumas_tiles(n, cx, cy)
	_descarregar_lote(n)


func _desenhar_espumas_tiles(n: Node2D, cx: int, cy: int) -> void:
	for y in range(cy * CHUNK, mini(H, (cy + 1) * CHUNK)):
		for x in range(cx * CHUNK, mini(W, (cx + 1) * CHUNK)):
			if ch(x, y) == "~" and g.bi(x, y) != WorldGen.BIOMAS.find("penhascos"):
				_espuma(n, x, y)


## Espuma macia na beira da água (brilho alaranjado na lava, esverdeado no brejo).
func _espuma(n: Node2D, x: int, y: int) -> void:
	var bia := g.bi(x, y)
	var cor := Color(1, 1, 1, 0.5)
	if bia == WorldGen.BIOMAS.find("caldeira"): cor = Color(1, 0.8, 0.25, 0.7)
	elif bia == WorldGen.BIOMAS.find("floresta"): cor = Color(0.55, 0.75, 0.35, 0.55)
	var o := Vector2(x * T, y * T)
	var transp := Color(cor.r, cor.g, cor.b, 0)
	for d in LADOS:
		var nx: int = x + d.x
		var ny: int = y + d.y
		if nx < 0 or ny < 0 or nx >= W or ny >= H or ch(nx, ny) == "~":
			continue
		var seg := 8
		var a: Array = []
		var m: Array = []
		var b: Array = []
		for i in seg + 1:
			var t := float(i) / seg
			var e: Vector2
			var s: float
			var linha: float
			if d.x != 0:
				e = Vector2(T if d.x > 0 else 0, t * T)
				s = y * T + t * T
				linha = float(x + (1 if d.x > 0 else 0))
			else:
				e = Vector2(t * T, T if d.y > 0 else 0)
				s = x * T + t * T
				linha = float(y + (1 if d.y > 0 else 0)) + 0.5
			var lp := _ondula(s, linha, 22.0) * 0.5
			var dir := -Vector2(d)
			a.append(o + e + dir * maxf(0.0, lp - 5.0))
			m.append(o + e + dir * lp)
			b.append(o + e + dir * (lp + 12.0))
		for par in [[a, m, transp, cor], [m, b, cor, transp]]:
			var pts := PackedVector2Array()
			var cs := PackedColorArray()
			for i in seg + 1:
				pts.append(par[0][i]); cs.append(par[2])
			for i in range(seg, -1, -1):
				pts.append(par[1][i]); cs.append(par[3])
			_poli(n, pts, cs)


# ---------------- decoração em pedaços (streaming) ----------------
func _tex_obj(tipo: String, bid: String, var_idx := -1) -> Texture2D:
	var nome := ""
	if bid == "canion":  # objetos originais do kit do Gah
		nome = "res://assets/mapa/%s.png" % (tipo if var_idx < 0 else "%s_%d" % [tipo, var_idx])
	else:
		nome = "res://assets/mundo/%s_%s.png" % [tipo, bid] if var_idx < 0 else "res://assets/mundo/%s_%s_%d.png" % [tipo, bid, var_idx]
	if not _texs.has(nome):
		_texs[nome] = GameData.tex(nome)
	return _texs[nome]


func _tex_png(caminho: String) -> Texture2D:
	if not _texs.has(caminho):
		_texs[caminho] = GameData.tex(caminho)
	return _texs[caminho]


func _sprite(tex: Texture2D, t: Vector2i, pai: Node2D, desloc := Vector2.ZERO, com_sombra := true) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.offset = Vector2(0, -tex.get_height() / 2.0)
	s.position = Vector2(t.x * T + T / 2.0, t.y * T + T - 2) + desloc
	pai.add_child(s)
	if com_sombra:
		sombra_projetada(s)
	return s


var _mat_vento: ShaderMaterial
var _tex_particulas := {}

## O que cai de cada árvore, por bioma: [textura, cor, cor2, sobe?]
const QUEDA := {
	"floresta": ["folha", Color(0.78, 0.9, 0.35), Color(0.85, 0.55, 0.2), false],
	"vale": ["folha", Color(1.0, 0.8, 0.2), Color(0.95, 0.6, 0.15), false],
	"lagoa": ["folha", Color(0.75, 0.95, 0.55), Color(0.95, 0.85, 0.45), false],
	"penhascos": ["neve", Color(1, 1, 1, 0.95), Color(0.85, 0.92, 1.0, 0.9), false],
	"caldeira": ["brasa", Color(1.0, 0.55, 0.15), Color(1.0, 0.85, 0.3), true],
	"canion": ["folha", Color(0.72, 0.55, 0.3), Color(0.6, 0.65, 0.3), false],
	"cidade": ["folha", Color(0.5, 0.8, 0.3), Color(0.95, 0.6, 0.7), false],
	"cidade_0": ["folha", Color(1.0, 0.85, 0.2), Color(1.0, 0.65, 0.15), false],   # ipê amarelo
	"cidade_1": ["folha", Color(1.0, 0.72, 0.82), Color(0.98, 0.55, 0.72), false],  # cerejeira
}


func _material_vento() -> ShaderMaterial:
	if _mat_vento == null:
		_mat_vento = ShaderMaterial.new()
		_mat_vento.shader = load("res://shaders/arvore_vento.gdshader")
	return _mat_vento


## Folhas (neve nos Penhascos, brasas na Caldeira) soltando da copa e levadas pelo vento.
func _folhas_caindo(arv: Sprite2D, bid: String) -> void:
	var q: Array = QUEDA.get(bid, QUEDA["floresta"])
	if not _tex_particulas.has(q[0]):
		_tex_particulas[q[0]] = _tex_png("res://assets/mundo/particula_%s.png" % q[0])
	var h := arv.texture.get_height()
	var w := arv.texture.get_width()
	var p := CPUParticles2D.new()
	p.texture = _tex_particulas[q[0]]
	p.position = Vector2(0, -h * 0.62)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(w * 0.28, h * 0.16)
	p.amount = 5 if q[0] == "folha" else 6
	p.lifetime = 5.5
	p.preprocess = 5.0
	p.randomness = 0.6
	p.local_coords = false
	p.z_index = 2
	p.direction = Vector2(1, 0.2)
	p.spread = 35.0
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 18.0
	if q[3]:  # brasas sobem
		p.gravity = Vector2(6, -22)
	else:
		p.gravity = Vector2(10, 26)
	p.angular_velocity_min = -160.0
	p.angular_velocity_max = 160.0
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_amount_min = 1.2
	p.scale_amount_max = 1.9
	# balanço de folha caindo (vai e volta de lado)
	p.tangential_accel_min = -8.0
	p.tangential_accel_max = 8.0
	p.color = q[1]
	var g := Gradient.new()
	g.set_color(0, Color(q[1].r, q[1].g, q[1].b, 0.0))
	g.set_color(1, Color(q[2].r, q[2].g, q[2].b, 0.0))
	g.add_point(0.12, q[1])
	g.add_point(0.8, q[2])
	p.color_ramp = g
	p.color = Color.WHITE
	arv.add_child(p)


var _tex_sombra_base: GradientTexture2D


## Sombra de contato sob prédios: mancha escura e macia colada na base, um pouco puxada para
## o lado oposto à luz. Assenta o prédio no chão (a sombra projetada esticada fazia flutuar).
func _sombra_base(s: Sprite2D, largura: float) -> void:
	if _tex_sombra_base == null:
		var gr := Gradient.new()
		gr.set_color(0, Color(0, 0, 0, 0.5))
		gr.set_color(1, Color(0, 0, 0, 0))
		gr.add_point(0.55, Color(0, 0, 0, 0.32))
		_tex_sombra_base = GradientTexture2D.new()
		_tex_sombra_base.gradient = gr
		_tex_sombra_base.fill = GradientTexture2D.FILL_RADIAL
		_tex_sombra_base.fill_from = Vector2(0.5, 0.5)
		_tex_sombra_base.fill_to = Vector2(1.0, 0.5)
		_tex_sombra_base.width = 128
		_tex_sombra_base.height = 128
	var sb := Sprite2D.new()
	sb.texture = _tex_sombra_base
	sb.show_behind_parent = true
	var sx := 1.0 / maxf(absf(s.scale.x), 0.01)
	sb.scale = Vector2(largura * 1.18 / 128.0, 46.0 / 128.0) * sx
	sb.position = Vector2(14, -6) * sx
	s.add_child(sb)


func _sincronizar_sombra(s: Sprite2D) -> void:
	for c in s.get_children():
		if c is Sprite2D:
			c.flip_h = s.flip_h


## Sombra projetada igual à dos personagens (luz de cima à esquerda): tudo no mundo
## cai para o mesmo lado, o que amarra artes de origens diferentes numa mesma cena.
static func sombra_projetada(s: Sprite2D, forca := 0.22) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = s.texture
	sp.offset = s.offset
	sp.flip_h = s.flip_h
	sp.scale = Vector2(1, -0.32)
	sp.skew = -0.75
	sp.position = Vector2(0, -2)
	sp.modulate = Color(0, 0, 0, forca)
	sp.show_behind_parent = true
	s.add_child(sp)
	return sp


func _atualizar_chunks(forcar := false) -> void:
	var cc := Vector2i(floori(jogador.position.x / (CHUNK * T)), floori(jogador.position.y / (CHUNK * T)))
	if cc == _chunk_atual and not forcar:
		return
	_chunk_atual = cc
	_atualizar_bordas(cc)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var k := cc + Vector2i(dx, dy)
			if not chunks.has(k) and k.x >= 0 and k.y >= 0 and k.x * CHUNK < W and k.y * CHUNK < H:
				chunks[k] = _criar_chunk(k)
				if m3d:
					m3d.chunk_criado(k, chunks[k])
	for k in chunks.keys():
		if absi(k.x - cc.x) > 2 or absi(k.y - cc.y) > 2:
			var n: Node2D = chunks[k]
			for y in range(k.y * CHUNK, (k.y + 1) * CHUNK):
				for x in range(k.x * CHUNK, (k.x + 1) * CHUNK):
					capins.erase(Vector2i(x, y))
			n.queue_free()
			chunks.erase(k)
			if m3d:
				m3d.chunk_removido(k)


func _criar_chunk(k: Vector2i) -> Node2D:
	var n := Node2D.new()
	n.y_sort_enabled = true
	mundo.add_child(n)
	for y in range(k.y * CHUNK, mini(H, (k.y + 1) * CHUNK)):
		for x in range(k.x * CHUNK, mini(W, (k.x + 1) * CHUNK)):
			var c := ch(x, y)
			var t := Vector2i(x, y)
			var bid := _bid(x, y)
			if bid == "mar" or bid == "cidade":
				continue
			match c:
				"\"":
					if bool(GameData.cfg("grama_3d", {}).get("ativo", true)):
						continue  # grama 3D (mundo3d)
					var s := _sprite(_tex_obj("capim", bid, (x * 7 + y * 3) % 3), t, n, Vector2(((x * 13 + y * 5) % 9) - 4, 0), false)
					s.flip_h = (x + y) % 2 == 0
					if bid != "canion":
						s.scale = Vector2(0.8, 0.8)
					capins[t] = s
				"o":
					_sprite(_tex_obj("pedra", bid, (x + y) % 2), t, n)
				"*":
					_sprite(_tex_obj("cristal", bid, (x * 3 + y) % 2), t, n)
				"b":
					_sprite(_tex_obj("arbusto", bid), t, n)
				"T":
					if bool(GameData.cfg("arvores_3d", {}).get("ativo", true)):
						continue  # árvore 3D (mundo3d) — o bloco só guarda o tronco
					# árvores grandes: em matas densas desenha uma sim, outra não (xadrez), para não amontoar
					var vizinhas := int(ch(x - 1, y) == "T") + int(ch(x + 1, y) == "T") + int(ch(x, y - 1) == "T") + int(ch(x, y + 1) == "T")
					if vizinhas >= 3 and (x + y) % 2 == 1:
						continue
					var tv := _arvore_tex(bid, x, y, vizinhas >= 2)
					var a := _sprite(tv, t, n, Vector2(((x * 17 + y * 7) % 13) - 6, 14 if _tem_variantes(bid) else 6))
					a.flip_h = (x * 5 + y) % 2 == 0
					_sincronizar_sombra(a)
					if not _rigidas.has(a.texture):  # cacto e árvore de cristal não balançam
						a.material = _material_vento()
						if (x * 7 + y * 13) % 2 == 0:
							_folhas_caindo(a, bid)
					if _tem_variantes(bid):
						a.scale = Vector2.ONE * (0.92 + float((x * 31 + y * 11) % 5) * 0.04)
					elif bid != "canion":
						a.scale = Vector2.ONE * (1.05 + float((x * 31 + y * 11) % 5) * 0.06)
				"#":
					_decorar_plato_mundo(x, y, t, bid, n)
	_cercas_chunk(k, n)
	return n


## Cercas nos cantos dos blocos: cada peça do kit (64×64) fica centrada no canto, então a cerca
## corre exatamente pela linha entre dois terrenos. Pilares marcam os portões.
func _cercas_chunk(k: Vector2i, n: Node2D) -> void:
	for y in range(k.y * CHUNK, mini(H, (k.y + 1) * CHUNK)):
		for x in range(k.x * CHUNK, mini(W, (k.x + 1) * CHUNK)):
			var m := g.mascara_canto(x, y)
			if m != 0:
				var lados := g.lados_borda_canto(x, y)
				var mat := "carvalho"
				if not lados.is_empty():
					var lo := mini(lados[0], lados[1])
					var hi := maxi(lados[0], lados[1])
					mat = "cerca_viva" if lo == 0 else MATERIAL_CERCA.get(WorldGen.BIOMAS[hi], "carvalho")
				var cs := Sprite2D.new()
				cs.texture = _tex_png("res://assets/cercas/%s_%d.png" % [mat, m])
				cs.offset = Vector2(0, -T / 2.0)
				cs.position = Vector2(x * T, y * T + T / 2.0)
				if modo_3d:
					cs.set_meta("cerca_3d", [mat, m])
				n.add_child(cs)
			var cv := Vector2i(x, y)
			if _pilares.has(cv):
				var ps := Sprite2D.new()
				var tx := _tex_png("res://assets/cidade/pilar_%s.png" % _pilares[cv])
				ps.texture = tx
				ps.offset = Vector2(0, -tx.get_height() / 2.0 + 6)
				ps.position = Vector2(x * T, y * T + 8)
				n.add_child(ps)


var _variantes := {}
var _rigidas := {}
## Variações que não balançam nem soltam folhas: [bioma, índice]
const RIGIDAS := [["canion", 1], ["caldeira", 2]]


## Árvores desenhadas por bioma (assets/mundo/arvore_<bioma>_0..2: grande, média, pequena).
func _tem_variantes(bid: String) -> bool:
	if not _variantes.has(bid):
		var lista: Array = []
		for k in 4:
			var cam := "res://assets/mundo/arvore_%s_%d.png" % [bid, k]
			if ResourceLoader.exists(cam):
				lista.append(_tex_png(cam))
		_variantes[bid] = lista
		for r in RIGIDAS:
			if r[0] == bid and r[1] < lista.size():
				_rigidas[lista[r[1]]] = true
	return not _variantes[bid].is_empty()


func _arvore_tex(bid: String, x: int, y: int, densa: bool) -> Texture2D:
	if not _tem_variantes(bid):
		return _tex_obj("arvore", bid)
	var lista: Array = _variantes[bid]
	var h := (x * 92821 + y * 68917 + 7) % 100
	var k := 0
	if densa:  # nas matas, mais árvores grandes e médias
		k = 0 if h < 45 else (1 if h < 85 else 2)
	else:
		k = 0 if h < 30 else (1 if h < 60 else 2)
	return lista[mini(k, lista.size() - 1)]


func _decorar_plato_mundo(x: int, y: int, t: Vector2i, bid: String, n: Node2D) -> void:
	if ch(x, y + 1) != "#" or ch(x, y - 1) != "#" or _face(x, y) or _face(x, y + 1):
		return
	var h := (x * 92821 + y * 68917) % 100
	if h < 4 and ch(x - 1, y) == "#" and ch(x + 1, y) == "#" and ch(x, y + 2) == "#":
		if bool(GameData.cfg("limpeza_2_5d", {}).get("sem_arvores", true)):
			return
		var a := _sprite(_arvore_tex(bid, x, y, false), t, n)
		a.scale = Vector2(0.8, 0.8) if _tem_variantes(bid) else Vector2(0.85, 0.85)
		a.flip_h = h % 2 == 0
		_sincronizar_sombra(a)
	elif h < 12:
		var s := _sprite(_tex_obj("arbusto" if h % 3 != 0 else "pedra", bid, -1 if h % 3 != 0 else h % 2), t, n, Vector2((h % 7) - 3, -8))
		s.scale = Vector2(0.75, 0.75)


## Relevo 2,5D: cada estrada que cruza a crista entre dois biomas é uma passagem, marcada por
## dois pilares com o estandarte do bioma de destino (um de cada lado da estrada).
func _montar_passagens() -> void:
	var feitas: Array = []
	for ps in g.relevo.passagens:
		var de := Vector2(ps["de"][0], ps["de"][1])
		var para := Vector2(ps["para"][0], ps["para"][1])
		var meio := (de + para) / 2.0 + Vector2(0.5, 0.5)
		var perto := false
		for f in feitas:
			if f.distance_to(meio) < 5.0:
				perto = true
		if perto:
			continue
		feitas.append(meio)
		var bios: Array = ps["biomas"]
		var dirv := (para - de).normalized()
		var lado := Vector2(-dirv.y, dirv.x)
		for k in 2:
			var bid: String = WorldGen.BIOMAS[int(bios[k])]
			var tx := _tex_png("res://assets/cidade/pilar_%s.png" % bid)
			if tx == null:
				continue
			for sgn in [-1.0, 1.0]:
				var sp := Sprite2D.new()
				sp.texture = tx
				sp.offset = Vector2(0, -tx.get_height() / 2.0 + 6)
				sp.position = (meio + lado * sgn * 2.3 + dirv * (k - 0.5) * 1.6) * T
				mundo.add_child(sp)


# ---------------- Cidade Central ----------------
func _montar_cidade() -> void:
	var chao := Node2D.new()  # decalques de chão (marcador de retorno)
	chao.name = "DecalquesChao"
	add_child(chao)
	move_child(chao, 6)
	for p in g.predios:
		var tex := _tex_png("res://assets/cidade/%s.png" % p["tipo"])
		if tex == null:
			continue
		var s := Sprite2D.new()
		s.texture = tex
		s.offset = Vector2(0, -tex.get_height() / 2.0)
		s.position = Vector2((p["x0"] + p["larg"] / 2.0) * T, (p["y0"] + p["alt"]) * T + 10)
		if modo_3d and EstruturasMapa3D.TELHADOS.has(p["tipo"]):
			s.set_meta("casa_3d", [p["tipo"], Vector2(p["larg"], p["alt"])])
		mundo.add_child(s)
		if p["tipo"] != "fonte":
			_sombra_base(s, tex.get_width() * s.scale.x)
		if p["tipo"] == "fonte":
			s.position.y -= 4
			_jato(s)
	for o in g.objetos:
		var t: Vector2i = o["tile"]
		if String(o["tipo"]).begins_with("arvore_"):
			var ta := _tex_png("res://assets/mundo/%s.png" % o["tipo"])
			if ta:
				var av := _sprite(ta, t, mundo, Vector2(0, 14))
				av.scale = Vector2.ONE * (0.85 + float((t.x * 7 + t.y * 3) % 4) * 0.05)
				av.material = _material_vento()
				_folhas_caindo(av, String(o["tipo"]).trim_prefix("arvore_"))
			continue
		var tex := _tex_png("res://assets/cidade/%s.png" % o["tipo"])
		if tex == null:
			continue
		if o.get("chao", false):
			var d := Sprite2D.new()
			d.texture = tex
			d.position = _centro(t)
			chao.add_child(d)
			continue
		var s := _sprite(tex, t, mundo, Vector2(0, -2))
		if modo_3d and o["tipo"] == "cerca_viva":
			s.set_meta("canteiro_3d", true)
	for pl in g.placas:
		_sprite(_tex_png("res://assets/mapa/placa.png"), pl["tile"], mundo)
	for n in g.npcs:
		var info: Dictionary = NPCS[n["id"]]
		DialogueBox.extras["npc_" + n["id"]] = {"nome": info["nome"], "retrato": "res://assets/cidade/%s_retrato.png" % info["arte"]}
		var a := Actor.new().setup(_tex_png("res://assets/cidade/%s.png" % info["arte"]), 118.0)
		a.position = _centro(n["tile"]) + Vector2(0, 26)
		mundo.add_child(a)
	# barcos no píer do porto e nos cais das ilhas (mapa desenhado)
	for c in _cais_lista():
		if modo_3d and ResourceLoader.exists(BARCO_3D):
			_barco_3d.call_deferred(c)   # o mundo 3D nasce depois da cidade
			continue
		var bq := Actor.new().setup(_tex_png("res://assets/mapa/barco.png"), 70.0)
		bq.position = _pos_barco(c["tile"])
		bq.name = "Barco_" + String(c["id"])
		mundo.add_child(bq)
		bq.definir_prof(escala_em(bq.position.y))


func _jato(fonte: Sprite2D) -> void:
	var p := CPUParticles2D.new()
	p.position = Vector2(0, -fonte.texture.get_height() * 0.78)
	p.amount = 28
	p.lifetime = 0.9
	p.direction = Vector2(0, -1)
	p.spread = 18.0
	p.initial_velocity_min = 70.0
	p.initial_velocity_max = 110.0
	p.gravity = Vector2(0, 220)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	p.color = Color(0.8, 0.95, 1.0, 0.85)
	fonte.add_child(p)


func _montar_interativos() -> void:
	interativos = []
	var porta := _centro(g.porta_lab)
	var tem_lab := false
	for p in g.predios:
		if not String(p["tipo"]).begins_with("casa_"):
			tem_lab = true
	if tem_lab:
		interativos.append({"id": "lab", "pos": porta, "raio": 80.0, "rotulo": "Laboratório", "acao": _falar.bind("felps", ["Voltou! Os Fauns de cada bioma são bem diferentes. Explore todos e me conte o que encontrar.", "A Faunpedia registra tudo que você avistar."]), "prompt_pos": porta + Vector2(0, -170)})
	var avisos := {"arena": ["Arena Faun", "As portas da Arena estão fechadas por enquanto. Um cartaz diz: \"Duelos entre exploradores. Em breve!\""],
		"loja_cartas": ["Loja de cartas", "A vitrine está cheia de pacotes lacrados. Um cartaz diz: \"Inauguração depois da Primeira Expedição.\""],
		"casa_trocas": ["Casa de Trocas", "O balcão está vazio. Um bilhete diz: \"Volto já! Ass.: Atendente\""]}
	for p in g.predios:
		if avisos.has(p["tipo"]):
			var pp := _centro(p["porta"])
			interativos.append({"id": p["tipo"], "pos": pp, "raio": 70.0, "rotulo": avisos[p["tipo"]][0], "acao": _falar.bind("narrador", [avisos[p["tipo"]][1]]), "prompt_pos": pp + Vector2(0, -150)})
	for n in g.npcs:
		var pn := _centro(n["tile"])
		interativos.append({"id": "npc_" + n["id"], "pos": pn + Vector2(0, 30), "raio": 85.0, "rotulo": "Conversar", "acao": _falar.bind("npc_" + n["id"], NPCS[n["id"]]["falas"]), "prompt_pos": pn + Vector2(0, -120)})
	for o in g.objetos:
		if o["tipo"] == "totem":
			var pt := _centro(o["tile"])
			interativos.append({"id": "totem", "pos": pt + Vector2(0, 30), "raio": 80.0, "rotulo": "Ler o totem", "acao": _ler_totem, "prompt_pos": pt + Vector2(0, -130)})
		elif o["tipo"] == "marcador":
			var pm := _centro(o["tile"])
			interativos.append({"id": "marcador", "pos": pm, "raio": 60.0, "rotulo": "Ponto de retorno", "acao": _falar.bind("faunpedia", ["Este é o Ponto de Retorno. Se o seu parceiro desmaiar numa batalha, vocês voltam para cá."]), "prompt_pos": pm + Vector2(0, -90)})
	for c in _cais_lista():
		var pc := _centro(c["tile"])
		interativos.append({"id": "barco_" + String(c["id"]), "pos": pc, "raio": 110.0, "rotulo": "Pegar o barco",
			"acao": _barco.bind(String(c["id"])), "prompt_pos": pc + Vector2(0, -110)})
	for pl in g.placas:
		var t: Vector2i = pl["tile"]
		var bid: String = pl["bioma"]
		interativos.append({"id": "placa_" + bid, "pos": _centro(t) + Vector2(0, 40), "raio": 80.0, "rotulo": "Ler a placa", "acao": _ler_placa_mundo.bind(bid), "prompt_pos": _centro(t) + Vector2(0, -90)})


func _falar(quem: String, textos: Array) -> void:
	var falas: Array = []
	for tx in textos:
		falas.append({"quem": quem, "texto": tx})
	DialogueBox.falar(falas)


func _ler_totem() -> void:
	var partes: Array = []
	for bid in g.centros:
		partes.append("%s: %s" % [GameData.bioma(bid)["nome"], _rumo(g.centros[bid]).trim_prefix("a ")])
	_falar("narrador", ["Arena Faun ao nordeste, Loja de cartas ao sudeste, Casa de Trocas ao sudoeste.", "Biomas: " + ", ".join(partes) + "."])


func _ler_placa_mundo(bid: String) -> void:
	var bd: Dictionary = GameData.bioma(bid)
	var el: String = GameData.elemento(bd["elemento"])["nome"]
	_falar("narrador", ["→ %s. Fauns de %s vivem por lá. Siga a trilha até o portão." % [bd["nome"], el]])


func _atualizar_objetivo() -> void:
	if Game.mundo_aberto() and not Game.biomas_liberados.is_empty() and Game.inicial_id != "":
		objetivo(_texto_missoes())
		return
	var txt := ""
	if Game.destino != "" and not Game.missao_concluida and Game.zona_atual != Game.destino:
		txt = "Siga até %s (%s)" % [GameData.bioma(Game.destino)["nome"], _rumo(g.centros[Game.destino])]
	elif Game.zona_atual == "cidade":
		txt = "Escolha uma estrada e explore um bioma" if Game.missao_concluida else "Saia da cidade e encontre um Faun"
	elif Game.zona_atual == "mar":
		txt = ""
	else:
		txt = "Ande pelo capim e encontre Fauns · equipe: %d" % Game.equipe.size() if Game.missao_concluida else "Ande pelo capim e encontre um Faun selvagem"
	objetivo(txt)


## Missões básicas do bioma inicial (demo) e o caminho até o chefe.
func _texto_missoes() -> String:
	var bid: String = Game.bioma_campanha()
	var nome: String = GameData.bioma(bid)["nome"]
	if Game.zona_atual != bid and not Game.missoes.get("chefe", false):
		return "Siga até %s (%s)" % [nome, _rumo(g.centros[bid])]
	var m := Game.missoes
	var linhas := ["Missões · %s" % nome,
		("✓ " if m.get("amizade", false) else "• ") + "Crie vínculo e recrute um Faun com a carta",
		("✓ " if m.get("captura_combate", false) else "• ") + "Vença um Faun e capture-o com a carta",
		("✓ " if m.get("selo", false) else "• ") + "Desperte o selo do chefe (%s)" % _rumo(Vector2i(chefe.pos_chefe / T)) if chefe and chefe.selo_ativo else "",
		("✓ " if m.get("chefe", false) else "• ") + "Derrote o chefe do bioma" + (" (%s)" % _rumo(Vector2i(chefe.pos_chefe / T)) if chefe and not chefe.selo_ativo and chefe.pos_chefe != Vector2.ZERO else "")]
	return "\n".join(linhas.filter(func(l): return l != ""))


func atualizar_missoes() -> void:
	_atualizar_objetivo()
	# recompensas de missão (Cartinhas Faun etc.), uma vez cada
	var nomes := {"amizade": "Amizade", "captura_combate": "Captura em combate", "selo": "Selo do chefe"}
	for m in nomes:
		if Game.missoes.get(m, false):
			var txt := Game.pagar_missao(m)
			if txt != "":
				aviso("Missão concluída: %s! Recompensa: %s." % [nomes[m], txt])
				Game.salvar_agora()


func vitoria_chefe() -> void:
	_em_cena = true
	await get_tree().create_timer(0.5).timeout
	var loot := Game.receber(Game.regra("loot_chefe", {}))
	var rc: Dictionary = GameData.cfg("demo", {}).get("chefe", {}).get("recompensa", {})
	var extra := "XP ×%s%s" % [str(rc.get("xp_mult", 1)), " para toda a equipe" if rc.get("xp_equipe_toda", false) else ""]
	if int(rc.get("moedas", 0)) > 0:
		extra += " · +%d moedas de bônus" % int(rc["moedas"])
	await DialogueBox.falar([{"quem": "narrador", "texto": "Recompensa do chefe: %s%s." % [loot + " · " if loot != "" else "", extra]}]).terminou
	var vencido := Game.bioma_campanha()
	await DialogueBox.falar([{"quem": "felps", "texto": "Incrível! Você venceu o chefe de %s. Isso prova que está preparado para o próximo bioma!" % GameData.bioma(vencido)["nome"]}]).terminou
	var prox := Game.avancar_bioma()
	if prox == "":
		Game.salvar()
		Game.ir("final")
		return
	await DialogueBox.falar([{"quem": "narrador", "texto": "A névoa sobre %s se dissipou! O caminho fica %s." % [GameData.bioma(prox)["nome"], _rumo(g.centros[prox])]}]).terminou
	_em_cena = false
	Game.pos_mapa = jogador.position
	Game.salvar()
	Game.ir("mundo")  # recarrega o mapa: névoa, missões e chefe do novo bioma


## Jogo salvo: só grava fora de luta, de captura e de cena roteirizada.
func pode_salvar() -> bool:
	return jogador != null and not _em_cena and not _encontrando and not (batalha != null and batalha.ativa) \
		and not Game.bloqueado()


func posicao_para_salvar() -> Vector2:
	return jogador.position if jogador != null and not (batalha != null and batalha.ativa) else Vector2.INF


func _add_decal_chao(n: Node) -> void:
	var camada: Node = get_node_or_null("DecalquesChao")
	if camada == null and m3d and m3d.vp:
		camada = m3d.vp.get_node_or_null("DecalquesChao")
	(camada if camada else mundo).add_child(n)


func _rumo(alvo: Vector2i) -> String:
	var d := Vector2(alvo) - jogador.position / T
	if d.length() < 6:
		return "aqui"
	var a := rad_to_deg(atan2(d.y, d.x))
	var nomes := ["leste", "sudeste", "sul", "sudoeste", "oeste", "noroeste", "norte", "nordeste"]
	return "a " + nomes[posmod(roundi(a / 45.0), 8)]


func _atualizar_zona(inicial := false) -> void:
	var t := _tile(jogador.position)
	var i := g.bi(t.x, t.y)
	if i == _zona:
		return
	_zona = i
	var bid := _bid(t.x, t.y)
	Game.zona_atual = bid
	_aplicar_grade(bid, inicial)
	if bid == "cidade" or bid == "mar":
		titulo_area("Cidade Central" if bid == "cidade" else "Mar", "")
	else:
		Game.bioma_id = bid
		var bd: Dictionary = GameData.bioma(bid)
		titulo_area(bd["nome"], bd["elemento"])
	_atualizar_objetivo()
	if not inicial or Game.pos_mapa == Vector2.INF:
		_mostrar_banner(bid)


## Correção de cor por bioma (pós-processamento leve, entre o mundo e o HUD).
## Paleta dos biomas: a correção de tela ficou quase neutra (a cor vem dos materiais).
const GRADES := {
	"cidade": {"sombras": Color(0.49, 0.50, 0.52), "luzes": Color(0.52, 0.51, 0.48), "saturacao": 1.0, "contraste": 1.04},
	"floresta": {"sombras": Color(0.46, 0.51, 0.50), "luzes": Color(0.52, 0.52, 0.48), "saturacao": 1.0, "contraste": 1.06},
	"vale": {"sombras": Color(0.49, 0.48, 0.53), "luzes": Color(0.54, 0.52, 0.46), "saturacao": 1.0, "contraste": 1.05},
	"lagoa": {"sombras": Color(0.47, 0.50, 0.54), "luzes": Color(0.52, 0.52, 0.49), "saturacao": 1.0, "contraste": 1.03},
	"penhascos": {"sombras": Color(0.47, 0.49, 0.56), "luzes": Color(0.51, 0.52, 0.53), "saturacao": 1.0, "contraste": 1.04},
	"caldeira": {"sombras": Color(0.51, 0.46, 0.50), "luzes": Color(0.55, 0.50, 0.46), "saturacao": 1.0, "contraste": 1.08},
	"canion": {"sombras": Color(0.50, 0.48, 0.52), "luzes": Color(0.54, 0.51, 0.47), "saturacao": 1.0, "contraste": 1.05},
	"mar": {"sombras": Color(0.48, 0.50, 0.54), "luzes": Color(0.52, 0.52, 0.50), "saturacao": 1.0, "contraste": 1.0},
}


func _montar_grade_cor() -> void:
	if not bool(GameData.cfg("pos_processamento", true)):
		return
	var camada := CanvasLayer.new()
	camada.layer = 4
	add_child(camada)
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = Vector2(1280, 720)
	_grade = ShaderMaterial.new()
	_grade.shader = load("res://shaders/grade_cor.gdshader")
	r.material = _grade
	camada.add_child(r)
	_aplicar_grade(Game.zona_atual if GRADES.has(Game.zona_atual) else "cidade", true)


func _aplicar_grade(zona: String, imediato := false) -> void:
	if _grade == null or not GRADES.has(zona):
		return
	var alvo: Dictionary = GRADES[zona]
	if _grade_tw:
		_grade_tw.kill()
	if imediato:
		for k in alvo:
			_grade.set_shader_parameter(k, alvo[k])
		return
	_grade_tw = create_tween().set_parallel(true)
	for k in alvo:
		var de = _grade.get_shader_parameter(k)
		if de == null:
			de = alvo[k]
		_grade_tw.tween_method(func(v): _grade.set_shader_parameter(k, v), de, alvo[k], 1.2)


func _mostrar_banner(bid: String) -> void:
	if bid == "mar":
		return
	if _banner:
		_banner.queue_free()
	var nome := "Cidade Central"
	var cor := UIKit.DOURADO
	if bid != "cidade":
		nome = GameData.bioma(bid)["nome"]
		cor = Color(GameData.bioma(bid)["cor"])
	_banner = UIKit.label(nome, 48, cor, true)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.size = Vector2(1280, 70)
	_banner.position = Vector2(0, 118)
	_hud.add_child(_banner)
	var b := _banner
	var tw := b.create_tween()
	b.modulate.a = 0.0
	tw.tween_property(b, "modulate:a", 1.0, 0.3)
	tw.tween_interval(1.4)
	tw.tween_property(b, "modulate:a", 0.0, 0.6)
	tw.tween_callback(b.queue_free)


# ---------------- minimapa ----------------
func _montar_minimapa() -> void:
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var cores := {}
	for k in WorldGen.BIOMAS.size():
		var bid: String = WorldGen.BIOMAS[k]
		cores[k] = Color("d9cfb8") if bid == "cidade" else Color(GameData.bioma(bid).get("cor", "#888888"))
	for y in H:
		for x in W:
			var c := ch(x, y)
			var i := g.bi(x, y)
			var cor: Color
			if c == "~":
				cor = Color("e0561f") if i == WorldGen.BIOMAS.find("caldeira") else Color("2f86d0")
			elif i == WorldGen.MAR:
				cor = Color("2f86d0")
			else:
				cor = cores[i]
				if not Game.liberado(WorldGen.BIOMAS[i]) and i != 0:
					cor = cor.darkened(0.55).lerp(Color("15101f"), 0.6)
				if c == "#": cor = cor.darkened(0.45)
				elif c == ",": cor = cor.lightened(0.45)
				elif c == "T": cor = cor.darkened(0.25)
				elif c == "H": cor = Color("7a4a2a")
				elif c == "F": cor = Color("5a3418")
				elif c == "V": cor = Color("1e5e1a")
				elif c == "Q": cor = Color("ffffff")
				elif c == "P": cor = Color("fff2c0")
			img.set_pixel(x, y, cor)
	_mini_tex = ImageTexture.create_from_image(img)
	var painel := PanelContainer.new()
	painel.name = "Minimapa"
	var st := HudFW.painel(Vector4(10, 10, 10, 10))
	st.set_content_margin_all(5)
	painel.add_theme_stylebox_override("panel", st)
	painel.position = Vector2(1280 - 33 - 190, 85)
	painel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.get_child(0).add_child(painel)
	minimapa = Control.new()
	minimapa.custom_minimum_size = Vector2(180, 180)
	painel.draw.connect(func(): HudFW.filete(painel, Rect2(Vector2.ZERO, painel.size), 10))
	minimapa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	painel.add_child(minimapa)
	minimapa.draw.connect(_desenhar_minimapa)


func _desenhar_minimapa() -> void:
	var tam := minimapa.size
	minimapa.draw_texture_rect(_mini_tex, Rect2(Vector2.ZERO, tam), false)
	var esc := tam.x / W
	if Game.destino != "" and g.centros.has(Game.destino):
		var pd: Vector2 = (Vector2(g.centros[Game.destino]) + Vector2(0.5, 0.5)) * esc
		var pulso := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 250.0)
		minimapa.draw_circle(pd, 6.0 + pulso * 2.0, Color(1, 0.85, 0.2, 0.35))
		minimapa.draw_colored_polygon(PackedVector2Array([pd + Vector2(0, 2), pd + Vector2(-5, -7), pd + Vector2(5, -7)]), UIKit.DOURADO)
		minimapa.draw_circle(pd + Vector2(0, -8), 4.5, UIKit.DOURADO)
	# chefe do bioma: marca vermelha com coroa, pulsando
	if chefe and chefe.pos_chefe != Vector2.ZERO and not Game.missoes.get("chefe", false):
		var pc: Vector2 = chefe.pos_chefe / T * esc
		var pul := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0)
		minimapa.draw_circle(pc, 9.0 + pul * 4.0, Color(1, 0.25, 0.15, 0.35))
		var tc := 20.0 + pul * 2.0
		minimapa.draw_texture_rect(HudFW.icone(chefe.icone()), Rect2(pc - Vector2(tc, tc) / 2.0, Vector2(tc, tc)), false)
	if jogador:
		var pj := jogador.position / T * esc
		minimapa.draw_circle(pj, 5.0, Color(0.05, 0.1, 0.2))
		minimapa.draw_circle(pj, 3.5, Color.WHITE)


# ---------------- barco (porto ↔ ilhas) ----------------
## Píer do porto e cais das ilhas: {id, nome, tile}.
func _cais_lista() -> Array:
	var l: Array = []
	if g.porto.x >= 0:
		l.append({"id": "porto", "nome": "Porto da cidade", "tile": g.porto})
	for il in g.ilhas:
		if il.get("cais", Vector2i(-1, -1)).x >= 0:
			l.append({"id": il["id"], "nome": il["nome"], "tile": il["cais"]})
	return l


const BARCO_3D := "res://assets/barco/Faun_World_Barco_Cartoon.glb"


## Barco 3D (Drive › Forward Assets): linha d'água no nível do mar, proa para fora do cais,
## balançando de leve. O modelo tem a proa em −Z e a origem na linha d'água.
func _barco_3d(c: Dictionary) -> void:
	var cais := _centro(c["tile"])
	# proa para onde há mais água aberta em volta do cais
	var soma := Vector2.ZERO
	var t0: Vector2i = c["tile"]
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			if _bid(t0.x + dx, t0.y + dy) == "mar":
				soma += Vector2(dx, dy)
	var dir := soma.normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.DOWN
	var p := cais + dir * float(GameData.cfg("barco", {}).get("distancia_cais", 2.6)) * T
	var raiz := Node3D.new()
	raiz.name = "Barco3D_" + String(c["id"])
	raiz.position = Mundo3D.p3(p, 0.0)
	raiz.rotation.y = atan2(-dir.x, -dir.y)
	m3d.add_child(raiz)
	var modelo: Node3D = (load(BARCO_3D) as PackedScene).instantiate()
	modelo.scale = Vector3.ONE * float(GameData.cfg("barco", {}).get("escala", 1.0))
	raiz.add_child(modelo)
	# balanço na água
	var tw := modelo.create_tween().set_loops()
	tw.tween_property(modelo, "rotation:z", 0.035, 1.6).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(modelo, "position:y", -0.04, 1.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(modelo, "rotation:z", -0.035, 1.6).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(modelo, "position:y", 0.02, 1.6).set_trans(Tween.TRANS_SINE)


## O barco fica na água ao lado do cais.
func _pos_barco(t: Vector2i) -> Vector2:
	for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
		if _bid(t.x + d.x, t.y + d.y) == "mar":
			return _centro(t + d) + Vector2(0, 10)
	return _centro(t) + Vector2(40, 30)


func _barco(origem: String) -> void:
	var ops: Array = []
	for c in _cais_lista():
		if c["id"] == origem:
			continue
		var sub := "voltar à cidade" if c["id"] == "porto" else ("chefe da Lagoa" if c["id"] == "domini" else ("Lagoa Cristalina" if c["id"] == "lagoa" else "ilha pequena"))
		ops.append({"chave": c["id"], "rotulo": c["nome"], "sub": sub, "icone": "mapa", "cor": Color.WHITE})
	if ops.is_empty():
		return
	Game.abrir_modal()
	var sel := SeletorItens.abrir(self, "Barco: para onde?", ops)
	var k: String = await sel.escolhido
	Game.fechar_modal()
	for c in _cais_lista():
		if c["id"] == k:
			await viajar_barco(c)
			return


func viajar_barco(c: Dictionary) -> void:
	var veu := ColorRect.new()
	veu.color = Color(0.02, 0.05, 0.1, 0.0)
	veu.size = Vector2(1280, 720)
	veu.mouse_filter = Control.MOUSE_FILTER_STOP
	_hud.get_child(0).add_child(veu)
	_em_cena = true
	var tw := veu.create_tween()
	tw.tween_property(veu, "color:a", 1.0, 0.35)
	await tw.finished
	var p := _centro(c["tile"]) + Vector2(0, 16)
	jogador.position = p
	parceiro.position = p + Vector2(-34, 24)
	_rastro.clear()
	_ultimo_tile = _tile(p)
	_atualizar_chunks(true)
	_atualizar_zona()
	_pos_segura = p
	await get_tree().create_timer(0.25).timeout
	var tw2 := veu.create_tween()
	tw2.tween_property(veu, "color:a", 0.0, 0.45)
	tw2.tween_callback(veu.queue_free)
	_em_cena = false
	aviso("%s" % c["nome"])


# ---------------- seta para o chefe ----------------
var _seta_chefe: Control
## Seta na borda da tela apontando para a área do chefe (com a distância), enquanto ele
## estiver fora da tela. Some quando ele aparece ou depois de vencido.
func _seta_chefe_atualizar() -> void:
	var mostrar: bool = chefe != null and chefe.pos_chefe != Vector2.ZERO and not Game.missoes.get("chefe", false) \
		and jogador != null and not (batalha != null and batalha.ativa) and bool(GameData.cfg("demo", {}).get("chefe", {}).get("seta", true))
	if not mostrar:
		if _seta_chefe:
			_seta_chefe.visible = false
		return
	if _seta_chefe == null:
		_seta_chefe = Control.new()
		_seta_chefe.name = "SetaChefe"
		_seta_chefe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_seta_chefe.size = Vector2(1280, 720)
		_seta_chefe.draw.connect(_desenhar_seta_chefe)
		_hud.get_child(0).add_child(_seta_chefe)
	_seta_chefe.visible = true
	_seta_chefe.queue_redraw()


func _desenhar_seta_chefe() -> void:
	var alvo: Vector2 = chefe.pos_chefe
	var tela: Vector2 = projetar.call(alvo, 3.0) if projetar.is_valid() else get_viewport().get_canvas_transform() * alvo
	var area := Rect2(Vector2(80, 290), Vector2(1120, 320))   # abaixo das missões e do minimapa
	var dist := jogador.position.distance_to(alvo) / T
	var cor := Color("ff4a2e")
	var pul := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 220.0)
	var f := ThemeDB.fallback_font
	if Rect2(Vector2(40, 60), Vector2(1200, 620)).has_point(tela):
		# chefe na tela: marca de coroa em cima dele
		var c := tela + Vector2(0, -44 - pul * 6)
		_seta_chefe.draw_texture_rect(HudFW.icone(chefe.icone()), Rect2(c - Vector2(24, 24), Vector2(48, 48)), false)
		return
	var centro := Vector2(640, 380)
	var d := (tela - centro).normalized()
	# ponto na borda do retângulo
	var tx := INF if absf(d.x) < 0.001 else (area.size.x / 2.0) / absf(d.x)
	var ty := INF if absf(d.y) < 0.001 else (area.size.y / 2.0) / absf(d.y)
	var p := centro + d * minf(tx, ty)
	var ang := d.angle()
	var r := 26.0 + pul * 3.0
	_seta_chefe.draw_circle(p, r + 4, Color("2a0d0d", 0.85))
	_seta_chefe.draw_circle(p, r, cor)
	var ponta := p + Vector2.from_angle(ang) * (r + 18)
	_seta_chefe.draw_colored_polygon(PackedVector2Array([ponta, p + Vector2.from_angle(ang + 0.5) * (r + 2), p + Vector2.from_angle(ang - 0.5) * (r + 2)]), cor)
	_seta_chefe.draw_texture_rect(HudFW.icone(chefe.icone()), Rect2(p - Vector2(21, 21), Vector2(42, 42)), false)
	var txt := "Chefe · %d m" % int(dist * 2.0)
	var larg := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var pt := p + Vector2(-larg / 2.0, r + 24)
	pt.x = clampf(pt.x, 8, 1280 - larg - 8)
	_seta_chefe.draw_string_outline(f, pt, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color("2a0d0d"))
	_seta_chefe.draw_string(f, pt, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)


# ---------------- movimento ----------------
func livre(p: Vector2) -> bool:
	if chefe and chefe.bloqueia(p):
		return false
	for d in [Vector2(-13, -10), Vector2(13, -10), Vector2(-13, 4), Vector2(13, 4)]:
		var t := _tile(p + d)
		if BLOQ.contains(ch(t.x, t.y)):
			return false
	return not _cerca_em(Rect2(p + Vector2(-13, -10), Vector2(26, 14)))


## A cerca bloqueia uma faixa fina sobre a linha entre os blocos (e os pilares nos cantos).
func _cerca_em(r: Rect2) -> bool:
	var x0 := floori((r.position.x - 10) / T)
	var x1 := floori((r.end.x + 10) / T)
	var y0 := floori((r.position.y - 10) / T)
	var y1 := floori((r.end.y + 10) / T)
	for ty in range(y0, y1 + 1):
		for tx in range(x0, x1 + 1):
			if g.bv(tx, ty) == 1 and r.intersects(Rect2(tx * T - 7, ty * T - 2, 14, T + 4)):
				return true
			if g.bh(tx, ty) == 1 and r.intersects(Rect2(tx * T - 2, ty * T - 10, T + 4, 16)):
				return true
			if _pilares.has(Vector2i(tx, ty)) and r.intersects(Rect2(tx * T - 12, ty * T - 8, 24, 14)):
				return true
	return false


func _process(_dt: float) -> void:
	if minimapa:
		minimapa.queue_redraw()
	_seta_chefe_atualizar()
	if jogador == null or _encontrando:
		return
	var t := _tile(jogador.position)
	if t == _ultimo_tile:
		return
	_ultimo_tile = t
	_atualizar_chunks()
	var nova := _bid(t.x, t.y)
	if nova != Game.zona_atual and nova != "cidade" and nova != "mar" and bool(GameData.mundo.get("perguntar_no_portao", true)):
		_perguntar_portao(nova)
		return
	_atualizar_zona()
	if Game.zona_atual == nova:
		_pos_segura = jogador.position
	if Game.destino != "" and Game.zona_atual != Game.destino and t.x % 4 == 0:
		_atualizar_objetivo()
	var bid := _bid(t.x, t.y)
	if ch(t.x, t.y) == "\"" and bid != "cidade" and bid != "mar":
		_farfalhar(t)
		if not bool(GameData.cfg("encontros_capim", true)):
			pass
		elif _graca > 0:
			_graca -= 1
		elif not _em_cena and not Game.bloqueado() and Game.rng.randf() < float(cfg_mapa["chance_por_passo"]):
			Game.bioma_id = bid
			_encontro(t)
	elif _graca > 0:
		_graca -= 1


var nevoa: Sprite2D


## Névoa escura sobre os biomas bloqueados (máscara de 1 pixel por bloco, esticada sobre o mundo).
func _montar_nevoa() -> void:
	if nevoa:
		nevoa.queue_free()
		nevoa = null
	var img := Image.create(W, H, false, Image.FORMAT_L8)
	var algum := false
	for y in H:
		for x in W:
			var i := g.bi(x, y)
			if i != WorldGen.MAR and i != 0 and not Game.liberado(WorldGen.BIOMAS[i]):
				img.set_pixel(x, y, Color.WHITE)
				algum = true
	if not algum:
		return
	nevoa = Sprite2D.new()
	nevoa.name = "Nevoa"
	nevoa.texture = ImageTexture.create_from_image(img)
	nevoa.centered = false
	nevoa.scale = Vector2(T, T)
	nevoa.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	nevoa.z_index = 20
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/nevoa.gdshader")
	nevoa.material = m
	add_child(nevoa)


## Ao cruzar um portão para outro bioma, o jogador decide se quer mesmo avançar.
func _perguntar_portao(bid: String) -> void:
	if _perguntando:
		return
	_perguntando = true
	_encontrando = true
	if not Game.liberado(bid):
		var atual: String = Game.biomas_liberados[-1]
		_voltar_portao()
		var d := DialogueBox.falar([{"quem": "narrador", "texto": "%s está coberto pela névoa. Conclua as missões e enfrente o Boss de %s para liberar o próximo bioma." % [GameData.bioma(bid)["nome"], GameData.bioma(atual)["nome"]]}])
		await d.terminou
	else:
		# sem janela: o portão só leva para o outro bioma (o nome aparece em destaque)
		_atualizar_zona()
		_pos_segura = jogador.position
		_graca = int(cfg_mapa["passos_de_graca"])
	await get_tree().create_timer(0.2).timeout
	_encontrando = false
	_perguntando = false


func _voltar_portao() -> void:
	var volta := _pos_segura if _pos_segura != Vector2.ZERO else _centro(g.inicio)
	var dirv := (volta - jogador.position).normalized()
	jogador.position = volta + dirv * 20.0
	parceiro.position = jogador.position - dirv * 30.0
	_rastro.clear()
	_ultimo_tile = _tile(jogador.position)


## Usado pelos testes: posiciona o explorador num capim perto do centro de um bioma.
func teleportar_bioma(bid: String) -> Vector2:
	var c: Vector2i = g.centros.get(bid, g.inicio)
	var melhor := c
	var md := INF
	for y in range(c.y - 20, c.y + 21):
		for x in range(c.x - 20, c.x + 21):
			if ch(x, y) == "\"" and _bid(x, y) == bid and livre(_centro(Vector2i(x, y)) + Vector2(0, 20)):
				var dd := Vector2(x - c.x, y - c.y).length()
				if dd < md:
					md = dd
					melhor = Vector2i(x, y)
	var p := _centro(melhor) + Vector2(0, 20)
	jogador.position = p
	parceiro.position = p + Vector2(-34, 24)
	_rastro.clear()
	_ultimo_tile = _tile(p)
	_atualizar_chunks(true)
	_atualizar_zona()
	_pos_segura = p
	return p
