extends RefCounted
## Efeitos próprios dos novos Faun. O combate continua responsável por acertos, dano e carga.

var batalha
var eventos: Array[Dictionary] = []


func _init(campo) -> void:
	batalha = campo


func disparar(k) -> void:
	var golpe: Dictionary = k.golpe
	var esp: bool = k.golpe_esp
	var id: String = golpe["campo"]
	var p: Vector2 = k.a.position
	var d: Vector2 = k.olhar
	var cor: Color = batalha._cor_elem(k)
	match id:
		"onda", "fogo":
			if _no_cone(p, d, _alvo(k).a.position, 150.0):
				_acertar(k, golpe, esp, d)
			batalha._anel(p + d * 90.0, 63.0, cor)
		"perola":
			var ponto := _mira(k, 230.0)
			_fase(k, id, 1.65, {"p": ponto})
		"luzes":
			var ponto := _mira(k, 235.0)
			var lateral := d.orthogonal() * 83.0
			_impacto(k, golpe, esp, ponto - lateral, 67.0, 0.25)
			_impacto(k, golpe, esp, ponto + lateral, 67.0, 0.57)
			_impacto(k, golpe, esp, ponto, 97.0, 0.94, 2)
		"recife":
			_fase(k, id, 3.0, {"p": p + d * 72.0, "dir": d})
		"atol":
			var ponto := _mira(k, 155.0)
			_fase(k, id, 2.7, {"p": ponto})
			_impacto(k, golpe, esp, ponto, 95.0, 0.25, 0, true)
			_impacto(k, golpe, esp, ponto, 143.0, 0.72, 0, true)
		"tomada":
			_fase(k, id, 3.8, {"p": p, "atingiu": false})
		"circuito":
			_deslizar(k, d, 115.0)
			_fase(k, id, 1.05, {"p": k.a.position})
		"penas":
			_deslizar(k, d, 180.0)
			_fase(k, id, 1.8, {"p": p, "fim": k.a.position})
		"fornalha":
			_fase(k, id, 0.52, {"p": _mira(k, 220.0)})
			batalha._brilho(k.a, Color(2.0, 1.25, 0.6))
		"cometa", "cratera":
			_fase(k, id, 0.55, {"p": p, "dir": d, "dist": 0.0})
		"rebate":
			_fase(k, id, 1.2, {"dir": d, "defendeu": false})
		"pulmao":
			k.t = 0.9
			_fase(k, id, 0.85, {"pulso": 0, "tempo": 0.03})
		"sifao":
			_fase(k, id, 1.35, {"dir": d})
		"sedimentos":
			_fase(k, id, 0.55, {"dir": d})
		"ventos":
			var ponto := _mira(k, 230.0)
			var lateral := d.orthogonal() * 98.0
			batalha._atirar(k, d.rotated(0.45), p + lateral * 0.22, ponto)
			batalha._atirar(k, d.rotated(-0.45), p - lateral * 0.22, ponto)
		"maos":
			_fase(k, id, 2.4, {"laminas": [true, true, true, true]})
		"eco":
			if _no_cone(p, d, _alvo(k).a.position, 230.0):
				k.eco_alvo = _alvo(k).get_instance_id()
				k.eco_t = 4.0
				batalha._flutuante(_alvo(k).a, "Eco Condutor", cor)
			batalha._anel(p + d * 115.0, 85.0, cor)
		"asa":
			var ponto := p
			for i in 3:
				var direcao := d.rotated(-0.39 + i * 0.39)
				_deslizar(k, direcao, 58.0)
				ponto = k.a.position
				if i == 2 and _marcado(k, _alvo(k)) and p.distance_to(_alvo(k).a.position) <= 290.0:
					ponto = _alvo(k).a.position
				_impacto(k, golpe, esp, ponto, 64.0, 0.38 + 0.25 * i)


func _fase(k, id: String, duracao: float, dados: Dictionary) -> void:
	dados.merge({"id": id, "resta": duracao, "duracao": duracao, "golpe": k.golpe, "esp": k.golpe_esp})
	k.lote = dados


func pode_repetir(k, golpe: Dictionary) -> bool:
	var id: String = k.lote.get("id", "")
	return id == golpe.get("campo", "") and id in ["perola", "circuito", "penas", "sifao", "maos"]


func repetir(k, golpe: Dictionary) -> bool:
	if not pode_repetir(k, golpe):
		return false
	_concluir(k, _direcao(k))
	return true


func soltar_rebate(k) -> void:
	if k.lote.get("id") == "rebate":
		_concluir(k, _direcao(k))
	elif k.estado == "preparo" and k.golpe.get("campo") == "rebate":
		k.soltou_rebate = true


func atualizar(k, dt: float) -> void:
	k.eco_t = maxf(0.0, k.eco_t - dt)
	var f: Dictionary = k.lote
	if f.is_empty():
		return
	if k.f.vida <= 0:
		k.lote = {}
		return
	f["resta"] -= dt
	var p: Vector2 = k.a.position
	var alvo = _alvo(k)
	var q: Vector2 = alvo.a.position
	var cor: Color = batalha._cor_elem(k)
	match f["id"]:
		"tomada":
			if p.distance_to(f["p"]) > 260.0:
				k.lote = {}
				return
			if not f["atingiu"] and p.distance_to(f["p"]) > 12.0 and _perto_linha(q, f["p"], p, 26.0):
				f["atingiu"] = true
				_acertar(k, f["golpe"], false, (q - p).normalized())
		"fornalha":
			f["p"] = _mira(k, 220.0)
		"cometa", "cratera":
			var ajustavel: bool = f["id"] == "cratera"
			if ajustavel:
				var dir: Vector2 = f["dir"]
				f["dir"] = dir.slerp(_direcao(k), minf(dt * 4.0, 1.0))
			batalha._deslocar(k, f["dir"] * dt * 430.0)
			f["dist"] += p.distance_to(k.a.position)
			if p.distance_to(k.a.position) < 0.1 or q.distance_to(k.a.position) < 61.0:
				f["colidiu"] = q.distance_to(k.a.position) < 61.0
				_concluir(k, f["dir"])
				return
		"pulmao":
			if f["resta"] <= f["duracao"] - f["tempo"] and f["pulso"] < 3:
				f["pulso"] += 1
				f["tempo"] += 0.28
				var d := _direcao(k)
				if _no_cone(p, d, q, 210.0, 0.58):
					_acertar(k, f["golpe"], true, d)
				batalha._anel(p + d * 125.0, 88.0, cor)
		"sedimentos":
			if not (batalha.chefe and alvo == batalha.selvagem) and _no_cone(p, f["dir"], q, 190.0, 0.55):
				batalha._deslocar(alvo, (p - q).normalized() * minf(dt * 230.0, maxf(0.0, q.distance_to(p) - 52.0)))
		"maos":
			for i in 4:
				var ponto := _lamina(p, f, i)
				if f["laminas"][i] and q.distance_to(ponto) < 39.0:
					f["laminas"][i] = false
					_acertar(k, f["golpe"], true, (q - p).normalized())
	if k.lote == f and (f["resta"] <= 0.0 or (k.lado == "selvagem" and _retorno_ia(k))):
		_concluir(k, _direcao(k), f["resta"] <= 0.0)


func _retorno_ia(k) -> bool:
	var f: Dictionary = k.lote
	var alvo = _alvo(k)
	match f["id"]:
		"perola":
			return f["resta"] < 0.85 and alvo.a.position.distance_to(f["p"]) < 100.0
		"circuito", "penas":
			return f["resta"] < f["duracao"] - 0.30
		"rebate":
			return f["defendeu"]
		"sifao":
			return f.has("capturado")
		"maos":
			return f["resta"] < 0.8 and alvo.a.position.distance_to(k.a.position) > 110.0
	return false


func _concluir(k, d: Vector2, expirou := false) -> void:
	var f: Dictionary = k.lote
	k.lote = {}
	var p: Vector2 = k.a.position
	var q: Vector2 = _alvo(k).a.position
	var golpe: Dictionary = f["golpe"]
	var cor: Color = batalha._cor_elem(k)
	match f["id"]:
		"perola":
			_impacto(k, golpe, false, f["p"], 100.0 if f["resta"] <= 0.90 else 65.0)
		"circuito":
			_deslizar(k, d, 155.0)
			_linha(k, golpe, true, f["p"], k.a.position, 42.0)
		"penas":
			if not expirou:
				_deslizar(k, (f["p"] - p).normalized(), p.distance_to(f["p"]))
				_linha(k, golpe, false, f["fim"], f["p"], 44.0)
		"fornalha":
			var ponto: Vector2 = f["p"]
			_deslizar(k, (ponto - p).normalized(), p.distance_to(ponto))
			_impacto(k, golpe, true, k.a.position, 76.0, 0.0, 1)
			_impacto(k, golpe, true, k.a.position, 147.0, 0.23, 0, true)
		"cometa":
			if f.get("colidiu", false):
				_acertar(k, golpe, false, d, floori(f["dist"] / 58.0))
		"cratera":
			_impacto(k, golpe, true, p, 76.0)
			_impacto(k, golpe, true, p, 115.0, 0.54, 2)
		"rebate":
			var alcance := 212.0 if f["defendeu"] else 137.0
			if _no_cone(p, d, q, alcance, 0.6 if f["defendeu"] else 0.78):
				_acertar(k, golpe, false, d)
			batalha._anel(p + d * alcance * 0.55, alcance * 0.45, cor)
		"sifao":
			var capturado: Dictionary = f.get("capturado", {})
			if not expirou:
				batalha._atirar(k, d, p, Vector2.INF, capturado.get("golpe", golpe), false, capturado.get("cor", cor), 130.0 if capturado.is_empty() else 0.0)
		"sedimentos":
			for i in range(-2, 3):
				batalha._atirar(k, d.rotated(i * 0.19), p, Vector2.INF, golpe, true, cor, 190.0, f, 3)
		"maos":
			if not expirou:
				for i in 4:
					if f["laminas"][i]:
						batalha._atirar(k, d.rotated((i - 1.5) * 0.23), p, Vector2.INF, golpe, true)


func capturar_projetil(k, pr: Dictionary, de: Vector2, ate: Vector2) -> bool:
	var f: Dictionary = k.lote
	if not pr["leve"]:
		return false
	match f.get("id", ""):
		"recife":
			var lateral: Vector2 = (f["dir"] as Vector2).orthogonal() * 54.0
			var origem: Vector2 = f["p"]
			var intersecao = Geometry2D.segment_intersects_segment(de, ate, origem - lateral, origem + lateral)
			if intersecao != null or _perto_linha(ate, origem - lateral, origem + lateral, 12.0):
				batalha._anel(f["p"], 53.0, batalha._cor_elem(k))
				k.lote = {}
				return true
		"sifao":
			if not f.has("capturado") and _no_cone(k.a.position, f["dir"], ate, 140.0):
				f["capturado"] = {"golpe": pr["golpe"], "cor": pr["cor"]}
				batalha._flutuante(k.a, "Projétil retido", pr["cor"])
				return true
	return false


func reducao_rebate(alvo, de) -> int:
	var f: Dictionary = alvo.lote
	if f.get("id") == "rebate" and not f["defendeu"] and _no_cone(alvo.a.position, f["dir"], de.a.position, INF):
		f["defendeu"] = true
		return 2
	return 0


func _marcado(k, alvo) -> bool:
	return k.eco_t > 0.0 and k.eco_alvo == alvo.get_instance_id()


func eco(k, alvo, golpe: Dictionary) -> void:
	if golpe.get("campo") == "raio_base" and _marcado(k, alvo):
		k.eco_t = 0.0
		batalha._anel(alvo.a.position, 47.0, batalha._cor_elem(k))
		batalha._dano(alvo, 2)


func velocidade(k) -> float:
	if k.lote.get("id") == "atol":
		var d: float = k.a.position.distance_to(k.lote["p"])
		if d >= 72.0 and d <= 151.0:
			return 1.30
	return 1.0


func trava_movimento(k) -> bool:
	return k.lote.get("id") in ["rebate", "pulmao", "sifao", "sedimentos", "cometa", "cratera", "fornalha"]


func atualizar_eventos(dt: float) -> void:
	for ev in eventos.duplicate():
		var k = ev["origem"]
		if batalha._fim or k.f.vida <= 0 or (k != batalha.aliado and k != batalha.selvagem):
			eventos.erase(ev)
			continue
		ev["resta"] -= dt
		if ev["resta"] <= 0.0:
			eventos.erase(ev)
			_impacto(k, ev["golpe"], ev["esp"], ev["p"], ev["raio"], 0.0, ev["extra"], ev["expande"])


func desenhar(n: Node2D) -> void:
	for ev in eventos:
		var cor := Color("ff5350") if ev["origem"].lado == "selvagem" else Color("ffe489")
		n.draw_circle(ev["p"], ev["raio"], Color(cor, 0.22))
		n.draw_arc(ev["p"], ev["raio"], 0.0, TAU, 40, cor, 3.0)
	for k in [batalha.aliado, batalha.selvagem]:
		var f: Dictionary = k.lote
		var p: Vector2 = k.a.position
		var cor: Color = batalha._cor_elem(k)
		match f.get("id", ""):
			"perola", "fornalha":
				var grande: bool = f["id"] == "fornalha" or f["resta"] <= 0.9
				n.draw_arc(f["p"], 100.0 if grande else 65.0, 0.0, TAU, 40, cor, 4.0)
				n.draw_circle(f["p"], 15.0, Color(cor, 0.8))
			"recife":
				var lateral: Vector2 = (f["dir"] as Vector2).orthogonal() * 54.0
				n.draw_line(f["p"] - lateral, f["p"] + lateral, Color("fa8f83"), 20.0, true)
			"atol":
				for ang in [0.25, PI + 0.25]:
					n.draw_arc(f["p"], 114.0, ang, ang + PI - 0.5, 24, Color("fa8f83"), 21.0, true)
			"tomada", "circuito":
				n.draw_circle(f["p"], 16.0, cor)
				if f["id"] == "tomada":
					n.draw_line(f["p"], p, cor, 9.0, true)
			"penas":
				for i in range(1, 8):
					var inicio: Vector2 = f["p"]
					n.draw_circle(inicio.lerp(f["fim"], i / 8.0), 8.0, cor)
			"maos":
				for i in 4:
					if f["laminas"][i]:
						n.draw_circle(_lamina(p, f, i), 13.0, cor)


func _impacto(k, golpe: Dictionary, esp: bool, p: Vector2, raio: float, espera := 0.0, extra := 0, expande := false) -> void:
	if espera > 0.0:
		eventos.append({"origem": k, "golpe": golpe, "esp": esp, "p": p, "raio": raio, "resta": espera, "extra": extra, "expande": expande})
		return
	var delta: Vector2 = _alvo(k).a.position - p
	if delta.length() <= raio:
		_acertar(k, golpe, esp, delta.normalized() if expande else k.olhar, extra)
	batalha._anel(p, raio, batalha._cor_elem(k))


func _linha(k, golpe: Dictionary, esp: bool, de: Vector2, ate: Vector2, largura: float) -> void:
	if _perto_linha(_alvo(k).a.position, de, ate, largura):
		_acertar(k, golpe, esp, (ate - de).normalized())
	batalha._raios.append({"de": de, "ate": ate, "t": 0.25, "cor": batalha._cor_elem(k)})


func _acertar(k, golpe: Dictionary, esp: bool, d: Vector2, extra := 0) -> void:
	if not batalha._fim:
		batalha._acertar(k, _alvo(k), golpe, esp, d, extra, true)


func _alvo(k):
	return batalha.oponente(k)


func _no_cone(p: Vector2, d: Vector2, q: Vector2, alcance: float, abertura := 0.68) -> bool:
	var v := q - p
	return v.length() <= alcance and (v.length_squared() < 1.0 or d.dot(v.normalized()) >= abertura)


func _perto_linha(p: Vector2, de: Vector2, ate: Vector2, largura: float) -> bool:
	var ponto := de if de.is_equal_approx(ate) else Geometry2D.get_closest_point_to_segment(p, de, ate)
	return p.distance_to(ponto) < largura


func _lamina(p: Vector2, f: Dictionary, i: int) -> Vector2:
	return p + Vector2.RIGHT.rotated(i * TAU / 4.0 + 5.0 * (f["duracao"] - f["resta"])) * 73.0


func _direcao(k) -> Vector2:
	if k.lado == "aliado":
		if batalha.mira_toque != Vector2.ZERO:
			return batalha.mira_toque.normalized()
		if not batalha.mirando.is_empty() and batalha.mirando.get("dir", Vector2.ZERO) != Vector2.ZERO:
			return batalha.mirando["dir"]
		if batalha.mira_mouse:
			return batalha.dir_mouse()
	var d: Vector2 = _alvo(k).a.position - k.a.position
	return d.normalized() if d.length_squared() > 1.0 else k.olhar


func _mira(k, alcance: float) -> Vector2:
	var p: Vector2 = k.a.position
	var d := _direcao(k)
	if k.lado == "aliado" and batalha.mira_mouse:
		var m: Vector2 = batalha.mouse_mundo()
		if m != Vector2.INF:
			return p + (m - p).limit_length(alcance)
	return p + d * minf(alcance, p.distance_to(_alvo(k).a.position))


func _deslizar(k, d: Vector2, distancia: float) -> void:
	var trechos := maxi(1, ceili(distancia / 24.0))
	for i in trechos:
		batalha._deslocar(k, d * (distancia / trechos))
