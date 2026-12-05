class_name FaunSprites
## Folhas de sprites dos Fauns (data/sprites_fauns.json, geradas por tools/prep_sprites_fauns.py):
## caminhada/voo em 8 direções, pairar parado, golpes (basico, hab_0..2, especial, esquiva) e reações
## (alegre, dano, derrota). Sem folha para aquele Faun/forma, o jogo usa a ilustração de sempre.

static var _dados: Dictionary = {}
const ARQ := "res://data/sprites_fauns.json"


static func dados() -> Dictionary:
	if _dados.is_empty() and FileAccess.file_exists(ARQ):
		var d = JSON.parse_string(FileAccess.get_file_as_string(ARQ))
		_dados = d if d is Dictionary else {"_vazio": true}
	return _dados


## Entrada do Faun na forma pedida ({} se não houver folha). chave = id da folha (ex.: "tyrex" do chefe).
static func entrada(chave: String, forma: String) -> Dictionary:
	if not bool(GameData.cfg("sprites_fauns", true)):
		return {}
	var f: Dictionary = dados().get(chave, {})
	var e: Dictionary = f.get(forma, {})
	return e if (e.get("anims", {}) as Dictionary).has("andar") else {}


static func tem(chave: String, forma: String) -> bool:
	return not entrada(chave, forma).is_empty()


## Ator animado pela folha, ou null (quem chama cai na ilustração parada).
static func ator(chave: String, forma: String, alt: float) -> Actor:
	var e := entrada(chave, forma)
	if e.is_empty():
		return null
	var anims: Dictionary = e["anims"]
	var an: Dictionary = anims["andar"]
	var a := Actor.new()
	a.col_repouso = 0
	a.margem_pes_folha = 0.0
	a.px_ref = float(e.get("px_ref", 0.0))
	a.setup_folha(load(an["arquivo"]), alt, true, int(an["cols"]))
	for nome in anims:
		if nome == "andar":
			continue
		var d: Dictionary = anims[nome]
		a.adicionar_anim(nome, load(d["arquivo"]), int(d["cols"]), int(d["rows"]), float(d["fps"]), bool(d["por_dir"]))
	if anims.has("parado") and bool(anims["parado"]["por_dir"]):
		a.parado_loop = "parado"
	return a


## Toca o golpe pela chave da luta (basico, hab_0..2, especial). Sem folha do básico, usa a 1ª habilidade.
static func tocar_golpe(a: Actor, chave: String) -> void:
	if a == null or not a.folha:
		return
	if a.extras.has(chave):
		a.tocar(chave)
	elif chave == "basico" and a.extras.has("hab_0"):
		a.tocar("hab_0")
