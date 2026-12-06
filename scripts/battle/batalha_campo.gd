class_name BatalhaCampo
extends Node
## Batalha no próprio mapa, em ação direta (estilo FF XII / MH Stories, com esquiva de soulslike).
## Regras do Gah:
##  - Atributos das fichas (Vida, Ataque, Defesa, Carga) escalados pelo nível; bônus de bioma mantido.
##  - Sem D6: dano = Ataque − Defesa (pode ser 0). "direto" e "perda_vida" ignoram a Defesa.
##  - Golpes têm recarga; golpes e esquiva gastam estamina.
##  - Carga +1 por golpe que acerta (fora o especial); cheia, libera o especial, que zera a carga.
##  - Na luta você controla o Faun; o explorador dá os comandos e (futuramente) usa itens.
## Tempos, distâncias e custos: data/config.json → batalha_campo (provisórios).

signal terminou(venceu: bool)

const T := 64.0
const PASSOS_OFENSIVOS := ["ataque", "direto", "perda_vida", "quebra_def", "guarda_punch"]

var w  # world.gd
var cfg: Dictionary
var ativa := false
var aliado: Comb
var selvagem: Comb
var selvagem_ator: Actor
var dados_selvagem: Dictionary
var centro := Vector2.ZERO
var _fim := false
var _rng := RandomNumberGenerator.new()
var _golpes_lote := preload("res://scripts/battle/golpes_lote.gd").new(self)
var _proj: Array = []     # projéteis em voo
var _decal: Node2D       # desenhos no chão (avisos, arena)
var hud: CanvasLayer
var _h := {}              # elementos do HUD
var _flutuantes: Array = []
var mira_mouse := false   # no PC, o mouse aponta a direção dos golpes do Faun
var mira_toque := Vector2.ZERO  # celular: direção escolhida arrastando o botão do golpe
var mirando := {}         # celular: golpe sendo mirado agora {tipo, i, dir}
var hud_toque: HudToqueBatalha
var chefe := false        # luta de chefe: a equipe entra em sequência
var tutorial := false     # 1ª luta: ensina a esquiva e o bônus de bioma
var _tut_esquiva_feita := false
var _tut_pausa := false
var aliado_id := ""       # Faun que está lutando agora
var caidos: Array = []    # ids da equipe que já caíram (chefe)
var _atores_extra: Array = []
# chefe: fases de fúria (config demo.chefe)
var cfg_chefe: Dictionary = {}
var fase := 0                 # 0 = normal; 1, 2... = fases de fúria
var _ritmo := 1.0             # × tempo entre golpes do chefe
var _aviso_mult := 1.0        # × tempo da marca vermelha
var _vel_mult := 1.0
var _combo := false
var _onda: Dictionary = {}    # onda de choque da mudança de fase: {t, raio, pos}
# núcleo do combate
var nc: Dictionary = {}       # config batalha_campo.nucleo
var sfx: SfxCombate
var _carga_t := -1.0          # segurando o ataque (pesado) desde... (-1 = não)
var _mult_dano := 1.0         # dano × (alvo atordoado)
var _part: Array = []         # partículas de impacto na tela
var _critico_atual := false


class Comb:
	var f: Fighter
	var a: Actor
	var lado := ""
	var est := 100.0
	var est_max := 100.0
	var est_espera := 0.0
	var cds := {}
	var estado := "livre"   # livre, preparo, ativo, esquiva, recupera, caido
	var t := 0.0
	var invul := 0.0
	var buff_def_t := 0.0
	var imune_t := 0.0
	var olhar := Vector2.RIGHT
	var empurrao := Vector2.ZERO
	var golpe: Dictionary = {}
	var golpe_esp := false
	var acertou := false
	var dash_dir := Vector2.ZERO
	var dash_vel := 0.0
	var protetor := false     # veste o Protetor de Cristal
	var protetor_t := 0.0     # recarga restante do Protetor
	var capa := false         # veste a Capa de Bioma
	var aviso: Node2D
	var lote: Dictionary = {}
	var eco_t := 0.0
	var eco_alvo := 0
	var soltou_rebate := false
	var chave_golpe := ""     # basico, pesado, hab_0..2, especial (escolhe a animação da folha)
	# núcleo do combate (Doc. de Design §2–3)
	var postura := 100.0      # barra de postura: zerou = atordoado (STAGGERED)
	var postura_max := 100.0
	var postura_espera := 0.0 # sem pressão por este tempo, a postura volta
	var cong_t := 0.0         # hitstop: congelado por alguns quadros
	var parry_t := 0.0        # janela de aparar aberta
	var pesado := false       # o golpe atual é o ataque pesado


func c(chave: String, padrao = 0.0):
	return cfg.get(chave, padrao)


# =====================================================================
# início
# =====================================================================
## Zona de batalha: um círculo do próprio mapa. Quem está fora não entra nem interfere.
func raio_zona() -> float:
	return float(c("raio_arena", 480))


func na_zona(p: Vector2, margem := 0.0) -> bool:
	return ativa and p.distance_to(centro) < raio_zona() + margem


func iniciar(p_w, ator_selvagem: Actor, dados: Dictionary) -> void:
	w = p_w
	chefe = bool(dados.get("chefe", false))
	tutorial = Game.lutas == 0 and not chefe
	Game.lutas += 1
	cfg = GameData.cfg("batalha_campo", {})
	nc = c("nucleo", {})
	if sfx == null:
		sfx = SfxCombate.new()
		add_child(sfx)
	_rng.randomize()
	selvagem_ator = ator_selvagem
	dados_selvagem = dados
	Game.bioma_id = dados["bioma"]
	Game.selvagem_id = dados["id"]
	Game.selvagem_nivel = int(dados["nivel"])
	Game.avistar(dados["id"])
	var bioma: Dictionary = GameData.bioma(dados["bioma"])
	aliado_id = Game.inicial_id
	aliado = _comb(aliado_id, "aliado", w.parceiro, bioma, Game.nivel_de(aliado_id))
	selvagem = _comb(dados["id"], "boss" if chefe else "selvagem", ator_selvagem, bioma, int(dados["nivel"]))
	selvagem.lado = "selvagem"
	if chefe:
		cfg_chefe = GameData.cfg("demo", {}).get("chefe", {})
		var mv := float(cfg_chefe.get("mult_vida", 3.0))
		selvagem.f.vida_max = int(round(selvagem.f.vida_max * mv))
		selvagem.f.vida = selvagem.f.vida_max
		selvagem.f.atq += int(cfg_chefe.get("bonus_ataque", 0))
		selvagem.f.def_base += int(cfg_chefe.get("bonus_defesa", 0))
		selvagem.f.nome = String(dados.get("nome_chefe", selvagem.f.nome))
	# separa os dois: o Faun à frente do explorador, o selvagem a uma distância de luta
	var eixo: Vector2 = ator_selvagem.position - w.jogador.position
	if eixo.length() < 1.0:
		eixo = Vector2.RIGHT
	eixo = eixo.normalized()
	var p_al: Vector2 = w.jogador.position + eixo * 70.0
	var p_se: Vector2 = p_al + eixo * (230.0 * (float(cfg_chefe.get("alcance_mult", 1.0)) if chefe else 1.0))
	if not w.livre(p_se):
		p_se = ator_selvagem.position
	if not w.livre(p_al):
		p_al = w.parceiro.position
	var tw0: Tween = w.create_tween().set_parallel()
	tw0.tween_property(w.parceiro, "position", p_al, 0.35)
	tw0.tween_property(ator_selvagem, "position", p_se, 0.35)
	centro = (p_al + p_se) / 2.0
	w.parceiro.set_meta("segue", false)
	ativa = true
	_decal = Node2D.new()
	_decal.z_index = 5
	_decal.draw.connect(_desenhar_chao)
	var camada: Node = _camada_chao()
	camada.add_child(_decal)
	mira_mouse = not Game.toque()
	# o explorador fica em segundo plano na luta (os Fauns aparecem primeiro)
	if is_instance_valid(w.jogador):
		var tj: Tween = w.jogador.create_tween()
		tj.tween_property(w.jogador, "modulate", Color(0.78, 0.84, 0.88, float(c("explorador_alfa_luta", 0.55))), 0.3)
	_montar_hud()
	if chefe:
		_mensagem("Chefe: %s, nível %d!" % [selvagem.f.nome, selvagem.f.nivel], Color("ff9cf2"), 30)
	else:
		_mensagem("%s selvagem, nível %d!" % [selvagem.f.nome, selvagem.f.nivel], UIKit.DOURADO)
	selvagem.estado = "recupera"
	selvagem.t = 1.0  # um respiro antes do primeiro golpe
	_anunciar_bonus_bioma(bioma)
	if tutorial:
		selvagem.t = 1.6
		_dica("Primeira luta! Você controla %s. Mova, ataque e fique de olho no chão:\na marca VERMELHA mostra onde o golpe do inimigo vai cair." % aliado.f.nome, 4.5)


## Vantagem ambiental: só o bioma dá bônus (elementos não têm vantagem entre si).
func _anunciar_bonus_bioma(bioma: Dictionary) -> void:
	var linhas: Array = []
	for k in [aliado, selvagem]:
		if k.f.bonus.is_empty():
			continue
		var partes: Array = []
		for at in k.f.bonus:
			partes.append("+%d %s" % [int(k.f.bonus[at]), {"ataque": "Ataque", "defesa": "Defesa", "vida": "Vida"}.get(at, at)])
		linhas.append(("%s veste a Capa de Bioma (%s): %s" if k.capa else "%s está em casa (%s): %s") % [k.f.nome, bioma.get("nome", ""), ", ".join(partes)])
	if linhas.is_empty():
		if tutorial:
			linhas.append("Nenhum dos dois é do elemento deste bioma: sem bônus de bioma aqui.")
		else:
			return
	var txt := "Bônus de bioma: " + " · ".join(linhas)
	if tutorial:
		txt += "\nLutar no bioma do seu elemento deixa o Faun mais forte. Elementos não têm vantagem entre si."
	await get_tree().create_timer(4.8 if tutorial else 1.6).timeout
	if ativa:
		_dica(txt, 5.0)


func _comb(id: String, lado: String, a: Actor, bioma: Dictionary, nivel: int) -> Comb:
	var k := Comb.new()
	k.f = Fighter.new()
	k.f.setup(id, GameData.faun(id), lado, bioma, nivel)
	k.a = a
	k.lado = lado
	if lado == "aliado":
		k.protetor = Game.tem_equipado(id, "protetor")
		k.capa = Game.tem_equipado(id, "capa") and k.f.forcar_bioma(bioma)
	k.est_max = float(c("estamina_max", 100))
	k.est = k.est_max
	var nuc: Dictionary = c("nucleo", {})
	k.postura_max = float(nuc.get("postura_max_chefe" if lado == "boss" else "postura_max", 100))
	k.postura = k.postura_max
	return k


func _camada_chao() -> Node:
	var n: Node = w.get_node_or_null("DecalquesChao")
	if n == null and w.m3d and w.m3d.vp:
		n = w.m3d.vp.get_node_or_null("DecalquesChao")
	return n if n else w.mundo


## Ponto do mapa sob o mouse.
func mouse_mundo() -> Vector2:
	var tela := get_viewport().get_mouse_position()
	if w.m3d:
		return w.m3d.tela_para_mundo(tela, w.m3d._altura_px(aliado.a.position))
	return w.get_canvas_transform().affine_inverse() * tela


## Direção do Faun até o mouse (ou a direção atual se o mouse estiver em cima dele).
func dir_mouse() -> Vector2:
	var m := mouse_mundo()
	if m == Vector2.INF:
		return aliado.olhar
	var d := m - aliado.a.position
	return d.normalized() if d.length() > 8.0 else aliado.olhar


func oponente(k: Comb) -> Comb:
	return selvagem if k == aliado else aliado


# =====================================================================
# laço
# =====================================================================
func _physics_process(dt: float) -> void:
	if not ativa:
		return
	if Game.bloqueado():
		return
	for k in [aliado, selvagem]:
		_tick(k, dt)
	aliado.protetor_t = maxf(0.0, aliado.protetor_t - dt)
	if not _fim:
		_golpes_lote.atualizar_eventos(dt)
		if not _fim:
			_golpes_lote.atualizar(aliado, dt)
		if not _fim:
			_golpes_lote.atualizar(selvagem, dt)
	if not _fim and chefe:
		_checar_fase()
		_atualizar_onda(dt)
	if _carga_t >= 0.0:
		_carga_t += dt
	if w.m3d and is_instance_valid(aliado.a) and is_instance_valid(selvagem.a):
		w.m3d.definir_luta(centro, float(c("raio_arena", 480)), [aliado.a.position, selvagem.a.position], c("clareira_biomas", ["canion"]))
	if not _fim:
		_controle_jogador(dt)
		_ia_selvagem(dt)
	_projeteis(dt)
	_mover_ator(aliado, dt)
	_mover_ator(selvagem, dt)
	_atualizar_hud(dt)
	_decal.queue_redraw()
	# câmera entre os dois
	w.foco_camera = (aliado.a.position + selvagem.a.position) / 2.0 * 0.6 + w.jogador.position * 0.4


func _tick(k: Comb, dt: float) -> void:
	# hitstop: o combatente atingido fica parado alguns quadros (partículas e som seguem)
	if k.cong_t > 0.0:
		k.cong_t -= dt
		if k.cong_t <= 0.0:
			k.a.process_mode = Node.PROCESS_MODE_INHERIT
		return
	k.parry_t = maxf(0.0, k.parry_t - dt)
	# postura volta devagar fora de pressão
	if k.postura_espera > 0.0:
		k.postura_espera -= dt
	elif k.estado != "atordoado":
		k.postura = minf(k.postura_max, k.postura + float(nc.get("postura_regen_s", 18)) * dt)
	for n in k.cds.keys():
		k.cds[n] = maxf(0.0, k.cds[n] - dt)
	k.invul = maxf(0.0, k.invul - dt)
	k.imune_t = maxf(0.0, k.imune_t - dt)
	if k.buff_def_t > 0.0:
		k.buff_def_t -= dt
		if k.buff_def_t <= 0.0:
			k.f.buff_def_temp = 0
	if k.est_espera > 0.0:
		k.est_espera -= dt
	else:
		k.est = minf(k.est_max, k.est + float(c("estamina_regen_s", 32)) * dt)
	if k.estado == "caido":
		return
	k.t -= dt
	match k.estado:
		"preparo":
			if k.t <= 0.0:
				_disparar(k)
		"ativo":
			if k.dash_vel > 0.0:
				_checar_contato(k)
			if k.t <= 0.0:
				k.dash_vel = 0.0
				k.estado = "recupera"
				k.t = float(c("recuperacao_aliado_s", 0.18)) if k.lado == "aliado" else float(c("recuperacao_selvagem_s", 0.7))
				if chefe and k == selvagem and _combo and _rng.randf() < 0.5:
					k.t *= 0.35   # fúria: emenda outro golpe quase sem respiro
					k.cds["pensar"] = 0.0
		"esquiva":
			if k.t <= 0.0:
				k.dash_vel = 0.0
				k.estado = "livre"
		"recupera":
			if k.t <= 0.0:
				k.estado = "livre"
		"aparando":
			if k.t <= 0.0:
				k.estado = "livre"
		"atordoado":
			if k.t <= 0.0:
				k.estado = "recupera"
				k.t = 0.25
				k.postura = k.postura_max * float(nc.get("postura_volta", 0.5))
				k.a.modulate = Color.WHITE


func _mover_ator(k: Comb, dt: float) -> void:
	var a := k.a
	if k.cong_t > 0.0:
		return
	var mov := Vector2.ZERO
	if k.dash_vel > 0.0:
		mov += k.dash_dir * k.dash_vel * dt
	var forte := k.empurrao.length() > 230.0
	if k.empurrao.length() > 1.0:
		mov += k.empurrao * dt
		k.empurrao = k.empurrao.lerp(Vector2.ZERO, clampf(dt * 8.0, 0, 1))
	if mov != Vector2.ZERO:
		var antes := a.position
		_deslocar(k, mov)
		# empurrado com força contra obstáculo (pedra, árvore, borda): dano de postura e hitstop
		if forte and a.position.distance_to(antes) < mov.length() * 0.4 and k.estado != "caido":
			k.empurrao = Vector2.ZERO
			_flutuante(a, "Bateu!", Color("ffb347"), 24)
			sfx.tocar("parede")
			_congelar([k], float(nc.get("hitstop_pesado", 0.07)))
			w.tremer(float(nc.get("tremor_pesado", 0.4)))
			_postura(k, float(nc.get("postura_parede", 25)))
	a.set_meta("olhar_para", a.position + k.olhar * 40.0)
	a.direcao(k.olhar)
	a.definir_prof(w.escala_em(a.position.y))


func _deslocar(k: Comb, mov: Vector2) -> void:
	var novo := k.a.position + mov
	# arena: não sai do círculo
	var r := float(c("raio_arena", 480))
	if novo.distance_to(centro) > r:
		novo = centro + (novo - centro).normalized() * r
	if w.livre(novo):
		k.a.position = novo
	elif w.livre(k.a.position + Vector2(mov.x, 0)):
		k.a.position.x += mov.x
	elif w.livre(k.a.position + Vector2(0, mov.y)):
		k.a.position.y += mov.y


# =====================================================================
# jogador (controla o Faun)
# =====================================================================
func _controle_jogador(dt: float) -> void:
	var k := aliado
	var dir := Input.get_vector("mover_esq", "mover_dir", "mover_cima", "mover_baixo")
	if k.estado in ["livre", "recupera"] and not _golpes_lote.trava_movimento(k):
		if dir.length() > 0.1:
			var vel := float(c("vel_faun", 250)) * (0.55 if k.estado == "recupera" else 1.0)
			_deslocar(k, dir * vel * _golpes_lote.velocidade(k) * dt)
			k.olhar = dir.normalized()
			k.a.andando = true
		else:
			k.a.andando = false
			var para := selvagem.a.position - k.a.position
			if mira_mouse:
				k.olhar = dir_mouse()
			elif not mirando.is_empty() and mirando.get("dir", Vector2.ZERO) != Vector2.ZERO:
				k.olhar = mirando["dir"]
			elif para.length() > 1.0:
				k.olhar = k.olhar.slerp(para.normalized(), clampf(dt * 6.0, 0, 1))
	else:
		k.a.andando = k.estado == "esquiva"


func _input(e: InputEvent) -> void:
	if not ativa or _fim or Game.bloqueado():
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F1:
		_mostrar_atalhos(6.0)
		return
	if mira_mouse and e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			var sob := get_viewport().gui_get_hovered_control()
			if (sob != null and sob.mouse_filter != Control.MOUSE_FILTER_IGNORE) or (hud_toque and hud_toque.ocupa(e.position)):
				return  # clique num botão do HUD
			_carga_ini()
		else:
			_carga_soltar()
	elif mira_mouse and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
		acao("esquiva")
	elif mira_mouse and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_MIDDLE:
		acao("aparar")
	elif e.is_action_released("atacar"):
		_carga_soltar()
	elif e.is_action_pressed("aparar"):
		acao("aparar")
	elif e.is_action_released("hab_3") and golpe_do_botao("hab", 2).get("campo") == "rebate":
		_soltar_rebate()
	elif e.is_action_pressed("atacar"):
		_carga_ini()
	elif e.is_action_pressed("esquivar"):
		acao("esquiva")
	elif e.is_action_pressed("hab_1"):
		acao("hab", 0)
	elif e.is_action_pressed("hab_2"):
		acao("hab", 1)
	elif e.is_action_pressed("hab_3"):
		acao("hab", 2)
	elif e.is_action_pressed("especial"):
		acao("especial")
	elif e.is_action_pressed("itens"):
		acao("itens")
	elif e.is_action_pressed("lancar_carta"):
		acao("carta")
	elif e.is_action_pressed("fugir") or e.is_action_pressed("voltar"):
		acao("fugir")
	else:
		return
	get_viewport().set_input_as_handled()


## Golpe ligado a um botão (para nome, tipo e alcance da mira no celular).
func golpe_do_botao(tipo: String, i: int = 0) -> Dictionary:
	match tipo:
		"basico":
			return BattleEngine.ATAQUE_BASICO
		"hab":
			var habs := aliado.f.habilidades()
			return habs[i] if i < habs.size() else {}
		"especial":
			return aliado.f.especial()
	return {}


func golpe_em_continuacao(tipo: String, i: int) -> bool:
	return _golpes_lote.pode_repetir(aliado, golpe_do_botao(tipo, i))


func chave_do_botao(tipo: String, i: int = 0) -> String:
	return "basico" if tipo == "basico" else ("hab_%d" % i if tipo == "hab" else "especial")


## Celular: arrasto na tela (a partir do botão) → direção no mundo, vista da câmera.
func dir_da_tela(d: Vector2) -> Vector2:
	if d.length() < 1.0:
		return Vector2.ZERO
	if w.m3d and w.projetar.is_valid():
		var o: Vector2 = aliado.a.position
		var h: float = w.m3d._altura_px(o)
		var fs: Vector2 = w.projetar.call(o, 0.0)
		var m: Vector2 = w.m3d.tela_para_mundo(fs + d.normalized() * 140.0, h)
		if m != Vector2.INF and (m - o).length() > 1.0:
			return (m - o).normalized()
	return d.normalized()


## Celular: lança o golpe na direção mirada (Vector2.ZERO = mira automática no oponente).
func acao_mirada(tipo: String, i: int, dir: Vector2) -> void:
	mira_toque = dir
	acao(tipo, i)
	mira_toque = Vector2.ZERO


## Comando vindo do teclado ou dos botões da tela.
func _soltar_rebate() -> void:
	if ativa and not _fim:
		_golpes_lote.soltar_rebate(aliado)


func acao(tipo: String, i: int = 0) -> void:
	if not ativa or _fim:
		return
	var k := aliado
	match tipo:
		"basico":
			_tentar_golpe(k, BattleEngine.ATAQUE_BASICO, "basico", false)
		"pesado":
			_tentar_golpe(k, golpe_pesado(), "pesado", false)
		"aparar":
			_aparar(k)
		"hab":
			var habs := k.f.habilidades()
			if i < habs.size():
				_tentar_golpe(k, habs[i], "hab_%d" % i, false)
		"especial":
			if _golpes_lote.repetir(k, k.f.especial()):
				return
			if k.f.carga >= k.f.carga_max:
				_tentar_golpe(k, k.f.especial(), "especial", true)
			else:
				_mensagem("Carga %d/%d: acerte golpes para liberar o especial." % [k.f.carga, k.f.carga_max], Color("c9a7ff"))
		"esquiva":
			_esquivar(k)
		"itens":
			_menu_itens()
		"carta":
			_menu_carta(false)
		"fugir":
			_fugir()


func _esquivar(k: Comb) -> void:
	if not (k.estado == "livre" or k.estado == "recupera"):
		return
	if _tut_pausa:
		_fim_tut_esquiva(true)
	var custo := float(c("custo_esquiva", 25))
	if k.est < custo:
		_sem_folego(k)
		return
	_gastar(k, custo)
	var dir := Input.get_vector("mover_esq", "mover_dir", "mover_cima", "mover_baixo")
	if dir.length() < 0.1:
		dir = (k.a.position - oponente(k).a.position).normalized()  # para trás
	k.dash_dir = dir.normalized()
	var dur := float(c("esquiva_dur_s", 0.25))
	k.dash_vel = float(c("esquiva_dist", 150)) / dur
	k.estado = "esquiva"
	k.a.tocar("esquiva")
	k.t = dur
	k.invul = float(c("esquiva_invul_s", 0.32))
	k.a.pular()
	_rastro(k)
	sfx.tocar("esquiva", -6.0)


func _fim_tut_esquiva(desviou: bool) -> void:
	_tut_pausa = false
	_tut_esquiva_feita = true
	Engine.time_scale = 1.0
	if desviou:
		_dica("Isso! A esquiva deixa o Faun invulnerável por um instante.\nDepois do golpe o inimigo fica parado: é a hora de contra-atacar.", 4.0, Color("8ff0ff"))
	else:
		_dica("Ai! Da próxima vez, esquive quando a marca vermelha aparecer.", 3.0, Color("ff8d8d"))


func _gastar(k: Comb, v: float) -> void:
	k.est = maxf(0.0, k.est - v)
	k.est_espera = float(c("estamina_espera_s", 0.5))


func _sem_folego(k: Comb) -> void:
	if k.lado == "aliado":
		_flutuante(k.a, "Sem fôlego", Color("ffb347"))


# =====================================================================
# golpes
# =====================================================================
func _tipo(g: Dictionary) -> String:
	if g.has("campo"):
		return g["vfx"]["tipo"]
	var ofensivo := false
	for p in g.get("passos", []):
		if p["t"] in PASSOS_OFENSIVOS:
			ofensivo = true
	if not ofensivo:
		return "proprio"
	var v: Dictionary = g.get("vfx", {})
	var t: String = v.get("tipo", "corpo")
	if t in ["investida", "projetil", "feixe", "area", "quebra"]:
		return t
	if t in ["aura", "cura", "escudo"]:
		return "corpo"
	return "corpo"


func _tentar_golpe(k: Comb, g: Dictionary, chave: String, esp: bool) -> bool:
	if _golpes_lote.repetir(k, g):
		return true
	if _golpes_lote.trava_movimento(k):
		return false
	if not (k.estado == "livre" or k.estado == "recupera"):
		return false
	if k.cds.get(chave, 0.0) > 0.0:
		return false
	var custo := 0.0 if esp else (float(c("custo_basico", 8)) if chave == "basico" else (float(nc.get("custo_pesado", 22)) if chave == "pesado" else float(c("custo_habilidade", 18))))
	if k.est < custo:
		_sem_folego(k)
		return false
	_gastar(k, custo)
	k.cds[chave] = float(c("recarga_basico_s", 0.45)) if chave == "basico" else (float(nc.get("recarga_pesado_s", 0.8)) if chave == "pesado" else float(c("recarga_habilidade_s", 3.0)))
	k.pesado = chave == "pesado"
	if k.lado == "selvagem" and chave != "basico":
		k.cds[chave] *= 1.4
	k.golpe = g
	k.chave_golpe = chave
	k.soltou_rebate = false
	k.golpe_esp = esp
	k.acertou = false
	var alvo := oponente(k)
	var para := alvo.a.position - k.a.position
	if k.lado == "aliado" and mira_mouse:
		k.olhar = dir_mouse()   # o golpe vai para onde o mouse aponta
	elif k.lado == "aliado" and mira_toque != Vector2.ZERO:
		k.olhar = mira_toque    # o golpe vai para onde o dedo arrastou
	elif para.length() < 450.0 and para.length() > 1.0:
		k.olhar = para.normalized()   # mira suave no oponente
	k.estado = "preparo"
	if k.lado == "selvagem" and _tipo(g) == "proprio":
		k.t = 0.35  # preparo próprio (buff/cura): sem perigo, sem marca no chão
		_brilho(k.a, Color(1.4, 1.4, 0.8))
	elif k.lado == "selvagem":
		k.t = float(c("aviso_selvagem_s", 0.75)) * (1.25 if esp else 1.0) * (_aviso_mult if chefe else 1.0)
		_aviso(k)
		if tutorial and not _tut_esquiva_feita:
			_tut_pausa = true
			Engine.time_scale = 0.3
			_dica("Esquive agora!  %s" % ("Clique direito ou Espaço" if mira_mouse else ("Toque em ESQUIVA" if Game.toque() else "Espaço ou K")), 30.0, Color("ff8d8d"))
	else:
		k.t = float(nc.get("preparo_pesado_s", 0.22)) if k.pesado else float(c("preparo_aliado_s", 0.12))
		if k.pesado:
			k.a.amassar(0.6)
	_mensagem_golpe(k, g, esp)
	return true


func _alcance(tipo: String, k = null) -> float:
	var al: Dictionary = c("alcance", {})
	return (150.0 if tipo == "cone" else float(al.get(tipo, 90))) * (_mult_corpo(k) if k != null else 1.0)


## Chefe é grande: os golpes dele alcançam mais longe (demo.chefe.alcance_mult).
func _mult_corpo(k) -> float:
	return float(cfg_chefe.get("alcance_mult", 1.0)) if chefe and k == selvagem else 1.0


func _disparar(k: Comb) -> void:
	if _tut_pausa and k.lado == "selvagem":
		_fim_tut_esquiva(aliado.invul > 0.0)
	if k.aviso:
		k.aviso.queue_free()
		k.aviso = null
	var g := k.golpe
	var tipo := _tipo(g)
	k.estado = "ativo"
	k.t = 0.18
	k.a.set_meta("anim_unica", "attack")
	FaunSprites.tocar_golpe(k.a, k.chave_golpe)
	if g.has("campo") and tipo != "projetil" and g["campo"] != "raio":
		_golpes_lote.disparar(k)
		if k.soltou_rebate:
			_golpes_lote.soltar_rebate(k)
		if k.golpe_esp:
			k.f.carga = 0
			w.tremer(0.6)
		return
	match tipo:
		"proprio":
			_aplicar(k, k, g)
			_brilho(k.a, Color("ffe27a"))
		"corpo", "quebra":
			k.dash_dir = k.olhar
			k.dash_vel = 260.0
			k.t = 0.12
			_area_golpe(k, k.a.position + k.olhar * _alcance("corpo", k) * 0.55, _alcance("corpo", k) * 0.75)
		"investida":
			k.dash_dir = k.olhar
			var dur := 0.24
			k.dash_vel = _alcance("investida", k) / dur
			k.t = dur
		"area":
			_area_golpe(k, k.a.position, _alcance("area", k))
			_anel(k.a.position, _alcance("area", k), _cor_elem(k))
		"feixe":
			var fim := k.a.position + k.olhar * _alcance("feixe", k)
			_feixe(k, k.a.position, fim)
		"projetil":
			_atirar(k)
	if k.golpe_esp:
		k.f.carga = 0
		w.tremer(0.6)


func _area_golpe(k: Comb, p: Vector2, raio: float) -> void:
	var alvo := oponente(k)
	if alvo.a.position.distance_to(p) <= raio + 30.0 * _mult_corpo(alvo):
		_acertar(k, alvo)


func _checar_contato(k: Comb) -> void:
	if k.acertou:
		return
	var alvo := oponente(k)
	if alvo.a.position.distance_to(k.a.position) < 70.0 * maxf(_mult_corpo(alvo), _mult_corpo(k)):
		k.acertou = true
		k.dash_vel *= 0.3
		_acertar(k, alvo)


func _feixe(k: Comb, de: Vector2, ate: Vector2) -> void:
	var alvo := oponente(k)
	var q := Geometry2D.get_closest_point_to_segment(alvo.a.position, de, ate)
	if q.distance_to(alvo.a.position) < 44.0 * _mult_corpo(alvo):
		_acertar(k, alvo)
	var ln := {"de": de, "ate": ate, "t": 0.25, "cor": _cor_elem(k)}
	_raios.append(ln)


var _raios: Array = []
var _aneis: Array = []


func _atirar(k: Comb, dir := Vector2.ZERO, origem := Vector2.INF, destino := Vector2.INF,
		golpe: Dictionary = {}, especial = null, cor := Color.TRANSPARENT, alcance := 0.0,
		grupo: Dictionary = {}, limite := 0) -> void:
	var p := Actor.new()
	var d := k.olhar if dir == Vector2.ZERO else dir
	var cor_golpe := _cor_elem(k) if cor == Color.TRANSPARENT else cor
	var partida := k.a.position if origem == Vector2.INF else origem
	p.setup(_tex_bolinha(cor_golpe), 34.0)
	p.position = partida + d * 30.0
	p.sprite.position.y -= 26.0
	if p.sombra:
		p.sombra.visible = false
	w.mundo.add_child(p)
	_proj.append({"a": p, "de": k, "dir": d, "vel": 520.0,
		"resta": _alcance("projetil") if alcance <= 0.0 else alcance,
		"golpe": k.golpe if golpe.is_empty() else golpe, "esp": k.golpe_esp if especial == null else especial,
		"leve": not k.golpe_esp, "cor": cor_golpe, "destino": destino, "grupo": grupo, "limite": limite,
		"inicio": p.position, "curva": 0.0})


func _projeteis(dt: float) -> void:
	for pr in _proj.duplicate():
		var a: Actor = pr["a"]
		var k: Comb = pr["de"]
		var alvo := oponente(k)
		if _fim or k.f.vida <= 0 or (k != aliado and k != selvagem):
			_proj.erase(pr)
			a.queue_free()
			continue
		var antes := a.position
		var destino: Vector2 = pr["destino"]
		if destino == Vector2.INF:
			a.position += (pr["dir"] as Vector2) * float(pr["vel"]) * dt
		else:
			var inicio: Vector2 = pr["inicio"]
			var distancia := maxf(24.0, inicio.distance_to(destino))
			pr["curva"] = minf(1.0, float(pr["curva"]) + dt * float(pr["vel"]) / (distancia * 1.45))
			var curva: float = pr["curva"]
			var controle := inicio + (pr["dir"] as Vector2) * distancia * 0.85
			a.position = inicio.lerp(controle, curva).lerp(controle.lerp(destino, curva), curva)
		pr["resta"] -= a.position.distance_to(antes)
		var bloqueado := _golpes_lote.capturar_projetil(alvo, pr, antes, a.position)
		var bate := not bloqueado and a.position.distance_to(alvo.a.position) < 46.0 * _mult_corpo(alvo)
		var grupo: Dictionary = pr["grupo"]
		if bate and (pr["limite"] == 0 or int(grupo.get("acertos", 0)) < int(pr["limite"])):
			if _acertar(k, alvo, pr["golpe"], pr["esp"], antes.direction_to(a.position), 0, pr["golpe"].has("campo")) and pr["limite"] > 0:
				grupo["acertos"] = int(grupo.get("acertos", 0)) + 1
		if bloqueado or bate or pr["resta"] <= 0.0 or pr["curva"] >= 1.0 or not w.livre(a.position):
			_proj.erase(pr)
			a.queue_free()


## O golpe encostou no alvo: esquiva, escudo, imunidade ou efeito.
func _acertar(k: Comb, alvo: Comb, golpe: Dictionary = {}, especial = null,
		dir := Vector2.ZERO, extra := 0, personalizado := false) -> bool:
	if alvo.estado == "caido":
		return false
	if alvo.invul > 0.0:
		_flutuante(alvo.a, "Esquiva perfeita!" if alvo.lado == "aliado" else "Esquivou", Color("8ff0ff"))
		return false
	if alvo.parry_t > 0.0:
		_parry(alvo, k)
		return false
	if alvo.f.escudo > 0:
		alvo.f.escudo = 0
		_flutuante(alvo.a, "Bloqueou!", Color("8ff0ff"))
		return false
	var g := k.golpe if golpe.is_empty() else golpe
	var rebate := _golpes_lote.reducao_rebate(alvo, k)
	var pesado_hit := k.pesado and golpe.is_empty()
	var esp_hit: bool = k.golpe_esp if especial == null else especial
	var critico := pesado_hit or alvo.estado == "atordoado" or (alvo.estado == "recupera" and alvo.t > 0.5)
	_mult_dano = float(nc.get("dano_atordoado", 1.5)) if alvo.estado == "atordoado" else 1.0
	_critico_atual = critico
	_aplicar(k, alvo, g, extra, rebate)
	_mult_dano = 1.0
	_critico_atual = false
	_impacto(k, alvo, dir, pesado_hit, esp_hit, critico)
	_golpes_lote.eco(k, alvo, g)
	if not (k.golpe_esp if especial == null else especial):
		k.f.carga = mini(k.f.carga_max, k.f.carga + 1)
	if not (personalizado and chefe and alvo == selvagem):
		var firm := float(cfg_chefe.get("firmeza", 1.0)) if chefe and alvo == selvagem else 1.0
		alvo.empurrao = (k.olhar if dir == Vector2.ZERO else dir) * 260.0 * firm * (float(nc.get("pesado_empurrao", 1.8)) if pesado_hit else 1.0)
	_checar_fim()
	return true


# =====================================================================
# núcleo do combate: ataque pesado, aparar, postura, hitstop e "juice"
# =====================================================================
## Golpe pesado: o ataque básico com mais dano, mais empurrão e muito mais dano de postura.
func golpe_pesado() -> Dictionary:
	return {"nome": "Ataque Pesado", "texto": "Segure o ataque.", "passos": [{"t": "ataque", "dano_extra": int(nc.get("pesado_dano_extra", 2))}]}


func _carga_ini() -> void:
	_carga_t = 0.0


func _carga_soltar() -> void:
	if _carga_t < 0.0:
		return
	var segurou := _carga_t
	_carga_t = -1.0
	acao("pesado" if segurou >= float(nc.get("pesado_segurar_s", 0.35)) else "basico")


func carregando() -> float:
	return _carga_t


## Aparar (parry): janela curta; se o golpe chega nela, o atacante perde muita postura e fica aberto.
func _aparar(k: Comb) -> void:
	if not (k.estado == "livre" or k.estado == "recupera") or k.cds.get("aparar", 0.0) > 0.0:
		return
	var custo := float(nc.get("parry_custo", 12))
	if k.est < custo:
		_sem_folego(k)
		return
	_gastar(k, custo)
	k.cds["aparar"] = float(nc.get("parry_recarga_s", 0.5))
	k.estado = "aparando"
	k.parry_t = float(nc.get("parry_janela_s", 0.18))
	k.t = k.parry_t + float(nc.get("parry_erro_s", 0.35))   # errou o tempo: fica exposto um instante
	k.a.amassar(-0.4)
	_brilho(k.a, Color(0.8, 1.5, 2.2))


func _parry(defensor: Comb, atacante: Comb) -> void:
	defensor.parry_t = 0.0
	defensor.estado = "recupera"
	defensor.t = 0.05
	defensor.est = minf(defensor.est_max, defensor.est + 15.0)
	atacante.dash_vel = 0.0
	atacante.acertou = true
	atacante.estado = "recupera"
	atacante.t = float(nc.get("parry_punicao_s", 0.9))   # janela de contra-ataque
	atacante.empurrao = (atacante.a.position - defensor.a.position).normalized() * 220.0
	_flutuante(defensor.a, "Aparou!", Color("8ff0ff"), 34)
	sfx.tocar("parry")
	_branco(atacante.a)
	atacante.a.amassar(1.0)
	_particulas(atacante.a, (atacante.a.position - defensor.a.position), Color("bff6ff"), 10)
	_congelar([defensor, atacante], float(nc.get("hitstop_parry", 0.1)))
	w.tremer(float(nc.get("tremor_pesado", 0.4)))
	_postura(atacante, float(nc.get("postura_parry", 50)))


## Tira postura; zerou = atordoado (janela de punição e, mais tarde, de captura).
func _postura(k: Comb, v: float) -> void:
	if k.estado in ["caido", "atordoado"] or v <= 0.0:
		return
	k.postura = maxf(0.0, k.postura - v)
	k.postura_espera = float(nc.get("postura_espera_s", 2.0))
	if k.postura > 0.0:
		return
	# quebra de postura
	if is_instance_valid(k.aviso):
		k.aviso.queue_free()
	k.dash_vel = 0.0
	k.estado = "atordoado"
	k.t = float(nc.get("atordoado_chefe_s" if (chefe and k == selvagem) else ("atordoado_aliado_s" if k == aliado else "atordoado_s"), 2.2))
	k.a.modulate = Color(1.15, 1.1, 0.75)
	_mensagem("Postura quebrada!" if k == selvagem else "%s ficou tonto!" % k.f.nome, Color("ffd34d") if k == selvagem else Color("ff8d8d"), 30)
	_flutuante(k.a, "★ Atordoado", Color("ffd34d"), 30)
	sfx.tocar("quebra")
	_branco(k.a)
	_congelar([k], float(nc.get("hitstop_quebra", 0.1)))
	w.tremer(float(nc.get("tremor_quebra", 0.7)))


func _congelar(ks: Array, s: float) -> void:
	if s <= 0.0:
		return
	for k in ks:
		k.cong_t = maxf(k.cong_t, s)
		k.a.process_mode = Node.PROCESS_MODE_DISABLED


## Flash 100% branco por uma fração de segundo.
func _branco(a: Actor) -> void:
	var antes := a.modulate
	a.modulate = Color(8, 8, 8)
	var tw := a.create_tween()
	tw.tween_interval(float(nc.get("flash_s", 0.08)))
	tw.tween_callback(func():
		if is_instance_valid(a) and a.modulate.r > 4.0:
			a.modulate = antes if antes.r < 4.0 else Color.WHITE)


## Reação a um acerto: postura, flash, squash, partículas, hitstop, tremor e som (Doc. §2.2).
func _impacto(k: Comb, alvo: Comb, dir: Vector2, pesado_hit: bool, esp_hit: bool, critico: bool) -> void:
	var chave := "pesado" if pesado_hit else ("especial" if esp_hit else ("leve" if k.chave_golpe == "basico" else "habilidade"))
	var pv := float(nc.get("postura_" + chave, 12))
	if not k.f.bonus.is_empty():
		pv *= float(nc.get("bonus_bioma_postura", 1.3))   # em casa no bioma: quebra mais rápido
	var vetor := (alvo.a.position - k.a.position) if dir == Vector2.ZERO else dir
	_branco(alvo.a)
	alvo.a.amassar(1.0 if (pesado_hit or esp_hit) else 0.55)
	_particulas(alvo.a, vetor, _cor_elem(k), int(nc.get("particulas", 6)))
	sfx.tocar("pesado" if (pesado_hit or esp_hit) else "leve", -2.0 if k.lado == "aliado" else 0.0)
	if pesado_hit or esp_hit or critico:
		_congelar([k, alvo], float(nc.get("hitstop_pesado", 0.07)))
	if pesado_hit or critico:
		w.tremer(float(nc.get("tremor_pesado", 0.4)))
	elif chefe and k == selvagem:
		w.tremer(float(nc.get("tremor_chefe", 0.35)))
	# golpe pesado interrompe o aviso do inimigo (TELEGRAPH → HIT_REACT)
	if pesado_hit and alvo.estado == "preparo" and not (chefe and alvo == selvagem):
		if is_instance_valid(alvo.aviso):
			alvo.aviso.queue_free()
		alvo.estado = "recupera"
		alvo.t = 0.45
		_flutuante(alvo.a, "Interrompido!", Color("ffb347"), 24)
	_postura(alvo, pv)


## ~6 partículas saindo na direção oposta à do golpe (mostram de onde veio a força).
func _particulas(a: Actor, vetor: Vector2, cor: Color, n: int) -> void:
	var p0 := _tela(a, 0.55)
	var d := vetor.normalized() if vetor.length() > 0.1 else Vector2.UP
	if w.m3d and w.projetar.is_valid():
		var t1: Vector2 = w.projetar.call(a.position + d * 40.0, 0.5)
		var t0: Vector2 = w.projetar.call(a.position, 0.5)
		if (t1 - t0).length() > 0.5:
			d = (t1 - t0).normalized()
	for i in n:
		var r := ColorRect.new()
		var tam := _rng.randf_range(5, 10)
		r.size = Vector2(tam, tam)
		r.pivot_offset = r.size / 2.0
		r.color = cor.lightened(_rng.randf_range(0.1, 0.5))
		r.position = p0 - r.size / 2.0
		r.rotation = _rng.randf() * TAU
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(r)
		var ang := d.angle() + _rng.randf_range(-0.6, 0.6)
		var fim := p0 + Vector2.from_angle(ang) * _rng.randf_range(40, 95) + Vector2(0, _rng.randf_range(-10, 20))
		var tw := r.create_tween().set_parallel()
		tw.tween_property(r, "position", fim - r.size / 2.0, 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(r, "modulate:a", 0.0, 0.32).set_delay(0.1)
		tw.tween_property(r, "scale", Vector2(0.3, 0.3), 0.32)
		tw.chain().tween_callback(r.queue_free)


func _cor_elem(k: Comb) -> Color:
	var e: Dictionary = GameData.elemento(k.f.elemento)
	return e.get("cor", Color.WHITE)


# =====================================================================
# efeitos das fichas (sem D6)
# =====================================================================
func _aplicar(k: Comb, alvo: Comb, g: Dictionary, extra := 0, rebate := 0) -> void:
	var f := k.f
	var passos: Array = g.get("passos", [])
	if g.get("campo") in ["tomada", "rebate", "sifao"]:
		passos = [{"t": "ataque"}]
	for p in passos:
		match p["t"]:
			"ataque":
				var ign := int(p.get("ignora_def", 0))
				var dv := maxi(0, alvo.f.defesa() - ign)
				# ajuste de poder (demo): selvagens e chefes nunca ficam imunes aos golpes do seu Faun
				if k.lado == "aliado" and bool(GameData.cfg("demo", {}).get("ajuste_poder", true)):
					dv = mini(dv, maxi(0, f.ataque_atual() - 1))
				var dano := maxi(int(c("dano_minimo", 0)), f.ataque_atual() - dv) + int(p.get("dano_extra", 0))
				f.buff_atq_prox = 0
				_dano(alvo, maxi(0, dano + extra - rebate))
			"direto":
				_dano(alvo, maxi(0, int(p.get("dano", 1)) - rebate))
			"perda_vida":
				_dano(alvo, maxi(0, int(p.get("valor", 1)) - rebate), true)
			"quebra_def":
				var antes := alvo.f.quebra_def
				alvo.f.quebra_def = mini(int(p.get("max", 99)), alvo.f.quebra_def + int(p.get("valor", 1)))
				if alvo.f.quebra_def > antes:
					_flutuante(alvo.a, "−%d Def" % (alvo.f.quebra_def - antes), Color("ffb347"))
			"guarda_punch":
				var m := f.marcadores
				f.marcadores = 0
				_dano(alvo, m)
			"cura":
				_curar(k, int(p.get("valor", 1)))
			"cresce":
				if f.cresce < int(p.get("max", 4)):
					f.cresce += 1
					f.vida_max += int(p.get("valor", 1))
					f.vida += int(p.get("valor", 1))
					_flutuante(k.a, "+%d Vida" % int(p.get("valor", 1)), Color("7dff9a"))
			"buff_def":
				f.buff_def_temp += int(p.get("valor", 1))
				k.buff_def_t = float(c("duracao_turno_s", 6.0))
				_flutuante(k.a, "+%d Def" % int(p.get("valor", 1)), Color("8fd0ff"))
			"buff_atq":
				f.buff_atq_prox += int(p.get("valor", 1))
				_flutuante(k.a, "Próximo +%d Atq" % int(p.get("valor", 1)), Color("ffd27a"))
			"carga_extra":
				f.carga = mini(f.carga_max, f.carga + int(p.get("valor", 1)))
			"escudo":
				f.escudo = 1
				_flutuante(k.a, "Evita o próximo golpe", Color("8ff0ff"))
			"reducao":
				f.reducao = maxi(f.reducao, int(p.get("valor", 1)))
				_flutuante(k.a, "Dano −%d" % f.reducao, Color("8fd0ff"))
			"estado_def":
				f.estado_def = maxi(f.estado_def, int(p.get("valor", 1)))
				_flutuante(k.a, "+%d Def" % f.estado_def, Color("8fd0ff"))
			"def_por_turno":
				f.concha_ativa = true
				f.concha_val = mini(int(p.get("max", 4)), f.concha_val + int(p.get("valor", 1)))
				_flutuante(k.a, "Concha +%d Def" % f.concha_val, Color("8fd0ff"))
			"restaura_def":
				f.quebra_def = 0
				_flutuante(k.a, "Defesa restaurada", Color("8fd0ff"))
			"ninho":
				if f.vida < f.vida_max:
					_curar(k, 1)
				else:
					f.ninho_def += 1
					_flutuante(k.a, "+1 Def", Color("8fd0ff"))
			"cura_dado", "def_dado", "imune_dado":
				# Dependiam do D6 (Algodão da Vitalidade, Pedra sobre Pedra, Ritmo Jump): aguardando regra nova do Gah.
				_flutuante(k.a, "Efeito a definir", Color(1, 1, 1, 0.8))
			_:
				push_warning("Passo de efeito desconhecido: %s" % p["t"])


func _dano(alvo: Comb, v: int, sem_reducao := false) -> void:
	var f := alvo.f
	if not sem_reducao:
		v = maxi(0, v - f.reducao)
	if alvo.protetor and alvo.protetor_t <= 0.0 and v > 0 and alvo == aliado:
		var abs_v := mini(v, int(Game.regra("protetor_absorve", 3)))
		v -= abs_v
		alvo.protetor_t = float(Game.regra("protetor_recarga_s", 10.0))
		_flutuante(alvo.a, "Protetor −%d" % abs_v, Color("8ff0ff"), 24)
		_brilho(alvo.a, Color(0.7, 1.4, 1.6))
	if v > 0 and _mult_dano != 1.0:
		v = int(ceil(v * _mult_dano))
	if v > 0:
		f.vida = maxi(0, f.vida - v)
		f.marcadores += 1
		if f.vida <= 0:
			alvo.a.tocar("derrota", true)
		elif alvo.a.tocando() == "" or alvo.a.tocando() == "dano":
			alvo.a.tocar("dano")
		if _critico_atual:
			_flutuante(alvo.a, "-%d!" % v, Color("ffd34d"), 46)
		else:
			_flutuante(alvo.a, "-%d" % v, Color("ff5a5a"), 34)
	else:
		_flutuante(alvo.a, "0", Color(1, 1, 1, 0.85), 30)


func _curar(k: Comb, v: int) -> void:
	var antes := k.f.vida
	k.f.vida = mini(k.f.vida_max, k.f.vida + v)
	_flutuante(k.a, "+%d" % (k.f.vida - antes), Color("7dff9a"), 30)


# =====================================================================
# IA do selvagem: aproxima, avisa (brilho vermelho + marca no chão), golpeia e fica aberto
# =====================================================================
func _ia_selvagem(dt: float) -> void:
	var k := selvagem
	if k.estado != "livre" or _golpes_lote.trava_movimento(k):
		k.a.andando = false
		return
	var alvo := aliado
	var para := alvo.a.position - k.a.position
	var dist := para.length()
	if dist > 1.0:
		k.olhar = k.olhar.slerp(para.normalized(), clampf(dt * 5.0, 0, 1))
	# escolhe o golpe
	var opcoes: Array = []
	if k.f.carga >= k.f.carga_max:
		opcoes.append([k.f.especial(), "especial", true])
	var habs := k.f.habilidades()
	for i in habs.size():
		if k.cds.get("hab_%d" % i, 0.0) <= 0.0:
			opcoes.append([habs[i], "hab_%d" % i, false])
	opcoes.append([BattleEngine.ATAQUE_BASICO, "basico", false])
	var esc: Array = opcoes[0] if opcoes[0][2] else opcoes[_rng.randi_range(0, opcoes.size() - 1)]
	var tipo := _tipo(esc[0])
	var alcance := 9999.0 if tipo == "proprio" else _alcance(tipo, k)
	if k.cds.get("pensar", 0.0) <= 0.0 and dist <= alcance * 0.9:
		k.cds["pensar"] = float(c("recarga_selvagem_s", 1.4)) * _rng.randf_range(0.8, 1.3) * (_ritmo if chefe else 1.0)
		if _tentar_golpe(k, esc[0], esc[1], esc[2]):
			return
	if dist > _alcance("corpo", k) * 0.8:
		_deslocar(k, para.normalized() * float(c("vel_selvagem", 150)) * (_vel_mult if chefe else 1.0) * dt)
		k.a.andando = true
	else:
		k.a.andando = false


# ---------------- chefe: fases de fúria e onda de choque ----------------
func _checar_fase() -> void:
	var fases: Array = cfg_chefe.get("fases", [])
	if fase >= fases.size() or selvagem.estado == "caido" or selvagem.f.vida <= 0:
		return
	var fr := float(selvagem.f.vida) / maxf(1.0, float(selvagem.f.vida_max))
	if fr > float(fases[fase].get("vida", 0.5)):
		return
	var fd: Dictionary = fases[fase]
	fase += 1
	_ritmo = float(fd.get("ritmo", 1.0))
	_aviso_mult = float(fd.get("aviso", 1.0))
	_vel_mult = float(fd.get("vel", 1.0))
	_combo = bool(fd.get("combo", false))
	selvagem.f.carga = selvagem.f.carga_max   # volta da fúria com o especial pronto
	selvagem.a.tocar("alegre")
	selvagem.a.modulate = Color(1.35, 0.85, 0.8)
	w.tremer(0.8)
	_mensagem("%s se enfurece! (fase %d)" % [selvagem.f.nome, fase + 1], Color("ff7a6a"), 32)
	# onda de choque: marca no chão, dá para escapar saindo do círculo ou esquivando
	var od: Dictionary = cfg_chefe.get("onda_fase", {})
	if not od.is_empty():
		_onda = {"t": float(od.get("aviso_s", 1.1)), "dur": float(od.get("aviso_s", 1.1)), "raio": float(od.get("raio", 260)),
			"pos": selvagem.a.position, "dano": int(od.get("dano", 3))}
		selvagem.estado = "recupera"
		selvagem.t = float(od.get("aviso_s", 1.1)) + 0.4


func _atualizar_onda(dt: float) -> void:
	if _onda.is_empty():
		return
	_onda["t"] -= dt
	if _onda["t"] > 0.0:
		return
	var p: Vector2 = _onda["pos"]
	var r: float = _onda["raio"]
	_anel(p, r, Color("ff7a6a"))
	w.tremer(0.7)
	if aliado.a.position.distance_to(p) <= r and aliado.invul <= 0.0 and aliado.estado != "caido":
		_dano(aliado, int(_onda["dano"]), true)
		aliado.empurrao = (aliado.a.position - p).normalized() * 420.0
		_checar_fim()
	elif aliado.invul > 0.0:
		_flutuante(aliado.a, "Desviou!", Color("8ff0ff"), 26)
	_onda = {}


func _aviso(k: Comb) -> void:
	var tipo := _tipo(k.golpe)
	var tw := k.a.create_tween()
	tw.tween_property(k.a, "modulate", Color(1.8, 0.6, 0.5), k.t * 0.5)
	tw.tween_property(k.a, "modulate", Color(2.2, 0.5, 0.4), k.t * 0.5)
	tw.tween_property(k.a, "modulate", Color.WHITE, 0.15)
	_flutuante(k.a, "!", Color(1, 0.35, 0.3), 46)
	var n := Node2D.new()
	n.set_meta("tipo", tipo)
	n.set_meta("k", k)
	k.aviso = n
	_decal.add_child(n)
	n.draw.connect(_desenhar_aviso.bind(n, k, tipo))
	n.set_process(true)


func _desenhar_aviso(n: Node2D, k: Comb, tipo: String) -> void:
	if not is_instance_valid(k.a):
		return
	_forma_golpe(n, k.a.position, k.olhar, tipo, Color(1, 0.2, 0.15), 0.35 + 0.25 * sin(Time.get_ticks_msec() / 60.0), _mult_corpo(k))


## Desenha no chão a área que um golpe atinge (aviso do inimigo ou mira do celular).
func _forma_golpe(n: Node2D, p: Vector2, olhar: Vector2, tipo: String, cor: Color, alpha: float, mult := 1.0) -> void:
	match tipo:
		"area", "proprio":
			n.draw_circle(p, (_alcance("area") * mult), Color(cor, alpha * 0.55))
			n.draw_arc(p, (_alcance("area") * mult), 0, TAU, 48, Color(cor, 0.9), 4)
		"cone":
			var L := (_alcance(tipo) * mult)
			var pontos := PackedVector2Array([p])
			for i in 13:
				pontos.append(p + olhar.rotated(lerpf(-0.8, 0.8, i / 12.0)) * L)
			n.draw_colored_polygon(pontos, Color(cor, alpha * 0.55))
			pontos.append(p)
			n.draw_polyline(pontos, Color(cor, 0.9), 4)
		"investida", "feixe", "projetil":
			var L := (_alcance(tipo) * mult)
			var lado := Vector2(-olhar.y, olhar.x) * 40.0
			var fim := p + olhar * L
			n.draw_colored_polygon(PackedVector2Array([p + lado, fim + lado, fim - lado, p - lado]), Color(cor, alpha * 0.55))
			n.draw_polyline(PackedVector2Array([p + lado, fim + lado, fim - lado, p - lado, p + lado]), Color(cor, 0.9), 4)
		_:
			var ctr := p + olhar * (_alcance("corpo") * mult) * 0.55
			n.draw_circle(ctr, (_alcance("corpo") * mult) * 0.75, Color(cor, alpha * 0.55))
			n.draw_arc(ctr, (_alcance("corpo") * mult) * 0.75, 0, TAU, 32, Color(cor, 0.9), 4)


# =====================================================================
# fim, convite, fuga
# =====================================================================
func _checar_fim() -> void:
	if _fim:
		return
	if selvagem.f.vida <= 0:
		_terminar(true)
	elif aliado.f.vida <= 0:
		if chefe and not _proximos().is_empty():
			_cair_e_trocar()
		else:
			_terminar(false)


## Fauns da equipe que ainda podem entrar (chefe).
func _proximos() -> Array:
	var r: Array = []
	for e in Game.equipe:
		if e["id"] != aliado_id and not (e["id"] in caidos):
			r.append(e["id"])
	return r


func _cair_e_trocar() -> void:
	caidos.append(aliado_id)
	var antigo := aliado
	antigo.estado = "caido"
	antigo.dash_vel = 0.0
	antigo.a.create_tween().tween_property(antigo.a, "modulate", Color(0.6, 0.6, 0.65, 0.0), 0.6)
	_mensagem("%s caiu! Escolha o próximo Faun." % antigo.f.nome, Color("ff8d8d"), 28)
	selvagem.estado = "recupera"
	selvagem.t = 99.0  # o chefe espera a troca
	if selvagem.aviso:
		selvagem.aviso.queue_free()
		selvagem.aviso = null
	var box := UIKit.vbox(8)
	box.name = "Troca"
	var titulo := UIKit.label("Quem entra agora?", 22, UIKit.DOURADO, true)
	box.add_child(titulo)
	var linha := UIKit.hbox(12)
	box.add_child(linha)
	var primeiro: Button
	for id in _proximos():
		var b := UIKit.botao("%s  Nv %d" % [GameData.faun(id)["nome"], Game.nivel_de(id)], 19, Vector2(230, 58))
		b.pressed.connect(_entrar.bind(id, box))
		linha.add_child(b)
		if primeiro == null:
			primeiro = b
	hud.get_node("Raiz").add_child(box)
	box.position = Vector2(640 - 125 * _proximos().size(), 470)
	if primeiro:
		primeiro.grab_focus()
	_h["troca"] = box


func _entrar(id: String, box: Control) -> void:
	box.queue_free()
	_h.erase("troca")
	var forma := Game.forma_de(id)
	var alt := GameData.altura_faun(id, w.altura_parceiro, forma)
	var a := FaunSprites.ator(id, forma, alt)
	if a == null:
		a = Actor.new()
		a.largura_max = alt * 1.45
		a.espelhar_base = GameData.olha_esquerda(id, forma)
		a.setup(GameData.tex(AscensaoFX.arte_da_forma(id, forma)), alt)
	a.position = w.jogador.position + (selvagem.a.position - w.jogador.position).normalized() * 70.0
	w.mundo.add_child(a)
	a.definir_prof(w.escala_em(a.position.y))
	a.pular()
	_atores_extra.append(a)
	aliado_id = id
	aliado = _comb(id, "aliado", a, GameData.bioma(Game.bioma_id), Game.nivel_de(id))
	_reconstruir_hud_aliado()
	_mensagem("Vai, %s!" % aliado.f.nome, UIKit.DOURADO, 30)
	selvagem.t = 1.2


func _reconstruir_hud_aliado() -> void:
	var raiz: Control = hud.get_node("Raiz")
	(_h["aliado"]["painel"] as Control).queue_free()
	_h["aliado"] = _painel_lutador(raiz, aliado, Vector2(33, 33), true)
	if hud_toque:
		hud_toque.queue_redraw()
	for bd in _h.get("botoes", []):
		(bd["b"] as Control).get_parent().queue_free()
		break
	_h["botoes"] = []
	_montar_botoes(raiz)


func _terminar(venceu: bool) -> void:
	_fim = true
	for k in [aliado, selvagem]:
		if k.aviso:
			k.aviso.queue_free()
			k.aviso = null
		k.dash_vel = 0.0
	var perdedor := selvagem if venceu else aliado
	perdedor.estado = "caido"
	perdedor.a.tocar("derrota", true)
	(aliado if venceu else selvagem).a.tocar("alegre")
	perdedor.a.create_tween().tween_property(perdedor.a, "modulate", Color(0.75, 0.75, 0.8), 0.4)
	_mensagem("Vitória!" if venceu else "%s precisa descansar." % aliado.f.nome, UIKit.DOURADO if venceu else Color("ff8d8d"), 40)
	await get_tree().create_timer(1.0).timeout
	var rc: Dictionary = cfg_chefe.get("recompensa", {}) if chefe else {}
	var res := Game.resultado_batalha(venceu, aliado_id, selvagem.f.nivel, float(rc.get("xp_mult", 1.0)) if venceu else 1.0,
		bool(rc.get("xp_equipe_toda", false)) and venceu)
	if venceu and w.jogador:
		w.jogador.direcao(Vector2(0, 1))
		w.jogador.tocar("vitoria")
	if venceu:
		var mv: Dictionary = Game.regra("moedas_vitoria", {"base": 8, "por_nivel": 2})
		var ganho := int(mv.get("base", 8)) + int(mv.get("por_nivel", 2)) * selvagem.f.nivel + int(rc.get("moedas", 0))
		Game.moedas += ganho
		_flutuante(aliado.a, "+%d moedas" % ganho, UIKit.DOURADO, 24)
	if res["forma"] != res["forma_antes"]:
		var asc := AscensaoFX.tocar(aliado_id, res["forma_antes"], res["forma"])
		await asc.terminou
		if aliado_id == Game.inicial_id:
			w.trocar_forma_parceiro(res["forma"])
	_mostrar_progresso(res)
	if venceu and chefe and Game.total_cartas() <= 0:
		Game.missoes["chefe"] = true
		await get_tree().create_timer(3.5).timeout
		_encerrar()
		w.vitoria_chefe()
		return
	if venceu:
		_mostrar_convite()
	else:
		await get_tree().create_timer(2.0).timeout
		Game.tentativas += 1
		Game.pos_mapa = Vector2.INF
		Game.aviso_mapa = "%s descansou na Cidade Central e está recuperado." % aliado.f.nome
		_encerrar()
		Game.ir(Game.cena_bioma())


func _mostrar_convite() -> void:
	# bandeja de Cartinhas pós-vitória, no padrão do HUD
	var box := PanelContainer.new()
	box.name = "Convite"
	var st := HudFW.painel(Vector4(10, 10, 10, 10))
	st.set_content_margin_all(10)
	box.add_theme_stylebox_override("panel", st)
	box.draw.connect(func(): HudFW.filete(box, Rect2(Vector2.ZERO, box.size), 10))
	var v := UIKit.vbox(8)
	box.add_child(v)
	var nome := selvagem.f.nome
	var tit := UIKit.hbox(7)
	v.add_child(tit)
	var ic := UIKit.imagem(HudFW.icone("card"), Vector2(20, 20))
	ic.modulate = HudFW.CARGA
	tit.add_child(ic)
	tit.add_child(HudFW.label("Cartinhas Faun · %s foi derrotado" % nome, 16, HudFW.CREME))
	var h := UIKit.hbox(8)
	v.add_child(h)
	var primeiro: Button = null
	for o in Captura.opcoes(float(dados_selvagem.get("vinculo", 0.0)), true):
		var b := Button.new()
		b.name = "Convite_" + String(o["chave"])
		b.text = "%s\n%s" % [o["rotulo"], o["sub"]]
		b.icon = HudFW.icone("card")
		b.custom_minimum_size = Vector2(148, 56)
		b.focus_mode = Control.FOCUS_ALL
		HudFW.estilizar_botao(b, 8, 14)
		b.add_theme_color_override("icon_normal_color", o["cor"])
		b.add_theme_color_override("icon_hover_color", o["cor"])
		b.add_theme_color_override("icon_pressed_color", o["cor"])
		b.add_theme_color_override("icon_focus_color", o["cor"])
		b.add_theme_constant_override("icon_max_width", 22)
		if o.get("fraco", false):
			b.add_theme_color_override("font_color", HudFW.SUAVE)
		b.pressed.connect(_convidar.bind(String(o["chave"])))
		h.add_child(b)
		if primeiro == null:
			primeiro = b
	var b2 := HudFW.botao_util("Deixar ir" if not chefe else "Seguir", "door", 56)
	b2.name = "ConviteSair"
	h.add_child(b2)
	hud.get_node("Raiz").add_child(box)
	box.reset_size()
	box.position = Vector2(640 - box.size.x / 2.0, 430 if Game.toque() else 520)
	if primeiro and not Game.toque():
		primeiro.grab_focus()
	_h["convite"] = box
	b2.pressed.connect(func():
		(_h["convite"] as Control).queue_free()
		_h.erase("convite")
		if chefe:
			_fim_chefe()
			return
		w.selvagens.remover(selvagem_ator)
		_encerrar())


## Depois de vencer (ou capturar) o chefe.
func _fim_chefe(capturado := false) -> void:
	Game.missoes["chefe"] = true
	await get_tree().create_timer(0.6).timeout
	var ator := selvagem_ator
	var ww = w
	_encerrar()
	if capturado and is_instance_valid(ator):
		ator.queue_free()
	ww.vitoria_chefe()


## Lança a Cartinha depois da vitória (alvo derrotado).
func _convidar(item: String = "carta_vermelha") -> void:
	if not _h.has("convite") or Game.qtd(item) <= 0:
		return
	(_h["convite"] as Control).visible = false
	var r := await _lancar_em_selvagem(item, true)
	if r["ok"]:
		return
	_mensagem(r["motivo"] + ("" if r["gastou"] else " A carta voltou."), Color("ff8d8d"), 24)
	if is_instance_valid(_h.get("convite")):
		(_h["convite"] as Control).queue_free()
		_h.erase("convite")
	_mostrar_convite()


## Menu de cartas no meio da luta (câmera lenta). O lançamento não para o combate.
func _menu_carta(derrotado: bool) -> void:
	if _fim or Game.total_cartas() <= 0:
		if Game.total_cartas() <= 0:
			_mensagem("Sem Cartinhas Faun na pasta.", Color("ff8d8d"))
		return
	var sel := SeletorItens.abrir(self, "Cartinhas Faun · %s" % selvagem.f.nome, Captura.opcoes(float(dados_selvagem.get("vinculo", 0.0)), derrotado), float(Game.regra("camera_lenta_menu", 0.25)))
	var item: String = await sel.escolhido
	if item == "" or _fim or not ativa:
		return
	var r := await _lancar_em_selvagem(item, derrotado)
	if not r["ok"] and not _fim:
		_mensagem(r["motivo"] + ("" if r["gastou"] else " A carta voltou."), Color("ff8d8d"), 22)


## Voo da carta e resultado. Sucesso: a Faunpedia transforma o Faun em carta e a luta acaba.
func _lancar_em_selvagem(item: String, derrotado: bool) -> Dictionary:
	await w.animar_lancamento(selvagem.a.position)
	var de: Vector2 = w.projetar.call(w.jogador.position, 1.2) if w.projetar.is_valid() else Vector2(400, 400)
	var ate: Vector2 = w.projetar.call(selvagem.a.position, 0.8) if w.projetar.is_valid() else Vector2(800, 300)
	var lc := LancarCarta.voar(self, de, ate, item)
	await lc.chegou
	var r := Captura.tentar(item, float(dados_selvagem.get("vinculo", 0.0)), derrotado, _rng)
	if not r["ok"]:
		return r
	_fim = true
	var id := selvagem.f.id
	var nome := selvagem.f.nome
	var rota := "vinculo" if item == "carta_verde" else "combate"
	var novo := Game.capturar(id, rota, float(dados_selvagem.get("vinculo", 0.0)))
	await CartaCaptura.revelar(self, id, nome, novo, GameData.bioma(Game.bioma_id).get("nome", ""))
	if chefe:
		selvagem_ator.visible = false
		_fim_chefe(true)
		return r
	w.selvagens.remover(selvagem_ator)
	_encerrar()
	if novo:
		if derrotado or rota == "combate":
			Game.marcar_missao("captura_combate", Game.bioma_id)
		if rota == "vinculo":
			Game.marcar_missao("amizade", Game.bioma_id)
		w.aviso("A Faunpedia registrou %s como carta na sua Pasta (vínculo %d, Nv %d)." % [nome, int(Game.membro(id).get("vinculo", 0)), Game.nivel_de(id)])
	else:
		w.aviso("Você já tem um %s na equipe." % nome)
	w.atualizar_missoes()
	return r


## Itens de batalha: Kit de Cuidados, Maleta de Campo (cura OU remove condição) e Fragmento Energizado.
func _menu_itens() -> void:
	if _fim:
		return
	var cat: Dictionary = GameData.cfg("itens", {})
	var ops: Array = []
	if Game.qtd("kit") > 0:
		ops.append({"chave": "kit", "rotulo": "Kit de Cuidados (%d)" % Game.qtd("kit"), "sub": "+%d Vida" % int(Game.regra("kit_cura", 4)), "icone": "kit", "cor": Color.WHITE})
	if Game.qtd("maleta") > 0:
		ops.append({"chave": "maleta", "rotulo": "Maleta do Dr. Felps", "sub": "%d/3" % Game.maleta_cargas, "arte": cat["maleta"]["arte"], "ativo": Game.maleta_cargas > 0})
	if Game.qtd("fragmento") > 0:
		var alvo := _hab_mais_lenta()
		ops.append({"chave": "fragmento", "rotulo": "Fragmento (%d)" % Game.qtd("fragmento"), "sub": alvo["nome"] if not alvo.is_empty() else "nada recarregando", "icone": "bolt", "cor": HudFW.CARGA, "ativo": not alvo.is_empty()})
	if ops.is_empty():
		_mensagem("Nenhum item de batalha na mochila.", Color("9fd8ff"))
		return
	var lento := float(Game.regra("camera_lenta_menu", 0.25))
	var sel := SeletorItens.abrir(self, "Itens · %s" % aliado.f.nome, ops, lento)
	var it: String = await sel.escolhido
	if it == "" or _fim:
		return
	match it:
		"kit":
			Game.gastar_item("kit")
			_curar(aliado, int(Game.regra("kit_cura", 4)))
			_limpar_condicao(aliado)
		"maleta":
			var s2 := SeletorItens.abrir(self, "Maleta de Campo: qual tratamento?", [
				{"chave": "cura", "rotulo": "Curar", "sub": "+%d Vida" % int(Game.regra("maleta_cura", 3)), "icone": "heart", "cor": HudFW.VIDA},
				{"chave": "limpa", "rotulo": "Remover condição", "sub": "limpa", "icone": "shield", "cor": HudFW.ESQUIVA}], lento)
			var tr: String = await s2.escolhido
			if tr == "" or _fim or Game.maleta_cargas <= 0:
				return
			Game.maleta_cargas -= 1
			if tr == "cura":
				_curar(aliado, int(Game.regra("maleta_cura", 3)))
			else:
				_limpar_condicao(aliado)
		"fragmento":
			var alvo2 := _hab_mais_lenta()
			if alvo2.is_empty():
				return
			Game.gastar_item("fragmento")
			aliado.cds[alvo2["chave"]] = float(aliado.cds[alvo2["chave"]]) * (1.0 - float(Game.regra("fragmento_adianta", 0.6)))
			_flutuante(aliado.a, "Recarga: %s" % alvo2["nome"], Color("c9a7ff"), 24)
			if hud_toque:
				hud_toque.destacar(alvo2["chave"])
	_brilho(aliado.a, Color(1.2, 1.5, 1.2))


func _limpar_condicao(k: Comb) -> void:
	var tinha := k.f.quebra_def > 0
	k.f.quebra_def = 0
	_flutuante(k.a, "Condição removida" if tinha else "Sem condições", Color("9fe39b"), 22)


## Habilidade do aliado com mais recarga pela frente (alvo do Fragmento Energizado).
func _hab_mais_lenta() -> Dictionary:
	var melhor := {}
	var mx := 0.05
	var habs := aliado.f.habilidades()
	for i in habs.size():
		var ch := "hab_%d" % i
		var cd := float(aliado.cds.get(ch, 0.0))
		if cd > mx:
			mx = cd
			melhor = {"chave": ch, "nome": String(habs[i]["nome"])}
	return melhor


func _fugir() -> void:
	if _fim:
		return
	_fim = true
	_mensagem("Vocês recuam em segurança.", Color("9fd8ff"))
	w.selvagens.acalmar(selvagem_ator)
	selvagem.a.modulate = Color.WHITE
	_encerrar()


func _encerrar() -> void:
	ativa = false
	Engine.time_scale = 1.0
	if w.m3d:
		w.m3d.fim_luta()
	if is_instance_valid(w.jogador):
		w.jogador.create_tween().tween_property(w.jogador, "modulate", Color.WHITE, 0.4)
	for a in _atores_extra:
		if is_instance_valid(a):
			a.queue_free()
	_atores_extra.clear()
	if is_instance_valid(w.parceiro):
		w.parceiro.modulate = Color.WHITE
		w.parceiro.parar_anim()
	for pr in _proj:
		pr["a"].queue_free()
	_proj.clear()
	for k in [aliado, selvagem]:
		if k.aviso:
			k.aviso.queue_free()
		if is_instance_valid(k.a):
			k.a.remove_meta("olhar_para")
	if is_instance_valid(_decal):
		_decal.queue_free()
	w.parceiro.set_meta("segue", true)
	w.foco_camera = Vector2.INF
	var tw := hud.create_tween()
	tw.tween_property(hud.get_node("Raiz"), "modulate:a", 0.0, 0.4)
	tw.tween_callback(hud.queue_free)
	w.fim_batalha()
	terminou.emit(selvagem.f.vida <= 0)
	queue_free()


func _mostrar_progresso(res: Dictionary) -> void:
	var nome := aliado.f.nome
	var linhas: Array = []
	if res.has("xp_base"):
		var m := Game.membro(aliado_id)
		linhas.append("[color=#ffffff]%s · Nv %d · XP %d/%d[/color]" % [nome, int(res["nivel"]), int(m.get("xp", 0)), int(Progressao.xp_para_subir(int(res["nivel"])))])
	if int(res["xp"]) > 0:
		var bv := float(res.get("bonus_vinculo", 0.0))
		linhas.append(HudFW.bb_icone("xp", 26) + " [color=#7fe0ff]+%d XP[/color]  [color=#9aa]( %d base %s )[/color]" % [int(res["xp"]), int(res.get("xp_base", res["xp"])),
			("+ [color=#ff8fc8]%d%% do vínculo %d[/color]" % [int(round(bv * 100)), int(res.get("vinculo_total", 0))]) if bv > 0.0 else "sem bônus de vínculo"])
	if int(res["nivel"]) > int(res["nivel_antes"]):
		linhas.append("[color=#ffd23f]%s subiu para o nível %d![/color]" % [nome, int(res["nivel"])])
	if res["forma"] != res["forma_antes"]:
		linhas.append("[color=#ff9cf2]%s ascendeu para a forma %s![/color]" % [nome, res["forma"]])
	linhas.append(HudFW.bb_icone("vinculo", 26) + " [color=#9fe39b]Vínculo +%s[/color]" % String.num(float(res["vinculo"]), 1))
	var p := PanelContainer.new()
	var st := UIKit.painel_jogo(UIKit.COR_AZUL)
	st.content_margin_top = 10
	st.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", st)
	p.position = Vector2(430, 150)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.get_node("Raiz").add_child(p)
	var r := UIKit.rich("[center]" + "\n".join(linhas) + "[/center]", 22)
	r.custom_minimum_size = Vector2(420, 0)
	p.add_child(r)
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.3)
	tw.tween_interval(3.2)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


# =====================================================================
# visuais
# =====================================================================
func _desenhar_chao() -> void:
	# sombra curta de contato + anel de lado: turquesa = seu Faun, salmão = adversário
	for k in [aliado, selvagem]:
		if not is_instance_valid(k.a) or k.estado == "caido":
			continue
		var r: float = clampf(float(k.a.altura) * float(k.a.escala_prof) * 0.32, 24.0, 110.0)
		_decal.draw_circle(k.a.position, r, Color(0.02, 0.05, 0.06, 0.32))
		var cor_l: Color = HudFW.FOCO if k == aliado else HudFW.PERIGO
		_decal.draw_arc(k.a.position, r + 6.0, 0, TAU, 48, Color(cor_l, 0.85), 4.0, true)
	# segurando o ataque: anel que enche até o golpe pesado ficar pronto
	if _carga_t > 0.08 and is_instance_valid(aliado.a):
		var lim := float(nc.get("pesado_segurar_s", 0.35))
		var fr := clampf(_carga_t / lim, 0, 1)
		var cor := Color("ffd34d") if fr >= 1.0 else Color(1, 1, 1, 0.7)
		_decal.draw_arc(aliado.a.position, 46.0, -PI / 2, -PI / 2 + TAU * fr, 40, cor, 6.0 if fr >= 1.0 else 4.0)
	# onda de choque do chefe: círculo vermelho que vai enchendo até estourar
	if not _onda.is_empty():
		var pr := 1.0 - float(_onda["t"]) / maxf(0.01, float(_onda["dur"]))
		_decal.draw_circle(_onda["pos"], _onda["raio"], Color(1, 0.25, 0.2, 0.12 + 0.18 * pr))
		_decal.draw_circle(_onda["pos"], _onda["raio"] * pr, Color(1, 0.35, 0.25, 0.28))
		_decal.draw_arc(_onda["pos"], _onda["raio"], 0, TAU, 72, Color(1, 0.45, 0.35, 0.95), 6.0)
	# celular: área do golpe que está sendo mirado
	if not mirando.is_empty() and not _fim and is_instance_valid(aliado.a):
		var g := golpe_do_botao(mirando["tipo"], mirando["i"])
		var dm: Vector2 = mirando.get("dir", Vector2.ZERO)
		if dm == Vector2.ZERO:
			var para := selvagem.a.position - aliado.a.position
			dm = para.normalized() if para.length() > 1.0 else aliado.olhar
		_forma_golpe(_decal, aliado.a.position, dm, _tipo(g), Color(0.35, 0.9, 1.0), 0.32)
	# mira do mouse: seta no chão saindo do Faun
	if mira_mouse and not _fim:
		var o := aliado.a.position
		var d := aliado.olhar
		var lado := Vector2(-d.y, d.x)
		var ini := o + d * 50.0
		var fim := o + d * 120.0
		_decal.draw_line(ini, fim, Color(1, 1, 1, 0.75), 6.0)
		_decal.draw_colored_polygon(PackedVector2Array([fim + d * 26.0, fim + lado * 16.0, fim - lado * 16.0]), Color(1, 1, 1, 0.85))
		var m := mouse_mundo()
		if m != Vector2.INF:
			_decal.draw_arc(m, 22.0, 0, TAU, 24, Color(1, 1, 1, 0.7), 3.0)
	_golpes_lote.desenhar(_decal)
	# limite da arena
	var r := float(c("raio_arena", 480))
	_decal.draw_arc(centro, r, 0, TAU, 96, Color(1, 0.85, 0.3, 0.55), 5)
	for ln in _raios.duplicate():
		ln["t"] -= get_physics_process_delta_time()
		if ln["t"] <= 0.0:
			_raios.erase(ln)
			continue
		var a := clampf(ln["t"] / 0.25, 0, 1)
		_decal.draw_line(ln["de"], ln["ate"], Color(ln["cor"], a), 30.0 * a + 6.0)
		_decal.draw_line(ln["de"], ln["ate"], Color(1, 1, 1, a), 8.0 * a + 2.0)
	for an in _aneis.duplicate():
		an["t"] -= get_physics_process_delta_time()
		if an["t"] <= 0.0:
			_aneis.erase(an)
			continue
		var s: float = 1.0 - an["t"] / 0.35
		_decal.draw_arc(an["p"], an["r"] * (0.4 + 0.6 * s), 0, TAU, 48, Color(an["cor"], 1.0 - s), 10)
	for n in _decal.get_children():
		n.queue_redraw()


func _anel(p: Vector2, raio: float, cor: Color) -> void:
	_aneis.append({"p": p, "r": raio, "cor": cor, "t": 0.35})


func _rastro(k: Comb) -> void:
	var tw := k.a.create_tween()
	tw.tween_property(k.a, "modulate:a", 0.45, 0.06)
	tw.tween_property(k.a, "modulate:a", 1.0, 0.2)


func _brilho(a: Actor, cor: Color) -> void:
	var tw := a.create_tween()
	tw.tween_property(a, "modulate", cor, 0.05)
	tw.tween_property(a, "modulate", Color.WHITE, 0.18)


static var _cache_bolinha := {}


func _tex_bolinha(cor: Color) -> Texture2D:
	var k := cor.to_html()
	if _cache_bolinha.has(k):
		return _cache_bolinha[k]
	var img := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	for y in 48:
		for x in 48:
			var d := Vector2(x - 23.5, y - 23.5).length() / 24.0
			var a := clampf(1.0 - d, 0, 1)
			var core := clampf(1.0 - d * 2.2, 0, 1)
			img.set_pixel(x, y, Color(lerpf(cor.r, 1, core), lerpf(cor.g, 1, core), lerpf(cor.b, 1, core), a * a * 1.6))
	var t := ImageTexture.create_from_image(img)
	_cache_bolinha[k] = t
	return t


func _tela(a: Actor, altura := 1.6) -> Vector2:
	if w.projetar.is_valid():
		return w.projetar.call(a.position, altura)
	return w.get_viewport().get_canvas_transform() * (a.position + Vector2(0, -a.altura * a.escala_prof - 20))


func _flutuante(a: Actor, txt: String, cor: Color, tam := 22) -> void:
	if hud == null:
		return
	var l := UIKit.label(txt, tam, cor, true)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	hud.get_node("Raiz").add_child(l)
	_flutuantes.append({"l": l, "a": a, "t": 0.0, "dx": _rng.randf_range(-24, 24)})


func _mensagem(txt: String, cor: Color, tam := 24) -> void:
	if hud == null:
		return
	var l: Label = _h["msg"]
	l.text = txt
	l.add_theme_color_override("font_color", cor)
	l.add_theme_font_size_override("font_size", mini(tam, 22))
	l.modulate.a = 1.0
	var tw := l.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.5)


func _dica(txt: String, dur: float, cor := Color("ffe9a8")) -> void:
	if hud == null or not _h.has("dica"):
		return
	var alerta := cor.r > 0.9 and cor.g < 0.7
	var p: PanelContainer = _h["alerta"] if alerta else _h["dica"]
	(_h["dica"] as Control).visible = false
	(_h["alerta"] as Control).visible = false
	if alerta:
		var la: Label = p.find_child("T", true, false)
		la.text = txt
		p.reset_size()
		p.position = Vector2(640 - p.size.x / 2.0, 120)
	else:
		var l: RichTextLabel = p.get_node("T")
		l.text = "[center]%s[/center]" % txt
		l.add_theme_color_override("default_color", HudFW.CREME if cor == Color("ffe9a8") else cor)
	p.visible = true
	p.modulate.a = 1.0
	if p.has_meta("tw"):
		var old: Tween = p.get_meta("tw")
		if old and old.is_valid():
			old.kill()
	var tw := p.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_interval(dur)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	p.set_meta("tw", tw)


func _mensagem_golpe(k: Comb, g: Dictionary, esp: bool) -> void:
	if g == BattleEngine.ATAQUE_BASICO:
		return
	_flutuante(k.a, ("★ " if esp else "") + String(g.get("nome", "")), Color("ffe27a") if esp else Color.WHITE, 22)


# =====================================================================
# HUD: barras dos dois, botões de comando (toque) e dicas de teclado
# =====================================================================
func _montar_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 7
	add_child(hud)
	var raiz := Control.new()
	raiz.name = "Raiz"
	raiz.theme = get_tree().root.theme
	raiz.size = Vector2(1280, 720)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(raiz)
	_h["aliado"] = _painel_lutador(raiz, aliado, Vector2(33, 33), true)
	_h["selvagem"] = _painel_lutador(raiz, selvagem, Vector2(0, 33), false)
	var msg := UIKit.label("", 24, UIKit.DOURADO, true)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.add_theme_constant_override("outline_size", 8)
	msg.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	msg.size = Vector2(1280, 44)
	msg.position = Vector2(0, 26)   # faixa de cima, entre os dois status: não cobre a luta
	msg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(msg)
	_h["msg"] = msg
	var dp := PanelContainer.new()
	var dst := HudFW.painel(Vector4(10, 10, 10, 10))
	dst.content_margin_left = 18
	dst.content_margin_right = 18
	dp.add_theme_stylebox_override("panel", dst)
	dp.draw.connect(func(): HudFW.filete(dp, Rect2(Vector2.ZERO, dp.size), 10))
	dp.position = Vector2(330, 76)   # avisos no alto, longe dos combatentes
	dp.custom_minimum_size = Vector2(620, 0)
	dp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dl := UIKit.rich("", 16)
	dl.name = "T"
	dl.custom_minimum_size = Vector2(584, 0)
	dl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dp.add_child(dl)
	dp.visible = false
	raiz.add_child(dp)
	_h["dica"] = dp
	# alerta (pílula salmão com o ícone de esquiva), como na referência
	var al := PanelContainer.new()
	var ast := HudFW.painel(Vector4(9, 9, 9, 9), HudFW.PAINEL)
	ast.content_margin_top = 7
	ast.content_margin_bottom = 7
	ast.content_margin_left = 12
	ast.content_margin_right = 14
	al.add_theme_stylebox_override("panel", ast)
	al.draw.connect(func(): HudFW.filete(al, Rect2(Vector2.ZERO, al.size), 9, Color("eb8e7f")))
	al.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ah := UIKit.hbox(7)
	al.add_child(ah)
	var ai := UIKit.imagem(HudFW.icone("dodge"), Vector2(18, 18))
	ai.modulate = HudFW.PERIGO
	ah.add_child(ai)
	var at := HudFW.label("", 15, HudFW.PERIGO)
	at.name = "T"
	ah.add_child(at)
	al.visible = false
	raiz.add_child(al)
	_h["alerta"] = al
	_montar_botoes(raiz)
	raiz.modulate.a = 0.0
	raiz.create_tween().tween_property(raiz, "modulate:a", 1.0, 0.3)


func _painel_lutador(raiz: Control, k: Comb, pos: Vector2, com_est: bool) -> Dictionary:
	# leitura de status no padrão do HUD (referência HTML): elemento · nome · nível, Vida, Carga, ATQ/DEF
	# status compacto: nome, nível, Vida, Postura, Carga (ícone + barra + número; não depende só de cor)
	var larg := 236.0
	var p := PanelContainer.new()
	var stp := HudFW.painel(Vector4(12, 5, 12, 12))
	stp.content_margin_top = 6
	stp.content_margin_bottom = 7
	stp.content_margin_left = 10
	stp.content_margin_right = 10
	# aliado com filete turquesa, adversário com filete salmão: dá para saber quem é quem
	p.add_theme_stylebox_override("panel", stp)
	p.position = pos if com_est else Vector2(1280 - 33 - larg, pos.y)
	p.custom_minimum_size = Vector2(larg, 0)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cor_lado := HudFW.FOCO if com_est else HudFW.PERIGO
	p.draw.connect(func(): HudFW.filete(p, Rect2(Vector2.ZERO, p.size), 12, Color(cor_lado, 0.8)))
	raiz.add_child(p)
	var v := UIKit.vbox(2)
	p.add_child(v)
	var topo := UIKit.hbox(6)
	v.add_child(topo)
	var el := UIKit.imagem(HudFW.icone_elemento(k.f.elemento), Vector2(17, 17))
	topo.add_child(el)
	topo.add_child(HudFW.label(String(GameData.elemento(k.f.elemento)["nome"]), 11, HudFW.CARGA))
	if k.lado == "boss" or (chefe and k == selvagem):
		topo.add_child(UIKit.imagem(HudFW.icone(w.chefe.icone() if w.get("chefe") else "chefe"), Vector2(26, 26)))
	var nm := HudFW.label(k.f.nome, 17, HudFW.CREME)
	nm.add_theme_constant_override("outline_size", 0)
	topo.add_child(nm)
	var esp := Control.new()
	esp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	esp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	topo.add_child(esp)
	var nv := HudFW.label("Nv %d" % k.f.nivel, 12, HudFW.SUAVE)
	topo.add_child(nv)
	var linhas := {}
	for m in [["vida", "heart", HudFW.VIDA], ["postura", "shield", Color("ffd34d")], ["carga", "bolt", HudFW.CARGA]]:
		var h := UIKit.hbox(7)
		v.add_child(h)
		h.add_child(UIKit.imagem(HudFW.icone(m[1]), Vector2(14, 14)))
		(h.get_child(0) as TextureRect).modulate = m[2]
		var cheio := HudFW.medidor(h, m[2], larg - 84.0, 6.0)
		var t := HudFW.label("", 11, HudFW.CREME)
		t.custom_minimum_size = Vector2(38, 0)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(t)
		linhas[m[0]] = [cheio, t]
	var at := HudFW.label("", 10, HudFW.CARGA)   # só aparece quando o especial está pronto
	at.add_theme_constant_override("line_spacing", 0)
	var mar := MarginContainer.new()
	mar.add_theme_constant_override("margin_left", 21)
	mar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mar.add_child(at)
	v.add_child(mar)
	return {"vida": linhas["vida"], "postura": linhas["postura"], "carga_m": linhas["carga"], "carga": at, "est": [], "painel": p}


func _montar_botoes(raiz: Control) -> void:
	# mesmo HUD para toque e mouse (referência Faun_World_HUD.html)
	if hud_toque:
		hud_toque.reconstruir()
		return
	hud_toque = HudToqueBatalha.new()
	hud_toque.bt = self
	raiz.add_child(hud_toque)
	_h["botoes"] = []
	if not Game.toque():
		var dica := HudFW.label("WASD move · clique (J) ataca, segure = pesado · botão do meio (Shift) apara · 1-3 habilidades · Q especial · clique direito/Espaço esquiva · R itens · C cartinhas · X fugir · F1 atalhos", 13, HudFW.SUAVE)
		dica.add_theme_constant_override("outline_size", 4)
		dica.add_theme_color_override("font_outline_color", Color(HudFW.TINTA, 0.9))
		dica.position = Vector2(33, 694)
		raiz.add_child(dica)
		# a faixa de atalhos não fica no rodapé: aparece no começo e some (F1 mostra de novo)
		_h["atalhos"] = dica
		_mostrar_atalhos(7.0 if Game.lutas <= 3 else 3.0)


func _mostrar_atalhos(dur: float) -> void:
	var d: Label = _h.get("atalhos")
	if d == null:
		return
	d.visible = true
	d.modulate.a = 1.0
	var tw := d.create_tween()
	tw.tween_interval(dur)
	tw.tween_property(d, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func(): d.visible = false)


func _atualizar_hud(dt: float) -> void:
	for lado in ["aliado", "selvagem"]:
		var k: Comb = aliado if lado == "aliado" else selvagem
		var h: Dictionary = _h[lado]
		var fr := clampf(float(k.f.vida) / maxf(1.0, k.f.vida_max), 0, 1)
		var bv: Panel = h["vida"][0]
		var tot: float = (bv.get_parent() as Control).size.x
		bv.size.x = lerpf(bv.size.x, tot * fr, clampf(dt * 10.0, 0, 1))
		bv.visible = bv.size.x > 3.0
		var sv := bv.get_theme_stylebox("panel") as StyleBoxFlat
		sv.bg_color = HudFW.VIDA if fr > 0.25 else HudFW.PERIGO
		(h["vida"][1] as Label).text = "%d/%d" % [k.f.vida, k.f.vida_max]
		if h.has("postura"):
			var bp: Panel = h["postura"][0]
			var frp := clampf(k.postura / maxf(1.0, k.postura_max), 0, 1)
			bp.size.x = lerpf(bp.size.x, tot * frp, clampf(dt * 12.0, 0, 1))
			bp.visible = bp.size.x > 3.0
			var spst := bp.get_theme_stylebox("panel") as StyleBoxFlat
			spst.bg_color = Color("ff7a3d") if k.estado == "atordoado" else (Color("ffd34d") if frp > 0.3 else Color("ff9f3d"))
			(h["postura"][1] as Label).text = "Tonto" if k.estado == "atordoado" else "%d%%" % int(frp * 100)
		var bc: Panel = h["carga_m"][0]
		bc.size.x = tot * clampf(float(k.f.carga) / maxf(1.0, k.f.carga_max), 0, 1)
		bc.visible = k.f.carga > 0
		(h["carga_m"][1] as Label).text = "%d/%d" % [k.f.carga, k.f.carga_max]
		(h["carga"] as Label).text = "★ ESPECIAL PRONTO" if k.f.carga >= k.f.carga_max else ""
		(h["carga"] as Label).get_parent().visible = k.f.carga >= k.f.carga_max
	if hud_toque:
		hud_toque.queue_redraw()
	for bd in _h.get("botoes", []):
		var b: Button = bd["b"]
		var chave: String = "basico" if bd["tipo"] == "basico" else ("hab_%d" % bd["i"] if bd["tipo"] == "hab" else "especial")
		var cd: float = aliado.cds.get(chave, 0.0)
		if golpe_em_continuacao(bd["tipo"], bd["i"]):
			b.modulate = Color(1.3, 1.15, 0.6)
			b.text = "%s  ↻" % bd["rot"]
		elif bd["tipo"] == "especial":
			var pronto := aliado.f.carga >= aliado.f.carga_max
			b.modulate = Color(1.3, 1.15, 0.6) if pronto else Color(1, 1, 1, 0.55)
			b.text = bd["rot"] if pronto else "%s  %d/%d" % [bd["rot"], aliado.f.carga, aliado.f.carga_max]
		elif cd > 0.05:
			b.modulate = Color(1, 1, 1, 0.5)
			b.text = "%s  %.1fs" % [bd["rot"], cd]
		else:
			b.modulate = Color.WHITE
			b.text = bd["rot"]
	# números flutuantes
	for fl in _flutuantes.duplicate():
		fl["t"] += dt
		var l: Label = fl["l"]
		if fl["t"] > 1.1 or not is_instance_valid(fl["a"]):
			l.queue_free()
			_flutuantes.erase(fl)
			continue
		l.reset_size()
		var p := _tela(fl["a"]) + Vector2(fl["dx"] - l.size.x / 2.0, -30.0 - 50.0 * fl["t"])
		l.position = p
		l.modulate.a = clampf(1.6 - fl["t"] * 1.5, 0, 1)
