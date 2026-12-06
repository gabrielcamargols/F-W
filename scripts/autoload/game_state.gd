extends Node
## Estado da aventura: explorador, parceiro, equipe, Faunpedia e progresso da missão.

signal equipe_mudou
signal toque_detectado  # primeiro toque na tela (ex.: iPad, que o navegador anuncia como Mac)

const CENAS := {
	"menu": "res://scenes/main_menu.tscn",
	"explorador": "res://scenes/explorer_select.tscn",
	"lab": "res://scenes/lab.tscn",
	"trilha": "res://scenes/trail.tscn",
	"explorar": "res://scenes/explore.tscn",
	"mundo": "res://scenes/world.tscn",
	"batalha": "res://scenes/battle.tscn",
	"final": "res://scenes/end_screen.tscn",
}

var explorador_id := ""
var inicial_id := ""
var bioma_id := ""
var selvagem_id := ""          # encontro atual
var equipe: Array = []         # [{id, papel, bioma, nivel, xp, vinculo}] (o 1º do Bonder anda com você)
var selvagem_nivel := 1
var faunpedia: Dictionary = {} # id -> {status, bioma}
var registros: Array = []      # registros especiais (Bot Peralum)
var tutorial_bioma_visto := false
var pista_vista := false
var missao_concluida := false
var tentativas := 0
var pos_mapa := Vector2.INF   # onde o explorador estava no mapa (volta após batalha/fuga)
var visitou_mapa := false
var aviso_mapa := ""
var destino := ""
var biomas_liberados: Array = []   # vazio = ainda não escolheu (tudo aberto); depois só os liberados              # bioma marcado no mapa do laboratório (pino no minimapa)
var zona_atual := ""           # "cidade", id do bioma ou "mar"
var mundo_gen: WorldGen        # mundo gerado (cache entre cenas)
var rng := RandomNumberGenerator.new()
# ---------- demo: vínculo, itens, missões do bioma ----------
var itens := {}                 # chave do item (config.itens) -> quantidade
var moedas := 0
var amarelas_obtidas := 0       # teto de Cartinhas Amarelas na campanha inteira
var equipamentos := {}          # item de equipamento -> id do Faun que o veste
var maleta_cargas := 0
var baus_abertos: Array = []    # chaves dos baús já abertos
var missoes_pagas: Array = []   # missões que já deram recompensa
var pasta_ordem := "chegada"    # chegada, nome, elemento, nivel
var liberados: Array = []       # ids que o jogador liberou pela Faunpedia
var missoes := {}               # amizade, captura_combate, selo, chefe -> bool
var selo_ordem: Array = []      # pedestais ativados (puzzle)
var lutas := 0                  # quantas lutas no mapa (a 1ª ensina)
var formas_vistas := {}         # id -> [formas que o jogador já viu] (Faunpedia não revela ascensões futuras)
var missoes_por_bioma := {}     # bioma já vencido -> missões concluídas nele
# ---------- jogo salvo ----------
const ARQ_SALVO := "user://salvo.txt"
const CAMPOS_SALVOS := ["explorador_id", "inicial_id", "bioma_id", "equipe", "faunpedia", "registros",
	"tutorial_bioma_visto", "pista_vista", "missao_concluida", "tentativas", "visitou_mapa", "destino",
	"biomas_liberados", "itens", "moedas", "amarelas_obtidas", "equipamentos", "maleta_cargas", "baus_abertos",
	"missoes_pagas", "pasta_ordem", "liberados", "missoes", "selo_ordem", "lutas", "formas_vistas",
	"missoes_por_bioma", "pos_salva"]
var pos_salva := Vector2.INF    # onde o explorador estava no mapa na última gravação
var autosalvar := true          # testes desligam (não mexem no jogo salvo do jogador)
var _t_salvar := 0.0

var _modais := 0
var _fechou_ms := 0
var _fade: ColorRect
var _camada: CanvasLayer
var _trocando := false


func _ready() -> void:
	rng.randomize()
	get_tree().root.theme = UIKit.tema()
	HudFW.precarregar()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a != "--toque":
			autosalvar = false
	print("Relevo 3D (Terrain3D): ", "ligado" if Relevo.disponivel() else "desligado")
	_camada = CanvasLayer.new()
	_camada.layer = 100
	add_child(_camada)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camada.add_child(_fade)
	# Robô de teste opcional: godot --path . -- --autoteste cenario=...
	if "--vfx-previa" in OS.get_cmdline_user_args():
		var vp = load("res://tests/vfx_previa.gd").new()
		add_child(vp)
	if "--tour" in OS.get_cmdline_user_args():
		add_child(load("res://tests/tour.gd").new())
	if "--teste-mapa" in OS.get_cmdline_user_args():
		add_child(load("res://tests/teste_mapa_editavel.gd").new())
	if "--congelar-mapa" in OS.get_cmdline_user_args():
		add_child(load("res://tools/congelar_mapa.gd").new())
	if "--mundo-previa" in OS.get_cmdline_user_args():
		add_child(load("res://tests/mundo_previa.gd").new())
	if "--exportar-mapa2d" in OS.get_cmdline_user_args():
		Relevo.desligado = true
		add_child(load("res://tools/relevo_dump.gd").new())
	if "--importar-relevo" in OS.get_cmdline_user_args():
		add_child(load("res://tools/relevo_importar.gd").new())
	if "--relevo-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/relevo_teste.gd").new())
	if "--salvo-combate-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/salvo_combate_teste.gd").new())
	if "--chefe-acesso-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/chefe_acesso_teste.gd").new())
	if "--mapa-desenho-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/mapa_desenho_teste.gd").new())
	if "--arena-chefe-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/arena_chefe_teste.gd").new())
	if "--hud-canion-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/hud_canion_teste.gd").new())
	if "--lab-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/lab_teste.gd").new())
	if "--transicao-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/transicao_teste.gd").new())
	if "--nucleo-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/nucleo_teste.gd").new())
	if "--sprites-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/sprites_teste.gd").new())
	if "--salvar-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/salvar_teste.gd").new())
	if "--gah-dirs" in OS.get_cmdline_user_args():
		add_child(load("res://tests/gah_dirs.gd").new())
	if "--toque-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/toque_teste.gd").new())
	if "--itens-fotos" in OS.get_cmdline_user_args():
		add_child(load("res://tests/itens_fotos.gd").new())
	if "--itens-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/itens_teste.gd").new())
	if "--demo-teste" in OS.get_cmdline_user_args():
		add_child(load("res://tests/demo_test.gd").new())
	if "--autoteste" in OS.get_cmdline_user_args():
		var t = load("res://tests/play_test.gd").new()
		t.name = "AutoTeste"
		add_child(t)


# ---------- aventura ----------
func nova_aventura() -> void:
	explorador_id = ""
	inicial_id = ""
	bioma_id = ""
	selvagem_id = ""
	equipe.clear()
	faunpedia.clear()
	registros.clear()
	tutorial_bioma_visto = false
	pista_vista = false
	missao_concluida = false
	tentativas = 0
	pos_mapa = Vector2.INF
	visitou_mapa = false
	aviso_mapa = ""
	destino = ""
	biomas_liberados = []
	zona_atual = ""
	_modais = 0
	var rg: Dictionary = GameData.cfg("itens_regras", {})
	itens = {}
	amarelas_obtidas = 0
	moedas = int(rg.get("moedas_iniciais", 0))
	equipamentos = {}
	baus_abertos = []
	missoes_pagas = []
	pasta_ordem = "chegada"
	liberados = []
	maleta_cargas = 0
	for k in (rg.get("outros_iniciais", {}) as Dictionary):
		dar_item(k, int(rg["outros_iniciais"][k]))
	maleta_cargas = int(rg.get("maleta_cargas", 3)) if itens.get("maleta", 0) > 0 else 0
	missoes = {}
	selo_ordem = []
	lutas = 0
	formas_vistas = {}
	missoes_por_bioma = {}
	pos_salva = Vector2.INF


func explorador() -> Dictionary:
	return GameData.exploradores.get(explorador_id, {})


func nome_inicial() -> String:
	return GameData.faun(inicial_id).get("nome", "")


func definir_inicial(id: String) -> void:
	inicial_id = id
	if not _na_equipe(id):
		equipe.append({"id": id, "papel": "Parceiro inicial", "bioma": "", "nivel": int(Progressao.cfg("nivel_inicial")), "xp": 0.0, "vinculo": 0.0})
	faunpedia[id] = {"status": "Parceiro inicial", "bioma": ""}
	ver_forma(id, forma_de(id))
	equipe_mudou.emit()


func novo_encontro() -> void:
	selvagem_id = GameData.sortear_selvagem(bioma_id, rng)
	selvagem_nivel = Progressao.sortear_nivel(nivel_de(inicial_id), rng)


func membro(id: String) -> Dictionary:
	for e in equipe:
		if e["id"] == id:
			return e
	return {}


func nivel_de(id: String) -> int:
	return int(membro(id).get("nivel", Progressao.cfg("nivel_inicial")))


func forma_de(id: String) -> String:
	return Progressao.forma(nivel_de(id))


## Depois de cada batalha: vínculo de quem lutou e, na vitória, XP (2% para o resto da equipe).
## Devolve o que mudou para a cena mostrar.
## mult = multiplicador de XP (chefe); equipe_toda = todos ganham o XP cheio (chefe).
func resultado_batalha(venceu: bool, lutador: String, nivel_selvagem: int, mult := 1.0, equipe_toda := false) -> Dictionary:
	var r := {"xp": 0, "nivel_antes": nivel_de(lutador), "nivel": nivel_de(lutador), "forma_antes": forma_de(lutador), "forma": forma_de(lutador), "vinculo": 0.0}
	var m := membro(lutador)
	if m.is_empty():
		return r
	var vb := float(Progressao.cfg("vinculo_por_batalha"))
	if equipe[0]["id"] == lutador:
		vb *= 1.0 + float(Progressao.cfg("vinculo_bonus_primeiro"))
	m["vinculo"] = minf(Progressao.VINCULO_MAX, float(m.get("vinculo", 0.0)) + vb)
	r["vinculo"] = vb
	if venceu:
		var xp_base := Progressao.xp_vitoria(int(m["nivel"]), nivel_selvagem)
		var bonus := Progressao.bonus_xp_vinculo(float(m["vinculo"]))
		var xp := xp_base * (1.0 + bonus) * mult
		r["xp"] = xp
		r["xp_base"] = xp_base
		r["bonus_vinculo"] = bonus
		r["vinculo_total"] = float(m["vinculo"])
		for e in equipe:
			_ganhar_xp(e, xp if (e == m or equipe_toda) else xp * float(Progressao.cfg("xp_equipe")))
	r["nivel"] = nivel_de(lutador)
	r["forma"] = forma_de(lutador)
	for e in equipe:
		ver_forma(e["id"], forma_de(e["id"]))
	equipe_mudou.emit()
	return r


func _ganhar_xp(e: Dictionary, xp: float) -> void:
	var nmax := int(Progressao.cfg("nivel_max"))
	if int(e.get("nivel", 1)) >= nmax:
		return
	e["xp"] = float(e.get("xp", 0.0)) + xp
	while int(e["nivel"]) < nmax and e["xp"] >= Progressao.xp_para_subir(int(e["nivel"])):
		e["xp"] -= Progressao.xp_para_subir(int(e["nivel"]))
		e["nivel"] = int(e["nivel"]) + 1


## O bioma atual tem mapa explorável (encontros aleatórios)?
func modo_exploracao() -> bool:
	return mundo_aberto() or GameData.bioma(bioma_id).has("mapa")


## Bioma liberado para o jogador? A cidade e o mar nunca bloqueiam.
func liberado(bid: String) -> bool:
	return bid == "cidade" or bid == "mar" or biomas_liberados.is_empty() or bid in biomas_liberados


# ---------- progressão de biomas ----------
## Bioma da campanha atual: o último liberado (missões, selo e chefe são dele).
func bioma_campanha() -> String:
	return String(biomas_liberados[-1]) if not biomas_liberados.is_empty() else ""


## Próximo bioma "ao lado" do atual, seguindo a volta do mapa (data/config.json → ordem_biomas).
func proximo_bioma() -> String:
	var ordem: Array = GameData.cfg("ordem_biomas", ["penhascos", "caldeira", "vale", "lagoa", "canion", "floresta"])
	var i := ordem.find(bioma_campanha())
	if i < 0:
		return ""
	for k in range(1, ordem.size()):
		var b: String = ordem[(i + k) % ordem.size()]
		if not b in biomas_liberados:
			return b
	return ""


## Depois do chefe: guarda as missões do bioma vencido e libera o próximo. Devolve o bioma liberado ("" = acabou).
func avancar_bioma() -> String:
	var atual := bioma_campanha()
	if atual != "":
		missoes_por_bioma[atual] = missoes.duplicate()
	var prox := proximo_bioma()
	if prox == "":
		return ""
	biomas_liberados.append(prox)
	missoes = {}
	selo_ordem = []
	destino = prox
	return prox


## Missão só conta se aconteceu no bioma da campanha atual.
func marcar_missao(m: String, bioma: String) -> void:
	if bioma == "" or bioma == bioma_campanha():
		missoes[m] = true


func mundo_aberto() -> bool:
	return bool(GameData.cfg("mundo_aberto", true))


func cena_bioma() -> String:
	if mundo_aberto():
		return "mundo"
	return "explorar" if modo_exploracao() else "trilha"


func mundo() -> WorldGen:
	if mundo_gen == null:
		mundo_gen = WorldGen.new()
		const MAPA := "res://scenes/mapa/mundo.tscn"
		if bool(GameData.cfg("mapa_editavel", true)) and ResourceLoader.exists(MAPA):
			var raiz: Node = (load(MAPA) as PackedScene).instantiate()
			mundo_gen.carregar_cena(raiz, GameData.mundo)
			raiz.free()
		else:
			mundo_gen.gerar(GameData.mundo)
		if Relevo.disponivel():
			mundo_gen.relevo = Relevo.aplicar(mundo_gen)
		var lp: Dictionary = GameData.cfg("limpeza_2_5d", {})
		mundo_gen.limpar_2_5d(bool(lp.get("sem_arvores", true)), bool(lp.get("so_casas", true)))
	return mundo_gen


func avistar(id: String, bioma: String = "") -> void:
	if not faunpedia.has(id) or faunpedia[id]["status"] == "":
		faunpedia[id] = {"status": "Avistado", "bioma": bioma if bioma != "" else bioma_id}
	ver_forma(id, "Bebê")


## Marca uma forma como vista (encontro, captura, ascensão).
func ver_forma(id: String, forma: String) -> void:
	if id == "" or forma == "":
		return
	if not formas_vistas.has(id):
		formas_vistas[id] = []
	if not (formas_vistas[id] as Array).has(forma):
		formas_vistas[id].append(forma)


## Formas que o jogador já viu deste Faun (inclui a forma atual de quem está na equipe).
func formas_vistas_de(id: String) -> Array:
	var r: Array = (formas_vistas.get(id, []) as Array).duplicate()
	if _na_equipe(id):
		var f := forma_de(id)
		if not r.has(f):
			r.append(f)
	return r


## Registra a captura uma única vez. Retorna false se já estava na equipe.
## Recruta o Faun. rota "vinculo": vínculo máximo (carta lançada com 100); rota "combate": vínculo menor.
## O nível (a força) é o mesmo nas duas rotas.
func capturar(id: String, rota: String = "combate", vinculo_atual: float = 0.0) -> bool:
	if _na_equipe(id):
		return false
	var dcfg: Dictionary = GameData.cfg("demo", {})
	var vinc := float(dcfg.get("vinculo_rota_amizade", 100)) if rota == "vinculo" else maxf(float(dcfg.get("vinculo_rota_combate", 20)), vinculo_atual)
	equipe.append({"id": id, "papel": "Equipe" if missao_concluida else "Primeira captura", "bioma": bioma_id, "nivel": selvagem_nivel, "xp": 0.0, "vinculo": vinc, "rota": rota})
	faunpedia[id] = {"status": "Capturado", "bioma": bioma_id}
	ver_forma(id, Progressao.forma(selvagem_nivel))
	missao_concluida = true
	equipe_mudou.emit()
	return true


func _na_equipe(id: String) -> bool:
	for e in equipe:
		if e["id"] == id:
			return true
	return false


func registrar(reg: Dictionary) -> void:
	for r in registros:
		if r["id"] == reg["id"]:
			return
	registros.append(reg)


# ---------- modais / bloqueio de controle ----------
## Controles de toque: automático em celular/tablet; "-- --toque" força no desktop.
var _toque_visto := false


func toque() -> bool:
	return _toque_visto or OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") \
		or (OS.has_feature("web") and DisplayServer.is_touchscreen_available()) or "--toque" in OS.get_cmdline_user_args()


func _input(e: InputEvent) -> void:
	if not _toque_visto and (e is InputEventScreenTouch or e is InputEventScreenDrag):
		var antes := toque()
		_toque_visto = true
		if not antes:
			toque_detectado.emit()


func abrir_modal() -> void:
	_modais += 1


func fechar_modal() -> void:
	_modais = maxi(0, _modais - 1)
	if _modais == 0:
		_fechou_ms = Time.get_ticks_msec()


## True logo após fechar uma fala/painel: evita que o mesmo E dispare outra ação.
func recem_fechado() -> bool:
	return Time.get_ticks_msec() - _fechou_ms < 350


# ---------- jogo salvo ----------
func tem_salvo() -> bool:
	return FileAccess.file_exists(ARQ_SALVO)


func salvar() -> bool:
	if inicial_id == "" or explorador_id == "":
		return false
	var cena := get_tree().current_scene
	if cena and cena.has_method("posicao_para_salvar"):
		var p: Vector2 = cena.posicao_para_salvar()
		if p != Vector2.INF:
			pos_salva = p
	var d := {"versao": 1, "quando": Time.get_datetime_string_from_system(false, true)}
	for c in CAMPOS_SALVOS:
		var v = get(c)
		d[c] = v.duplicate(true) if v is Array or v is Dictionary else v
	var f := FileAccess.open(ARQ_SALVO, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(var_to_str(d))
	f.close()
	_t_salvar = 0.0
	return true


func ler_salvo() -> Dictionary:
	if not tem_salvo():
		return {}
	var v = str_to_var(FileAccess.get_file_as_string(ARQ_SALVO))
	return v if v is Dictionary else {}


## Resumo para o menu: "Gah · Floresta Primordial · equipe 3 · 05/12 15:40".
func resumo_salvo() -> String:
	var d := ler_salvo()
	if d.is_empty():
		return ""
	var partes := [String(GameData.exploradores.get(d.get("explorador_id", ""), {}).get("nome", ""))]
	var bl: Array = d.get("biomas_liberados", [])
	if not bl.is_empty():
		partes.append(String(GameData.bioma(bl[-1]).get("nome", "")))
	partes.append("equipe %d" % (d.get("equipe", []) as Array).size())
	var q: String = d.get("quando", "")
	if q.length() >= 16:
		partes.append("%s/%s %s" % [q.substr(8, 2), q.substr(5, 2), q.substr(11, 5)])
	return " · ".join(partes.filter(func(x): return x != ""))


## Carrega o jogo salvo e volta para o mapa onde o explorador estava.
func continuar() -> bool:
	var d := ler_salvo()
	if d.is_empty():
		return false
	nova_aventura()
	for c in CAMPOS_SALVOS:
		if d.has(c):
			var atual = get(c)
			var v = d[c]
			if atual is Dictionary and v is Dictionary or atual is Array and v is Array or typeof(atual) == typeof(v):
				set(c, v)
	pos_mapa = pos_salva
	visitou_mapa = true
	tutorial_bioma_visto = true
	equipe_mudou.emit()
	ir(cena_bioma())
	return true


func _process(dt: float) -> void:
	if not autosalvar:
		return
	_t_salvar += dt
	if _t_salvar >= float(GameData.cfg("autosalvar_segundos", 15.0)):
		_t_salvar = 0.0
		var cena := get_tree().current_scene
		if cena and cena.has_method("pode_salvar") and cena.pode_salvar():
			salvar()


func _notification(what: int) -> void:
	# fechar a janela, trocar de app no celular ou de aba no navegador: grava na hora
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		salvar_agora()


## Grava se a cena atual permitir (fora de luta e de cena roteirizada).
func salvar_agora() -> void:
	if not autosalvar:
		return
	var cena := get_tree().current_scene if is_inside_tree() else null
	if cena and cena.has_method("pode_salvar") and cena.pode_salvar():
		salvar()


func bloqueado() -> bool:
	return _modais > 0 or _trocando


# ---------- cenas ----------
func ir(cena: String) -> void:
	if _trocando:
		return
	_trocando = true
	_modais = 0
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.35)
	await tw.finished
	get_tree().change_scene_to_file(CENAS[cena])
	await get_tree().process_frame
	await get_tree().process_frame
	var tw2 := create_tween()
	tw2.tween_property(_fade, "color:a", 0.0, 0.35)
	await tw2.finished
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trocando = false


## Camada de interface por cima da cena atual (um Control com o tema do jogo dentro de uma CanvasLayer).
func camada_ui() -> Control:
	var cena := get_tree().current_scene
	var c := cena.get_node_or_null("UILayer/Raiz")
	if c == null:
		var l := CanvasLayer.new()
		l.name = "UILayer"
		l.layer = 10
		cena.add_child(l)
		c = Control.new()
		c.name = "Raiz"
		c.theme = get_tree().root.theme
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.position = Vector2.ZERO
		c.size = Vector2(1280, 720)
		l.add_child(c)
	return c


func abrir_faunpedia(foco: String = "", so_ficha: bool = false, aba: String = "faunpedia") -> Node:
	var fp = load("res://scripts/ui/faunpedia.gd").new()
	fp.foco = foco
	fp.so_ficha = so_ficha
	fp.aba = aba
	camada_ui().add_child(fp)
	return fp


## Mochila do explorador: abas Pasta (cartas), Itens e Faunpedia.
func abrir_mochila(aba: String = "pasta") -> Node:
	return abrir_faunpedia(inicial_id, false, aba)


# ---------- itens ----------
func regra(chave: String, padrao = 0.0):
	return GameData.cfg("itens_regras", {}).get(chave, padrao)


func qtd(item: String) -> int:
	return int(itens.get(item, 0))


func total_cartas() -> int:
	var n := 0
	for c in ["carta_verde", "carta_vermelha", "carta_azul", "carta_amarela"]:
		n += qtd(c)
	return n


## Dá itens ao jogador. Respeita o teto de Cartinhas Amarelas da campanha. Devolve quantos entraram.
func dar_item(item: String, n: int = 1) -> int:
	if item == "moedas":
		moedas += n
		return n
	if item == "carta_amarela":
		var teto := int(regra("amarela_teto_campanha", 4))
		n = clampi(n, 0, teto - amarelas_obtidas)
		amarelas_obtidas += n
	if n <= 0:
		return 0
	itens[item] = qtd(item) + n
	if item == "maleta" and maleta_cargas <= 0:
		maleta_cargas = int(regra("maleta_cargas", 3))
	return n


func gastar_item(item: String, n: int = 1) -> bool:
	if qtd(item) < n:
		return false
	itens[item] = qtd(item) - n
	return true


## Aplica um pacote de recompensa {item: qtd, "moedas": n}. Devolve texto "2× Frutinha, 10 moedas".
func receber(pacote: Dictionary) -> String:
	var partes: Array = []
	for k in pacote:
		var got := dar_item(k, int(pacote[k]))
		if k == "moedas":
			partes.append("%d moedas" % got)
		elif got > 0:
			partes.append("%d× %s" % [got, nome_item(k)])
		elif k == "carta_amarela":
			partes.append("(Cartinha Amarela: limite da campanha atingido)")
	return ", ".join(partes)


func nome_item(item: String) -> String:
	return String(GameData.cfg("itens", {}).get(item, {}).get("nome", item))


## Recompensa de missão (uma vez por missão).
func pagar_missao(m: String) -> String:
	var chave := "%s:%s" % [bioma_campanha(), m]  # cada bioma paga as suas missões
	if missoes_pagas.has(chave):
		return ""
	var tab: Dictionary = regra("recompensa_missao", {})
	if not tab.has(m):
		return ""
	missoes_pagas.append(chave)
	return receber(tab[m])


func equipado_em(item: String) -> String:
	var id: String = equipamentos.get(item, "")
	return id if _na_equipe(id) else ""


func tem_equipado(fid: String, item: String) -> bool:
	return equipado_em(item) == fid and qtd(item) > 0


## A Faunpedia libera o Faun: volta para a natureza e sai da Pasta.
func liberar(id: String) -> bool:
	if id == inicial_id or not _na_equipe(id):
		return false
	for i in equipe.size():
		if equipe[i]["id"] == id:
			equipe.remove_at(i)
			break
	faunpedia[id] = {"status": "Liberado", "bioma": faunpedia.get(id, {}).get("bioma", "")}
	liberados.append(id)
	for k in equipamentos.keys():
		if equipamentos[k] == id:
			equipamentos.erase(k)
	equipe_mudou.emit()
	return true
