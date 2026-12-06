extends Node
## Carrega as fichas (data/*.json) e registra os controles da demo.

var fauns: Dictionary = {}
var biomas: Dictionary = {}
var exploradores: Dictionary = {}
var config: Dictionary = {}
var mundo: Dictionary = {}

const ELEMENTOS := {
	"raio": {"nome": "Raio", "icone": "res://assets/elementos/raio.png", "cor": Color("f2c230")},
	"agua": {"nome": "Água", "icone": "res://assets/elementos/agua.png", "cor": Color("3fa9f5")},
	"ar": {"nome": "Ar", "icone": "res://assets/elementos/ar.png", "cor": Color("a9dcff")},
	"folha": {"nome": "Folha", "icone": "res://assets/elementos/folha.png", "cor": Color("5cc93a")},
	"terra": {"nome": "Terra", "icone": "res://assets/elementos/terra.png", "cor": Color("d98a3a")},
	"fogo": {"nome": "Fogo", "icone": "res://assets/elementos/fogo.png", "cor": Color("ff5a2a")},
}
const INICIAIS := ["hanabum", "ponchetos", "bullmor", "forjagro", "piglek", "cotilim"]


func _ready() -> void:
	recarregar()
	_registrar_controles()


func recarregar() -> void:
	fauns = _ler("res://data/fauns.json")
	fauns.erase("_nota")
	biomas = _ler("res://data/biomas.json")
	exploradores = _ler("res://data/exploradores.json")
	config = _ler("res://data/config.json")
	mundo = _ler("res://data/mundo.json")
	_fichas_chefes()


## Cada chefe de bioma vira uma ficha "chefe_<bioma>" (atributos do Faun-base, nome e arte do chefe),
## para poder ser capturado, catalogado na Faunpedia e guardado na Pasta.
func _fichas_chefes() -> void:
	var chefes: Dictionary = config.get("demo", {}).get("chefes", {})
	for bid in chefes:
		var dc: Dictionary = chefes[bid]
		if not fauns.has(dc.get("base", "")):
			continue
		var f: Dictionary = (fauns[dc["base"]] as Dictionary).duplicate(true)
		f["nome"] = dc["nome"]
		f["arte"] = dc["arte"]
		f["olha"] = dc.get("olha", "esquerda")
		f["carta"] = ""
		f["chefe"] = true
		f["base"] = dc["base"]
		f["descricao"] = "Chefe de %s." % biomas.get(bid, {}).get("nome", bid)
		for k in ["estagios", "supremo_artes", "temporal_arte"]:
			f.erase(k)
		fauns["chefe_" + bid] = f


func _ler(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Não foi possível abrir " + path)
		return {}
	var d = JSON.parse_string(f.get_as_text())
	if d == null:
		push_error("JSON inválido em " + path)
		return {}
	return d


func cfg(chave: String, padrao = null):
	return config.get(chave, padrao)


func elemento(id: String) -> Dictionary:
	return ELEMENTOS.get(id, {"nome": id, "icone": "", "cor": Color.WHITE})


func tex(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path)


func faun(id: String) -> Dictionary:
	return fauns.get(id, {})


## Altura de exibição de um Faun: base da cena × porte da espécie × escala do estágio.
## "max_alt" limita os estágios grandes para que sempre caibam na cena.
func altura_faun(id: String, base: float, estagio: String = "", max_alt: float = INF) -> float:
	var f: Dictionary = faun(id)
	var est := estagio if estagio != "" else String(f.get("estagio", "Bebê"))
	var esc: float = float(cfg("escala_estagio", {}).get(est, 1.0))
	return minf(base * float(f.get("porte", 1.0)) * esc, max_alt)


## Arte da forma Suprema. Se o Faun tiver mais de uma (ex.: Hanabum), sorteia com chances iguais.
func arte_suprema(id: String, rng: RandomNumberGenerator = null) -> String:
	var lista: Array = faun(id).get("supremo_artes", [])
	if lista.is_empty():
		return ""
	if rng == null:
		return lista[randi() % lista.size()]
	return lista[rng.randi_range(0, lista.size() - 1)]


## A ilustração (da espécie ou do estágio) está virada para a esquerda?
func olha_esquerda(id: String, estagio: String = "") -> bool:
	var f: Dictionary = faun(id)
	var o: String = f.get("olha", "frente")
	for s in f.get("estagios", []):
		if s["estagio"] == estagio:
			o = s.get("olha", o)
	return o == "esquerda"


func bioma(id: String) -> Dictionary:
	return biomas.get(id, {})


## Escolhe o selvagem do encontro conforme o bioma (Nimbaru com chance configurável no Vale).
func sortear_selvagem(bioma_id: String, rng: RandomNumberGenerator = null) -> String:
	var forcado: String = cfg("forcar_selvagem", "")
	if forcado != "" and fauns.has(forcado):
		return forcado
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var lista: Array = (bioma(bioma_id)["selvagens"] as Array).duplicate()
	if lista.has("nimbaru"):
		lista.erase("nimbaru")
		if rng.randf() < float(cfg("nimbaru_chance_vale", 0.4)):
			return "nimbaru"
	return lista[rng.randi_range(0, lista.size() - 1)]


func _registrar_controles() -> void:
	# Controles da demo (projeto novo): setas/WASD, E interage, Enter confirma, Esc volta.
	_acao("mover_cima", [KEY_UP, KEY_W])
	_acao("mover_baixo", [KEY_DOWN, KEY_S])
	_acao("mover_esq", [KEY_LEFT, KEY_A])
	_acao("mover_dir", [KEY_RIGHT, KEY_D])
	_acao("interagir", [KEY_E])
	_acao("confirmar", [KEY_ENTER, KEY_KP_ENTER])
	_acao("voltar", [KEY_ESCAPE, KEY_BACK])
	_acao("faunpedia", [KEY_F, KEY_TAB])
	_acao("mochila", [KEY_I, KEY_B])
	_acao("lancar_carta", [KEY_C])
	_acao("historico", [KEY_H])
	_acao("mapa_missoes", [KEY_M])
	# batalha no mapa
	_acao("atacar", [KEY_J])
	_acao("aparar", [KEY_SHIFT, KEY_P])
	_acao("esquivar", [KEY_K, KEY_SPACE])
	_acao("hab_1", [KEY_1, KEY_U])
	_acao("hab_2", [KEY_2, KEY_I])
	_acao("hab_3", [KEY_3, KEY_O])
	_acao("especial", [KEY_Q, KEY_L])
	_acao("itens", [KEY_R])
	_acao("fugir", [KEY_X])


func _acao(nome: String, teclas: Array) -> void:
	if not InputMap.has_action(nome):
		InputMap.add_action(nome)
	for k in teclas:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(nome, ev)
