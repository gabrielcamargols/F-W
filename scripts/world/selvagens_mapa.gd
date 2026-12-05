class_name SelvagensMapa
extends Node
## Fauns selvagens visíveis andando pelos biomas liberados (no lugar dos encontros no capim).
## Alguns são agressivos: ao ver o explorador, vêm atrás e começam a luta.
## Os outros só lutam se o jogador chegar perto e escolher "Lutar".
## Valores em data/config.json → batalha_campo (provisórios).

const T := 64.0

var w  # world.gd
var cfg: Dictionary
var lista: Array = []   # [{a: Actor, id, nivel, bioma, agressivo, casa: Vector2, alvo: Vector2, espera, calmo}]
var _t_aparecer := 0.0
var _rng := RandomNumberGenerator.new()


func setup(p_w) -> void:
	w = p_w
	cfg = GameData.cfg("batalha_campo", {})
	_rng.randomize()


func c(chave: String, padrao = 0.0):
	return cfg.get(chave, padrao)


func _process(dt: float) -> void:
	if w == null or w.jogador == null:
		return
	var em_luta: bool = w.batalha != null and w.batalha.ativa
	_t_aparecer -= dt
	if _t_aparecer <= 0.0 and not em_luta:
		_t_aparecer = float(c("intervalo_aparecer_s", 2.5))
		_limpar_longe()
		if lista.size() < int(c("max_selvagens", 7)):
			_aparecer()
	for s in lista:
		if not is_instance_valid(s["a"]):
			continue
		if em_luta and w.batalha.selvagem_ator == s["a"]:
			continue
		_mover(s, dt, em_luta)
	_atualizar_interacao()


# ---------------- aparecer / sumir ----------------
func _aparecer() -> void:
	var pj: Vector2 = w.jogador.position
	var r := float(c("raio_aparecer", 900))
	var pontos: Array = w.g.pontos_fauns
	if not pontos.is_empty():
		_aparecer_em_ponto(pontos, pj, r)
		return
	for _tentativa in 12:
		var ang := _rng.randf() * TAU
		var dist := _rng.randf_range(r * 0.55, r)
		var p := pj + Vector2(cos(ang), sin(ang)) * dist
		var t := Vector2i(floori(p.x / T), floori(p.y / T))
		var bid: String = w._bid(t.x, t.y)
		if bid == "" or bid == "cidade" or bid == "mar" or not Game.liberado(bid):
			continue
		if not w.livre(p) or GameData.bioma(bid).is_empty():
			continue
		_criar(p, bid)
		return


## Mapa editável com "PontosFauns": só aparecem perto desses pontos (até o máximo de cada um).
func _aparecer_em_ponto(pontos: Array, pj: Vector2, r: float) -> void:
	var perto: Array = []
	for i in pontos.size():
		var pt: Dictionary = pontos[i]
		if pt["pos"].distance_to(pj) > r + pt["raio"]:
			continue
		var n := 0
		for s in lista:
			if s.get("ponto", -1) == i:
				n += 1
		if n < int(pt["maximo"]):
			perto.append(i)
	if perto.is_empty():
		return
	var i: int = perto[_rng.randi_range(0, perto.size() - 1)]
	var pt2: Dictionary = pontos[i]
	for _tentativa in 12:
		var ang := _rng.randf() * TAU
		var p: Vector2 = pt2["pos"] + Vector2(cos(ang), sin(ang)) * _rng.randf_range(0.0, pt2["raio"])
		if p.distance_to(pj) < 260.0:
			continue
		var t := Vector2i(floori(p.x / T), floori(p.y / T))
		var bid: String = w._bid(t.x, t.y)
		if bid == "" or bid == "cidade" or bid == "mar" or not Game.liberado(bid) or not w.livre(p) or GameData.bioma(bid).is_empty():
			continue
		_criar(p, bid)
		lista[-1]["ponto"] = i
		return


func _criar(p: Vector2, bid: String) -> void:
	var id := GameData.sortear_selvagem(bid, _rng)
	var ds: Dictionary = GameData.faun(id)
	var alt := GameData.altura_faun(id, w.altura_parceiro)
	var a := FaunSprites.ator(id, String(ds.get("estagio", "Bebê")), alt)
	if a == null:
		a = Actor.new()
		a.largura_max = alt * 1.45
		a.espelhar_base = GameData.olha_esquerda(id)
		a.setup(GameData.tex(ds["arte"]), alt)
	a.position = p
	a.name = "Selvagem_%s" % id
	a.set_meta("faun_id_selvagem", id)
	a.modulate.a = 0.0
	w.mundo.add_child(a)
	a.definir_prof(w.escala_em(p.y))
	a.create_tween().tween_property(a, "modulate:a", 1.0, 0.5)
	var nivel := Progressao.sortear_nivel(Game.nivel_de(Game.inicial_id), _rng)
	var pers := _sortear_personalidade()
	lista.append({"a": a, "id": id, "nivel": nivel, "bioma": bid, "pers": pers,
		"agressivo": pers == "hostil", "vinculo": 0.0, "carinho_cd": 0.0,
		"casa": p, "alvo": p, "espera": _rng.randf_range(0.5, 2.5), "calmo": 0.0})


## Personalidade de cada indivíduo: muda a reação ao explorador e a dificuldade de criar vínculo.
func _sortear_personalidade() -> String:
	var tab: Dictionary = GameData.cfg("demo", {}).get("personalidades", {})
	var r := _rng.randf()
	var soma := 0.0
	for k in tab:
		soma += float(tab[k]["chance"])
		if r <= soma:
			return k
	return "tranquilo"


static func info_pers(pers: String) -> Dictionary:
	return GameData.cfg("demo", {}).get("personalidades", {}).get(pers, {"nome": pers, "mult": 1.0, "irrita": 0.0, "cor": "ffffff"})


func _limpar_longe() -> void:
	var pj: Vector2 = w.jogador.position
	for s in lista.duplicate():
		if not is_instance_valid(s["a"]):
			lista.erase(s)
		elif s["a"].position.distance_to(pj) > float(c("raio_sumir", 1400)):
			s["a"].queue_free()
			lista.erase(s)


func remover(a: Actor) -> void:
	if _rotulos.has(a):
		_rotulos[a].queue_free()
		_rotulos.erase(a)
	for s in lista.duplicate():
		if s["a"] == a:
			lista.erase(s)
	if is_instance_valid(a):
		var tw := a.create_tween()
		tw.tween_property(a, "modulate:a", 0.0, 0.5)
		tw.tween_callback(a.queue_free)


func dados(a: Actor) -> Dictionary:
	for s in lista:
		if s["a"] == a:
			return s
	return {}


## Depois de uma fuga o selvagem fica calmo por um tempo e se afasta.
func acalmar(a: Actor, segundos: float = 8.0) -> void:
	var s := dados(a)
	if s.is_empty():
		return
	s["calmo"] = segundos
	var longe: Vector2 = a.position + (a.position - w.jogador.position).normalized() * 260.0
	s["alvo"] = longe


# ---------------- andar / perseguir ----------------
func _mover(s: Dictionary, dt: float, em_luta: bool) -> void:
	var a: Actor = s["a"]
	s["calmo"] = maxf(0.0, s["calmo"] - dt)
	s["carinho_cd"] = maxf(0.0, s["carinho_cd"] - dt)
	if s.get("parado", false):
		a.andando = false
		return
	# zona de batalha isolada: quem está fora não entra nem interfere
	if em_luta and w.batalha.na_zona(a.position, 40.0):
		var fora: Vector2 = w.batalha.centro + (a.position - w.batalha.centro).normalized() * (w.batalha.raio_zona() + 60.0)
		s["alvo"] = fora
		s["espera"] = 1.0
	var pj: Vector2 = w.jogador.position
	var dist := a.position.distance_to(pj)
	var bioma_ok: bool = w._bid(floori(pj.x / T), floori(pj.y / T)) == s["bioma"]
	var perseguir: bool = s["agressivo"] and s["vinculo"] < 50.0 and s["calmo"] <= 0.0 and not em_luta and bioma_ok \
		and dist < float(c("raio_visao_agressivo", 300)) and not Game.bloqueado() and not w._em_cena
	var vel := float(c("vel_selvagem", 150))
	if perseguir:
		if not a.has_meta("viu"):
			a.set_meta("viu", true)
			a.pular()
			_exclamar(a)
		s["alvo"] = pj
		vel = float(c("vel_selvagem_perseguir", 200))
		if dist < 70.0:
			w.iniciar_batalha(a, s)
			return
	elif s["pers"] == "arisco" and dist < 170.0 and not em_luta and s["vinculo"] < 60.0:
		# arisco: se afasta quando o explorador chega perto demais (a não ser que já confie)
		s["alvo"] = a.position + (a.position - pj).normalized() * 120.0
		vel = float(c("vel_selvagem", 150)) * 1.2
	elif s["pers"] == "curioso" and dist < 260.0 and dist > 90.0 and not em_luta:
		# curioso: chega perto para ver o explorador
		s["alvo"] = pj + (a.position - pj).normalized() * 80.0
	else:
		if a.has_meta("viu"):
			a.remove_meta("viu")
		s["espera"] -= dt
		if a.position.distance_to(s["alvo"]) < 8.0 or s["espera"] <= -6.0:
			if s["espera"] <= 0.0:
				var ang := _rng.randf() * TAU
				s["alvo"] = s["casa"] + Vector2(cos(ang), sin(ang)) * _rng.randf_range(40.0, 180.0)
				s["espera"] = _rng.randf_range(1.2, 3.5)
			a.andando = false
			return
	if em_luta and w.batalha.na_zona(s["alvo"], 40.0):
		s["alvo"] = s["casa"] if not w.batalha.na_zona(s["casa"], 40.0) else a.position
	var d: Vector2 = s["alvo"] - a.position
	if d.length() < 6.0:
		a.andando = false
		return
	var passo := d.normalized() * vel * dt
	var novo := a.position + passo
	var bid_novo: String = w._bid(floori(novo.x / T), floori(novo.y / T))
	if w.livre(novo) and bid_novo == s["bioma"]:
		a.position = novo
		a.andando = true
		a.direcao(passo)
		a.set_meta("olhar_para", a.position + passo)
		a.definir_prof(w.escala_em(a.position.y))
	else:
		s["alvo"] = s["casa"]
		s["espera"] = 0.6
		a.andando = false


func _exclamar(a: Actor) -> void:
	var ex := UIKit.label("!", 48, UIKit.DOURADO, true)
	ex.z_index = 60
	w._hud.add_child(ex)
	var tw := ex.create_tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(a):
			var p: Vector2 = w.projetar.call(a.position, 1.9) if w.projetar.is_valid() else (w.get_viewport().get_canvas_transform() * (a.position + Vector2(0, -a.altura - 30)))
			ex.position = p - Vector2(10, 40 + 10 * sin(t * PI)), 0.0, 1.0, 0.9)
	tw.tween_callback(ex.queue_free)


# ---------------- lutar com um pacífico ----------------
var _perto: Dictionary = {}


var _rotulos := {}  # Actor -> Control


func _atualizar_rotulos() -> void:
	if w._hud == null:
		return
	var pj: Vector2 = w.jogador.position
	var em_luta: bool = w.batalha != null and w.batalha.ativa
	for s in lista:
		var a: Actor = s["a"]
		if not is_instance_valid(a):
			continue
		var mostrar: bool = not em_luta and a.position.distance_to(pj) < 330.0 and not Game.bloqueado()
		if mostrar and not Game.faunpedia.has(s["id"]):
			Game.avistar(s["id"], s["bioma"])  # chegou perto: entra na Faunpedia como avistado
		var r: Control = _rotulos.get(a)
		if mostrar and r == null:
			r = _novo_rotulo()
			_rotulos[a] = r
		if r == null:
			continue
		r.visible = mostrar
		if not mostrar:
			continue
		var inf := info_pers(s["pers"])
		(r.get_node("T") as Label).text = "%s · Nv %d" % [inf["nome"], int(s["nivel"])]
		(r.get_node("T") as Label).add_theme_color_override("font_color", Color(inf["cor"]))
		var bar: ColorRect = r.get_node("B/V")
		bar.size.x = 76.0 * clampf(s["vinculo"] / 100.0, 0, 1)
		var tela: Vector2 = w.projetar.call(a.position, 1.75) if w.projetar.is_valid() else (w.get_viewport().get_canvas_transform() * (a.position + Vector2(0, -a.altura - 20)))
		r.position = tela - Vector2(50, 34)
	for a in _rotulos.keys():
		if not is_instance_valid(a):
			_rotulos[a].queue_free()
			_rotulos.erase(a)


func _novo_rotulo() -> Control:
	var r := Control.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := UIKit.label("", 14, Color.WHITE, true)
	t.name = "T"
	t.add_theme_constant_override("outline_size", 5)
	t.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	t.size = Vector2(100, 18)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.add_child(t)
	var b := ColorRect.new()
	b.name = "B"
	b.color = Color(0, 0, 0, 0.6)
	b.position = Vector2(10, 20)
	b.size = Vector2(80, 8)
	r.add_child(b)
	var v := ColorRect.new()
	v.name = "V"
	v.color = Color("ff8fc8")
	v.position = Vector2(2, 2)
	v.size = Vector2(0, 4)
	b.add_child(v)
	w._hud.add_child(r)
	return r


func _atualizar_interacao() -> void:
	_atualizar_rotulos()
	_perto = {}
	if w.batalha != null and w.batalha.ativa:
		return
	var pj: Vector2 = w.jogador.position
	var md := 120.0
	for s in lista:
		if is_instance_valid(s["a"]) and s["a"].position.distance_to(pj) < md and s["calmo"] <= 0.0:
			md = s["a"].position.distance_to(pj)
			_perto = s


func interativo() -> Dictionary:
	if _perto.is_empty():
		return {}
	var s: Dictionary = _perto
	var nome: String = GameData.faun(s["id"])["nome"]
	return {"id": "lutar_selvagem", "pos": s["a"].position, "raio": 9999.0,
		"rotulo": "Aproximar: %s Nv %d (%s)" % [nome, int(s["nivel"]), info_pers(s["pers"])["nome"]],
		"acao": func(): MenuAproximacao.abrir(w, s)}
