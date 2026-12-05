class_name Relevo
extends RefCounted
## Relevo 2,5D do mundo aberto (Terrain3D). Gerado por tools/gerar_relevo.py e importado por
## tools/relevo_importar.gd. Aqui fica o que a LÓGICA do jogo precisa:
##  - altura por bloco (para posicionar personagens/objetos e mirar);
##  - o terreno por bloco já ajustado (íngreme = "#", água/lava/rio = "~", mata densa = "T");
##  - água (nível por bloco), cachoeiras, pontes e passagens entre biomas.
## Sem cercas: os biomas são separados por cristas de montanha e só se entra pelas passagens
## (as estradas), marcadas com pilares.

const ARQ := "res://terreno3d/relevo.json"

var W := 256
var alturas := PackedFloat32Array()
var agua := {}            # Vector2i -> [nivel, tipo (1 água, 2 lava, 3 rio)]
var cachoeiras: Array = []
var pontes: Array = []      # [x, y, nível da água, altura do tabuleiro]
var tabuleiro := {}        # Vector2i -> altura do tabuleiro da ponte (o jogador anda por cima)
var passagens: Array = []
var vulcao := Vector2.ZERO


static var desligado := false  # tools/relevo_dump.gd liga para exportar o mapa 2D original


static func disponivel() -> bool:
	return not desligado and bool(GameData.cfg("terreno3d", true)) and ClassDB.class_exists("Terrain3D") and FileAccess.file_exists(ARQ) \
		and DirAccess.dir_exists_absolute("res://terreno3d/dados")


## Lê o relevo e aplica no mapa: terreno ajustado e sem cercas (o relevo separa os biomas).
static func aplicar(g: WorldGen) -> Relevo:
	var r := Relevo.new()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ARQ))
	r.W = int(d["W"])
	r.alturas = Marshalls.base64_to_raw(d["alturas"]).to_float32_array()
	var novo := Marshalls.base64_to_raw(d["terreno"])
	if novo.size() == g.terreno.size():
		g.terreno = novo
	for a in d["agua"]:
		r.agua[Vector2i(int(a[0]), int(a[1]))] = [float(a[2]), int(a[3])]
	r.cachoeiras = d.get("cachoeiras", [])
	r.pontes = d.get("pontes", [])
	for pp in r.pontes:
		if pp.size() > 3:
			r.tabuleiro[Vector2i(int(pp[0]), int(pp[1]))] = float(pp[3])
	r.passagens = d.get("passagens", [])
	var v: Array = d.get("vulcao", [0, 0])
	r.vulcao = Vector2(v[0], v[1])
	g.borda_v.fill(0)
	g.borda_h.fill(0)
	g.pilares = []
	return r


## Altura (em blocos) num ponto do mundo em blocos (bilinear entre os vértices dos blocos).
func altura(x: float, z: float) -> float:
	# alturas[t] é o centro do bloco t (coordenada t + 0,5)
	x = clampf(x - 0.5, 0.0, W - 1.001)
	z = clampf(z - 0.5, 0.0, W - 1.001)
	var x0 := int(x)
	var z0 := int(z)
	var fx := x - x0
	var fz := z - z0
	var a := alturas[z0 * W + x0]
	var b := alturas[z0 * W + x0 + 1]
	var c := alturas[(z0 + 1) * W + x0]
	var e := alturas[(z0 + 1) * W + x0 + 1]
	return lerpf(lerpf(a, b, fx), lerpf(c, e, fx), fz)


func altura_bloco(x: int, y: int) -> float:
	if x < 0 or y < 0 or x >= W or y >= W:
		return -1.0
	return alturas[y * W + x]


func nivel_agua(t: Vector2i) -> float:
	return float(agua[t][0]) if agua.has(t) else -INF
