class_name CapturaMapa
extends Node
## Lançamento de Cartinhas Faun no mapa (fora da batalha), à distância, contra selvagens e o chefe.
## Comando próprio: tecla C / botão "Carta" no celular. O alvo é o Faun mais perto dentro do alcance.

var w
var _rng := RandomNumberGenerator.new()
var _ocupado := false


func _ready() -> void:
	_rng.randomize()


func alcance() -> float:
	return float(Game.regra("alcance_lancamento", 420))


## {tipo: "selvagem"|"chefe", s?: dict, a: Actor, dist}
func alvo() -> Dictionary:
	var pj: Vector2 = w.jogador.position
	var melhor := {}
	var md := alcance()
	if w.selvagens:
		for s in w.selvagens.lista:
			var a: Actor = s["a"]
			if not is_instance_valid(a):
				continue
			var d := pj.distance_to(a.position)
			if d < md:
				md = d
				melhor = {"tipo": "selvagem", "s": s, "a": a, "dist": d}
	if w.chefe and w.chefe.alvo_de_carta():
		var d2: float = pj.distance_to(w.chefe.chefe_ator.position)
		if d2 < md:
			melhor = {"tipo": "chefe", "a": w.chefe.chefe_ator, "dist": d2}
	return melhor


func _input(e: InputEvent) -> void:
	if e.is_action_pressed("lancar_carta") and not Game.bloqueado() and not w._em_cena and (w.batalha == null or not w.batalha.ativa):
		get_viewport().set_input_as_handled()
		lancar()


## Escolhe a cor (ou usa a forçada) e lança no alvo mais perto.
func lancar(item_forcado := "", alvo_forcado: Dictionary = {}) -> void:
	if _ocupado:
		return
	var al := alvo_forcado if not alvo_forcado.is_empty() else alvo()
	if al.is_empty():
		w.aviso("Nenhum Faun ao alcance da Cartinha (chegue mais perto).")
		return
	if Game.total_cartas() <= 0:
		w.aviso("Sua Pasta está sem Cartinhas Faun. Compre mais na Loja da Cidade Central ou procure baús.")
		return
	_ocupado = true
	var vinc: float = al["s"]["vinculo"] if al["tipo"] == "selvagem" else 0.0
	var item := item_forcado
	if item == "":
		Game.abrir_modal()
		if al["tipo"] == "selvagem":
			al["s"]["parado"] = true
		var nome: String = GameData.faun(al["s"]["id"])["nome"] if al["tipo"] == "selvagem" else w.chefe.dados_chefe["nome"]
		var sel := SeletorItens.abrir(w, "Cartinhas Faun · %s" % nome, Captura.opcoes(vinc, false))
		item = await sel.escolhido
		Game.fechar_modal()
		if al["tipo"] == "selvagem":
			al["s"]["parado"] = false
	if item == "" or Game.qtd(item) <= 0 or not is_instance_valid(al["a"]):
		_ocupado = false
		return
	await w.animar_lancamento(al["a"].position)
	if not is_instance_valid(al["a"]):
		_ocupado = false
		return
	var de: Vector2 = w.projetar.call(w.jogador.position, 1.2) if w.projetar.is_valid() else Vector2(640, 400)
	var ate: Vector2 = w.projetar.call(al["a"].position, 0.8) if w.projetar.is_valid() else Vector2(640, 300)
	var lc := LancarCarta.voar(w, de, ate, item)
	await lc.chegou
	var r := Captura.tentar(item, vinc, false, _rng)
	if r["ok"]:
		await capturado(al, item)
	else:
		w.aviso(r["motivo"] + ("" if r["gastou"] else " A carta voltou para a pasta."))
		if is_instance_valid(al["a"]):
			al["a"].pular()
	_ocupado = false


## Captura bem-sucedida fora da batalha: a Faunpedia converte o Faun em carta.
func capturado(al: Dictionary, item: String) -> void:
	if al["tipo"] == "selvagem":
		var s: Dictionary = al["s"]
		var id: String = s["id"]
		var nome: String = GameData.faun(id)["nome"]
		Game.bioma_id = s["bioma"]
		Game.selvagem_nivel = int(s["nivel"])
		var rota := "vinculo" if item == "carta_verde" else "combate"
		var novo := Game.capturar(id, rota, float(s["vinculo"]))
		await CartaCaptura.revelar(w, id, nome, novo, GameData.bioma(s["bioma"]).get("nome", ""))
		w.selvagens.remover(s["a"])
		if novo and rota == "vinculo":
			Game.marcar_missao("amizade", s["bioma"])
		w.aviso("A Faunpedia registrou %s como carta na sua Pasta." % nome if novo else "Você já tem um %s na equipe." % nome)
		w.atualizar_missoes()
	else:
		var ch = w.chefe
		var id: String = ch.id_chefe()
		Game.bioma_id = ch.bid
		Game.selvagem_nivel = ch.nivel_chefe()
		Game.avistar(id, ch.bid)
		var novo2 := Game.capturar(id, "combate")
		await CartaCaptura.revelar(w, id, ch.dados_chefe["nome"], novo2, GameData.bioma(ch.bid).get("nome", ""))
		ch.chefe_ator.queue_free()
		Game.missoes["chefe"] = true
		w.vitoria_chefe()
