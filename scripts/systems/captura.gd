class_name Captura
extends RefCounted
## Regras das Cartinhas Faun (contra selvagens e chefes):
##  Verde: captura imediata com Vínculo máximo · Vermelha: 80% depois de derrotar o alvo
##  Azul: 50% em qualquer situação · Amarela: 100% (teto de 4 na campanha, controlado em Game.dar_item)
## Chances e condições ficam em config.json → itens.<carta>.

const CORES := ["carta_verde", "carta_vermelha", "carta_azul", "carta_amarela"]


static func info(item: String) -> Dictionary:
	return GameData.cfg("itens", {}).get(item, {})


## pode = a condição da cor foi atendida (senão a carta volta para a pasta, sem gastar).
static func avaliar(item: String, vinculo: float, derrotado: bool) -> Dictionary:
	var d := info(item)
	var cond: String = d.get("condicao", "qualquer")
	var r := {"pode": true, "chance": float(d.get("chance", 0.0)), "motivo": ""}
	match cond:
		"vinculo_max":
			if vinculo < Progressao.VINCULO_MAX:
				r["pode"] = false
				r["motivo"] = "A Verde só funciona com Vínculo máximo (%d/100)." % int(vinculo)
		"derrotado":
			if not derrotado:
				r["pode"] = false
				r["motivo"] = "A Vermelha só funciona depois de derrotar o alvo."
	return r


## Lança a carta: {ok, gastou, motivo, chance}
static func tentar(item: String, vinculo: float, derrotado: bool, rng: RandomNumberGenerator) -> Dictionary:
	var av := avaliar(item, vinculo, derrotado)
	if not av["pode"]:
		return {"ok": false, "gastou": false, "motivo": av["motivo"], "chance": 0.0}
	var ok: bool = rng.randf() < float(av["chance"])
	var gasta: bool = ok or bool(Game.regra("consome_na_falha", true))
	if gasta:
		Game.gastar_item(item)
	return {"ok": ok, "gastou": gasta, "chance": av["chance"],
		"motivo": "" if ok else "A carta brilhou, mas o Faun escapou (%d%% de chance)." % int(float(av["chance"]) * 100)}


## Opções para o seletor (só as cores que o jogador tem). Marca as que não funcionam agora.
static func opcoes(vinculo: float, derrotado: bool) -> Array:
	var r: Array = []
	for c in CORES:
		var n := Game.qtd(c)
		if n <= 0:
			continue
		var av := avaliar(c, vinculo, derrotado)
		var sub := "%d%%" % int(float(av["chance"]) * 100) if av["pode"] else ("Vínculo máx." if c == "carta_verde" else "após vitória")
		r.append({"chave": c, "rotulo": "%s (%d)" % [info(c).get("nome", c).trim_prefix("Cartinha Faun "), n], "sub": sub,
			"arte": info(c).get("arte", ""), "icone": "card", "cor": HudFW.CORES_CARTA.get(c, HudFW.CREME), "ativo": true, "fraco": not av["pode"]})
	return r
