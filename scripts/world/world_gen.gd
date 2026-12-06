class_name WorldGen
extends RefCounted
## Gera o mundo aberto: Cidade Central no meio, seis biomas em anel, mar em volta.
## Cada bioma é cercado (cerca de madeira entre biomas, cerca viva em volta da cidade);
## só se passa de um terreno para outro pelos portões, onde as trilhas cruzam a cerca.
## Terreno (um caractere por bloco):
##   #  paredão   .  chão   ,  trilha   "  capim (encontros)   g  gramado da cidade
##   ~  água/lava/mar   T  árvore   o  pedra   *  cristal   b  arbusto   H  construção/objeto
## As cercas não ocupam blocos: ficam nas BORDAS entre dois blocos de terrenos diferentes
## (arrays borda_v / borda_h: 0 nada, 1 cerca, 2 portão). Os pilares ficam nos cantos dos portões.

const BIOMAS := ["cidade", "floresta", "vale", "lagoa", "penhascos", "caldeira", "canion"]
const MAR := 7
const ANDAVEL := ".,\"g"
const BLOQUEIA := "#~ToH*b"

var W := 256
var H := 256
var terreno := PackedByteArray()
var bioma := PackedByteArray()
var predios: Array = []      # {tipo, x0, y0, larg, alt, porta}
var objetos: Array = []      # {tipo, tile, bloqueia}
var npcs: Array = []         # {id, tile}
var placas: Array = []       # {tile, bioma}
var arvores3d: Array = []    # {tile: Vector2i, modelo: String, rot: float, escala: float} — árvores 3D (GLB)
var portoes: Array = []      # {tile (lado do bioma), para}
var borda_v := PackedByteArray()  # borda vertical à ESQUERDA do bloco (x, y): entre (x-1, y) e (x, y)
var borda_h := PackedByteArray()  # borda horizontal ACIMA do bloco (x, y): entre (x, y-1) e (x, y)
var pilares: Array = []      # {canto: Vector2i, bioma}
var inicio := Vector2i.ZERO
var marcador := Vector2i.ZERO
var porta_lab := Vector2i.ZERO
var centro := Vector2i.ZERO
var centros := {}            # bioma -> Vector2i
var cfg: Dictionary
var semente := 0
var r_cid := 22.0
var relevo: Relevo   # relevo 2,5D (Terrain3D), quando existir
# mapa a partir do desenho do Gah (data/mapa_desenho.png): ilhas, cais e porto
var ilhas: Array = []        # {id, nome, cais: Vector2i (bloco de terra onde o barco encosta)}
var ilha_de := PackedByteArray()   # por bloco: 0 continente/mar, k = ilhas[k - 1]
var porto := Vector2i(-1, -1)      # ponta do píer do porto (bloco onde se pega o barco)
var _so_na_cidade := false         # prédio só entra se couber inteiro na cidade


func ch(x: int, y: int) -> String:
	if x < 0 or y < 0 or x >= W or y >= H:
		return "~"
	return char(terreno[y * W + x])


## Fase 2,5D: tira as árvores e, na cidade, tudo que não for casa (as artes novas virão depois).
## Libera também os blocos que essas peças ocupavam (sem paredes invisíveis).
func limpar_2_5d(sem_arvores: bool, so_casas: bool) -> void:
	var T_ := "T".unicode_at(0)
	var H_ := "H".unicode_at(0)
	if sem_arvores:
		_escolher_arvores3d()
		var fica := {}
		for a in arvores3d:
			fica[a["tile"]] = true
		for i in terreno.size():
			if terreno[i] == T_ and not fica.has(Vector2i(i % W, i / W)):
				terreno[i] = ".".unicode_at(0)
	if not so_casas:
		return
	var ficam: Array = []
	for p in predios:
		if String(p["tipo"]).begins_with("casa_"):
			ficam.append(p)
			continue
		for y in range(int(p["y0"]), int(p["y0"]) + int(p["alt"])):
			for x in range(int(p["x0"]), int(p["x0"]) + int(p["larg"])):
				if x >= 0 and y >= 0 and x < W and y < H and terreno[y * W + x] == H_:
					por_(x, y, "g" if bi(x, y) == 0 else ".")
	predios = ficam
	var objs: Array = []
	var cerejeiras: Array = GameData.cfg("arvores_3d", {}).get("cidade", [])
	var n_cer := 0
	for o in objetos:
		if String(o["tipo"]).begins_with("arvore") and not cerejeiras.is_empty() and bool(GameData.cfg("arvores_3d", {}).get("ativo", true)):
			# árvore da cidade vira cerejeira 3D no mesmo lugar (o bloco continua ocupado pelo tronco)
			var tc: Vector2i = o["tile"]
			por_(tc.x, tc.y, "T")
			var hh: int = ((tc.x * 31 + tc.y * 17) * 2654435761) & 0xffff
			arvores3d.append({"tile": tc, "modelo": cerejeiras[n_cer % cerejeiras.size()], "rot": float(hh % 360), "escala": 0.9 + float((hh >> 4) % 5) * 0.05})
			n_cer += 1
			continue
		if o["tipo"] == "marcador":
			objs.append(o)
			continue
		var t: Vector2i = o["tile"]
		if bool(o.get("bloqueia", false)) and ch(t.x, t.y) == "H":
			por_(t.x, t.y, "g" if bi(t.x, t.y) == 0 else ".")
	objetos = objs
	placas = []


## Árvores 3D (data/config.json → arvores_3d): das antigas matas ("T") escolhe algumas, espaçadas,
## por bioma; o bloco do tronco continua bloqueado. Modelo conforme o lugar (palmeira na areia/costa,
## mangue na beira da água, salgueiro no resto da Lagoa...).
func _escolher_arvores3d() -> void:
	arvores3d = []
	var cfg: Dictionary = GameData.cfg("arvores_3d", {})
	if not bool(cfg.get("ativo", true)):
		return
	var biomas: Dictionary = cfg.get("biomas", {})
	var ocupado := {}
	var cand: Array = []
	for y in H:
		for x in W:
			if terreno[y * W + x] == "T".unicode_at(0) and biomas.has(BIOMAS[bi(x, y)]):
				cand.append(Vector2i(x, y))
	# ordem pseudoaleatória fixa (o mapa é sempre o mesmo)
	cand.sort_custom(func(a, b): return ((a.x * 73856093) ^ (a.y * 19349663)) % 1000003 < ((b.x * 73856093) ^ (b.y * 19349663)) % 1000003)
	for t in cand:
		var bc: Dictionary = biomas[BIOMAS[bi(t.x, t.y)]]
		var esp := float(bc.get("espaco", 4.0))
		var r := int(ceil(esp))
		var livre := true
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if ocupado.has(t + Vector2i(dx, dy)) and Vector2(dx, dy).length() < esp:
					livre = false
		if not livre:
			continue
		ocupado[t] = true
		var h: int = ((t.x * 31 + t.y * 17) * 2654435761) & 0xffff
		arvores3d.append({"tile": t, "modelo": _modelo_arvore(t, bc, h), "rot": float(h % 360), "escala": 0.9 + float((h >> 4) % 5) * 0.05})


func _modelo_arvore(t: Vector2i, bc: Dictionary, h: int) -> String:
	var perto_agua := false
	var perto_mar := false
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var q := t + Vector2i(dx, dy)
			if q.x < 0 or q.y < 0 or q.x >= W or q.y >= H:
				continue
			if bi(q.x, q.y) == MAR:
				perto_mar = true
			elif ch(q.x, q.y) == "~" and absi(dx) <= 2 and absi(dy) <= 2:
				perto_agua = true
	if perto_mar and bc.has("costa"):
		return bc["costa"]
	if perto_agua and bc.has("agua"):
		return bc["agua"]
	var lista: Array = bc.get("modelos", [])
	return lista[h % lista.size()] if not lista.is_empty() else ""


func bi(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= W or y >= H:
		return MAR
	return bioma[y * W + x]


func por_(x: int, y: int, c: String) -> void:
	if x >= 0 and y >= 0 and x < W and y < H:
		terreno[y * W + x] = c.unicode_at(0)


func _hash(x: int, y: int) -> float:
	var h := (x * 73856093) ^ (y * 19349663) ^ (semente * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float(absi(h) % 10000) / 10000.0


func _ruido(seed_off: int, freq: float, oct := 3) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = semente + seed_off
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = oct
	return n


func gerar(p_cfg: Dictionary) -> void:
	cfg = p_cfg
	if String(cfg.get("desenho", "")) != "" and ResourceLoader.exists(String(cfg["desenho"])):
		_gerar_desenho()
		return
	semente = int(cfg.get("semente", 2026))
	W = int(cfg.get("tamanho", 256))
	H = W
	terreno.resize(W * H)
	bioma.resize(W * H)
	var c := Vector2(W / 2.0, H / 2.0)
	centro = Vector2i(c)
	r_cid = float(cfg.get("raio_cidade", 22))
	var r_anel := float(cfg.get("raio_anel", 0.3)) * W
	var r_ilha := float(cfg.get("raio_ilha", 0.47)) * W
	var angs: Dictionary = cfg.get("biomas", {})
	var lista_c: Array = []
	for bid in angs:
		var a := deg_to_rad(float(angs[bid]))
		var pc := c + Vector2(cos(a), sin(a)) * r_anel
		centros[bid] = Vector2i(pc)
		lista_c.append([BIOMAS.find(bid), pc])
	var n_elev := _ruido(1, 0.045)
	var n_warp := _ruido(2, 0.018, 2)
	var n_capim := _ruido(3, 0.08, 2)
	var n_ilha := _ruido(4, 0.025, 2)
	var n_mata := _ruido(5, 0.1, 2)

	for y in H:
		for x in W:
			var p := Vector2(x, y)
			var d := p.distance_to(c)
			var i := y * W + x
			var costa := r_ilha + n_ilha.get_noise_2d(x, y) * 12.0
			if d > costa:
				bioma[i] = MAR
				terreno[i] = "~".unicode_at(0)
				continue
			if d < r_cid:
				bioma[i] = 0
				terreno[i] = "g".unicode_at(0)
				continue
			var wp := p + Vector2(n_warp.get_noise_2d(x, y), n_warp.get_noise_2d(x + 777, y - 333)) * 16.0
			var melhor := 1
			var md := INF
			for bc in lista_c:
				var dd: float = wp.distance_to(bc[1])
				if dd < md:
					md = dd
					melhor = bc[0]
			bioma[i] = melhor
			var tc := _terreno_bioma(BIOMAS[melhor], x, y, n_elev.get_noise_2d(x, y), n_capim.get_noise_2d(x, y), n_mata.get_noise_2d(x, y))
			if d - r_cid < 4.0 and tc in "#~T\"":  # faixa livre logo depois da cerca da cidade
				tc = "."
			terreno[i] = tc.unicode_at(0)

	_limpar_fronteiras()
	_cidade()
	for bid in centros:
		_estrada_radial(bid)
	if bool(cfg.get("trilha_anel", true)):
		_trilha_anel(r_anel, angs)
	_cercar()
	_garantir_conexao()


func _terreno_bioma(b: String, x: int, y: int, e: float, g: float, m: float) -> String:
	var h := _hash(x, y)
	match b:
		"floresta":
			if e > 0.5: return "#"
			if e < -0.55: return "~"
			if m > 0.25 and h > 0.2: return "T"
			if g > 0.12: return "\""
			if h < 0.02: return "b"
			if h < 0.03: return "o"
		"vale":
			if e > 0.45: return "#"
			if m > 0.4 and h > 0.6: return "T"  # bosques esparsos de savana
			if g > 0.05: return "\""
			if h < 0.012: return "*"
			if h < 0.03: return "o"
			if h < 0.04: return "T"
		"lagoa":
			if e < -0.15: return "~"
			if e > 0.6: return "#"
			if m > 0.38 and h > 0.55: return "T"  # bosques de salgueiros, coqueiros e mangues
			if g > 0.25: return "\""
			if h < 0.015: return "T"
			if h < 0.03: return "o"
		"penhascos":
			if e > 0.3: return "#"
			if m > 0.35 and h > 0.5: return "T"  # bosques de pinheiros nevados
			if g > 0.25: return "\""
			if h < 0.02: return "o"
			if h < 0.03: return "*"
			if h < 0.038: return "T"
		"caldeira":
			if e < -0.35: return "~"
			if e > 0.45: return "#"
			if m > 0.4 and h > 0.55: return "T"  # árvores de brasa e troncos queimados
			if g > 0.3: return "\""
			if h < 0.02: return "o"
			if h < 0.032: return "*"
			if h < 0.038: return "T"
		"canion":
			if e > 0.25: return "#"
			if m > 0.42 and h > 0.6: return "T"  # baobás, cactos e árvores secas
			if g > 0.28: return "\""
			if h < 0.015: return "*"
			if h < 0.03: return "o"
			if h < 0.042: return "b"
	return "."


## Perto das divisas o chão fica aberto, para a cerca ficar visível e contínua.
func _limpar_fronteiras() -> void:
	var dist := PackedByteArray()
	dist.resize(W * H)
	dist.fill(255)
	var fila: Array[Vector2i] = []
	for y in H:
		for x in W:
			var b := bi(x, y)
			if b == MAR or b == 0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nb := bi(x + d.x, y + d.y)
				if nb != b and nb != MAR:
					dist[y * W + x] = 0
					fila.append(Vector2i(x, y))
					break
	var k := 0
	while k < fila.size():
		var t: Vector2i = fila[k]
		k += 1
		var dv := dist[t.y * W + t.x]
		if dv >= 3:
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t + d
			if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H:
				continue
			if dist[n.y * W + n.x] > dv + 1:
				dist[n.y * W + n.x] = dv + 1
				fila.append(n)
	for i in W * H:
		if dist[i] <= 2 and bioma[i] != MAR and bioma[i] != 0:
			var cc := char(terreno[i])
			if cc in "#~T*ob":
				terreno[i] = ".".unicode_at(0)


var _portao_so_cidade := false   # mapa desenhado: só se passa de um bioma a outro pela cidade


func _divisa(a: int, b: int) -> bool:
	return a != b and a != MAR and b != MAR


func _trilha(x: int, y: int) -> bool:
	var c := ch(x, y)
	return c == "," or (bi(x, y) == 0 and c == ".")


## Portão: a trilha toca a borda e os dois lados são caminháveis (abre a escada inteira das divisas em diagonal).
func _abre(ax: int, ay: int, bx: int, by: int) -> bool:
	if not (_trilha(ax, ay) or _trilha(bx, by)):
		return false
	return ANDAVEL.contains(ch(ax, ay)) and ANDAVEL.contains(ch(bx, by))


## Cerca em toda borda entre terrenos diferentes; portão onde a trilha atravessa a borda.
func _cercar() -> void:
	borda_v.resize(W * H)
	borda_h.resize(W * H)
	borda_v.fill(0)
	borda_h.fill(0)
	for y in H:
		for x in W:
			var b := bi(x, y)
			if x > 0 and _divisa(bi(x - 1, y), b):
				var pode := not _portao_so_cidade or bi(x - 1, y) == 0 or b == 0
				borda_v[y * W + x] = 2 if pode and _abre(x - 1, y, x, y) else 1
			if y > 0 and _divisa(bi(x, y - 1), b):
				var pode2 := not _portao_so_cidade or bi(x, y - 1) == 0 or b == 0
				borda_h[y * W + x] = 2 if pode2 and _abre(x, y - 1, x, y) else 1
	_derivar_portoes()


## Lista de portões (para onde levam) e pilares nos cantos onde um portão encontra a cerca.
func _derivar_portoes() -> void:
	portoes = []
	pilares = []
	for y in H:
		for x in W:
			var b := bi(x, y)
			if x > 0 and borda_v[y * W + x] == 2:
				var o := bi(x - 1, y)
				portoes.append({"tile": Vector2i(x if b > o else x - 1, y), "para": BIOMAS[mini(maxi(b, o), BIOMAS.size() - 1)]})
			if y > 0 and borda_h[y * W + x] == 2:
				var o2 := bi(x, y - 1)
				portoes.append({"tile": Vector2i(x, y if b > o2 else y - 1), "para": BIOMAS[mini(maxi(b, o2), BIOMAS.size() - 1)]})
	for y in range(1, H):
		for x in range(1, W):
			var m := mascara_canto(x, y)
			var g := mascara_canto(x, y, 2)
			if g != 0 and m != 0:
				# bioma do estandarte: o de índice maior em volta do canto
				var bb := maxi(maxi(_bi_ok(x - 1, y - 1), _bi_ok(x, y - 1)), maxi(_bi_ok(x - 1, y), _bi_ok(x, y)))
				pilares.append({"canto": Vector2i(x, y), "bioma": BIOMAS[bb]})


# =====================================================================
# Mapa editável (scenes/mapa/mundo.tscn): ler a cena em vez de gerar
# =====================================================================
const TERRENO_EDITOR := "#.,\"g~"
const OBJETOS_EDITOR := "To*b"


func carregar_cena(raiz: Node, p_cfg: Dictionary) -> void:
	cfg = p_cfg
	semente = int(cfg.get("semente", 2026))
	W = int(raiz.get("largura"))
	H = W
	r_cid = float(raiz.get("raio_cidade"))
	terreno.resize(W * H)
	terreno.fill("~".unicode_at(0))
	bioma.resize(W * H)
	bioma.fill(MAR)
	borda_v.resize(W * H)
	borda_v.fill(0)
	borda_h.resize(W * H)
	borda_h.fill(0)
	predios = []
	objetos = []
	npcs = []
	placas = []
	centros = {}
	var camada := func(nome: String) -> TileMapLayer: return raiz.get_node_or_null(nome) as TileMapLayer
	var tb: TileMapLayer = camada.call("Biomas")
	for c in tb.get_used_cells():
		if c.x >= 0 and c.y >= 0 and c.x < W and c.y < H:
			bioma[c.y * W + c.x] = tb.get_cell_atlas_coords(c).x
	var tt: TileMapLayer = camada.call("Terreno")
	for c in tt.get_used_cells():
		if c.x >= 0 and c.y >= 0 and c.x < W and c.y < H:
			terreno[c.y * W + c.x] = TERRENO_EDITOR.unicode_at(clampi(tt.get_cell_atlas_coords(c).x, 0, TERRENO_EDITOR.length() - 1))
	var to: TileMapLayer = camada.call("Objetos")
	for c in to.get_used_cells():
		if c.x >= 0 and c.y >= 0 and c.x < W and c.y < H:
			terreno[c.y * W + c.x] = OBJETOS_EDITOR.unicode_at(clampi(to.get_cell_atlas_coords(c).x, 0, OBJETOS_EDITOR.length() - 1))
	for par in [["CercasV", borda_v], ["CercasH", borda_h]]:
		var tc: TileMapLayer = camada.call(par[0])
		var arr: PackedByteArray = par[1]
		for c in tc.get_used_cells():
			if c.x >= 0 and c.y >= 0 and c.x < W and c.y < H:
				arr[c.y * W + c.x] = 2 if tc.get_cell_atlas_coords(c).x == 1 else 1
		if par[0] == "CercasV":
			borda_v = arr
		else:
			borda_h = arr
	# peças posicionadas à mão
	for n in _filhos(raiz, "Predios"):
		var t0: Vector2i = n.bloco()
		var w: int = n.larg
		var h: int = n.alt
		var porta := Vector2i(t0.x + w / 2, t0.y + h)
		predios.append({"tipo": n.tipo, "x0": t0.x, "y0": t0.y, "larg": w, "alt": h, "porta": porta})
		if n.tipo == "laboratorio":
			porta_lab = porta
		_bloquear_ret(t0.x, t0.y, w, h)
	for n in _filhos(raiz, "ObjetosCidade"):
		var t1: Vector2i = n.bloco()
		var o := {"tipo": n.tipo, "tile": t1, "bloqueia": n.bloqueia}
		if n.no_chao:
			o["chao"] = true
		if n.tipo == "marcador":
			marcador = t1
		objetos.append(o)
		if n.bloqueia:
			por_(t1.x, t1.y, "H")
	for n in _filhos(raiz, "NPCs"):
		var t2: Vector2i = n.bloco()
		npcs.append({"id": n.tipo, "tile": t2})
		por_(t2.x, t2.y, "H")
	for n in _filhos(raiz, "Placas"):
		var t3: Vector2i = n.bloco()
		placas.append({"tile": t3, "bioma": n.bioma})
		por_(t3.x, t3.y, "H")
	var pts := raiz.get_node_or_null("Pontos")
	if pts:
		var ini := pts.get_node_or_null("Inicio")
		if ini:
			inicio = _bloco_de((ini as Node2D).position)
		var ce := pts.get_node_or_null("Centro")
		if ce:
			centro = _bloco_de((ce as Node2D).position)
		var cs := pts.get_node_or_null("Centros")
		if cs:
			for m in cs.get_children():
				centros[String(m.name)] = _bloco_de((m as Node2D).position)
	# porto e ilhas (mapa desenhado): o cais de cada ilha marca a ilha inteira (terra ligada a ele)
	porto = Vector2i(-1, -1)
	if pts and pts.get_node_or_null("Porto"):
		porto = _bloco_de((pts.get_node("Porto") as Node2D).position)
	ilhas = []
	ilha_de.resize(W * H)
	ilha_de.fill(0)
	for m in _filhos(raiz, "Ilhas"):
		var cais := _bloco_de((m as Node2D).position)
		ilhas.append({"id": String(m.name), "nome": String(m.get_meta("nome", m.name)), "cais": cais})
		var k := ilhas.size()
		var fila: Array[Vector2i] = [cais]
		ilha_de[cais.y * W + cais.x] = k
		var q := 0
		while q < fila.size():
			var t: Vector2i = fila[q]
			q += 1
			for d in DIRS4:
				var n: Vector2i = t + d
				if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H:
					continue
				var j := n.y * W + n.x
				if ilha_de[j] == 0 and bioma[j] != MAR:
					ilha_de[j] = k
					fila.append(n)
	pontos_fauns = []
	for m in _filhos(raiz, "PontosFauns"):
		pontos_fauns.append({"pos": (m as Node2D).position, "raio": float(m.get("raio")), "maximo": int(m.get("maximo"))})
	_derivar_portoes()


## Pontos de aparição de Fauns selvagens (vazio = em qualquer lugar).
var pontos_fauns: Array = []   # {pos: Vector2 (pixels), raio, maximo}


func _filhos(raiz: Node, nome: String) -> Array:
	var n := raiz.get_node_or_null(nome)
	return n.get_children() if n else []


func _bloco_de(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / 64.0), floori(p.y / 64.0))


func _bi_ok(x: int, y: int) -> int:
	var b := bi(x, y)
	return 0 if b == MAR else b


func bv(x: int, y: int) -> int:
	if x <= 0 or y < 0 or x >= W or y >= H:
		return 0
	return borda_v[y * W + x]


func bh(x: int, y: int) -> int:
	if x < 0 or y <= 0 or x >= W or y >= H:
		return 0
	return borda_h[y * W + x]


## Conexões do canto superior esquerdo do bloco (x, y): N=1, L=2, S=4, O=8 (bordas com valor `tipo`).
func mascara_canto(x: int, y: int, tipo := 1) -> int:
	var m := 0
	if bv(x, y - 1) == tipo: m |= 1
	if bh(x, y) == tipo: m |= 2
	if bv(x, y) == tipo: m |= 4
	if bh(x - 1, y) == tipo: m |= 8
	return m


## Material da cerca de uma borda entre os blocos a e b.
func lados_borda_canto(x: int, y: int) -> Array:
	# os dois biomas de uma borda que chega neste canto (para escolher o material)
	for par in [[Vector2i(x - 1, y - 1), Vector2i(x, y - 1), bv(x, y - 1)], [Vector2i(x - 1, y), Vector2i(x, y), bv(x, y)],
			[Vector2i(x - 1, y - 1), Vector2i(x - 1, y), bh(x - 1, y)], [Vector2i(x, y - 1), Vector2i(x, y), bh(x, y)]]:
		if par[2] == 1:
			return [bi(par[0].x, par[0].y), bi(par[1].x, par[1].y)]
	return []


func pode_passar(de: Vector2i, para: Vector2i) -> bool:
	var d := para - de
	if d.x == 1: return bv(para.x, para.y) != 1
	if d.x == -1: return bv(de.x, de.y) != 1
	if d.y == 1: return bh(para.x, para.y) != 1
	if d.y == -1: return bh(de.x, de.y) != 1
	return true


func _bloquear_ret(x0: int, y0: int, w: int, h: int) -> void:
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			por_(x, y, "H")


func _chao_ret(x0: int, y0: int, w: int, h: int) -> void:
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			if bi(x, y) == 0 and ch(x, y) == "g":
				por_(x, y, ".")


func _disco(cx: int, cy: int, r: float, c: String) -> void:
	for y in range(cy - ceili(r), cy + ceili(r) + 1):
		for x in range(cx - ceili(r), cx + ceili(r) + 1):
			if Vector2(x - cx, y - cy).length() <= r:
				por_(x, y, c)


func _predio(tipo: String, cx: int, base_y: int, w: int, h: int) -> Vector2i:
	var x0 := cx - w / 2
	var y0 := base_y - h + 1
	if _so_na_cidade:
		for y in range(y0 - 1, y0 + h + 2):
			for x in range(x0 - 1, x0 + w + 1):
				if bi(x, y) != 0:
					return Vector2i(cx, base_y + 1)   # não cabe (mar ou outro bioma): fica sem
	_bloquear_ret(x0, y0, w, h)
	var porta := Vector2i(cx, base_y + 1)
	predios.append({"tipo": tipo, "x0": x0, "y0": y0, "larg": w, "alt": h, "porta": porta})
	return porta


func _caminho(de: Vector2i, para: Vector2i) -> void:
	# caminho de terra em L, 2 blocos de largura, só sobre o gramado
	var x := de.x
	var y := de.y
	while y != para.y:
		_chao_ret(x - 1, y, 2, 1)
		y += signi(para.y - y)
	while x != para.x:
		_chao_ret(x, y - 1, 1, 2)
		x += signi(para.x - x)


func _obj(tipo: String, t: Vector2i, bloqueia := true) -> void:
	objetos.append({"tipo": tipo, "tile": t, "bloqueia": bloqueia})
	if bloqueia:
		por_(t.x, t.y, "H")


func _cidade() -> void:
	var c := centro
	_disco(c.x, c.y, 7.4, ".")
	# praça: fonte, marcador de retorno, totem, bancos, floreiras, postes e lixeiras
	predios.append({"tipo": "fonte", "x0": c.x - 1, "y0": c.y - 1, "larg": 3, "alt": 2, "porta": c})
	_bloquear_ret(c.x - 1, c.y - 1, 3, 2)
	marcador = c + Vector2i(0, 3)
	objetos.append({"tipo": "marcador", "tile": marcador, "bloqueia": false, "chao": true})
	inicio = marcador + Vector2i(0, 1)
	_obj("totem", c + Vector2i(3, 2))
	for p in [Vector2i(-4, -3), Vector2i(4, -3)]:
		_obj("banco", c + p)
	for p in [Vector2i(-4, 3), Vector2i(4, 4)]:
		_obj("floreira", c + p)
	for p in [Vector2i(-6, -2), Vector2i(6, -2), Vector2i(-6, 3), Vector2i(6, 3), Vector2i(-2, -6), Vector2i(2, -6)]:
		_obj("poste", c + p)
	for p in [Vector2i(-5, -3), Vector2i(5, -3)]:
		_obj("lixeira", c + p)
	# prédios nos vãos entre as seis estradas
	porta_lab = _predio("laboratorio", c.x, c.y - 11, 7, 3)
	_caminho(porta_lab, c + Vector2i(0, -6))
	var p_arena := _predio("arena", c.x + 12, c.y - 6, 7, 3)
	_caminho(p_arena, c + Vector2i(5, -3))
	_obj("bicicletario", p_arena + Vector2i(-5, 0))
	var p_loja := _predio("loja_cartas", c.x + 12, c.y + 7, 5, 3)
	_caminho(p_loja + Vector2i(0, 0), c + Vector2i(6, 6))
	var p_trocas := _predio("casa_trocas", c.x - 12, c.y + 7, 5, 2)
	_caminho(p_trocas, c + Vector2i(-6, 6))
	# casas em tamanho de casa (5×3 blocos), proporcionais às lojas
	var casas := [["casa_terracota", Vector2i(-5, 13)], ["casa_azul", Vector2i(5, 13)], ["casa_turquesa", Vector2i(0, 19)],
		["casa_ameixa", Vector2i(-12, -5)], ["casa_verde_folha", Vector2i(-15, -11)]]
	for cs in casas:
		var o: Vector2i = cs[1]
		_predio(cs[0], c.x + o.x, c.y + o.y, 5, 3)
	npcs.append({"id": "loja", "tile": p_loja + Vector2i(2, 1)})
	npcs.append({"id": "arena", "tile": p_arena + Vector2i(2, 1)})
	npcs.append({"id": "trocas", "tile": p_trocas + Vector2i(-2, 1)})
	# jardim da Jardineira ao lado do laboratório
	var jd := c + Vector2i(-7, -14)
	for k in 3:
		_obj("cerca_viva", jd + Vector2i(k * 2 - 2, -2))
	for k in 5:
		_obj(["lirios", "campanulas", "margaridas"][k % 3], jd + Vector2i(k - 2, 0), false)
	npcs.append({"id": "jardineira", "tile": jd + Vector2i(0, 2)})
	# exploradora na saída para a Caldeira
	var ang := deg_to_rad(float(cfg.get("biomas", {}).get("caldeira", -55)))
	var pe := Vector2(c) + Vector2(cos(ang), sin(ang)) * (r_cid - 4) + Vector2(cos(ang), sin(ang)).orthogonal() * 3.0
	npcs.append({"id": "exploradora", "tile": Vector2i(pe.round())})
	for n in npcs:
		por_(n["tile"].x, n["tile"].y, "H")
	# flores e arbustos soltos no gramado
	for y in range(c.y - int(r_cid), c.y + int(r_cid)):
		for x in range(c.x - int(r_cid), c.x + int(r_cid)):
			if ch(x, y) != "g" or bi(x, y) != 0:
				continue
			var h := _hash(x, y)
			var dc := Vector2(x - c.x, y - c.y).length()
			if h < 0.025:
				objetos.append({"tipo": ["margaridas", "campanulas", "lirios"][int(h * 1000) % 3], "tile": Vector2i(x, y), "bloqueia": false})
			elif h < 0.034 and dc > 9 and _livre_em_volta(x, y):
				_obj("arvore_cidade_%d" % (int(h * 10000) % 2), Vector2i(x, y))  # ipês e cerejeiras
			elif h < 0.045 and dc > 9:
				_obj("arbusto_redondo" if h < 0.04 else "arbusto_alto", Vector2i(x, y))


## Árvore da cidade só onde há gramado em volta (não encosta em prédio nem caminho).
func _livre_em_volta(x: int, y: int) -> bool:
	for dy in range(-2, 2):
		for dx in range(-1, 2):
			if ch(x + dx, y + dy) != "g":
				return false
	return true


func _carimbar_trilha(t: Vector2i, para_bid: String) -> void:
	for dx in [0, 1]:
		for dy in [0, 1]:
			var x: int = t.x + dx
			var y: int = t.y + dy
			var cc := ch(x, y)
			var bb := bi(x, y)
			if bb == MAR or cc == "H":
				continue
			if bb == 0:
				if cc == "g":
					por_(x, y, ".")
				continue
			por_(x, y, ",")


func _tracar(pts: Array, bid: String) -> void:
	for k in range(pts.size() - 1):
		var a: Vector2 = pts[k]
		var b: Vector2 = pts[k + 1]
		var passos := int(a.distance_to(b) * 1.5)
		for s in passos + 1:
			var p := a.lerp(b, float(s) / maxi(1, passos))
			_carimbar_trilha(Vector2i(roundi(p.x), roundi(p.y)), bid)


func _estrada_radial(bid: String) -> void:
	var de := Vector2(centro)
	var para := Vector2(centros[bid])
	var dirv := (para - de).normalized()
	var perp := dirv.orthogonal()
	var pts: Array = [de + dirv * 7.0, de + dirv * (r_cid + 6.0)]
	var n := 4
	for k in range(1, n):
		var t := float(k) / n
		var base := (de + dirv * (r_cid + 6.0)).lerp(para, t)
		pts.append(base + perp * (_hash(k * 31, int(para.x)) - 0.5) * 16.0)
	pts.append(para)
	_tracar(pts, bid)
	# placa na saída da cidade
	var ps := de + dirv * (r_cid - 2.0) + perp * 2.5
	var pt := Vector2i(ps.round())
	if bi(pt.x, pt.y) == 0 and ch(pt.x, pt.y) in "g.":
		por_(pt.x, pt.y, "H")
		placas.append({"tile": pt, "bioma": bid})


## Trilha que dá a volta passando entre biomas vizinhos (portões nas divisas).
func _trilha_anel(r_anel: float, angs: Dictionary) -> void:
	var lista: Array = []
	for bid in angs:
		lista.append([float(angs[bid]), bid])
	lista.sort_custom(func(a, b): return a[0] < b[0])
	var c := Vector2(centro)
	for k in lista.size():
		var a0: float = lista[k][0]
		var a1: float = lista[(k + 1) % lista.size()][0]
		if a1 <= a0:
			a1 += 360.0
		var pts: Array = []
		var passos := 8
		for s in passos + 1:
			var a := deg_to_rad(lerpf(a0, a1, float(s) / passos))
			var r := r_anel + sin(float(s) / passos * PI) * 6.0 + (_hash(k, s) - 0.5) * 6.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		_tracar(pts, lista[k][1])


func _garantir_conexao() -> void:
	var vis := PackedByteArray()
	vis.resize(W * H)
	var fila: Array[Vector2i] = [inicio]
	vis[inicio.y * W + inicio.x] = 1
	for il in ilhas:   # ilhas: chega-se de barco, então o cais também é ponto de partida
		var c: Vector2i = il.get("cais", Vector2i(-1, -1))
		if c.x >= 0:
			vis[c.y * W + c.x] = 1
			fila.append(c)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var k := 0
	while k < fila.size():
		var t: Vector2i = fila[k]
		k += 1
		for d in dirs:
			var n: Vector2i = t + d
			if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H:
				continue
			var i := n.y * W + n.x
			if vis[i] == 0 and ANDAVEL.contains(char(terreno[i])) and pode_passar(t, n):
				vis[i] = 1
				fila.append(n)
	for i in W * H:
		if vis[i] == 0 and ANDAVEL.contains(char(terreno[i])):
			terreno[i] = ("H" if bioma[i] == 0 else "#").unicode_at(0)


# =====================================================================
# Mapa desenhado (data/mapa_desenho.png, feito por tools/mapa_do_desenho.py)
# Classes: 0 cidade, 1 floresta, 2 vale, 3 lagoa, 4 penhascos, 5 caldeira, 6 canion,
#          7 mar, 8 rio/lago, 9 areia, 10 rocha. Só se passa de um bioma a outro pela cidade.
# =====================================================================
const DIRS4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


func _gerar_desenho() -> void:
	var tex: Texture2D = load(String(cfg["desenho"]))
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	var pontos: Dictionary = {}
	var pj := String(cfg.get("desenho_pontos", ""))
	if pj != "" and FileAccess.file_exists(pj):
		pontos = JSON.parse_string(FileAccess.get_file_as_string(pj))
	W = img.get_width()
	H = img.get_height()
	terreno.resize(W * H)
	bioma.resize(W * H)
	ilha_de.resize(W * H)
	ilha_de.fill(0)
	var cls := PackedByteArray()
	cls.resize(W * H)
	for y in H:
		for x in W:
			cls[y * W + x] = int(round(img.get_pixel(x, y).r * 255.0))
	var n_elev := _ruido(1, 0.045)
	var n_capim := _ruido(3, 0.08, 2)
	var n_mata := _ruido(5, 0.1, 2)
	# cidade: centro da mancha branca; disco do tamanho da praça (config raio_cidade)
	var soma := Vector2.ZERO
	var nc := 0
	for i in W * H:
		if cls[i] == 0:
			soma += Vector2(i % W, i / W)
			nc += 1
	centro = Vector2i((soma / maxf(1, nc)).round())
	r_cid = float(cfg.get("raio_cidade_desenho", 17))
	for y in H:
		for x in W:
			var i := y * W + x
			var k := cls[i]
			if Vector2(x, y).distance_to(Vector2(centro)) < r_cid:
				k = 0
			match k:
				0:
					bioma[i] = 0
					terreno[i] = "g".unicode_at(0)
				7:
					bioma[i] = MAR
					terreno[i] = "~".unicode_at(0)
				8:
					bioma[i] = 255   # decide depois (bioma da margem)
					terreno[i] = "~".unicode_at(0)
				9:
					bioma[i] = 3
					terreno[i] = ".".unicode_at(0)
				10:
					bioma[i] = 3
					terreno[i] = "#".unicode_at(0)
				_:
					bioma[i] = k
					var tc := _terreno_bioma(BIOMAS[k], x, y, n_elev.get_noise_2d(x, y), n_capim.get_noise_2d(x, y), n_mata.get_noise_2d(x, y))
					if tc == "~":
						tc = "."   # lagos e rios só onde o desenho tem
					terreno[i] = tc.unicode_at(0)
	_bioma_dos_rios()
	# as ilhas da lagoa não encostam no continente: canal de mar de 2 blocos entre elas
	var perto := PackedByteArray()
	perto.resize(W * H)
	for i in W * H:
		if bioma[i] != MAR and bioma[i] != 3:
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var x := i % W + dx
					var y := i / W + dy
					if x >= 0 and y >= 0 and x < W and y < H:
						perto[y * W + x] = 1
	for i in W * H:
		if bioma[i] == 3 and perto[i] == 1:
			bioma[i] = MAR
			terreno[i] = "~".unicode_at(0)
	_achar_ilhas(pontos)
	# centros: miolo da maior mancha de cada bioma no continente (lagoa: a ilha grande)
	for k in range(1, 7):
		var sm := Vector2.ZERO
		var nn := 0
		for i in W * H:
			if bioma[i] == k and (ilha_de[i] == 0 or k == 3) and char(terreno[i]) != "~":
				if k == 3 and ilha_de[i] != _ilha_id("lagoa"):
					continue
				sm += Vector2(i % W, i / W)
				nn += 1
		if nn > 0:
			centros[BIOMAS[k]] = _mais_perto_do_bioma(Vector2i((sm / nn).round()), k)
	var angs := {}
	for bid in centros:
		angs[bid] = rad_to_deg((Vector2(centros[bid]) - Vector2(centro)).angle())
	cfg = cfg.duplicate()
	cfg["biomas"] = angs
	_limpar_fronteiras()
	_so_na_cidade = true
	_cidade()
	_so_na_cidade = false
	for bid in centros:
		if bid != "lagoa":
			_estrada_bfs(bid)
	_porto(pontos)
	_portao_so_cidade = true
	_cercar()
	_garantir_conexao()


## Rio/lago desenhado fica com o bioma da margem (o mais perto).
func _bioma_dos_rios() -> void:
	var fila: Array[Vector2i] = []
	for i in W * H:
		if bioma[i] != 255 and bioma[i] != MAR:
			fila.append(Vector2i(i % W, i / W))
	var k := 0
	while k < fila.size():
		var t: Vector2i = fila[k]
		k += 1
		var b: int = bioma[t.y * W + t.x]
		for d in DIRS4:
			var n: Vector2i = t + d
			if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H:
				continue
			if bioma[n.y * W + n.x] == 255:
				bioma[n.y * W + n.x] = b if b != 0 else 1
				fila.append(n)
	for i in W * H:
		if bioma[i] == 255:
			bioma[i] = MAR


## Ilhas: terra que não se liga ao continente (cidade) a pé. Nomes pelos pontos do desenho.
func _achar_ilhas(pontos: Dictionary) -> void:
	var comp := PackedInt32Array()
	comp.resize(W * H)
	comp.fill(-1)
	var tam: Array = []
	var cid := 0
	for i in W * H:
		if bioma[i] == MAR or comp[i] >= 0:
			continue
		var fila: Array[Vector2i] = [Vector2i(i % W, i / W)]
		comp[i] = cid
		var k := 0
		while k < fila.size():
			var t: Vector2i = fila[k]
			k += 1
			for d in DIRS4:
				var n: Vector2i = t + d
				if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H:
					continue
				var j := n.y * W + n.x
				if bioma[j] != MAR and comp[j] < 0:
					comp[j] = cid
					fila.append(n)
		tam.append(fila.size())
		cid += 1
	var cont := comp[centro.y * W + centro.x]
	var nomes: Dictionary = pontos.get("nomes", {})
	var rotulo := {"lagoa": "Ilha da Lagoa", "domini": "Ilha Domini", "ilhota": "Ilhota"}
	ilhas = []
	for id in nomes:
		var p := Vector2i(int(nomes[id][0]), int(nomes[id][1]))
		# componente de terra (que não seja só rocha) mais perto do ponto do nome
		var melhor := -1
		var md := INF
		for r in range(0, 14):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var q := p + Vector2i(dx, dy)
					if q.x < 0 or q.y < 0 or q.x >= W or q.y >= H:
						continue
					var c := comp[q.y * W + q.x]
					if c < 0 or c == cont or tam[c] < 20:
						continue
					var dd := Vector2(q - p).length()
					if dd < md:
						md = dd
						melhor = c
			if melhor >= 0:
				break
		if melhor < 0:
			continue
		ilhas.append({"id": id, "nome": rotulo.get(id, id), "comp": melhor})
		for i in W * H:
			if comp[i] == melhor:
				ilha_de[i] = ilhas.size()
	# rochas soltas e terra que sobrou fora do continente: só cenário
	for i in W * H:
		if bioma[i] != MAR and comp[i] != cont and ilha_de[i] == 0:
			terreno[i] = "#".unicode_at(0)


func _mar_em_volta(t: Vector2i, r: int) -> int:
	var n := 0
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if bi(t.x + dx, t.y + dy) == MAR:
				n += 1
	return n


func _ilha_id(id: String) -> int:
	for k in ilhas.size():
		if ilhas[k]["id"] == id:
			return k + 1
	return -1


func ilha_em(t: Vector2i) -> Dictionary:
	if t.x < 0 or t.y < 0 or t.x >= W or t.y >= H or ilha_de.is_empty():
		return {}
	var k := ilha_de[t.y * W + t.x]
	return ilhas[k - 1] if k > 0 else {}


func _mais_perto_do_bioma(p: Vector2i, k: int) -> Vector2i:
	for r in range(0, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := p + Vector2i(dx, dy)
				if q.x >= 0 and q.y >= 0 and q.x < W and q.y < H and bioma[q.y * W + q.x] == k and ANDAVEL.contains(ch(q.x, q.y)):
					return q
	return p


## Estrada da cidade até o miolo do bioma, sem sair da cidade nem do bioma e sem cruzar água.
## Caminho mais curto de verdade (custo 10 reto / 14 diagonal) e depois suavizado.
func _estrada_bfs(bid: String) -> void:
	var k := BIOMAS.find(bid)
	var alvo: Vector2i = centros[bid]
	var dist := {centro: 0}
	var prev := {centro: centro}
	var baldes := {0: [centro]}
	var custo := 0
	var achou := false
	var vizinhos := [[Vector2i(1, 0), 10], [Vector2i(-1, 0), 10], [Vector2i(0, 1), 10], [Vector2i(0, -1), 10],
		[Vector2i(1, 1), 14], [Vector2i(-1, 1), 14], [Vector2i(1, -1), 14], [Vector2i(-1, -1), 14]]
	var max_custo := W * 40
	while custo < max_custo and not achou:
		if not baldes.has(custo):
			custo += 1
			continue
		var lista: Array = baldes[custo]
		baldes.erase(custo)
		for t in lista:
			if dist.get(t, 1 << 30) < custo:
				continue
			if t == alvo:
				achou = true
				break
			for v in vizinhos:
				var n: Vector2i = t + v[0]
				if n.x < 1 or n.y < 1 or n.x >= W - 1 or n.y >= H - 1:
					continue
				var b := bi(n.x, n.y)
				if (b != 0 and b != k) or ch(n.x, n.y) == "~" or ilha_de[n.y * W + n.x] != 0:
					continue
				# longe da borda com outro bioma (a estrada não corre colada na cerca)
				var c2: int = custo + v[1] + (6 if _perto_de_outro(n, k) else 0)
				if c2 < dist.get(n, 1 << 30):
					dist[n] = c2
					prev[n] = t
					if not baldes.has(c2):
						baldes[c2] = []
					baldes[c2].append(n)
		custo += 1
	if not achou:
		push_warning("estrada: %s não alcançado pela cidade" % bid)
		return
	var cam: Array = []
	var t2 := alvo
	while t2 != centro:
		cam.append(Vector2(t2))
		t2 = prev[t2]
	cam.append(Vector2(centro))
	cam.reverse()
	var pts: Array = []
	for i in range(0, cam.size(), 5):
		if Vector2(cam[i]).distance_to(Vector2(centro)) >= 7.0:
			pts.append(cam[i])
	pts.append(cam[-1])
	if pts.size() >= 2:
		_tracar(pts, bid)


func _perto_de_outro(t: Vector2i, k: int) -> bool:
	for dy in range(-3, 4, 3):
		for dx in range(-3, 4, 3):
			var b := bi(t.x + dx, t.y + dy)
			if b != k and b != 0:
				return true
	return false


## Porto: píer de 2 blocos da borda da cidade até o ponto do desenho. Cais das ilhas: terra da ilha
## mais perto do ponto marcado (Domini) ou do porto.
func _porto(pontos: Dictionary) -> void:
	if not pontos.has("porto"):
		return
	var alvo := Vector2i(int(pontos["porto"][0]), int(pontos["porto"][1]))
	var dir := (Vector2(alvo) - Vector2(centro)).normalized()
	var ini := Vector2(centro) + dir * (r_cid - 3.0)
	var fim := Vector2(centro) + dir * maxf(r_cid + 7.0, Vector2(alvo).distance_to(Vector2(centro)) + 3.0)
	var passos := int(ini.distance_to(fim) * 2.0)
	var perp := dir.orthogonal()
	for s in passos + 1:
		var p := ini.lerp(fim, float(s) / maxi(1, passos))
		for o in [-0.5, 0.5]:
			var t := Vector2i((p + perp * o).round())
			if t.x < 0 or t.y < 0 or t.x >= W or t.y >= H:
				continue
			var i := t.y * W + t.x
			bioma[i] = 0
			terreno[i] = ".".unicode_at(0)
	porto = Vector2i(fim.round())
	if bioma[porto.y * W + porto.x] != 0:
		porto = Vector2i((fim - dir).round())
	objetos.append({"tipo": "cais", "tile": porto, "bloqueia": false, "chao": true})
	for il in ilhas:
		var ref := Vector2(porto)
		if il["id"] == "domini" and pontos.has("cais_domini"):
			ref = Vector2(int(pontos["cais_domini"][0]), int(pontos["cais_domini"][1]))
		var melhor := Vector2i(-1, -1)
		var md := INF
		var kk := _ilha_id(il["id"])
		for i in W * H:
			if ilha_de[i] != kk or not ANDAVEL.contains(char(terreno[i])):
				continue
			var t2 := Vector2i(i % W, i / W)
			# na costa: algum vizinho é mar
			var costa := false
			for d in DIRS4:
				if bi(t2.x + d.x, t2.y + d.y) == MAR:
					costa = true
			if not costa:
				continue
			# o barco (4 blocos) precisa de água aberta em volta, longe do píer do porto
			if _mar_em_volta(t2, 3) < 26 or Vector2(t2).distance_to(Vector2(porto)) < 11.0:
				continue
			var dd := Vector2(t2).distance_to(ref)
			if dd < md:
				md = dd
				melhor = t2
		il["cais"] = melhor
		if melhor.x >= 0:
			objetos.append({"tipo": "cais", "tile": melhor, "bloqueia": false, "chao": true})
			# trilha do cais até o miolo da ilha da Lagoa
			if il["id"] == "lagoa" and centros.has("lagoa"):
				_tracar([Vector2(melhor), Vector2(centros["lagoa"])], "lagoa")
