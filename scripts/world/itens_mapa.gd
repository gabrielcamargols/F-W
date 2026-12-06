class_name ItensMapa
extends Node
## Itens no mapa aberto:
##  - baús escondidos nos biomas liberados (loot em config → itens_regras.loot_bau);
##  - Loja da Cidade Central (compra com moedas; preços em itens_regras.loja);
##  - Dr. Felps (porta do laboratório) reabastece a Maleta de Campo;
##  - ferramentas de exploração: Binóculos (marca um Faun para seguir) e Bússola (aponta um objetivo),
##    com uma seta guia na tela.

const T := 64.0

var w
var baus: Array = []        # {chave, pos, a: Actor, loot}
var guia := {}              # {nome, a?: Actor, pos?: Vector2}
var _seta: Control
var _rng := RandomNumberGenerator.new()


func setup(p_w) -> void:
	w = p_w
	_colocar_baus()
	_bau_ilhota()
	_ligar_cidade()
	var cl := CanvasLayer.new()
	cl.layer = 5
	add_child(cl)
	_seta = Control.new()
	_seta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seta.size = Vector2(1280, 720)
	_seta.draw.connect(_desenhar_seta)
	cl.add_child(_seta)


# ---------------------------------------------------------------- baús
func _colocar_baus() -> void:
	var n := int(Game.regra("baus_por_bioma", 4))
	var lista: Array = Game.regra("loot_bau", [])
	for bid in Game.biomas_liberados:
		if not w.g.centros.has(bid):
			continue
		var r := RandomNumberGenerator.new()
		r.seed = hash("baus_" + bid)
		var c: Vector2i = w.g.centros[bid]
		var postos: Array = []
		var tent := 0
		while postos.size() < n and tent < 900:
			tent += 1
			var t := c + Vector2i(r.randi_range(-26, 26), r.randi_range(-26, 26))
			if w._bid(t.x, t.y) != bid or not (w.ch(t.x, t.y) in ".,\""):
				continue
			var p := Vector2(t.x * T + T / 2.0, t.y * T + T / 2.0)
			if not w.livre(p) or (w.chefe and w.chefe.pos_chefe.distance_to(p) < 6 * T):
				continue
			var longe := true
			for q in postos:
				if q.distance_to(p) < 9 * T:
					longe = false
			if longe:
				postos.append(p)
		for i in postos.size():
			var chave := "%s_%d" % [bid, i]
			var loot: Dictionary = lista[r.randi() % lista.size()] if not lista.is_empty() else {}
			var a := Actor.new()
			a.setup(load("res://assets/itens/bau.png"), 56.0)
			a.position = postos[i]
			a.name = "Bau_" + chave
			w.mundo.add_child(a)
			a.definir_prof(w.escala_em(postos[i].y))
			var b := {"chave": chave, "pos": postos[i], "a": a, "loot": loot}
			baus.append(b)
			if Game.baus_abertos.has(chave):
				a.modulate = Color(0.55, 0.5, 0.45)
			w.interativos.append({"id": "bau_" + chave, "pos": postos[i], "raio": 80.0, "rotulo": "Abrir baú",
				"acao": _abrir_bau.bind(b), "ativo": func(): return not Game.baus_abertos.has(chave), "prompt_pos": postos[i] + Vector2(0, -90)})


## Segredo da Ilhota (mapa desenhado): um baú com loot próprio (itens_regras.loot_ilhota).
func _bau_ilhota() -> void:
	var k: int = w.g._ilha_id("ilhota") if w.g.has_method("_ilha_id") else -1
	if k <= 0:
		return
	var soma := Vector2.ZERO
	var n := 0
	for i in w.g.W * w.g.H:
		if w.g.ilha_de[i] == k:
			soma += Vector2(i % w.g.W, i / w.g.W)
			n += 1
	if n == 0:
		return
	var c := Vector2i((soma / n).round())
	var melhor := Vector2.INF
	for r in range(0, 8):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t := c + Vector2i(dx, dy)
				var p := Vector2(t.x * T + T / 2.0, t.y * T + T / 2.0)
				if melhor == Vector2.INF and w.g.ilha_de[t.y * w.g.W + t.x] == k and w.ch(t.x, t.y) in ".,\"" and w.livre(p):
					melhor = p
	if melhor == Vector2.INF:
		return
	var chave := "ilhota_segredo"
	var a := Actor.new()
	a.setup(load("res://assets/itens/bau.png"), 64.0)
	a.position = melhor
	a.name = "Bau_" + chave
	w.mundo.add_child(a)
	a.definir_prof(w.escala_em(melhor.y))
	var b := {"chave": chave, "pos": melhor, "a": a, "loot": Game.regra("loot_ilhota", {"moedas": 50})}
	baus.append(b)
	if Game.baus_abertos.has(chave):
		a.modulate = Color(0.55, 0.5, 0.45)
	w.interativos.append({"id": "bau_" + chave, "pos": melhor, "raio": 80.0, "rotulo": "Abrir baú",
		"acao": _abrir_bau.bind(b), "ativo": func(): return not Game.baus_abertos.has(chave), "prompt_pos": melhor + Vector2(0, -90)})


func _abrir_bau(b: Dictionary) -> void:
	if Game.baus_abertos.has(b["chave"]):
		return
	Game.baus_abertos.append(b["chave"])
	var a: Actor = b["a"]
	a.pular()
	a.create_tween().tween_property(a, "modulate", Color(0.55, 0.5, 0.45), 0.4)
	var txt := Game.receber(b["loot"])
	w.aviso("Você abriu um baú escondido! Encontrou: %s." % (txt if txt != "" else "nada"))


func bau_mais_perto() -> Dictionary:
	var melhor := {}
	var md := INF
	for b in baus:
		if Game.baus_abertos.has(b["chave"]):
			continue
		var d: float = w.jogador.position.distance_to(b["pos"])
		if d < md:
			md = d
			melhor = b
	return melhor


# ---------------------------------------------------------------- cidade: loja e Felps
func _ligar_cidade() -> void:
	for it in w.interativos:
		match it["id"]:
			"loja_cartas", "npc_loja":
				it["rotulo"] = "Loja da Cidade Central"
				it["acao"] = abrir_loja
			"lab":
				var antes: Callable = it["acao"]
				it["acao"] = func():
					if Game.qtd("maleta") > 0 and Game.maleta_cargas < int(Game.regra("maleta_cargas", 3)):
						Game.maleta_cargas = int(Game.regra("maleta_cargas", 3))
						DialogueBox.falar([{"quem": "felps", "texto": "Deixa eu ver essa maleta… Pronto, reabasteci os %d suprimentos." % Game.maleta_cargas}])
					else:
						antes.call()


func abrir_loja() -> void:
	Loja.abrir(w)


# ---------------------------------------------------------------- ferramentas
func usar(item: String) -> void:
	match item:
		"binoculos":
			_binoculos()
		"bussola":
			_bussola()
		_:
			w.aviso("%s: use ao se aproximar de um Faun ou durante a batalha." % Game.nome_item(item))


func _binoculos() -> void:
	var ops: Array = []
	var pj: Vector2 = w.jogador.position
	var vistos: Array = []
	if w.selvagens:
		for s in w.selvagens.lista:
			var a: Actor = s["a"]
			if not is_instance_valid(a):
				continue
			var d := pj.distance_to(a.position)
			if d > 1600.0:
				continue
			vistos.append(s)
			var inf := SelvagensMapa.info_pers(s["pers"])
			var df: Dictionary = GameData.faun(s["id"])
			Game.avistar(s["id"], s["bioma"])
			ops.append({"chave": str(vistos.size() - 1), "rotulo": "%s Nv %d" % [df["nome"], int(s["nivel"])],
				"sub": "%s · %d m" % [inf["nome"], int(d / T)], "arte": df["arte"]})
	if ops.is_empty():
		w.aviso("Pelos binóculos, nenhum Faun à vista por aqui.")
		return
	Game.abrir_modal()
	var sel := SeletorItens.abrir(w, "Binóculos · seguir qual Faun?", ops.slice(0, 6))
	var k: String = await sel.escolhido
	Game.fechar_modal()
	if k == "":
		return
	var s2: Dictionary = vistos[int(k)]
	guia = {"nome": GameData.faun(s2["id"])["nome"], "a": s2["a"]}


func _bussola() -> void:
	var ops: Array = []
	var alvos := {}
	if w.chefe and w.chefe.chefe_ator and not Game.missoes.get("chefe", false):
		alvos["chefe"] = {"nome": "Selo do chefe" if w.chefe.barreira else w.chefe.dados_chefe["nome"], "pos": w.chefe.pos_chefe}
		alvos["placa"] = {"nome": "Placa do enigma", "pos": w.chefe.placa_pos}
	var b := bau_mais_perto()
	if not b.is_empty():
		alvos["bau"] = {"nome": "Baú escondido", "pos": b["pos"]}
	alvos["cidade"] = {"nome": "Cidade Central", "pos": Vector2(w.g.centro.x * T + T / 2.0, w.g.centro.y * T + T / 2.0)}
	for bid in Game.biomas_liberados:
		if w.g.centros.has(bid):
			alvos["bioma_" + bid] = {"nome": GameData.bioma(bid)["nome"], "pos": Vector2(w.g.centros[bid].x * T, w.g.centros[bid].y * T)}
	for k in alvos:
		ops.append({"chave": k, "rotulo": alvos[k]["nome"], "sub": "%d m" % int(w.jogador.position.distance_to(alvos[k]["pos"]) / T), "icone": "compass", "cor": HudFW.CARGA})
	Game.abrir_modal()
	var sel := SeletorItens.abrir(w, "Bússola · apontar para…", ops)
	var k2: String = await sel.escolhido
	Game.fechar_modal()
	if k2 != "":
		guia = alvos[k2]


func _process(_dt: float) -> void:
	if not guia.is_empty():
		if guia.has("a") and not is_instance_valid(guia["a"]):
			guia = {}
		elif w.jogador.position.distance_to(_pos_guia()) < 110.0:
			if not guia.has("a"):
				w.aviso("Você chegou: %s." % guia["nome"])
			guia = {}
	_seta.visible = not guia.is_empty() and not Game.bloqueado() and not (w.batalha and w.batalha.ativa)
	_seta.queue_redraw()


func _pos_guia() -> Vector2:
	return guia["a"].position if guia.has("a") else guia["pos"]


func _desenhar_seta() -> void:
	if guia.is_empty() or not w.projetar.is_valid():
		return
	var de: Vector2 = w.projetar.call(w.jogador.position, 0.2)
	var alvo: Vector2 = w.projetar.call(_pos_guia(), 0.2)
	var d := alvo - de
	if d.length() < 1.0:
		return
	var dir := d.normalized()
	var c := de + dir * 120.0
	var lado := Vector2(-dir.y, dir.x)
	var cor := HudFW.CARGA
	_seta.draw_colored_polygon(PackedVector2Array([c + dir * 34, c + lado * 20 - dir * 6, c + dir * 6, c - lado * 20 - dir * 6]), cor)
	_seta.draw_polyline(PackedVector2Array([c + dir * 34, c + lado * 20 - dir * 6, c + dir * 6, c - lado * 20 - dir * 6, c + dir * 34]), HudFW.TINTA, 3.0)
	var f := _seta.get_theme_default_font()
	var txt := "%s · %d m" % [guia["nome"], int(w.jogador.position.distance_to(_pos_guia()) / T)]
	var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var tp := c + dir * 50 - Vector2(tw / 2.0, -6)
	_seta.draw_string_outline(f, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color(0, 0, 0, 0.85))
	_seta.draw_string(f, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, cor)
