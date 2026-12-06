class_name Actor
extends Node2D
## Personagem ou Faun no cenário a partir de uma ilustração fornecida.
## Proposta provisória de animação: pose única com balanço ao andar, respiração parada e pulinhos.
## Origem do nó = pés (para ordenação por profundidade).

var sprite: Sprite2D
var sombra: Polygon2D
var sombra_proj: Sprite2D   # sombra projetada da silhueta (luz de cima à esquerda)
var altura := 150.0
var escala_prof := 1.0
var andando := false
var olhando_esq := false
var espelhar_base := false  # se a arte original olha para a esquerda
var largura_max := INF     # limita criaturas compridas (proporção da altura)
var _t := 0.0
var _tag: Label
var _pulo := 0.0
var folha := false
var _folha_oito_direcoes := false
var dir_linha := 0
var _anim_t := 0.0
var col_repouso := 2          # coluna do quadro parado na folha de 8 direções (Gah: 2; Fauns: 0)
var margem_pes_folha := 17.0  # px transparentes embaixo dos pés no quadro (folhas recortadas: 0)
var px_ref := 0.0             # altura do quadro da caminhada (escala única p/ golpes e reações)
var transicao_comecar := false   # toca "transicao" ao trocar parado → andando (de trás para a frente)
var transicao_parar := false      # e andando → parado (na ordem da folha)
var _andava := false
var parado_loop := ""         # animação por direção tocada em loop quando parado (ex.: Nimbaru pairando)
var _loop_t := 0.0
const CICLO := [1, 2, 3, 2]
const COLUNA_REPOUSO_8 := 2

## Animações extras da folha (mesmo tamanho de quadro): parado especial, lançar carta, vitória...
## nome -> {tex, cols, rows, fps, por_dir}. por_dir = uma linha por direção (ordem S, SE, L, NE, N, NO, O, SO).
var extras := {}
var _extra := {}           # tocando agora: {nome, t}
var _parado_t := 0.0
var _parado_prox := 6.0    # segundos parado até a animação "parado" (se houver)
signal anim_extra_fim(nome: String)


static var _mat_volume: ShaderMaterial
static var _mat_volume_folha: ShaderMaterial
static var _mat_volume_folha_oito_direcoes: ShaderMaterial


## Materiais compartilhados do "efeito 3D" para a pose única e cada grade de animação.
## Desligado: o Gah pediu as artes sem o efeito 3D (retorna null = desenho original).
static func material_volume(de_folha := false, oito_direcoes := false) -> ShaderMaterial:
	if not bool(GameData.cfg("efeito_volume", false)):
		return null
	if _mat_volume == null:
		_mat_volume = ShaderMaterial.new()
		_mat_volume.shader = load("res://shaders/volume.gdshader")
		_mat_volume_folha = ShaderMaterial.new()
		_mat_volume_folha.shader = _mat_volume.shader
		_mat_volume_folha.set_shader_parameter("quadros", Vector2(4, 4))
		_mat_volume_folha_oito_direcoes = _mat_volume_folha.duplicate() as ShaderMaterial
		_mat_volume_folha_oito_direcoes.set_shader_parameter("quadros", Vector2(6, 8))
	if de_folha and oito_direcoes:
		return _mat_volume_folha_oito_direcoes
	return _mat_volume_folha if de_folha else _mat_volume


func setup(tex: Texture2D, p_altura: float) -> Actor:
	altura = p_altura
	sombra = Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(Vector2(cos(a) * 0.36, sin(a) * 0.09))
	sombra.polygon = pts
	sombra.color = Color(0, 0, 0, 0.32)
	add_child(sombra)
	sombra_proj = Sprite2D.new()
	sombra_proj.texture = tex
	sombra_proj.centered = true
	sombra_proj.modulate = Color(0, 0, 0, 0.26)
	add_child(sombra_proj)
	sprite = Sprite2D.new()
	sprite.texture = tex
	sprite.centered = true
	sprite.material = material_volume()
	add_child(sprite)
	_aplicar_escala()
	return self


## Usa uma folha 4×4 ou uma folha 6×8 com direções em ordem da frente para a direita.
func setup_folha(tex: Texture2D, p_altura: float, oito_direcoes := false, colunas := 6) -> Actor:
	folha = true
	_folha_oito_direcoes = oito_direcoes
	setup(tex, p_altura)
	sprite.hframes = colunas if oito_direcoes else 4
	sprite.vframes = 8 if oito_direcoes else 4
	sprite.material = material_volume(true, oito_direcoes)
	sombra_proj.hframes = sprite.hframes
	sombra_proj.vframes = sprite.vframes
	sprite.frame = mini(col_repouso, sprite.hframes - 1) if oito_direcoes else 0
	sombra_proj.frame = sprite.frame
	_aplicar_escala()
	return self


func _alt_quadro() -> float:
	var h := sprite.texture.get_height() / float(sprite.vframes)
	if largura_max < INF and not folha:
		# se a arte for mais larga que o limite, reduz como se fosse mais alta
		var w := float(sprite.texture.get_width())
		var lim := largura_max / maxf(altura, 1.0)
		if w / h > lim:
			h = w / lim
	return h


## Altura de referência para a escala (folhas de Fauns: a da caminhada, igual em todas as animações).
func _alt_ref() -> float:
	return px_ref if px_ref > 0.0 else _alt_quadro()


func _aplicar_escala() -> void:
	if sprite == null or sprite.texture == null:
		return
	var s := altura * escala_prof / _alt_ref()
	var espelho := -1.0 if (not folha and olhando_esq != espelhar_base) else 1.0
	sprite.scale = Vector2(s * espelho, s)
	sprite.offset = Vector2(0, -_alt_quadro() / 2.0 + _margem_pes())
	var larg := sprite.texture.get_width() / float(sprite.hframes) * s * (0.55 if folha else 1.0)
	sombra.scale = Vector2(larg, larg)


func _margem_pes() -> float:
	if not folha:
		return 0.0
	return margem_pes_folha if _folha_oito_direcoes else 6.0


func definir_prof(e: float) -> void:
	escala_prof = e
	_aplicar_escala()
	if _tag:
		_tag.position = Vector2(-100, -altura * escala_prof - 34)


func olhar(dx: float) -> void:
	if absf(dx) < 0.01:
		return
	olhando_esq = dx < 0
	if folha:
		direcao(Vector2(dx, 0))
	_aplicar_escala()


## Vira para a direção do movimento ou espelha a pose única.
func direcao(v: Vector2) -> void:
	if v.length() < 0.01:
		return
	if not folha:
		olhar(v.x)
		return
	if _folha_oito_direcoes:
		var angulo := atan2(v.x, v.y)
		dir_linha = posmod(roundi(angulo / (TAU / 8.0)), 8)
	elif absf(v.x) > absf(v.y) * 1.1:
		dir_linha = 3 if v.x > 0 else 2
	else:
		dir_linha = 0 if v.y > 0 else 1
	olhando_esq = v.x < 0


func etiqueta(texto: String, cor: Color = Color.WHITE) -> void:
	if _tag == null:
		_tag = UIKit.label("", 17, cor, true)
		_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_tag.size = Vector2(200, 26)
		add_child(_tag)
	_tag.text = texto
	_tag.add_theme_color_override("font_color", cor)
	_tag.visible = texto != ""
	_tag.position = Vector2(-100, -altura * escala_prof - 34)


## Sombra no chão encolhe e clareia quando o corpo sobe (sensação de altura).
func _sombra_altura(y: float) -> void:
	var f := clampf(1.0 + y / (60.0 * maxf(escala_prof, 0.3)), 0.45, 1.0)
	sombra.modulate.a = f
	if sombra_proj:
		# silhueta deitada no chão, para baixo e à direita (oposto à luz), presa aos pés
		sombra_proj.frame = sprite.frame
		sombra_proj.offset = sprite.offset
		sombra_proj.scale = Vector2(sprite.scale.x, -absf(sprite.scale.y) * 0.32)
		sombra_proj.skew = -0.75
		sombra_proj.position = Vector2(0, -2)
		sombra_proj.modulate.a = 0.26 * f


func pular() -> void:
	_pulo = 1.0


var deform := Vector2.ONE   # squash & stretch (impacto): multiplica a escala do desenho
var _tw_deform: Tween


## Achata no impacto e volta com um leve estica (sem quadros extras de animação).
func amassar(forca := 1.0) -> void:
	if _tw_deform:
		_tw_deform.kill()
	deform = Vector2(1.0 + 0.28 * forca, 1.0 - 0.24 * forca)
	_tw_deform = create_tween()
	_tw_deform.tween_property(self, "deform", Vector2(1.0 - 0.1 * forca, 1.0 + 0.12 * forca), 0.07)
	_tw_deform.tween_property(self, "deform", Vector2.ONE, 0.12)


func adicionar_anim(nome: String, tex: Texture2D, cols: int, rows: int, fps := 10.0, por_dir := false) -> void:
	if tex != null:
		extras[nome] = {"tex": tex, "cols": cols, "rows": rows, "fps": fps, "por_dir": por_dir}


func tocando() -> String:
	return String(_extra.get("nome", ""))


## Toca uma animação extra uma vez (se existir). Devolve true se começou.
## segurar = fica no último quadro até parar_anim() (ex.: caído na luta).
func tocar(nome: String, segurar := false, reverso := false) -> bool:
	if not folha or not extras.has(nome):
		return false
	_extra = {"nome": nome, "t": 0.0, "segurar": segurar, "reverso": reverso}
	return true


func parar_anim() -> void:
	if not _extra.is_empty():
		_parar_extra()


func _parar_extra() -> void:
	var nome := tocando()
	_extra = {}
	sprite.flip_h = false
	sprite.texture = _tex_base
	sprite.hframes = _grade_base.x
	sprite.vframes = _grade_base.y
	sombra_proj.texture = _tex_base
	sombra_proj.hframes = _grade_base.x
	sombra_proj.vframes = _grade_base.y
	if nome != "":
		anim_extra_fim.emit(nome)


var _tex_base: Texture2D
var _grade_base := Vector2i(4, 4)


## Quadro atual da animação extra; false quando acabou.
func _quadro_extra(dt: float) -> bool:
	var e: Dictionary = extras[_extra["nome"]]
	_extra["t"] += dt * float(e["fps"])
	var n: int = int(e["cols"]) * (1 if e["por_dir"] else int(e["rows"]))
	var i := int(_extra["t"])
	if i >= n:
		if not _extra.get("segurar", false):
			return false
		i = n - 1
	if _extra.get("reverso", false):
		i = n - 1 - i
	if sprite.texture != e["tex"]:
		sprite.texture = e["tex"]
		sprite.hframes = e["cols"]
		sprite.vframes = e["rows"]
		sombra_proj.texture = e["tex"]
		sombra_proj.hframes = e["cols"]
		sombra_proj.vframes = e["rows"]
	var linha := clampi(dir_linha, 0, int(e["rows"]) - 1) if e["por_dir"] else 0
	sprite.frame = linha * int(e["cols"]) + i
	# folhas de golpe/reação desenhadas olhando para a direita: espelha quando vira para a esquerda
	sprite.flip_h = olhando_esq and not e["por_dir"]
	return true


func _usar_tex(tex: Texture2D, cols: int, rows: int) -> void:
	if sprite.texture == tex:
		return
	sprite.texture = tex
	sprite.hframes = cols
	sprite.vframes = rows
	sombra_proj.texture = tex
	sombra_proj.hframes = cols
	sombra_proj.vframes = rows


func _process(dt: float) -> void:
	_t += dt
	if sprite == null:
		return
	if folha:
		if _tex_base == null:
			_tex_base = sprite.texture
			_grade_base = Vector2i(sprite.hframes, sprite.vframes)
		var col := mini(col_repouso, _grade_base.x - 1) if _folha_oito_direcoes else 0
		# animações extras: andar interrompe; parado há um tempo toca "parado" (de frente)
		if not _extra.is_empty() and andando and tocando() == "parado":
			_parar_extra()
		# transição parado ↔ andando (folha "transicao": quadros de andando → parado)
		if andando != _andava:
			_andava = andando
			if extras.has("transicao") and (_extra.is_empty() or tocando() == "transicao"):
				if andando and transicao_comecar:
					tocar("transicao", false, true)
				elif not andando and transicao_parar:
					tocar("transicao")
		if andando or not _extra.is_empty():
			_parado_t = 0.0
		else:
			_parado_t += dt
			if parado_loop == "" and extras.has("parado") and _parado_t > _parado_prox:
				_parado_t = 0.0
				_parado_prox = randf_range(7.0, 12.0)
				dir_linha = 0
				tocar("parado")
		var em_extra := false
		if not _extra.is_empty():
			em_extra = _quadro_extra(dt)
			if not em_extra:
				_parar_extra()
		if em_extra:
			pass
		elif andando:
			_anim_t += dt * 9.0
		else:
			_anim_t = 0.0
		if not em_extra:
			sprite.flip_h = false
			if not andando and parado_loop != "" and extras.has(parado_loop):
				var pl: Dictionary = extras[parado_loop]
				_usar_tex(pl["tex"], pl["cols"], pl["rows"])
				_loop_t += dt * float(pl["fps"])
				sprite.frame = clampi(dir_linha, 0, int(pl["rows"]) - 1) * int(pl["cols"]) + int(_loop_t) % int(pl["cols"])
			else:
				_usar_tex(_tex_base, _grade_base.x, _grade_base.y)
				if andando:
					var passo := int(_anim_t)
					col = passo % sprite.hframes if _folha_oito_direcoes else CICLO[passo % CICLO.size()]
				sprite.frame = dir_linha * sprite.hframes + col
		sprite.offset = Vector2(0, -_alt_quadro() / 2.0 + _margem_pes())
		var yf := 0.0
		if _pulo > 0.0:
			_pulo = maxf(0.0, _pulo - dt * 2.5)
			yf -= sin((1.0 - _pulo) * PI) * 26.0 * escala_prof
		sprite.position.y = yf
		_sombra_altura(yf)
		var bf := altura * escala_prof / _alt_ref()
		sprite.scale = Vector2(bf * deform.x, bf * deform.y)
		return
	var y := 0.0
	var rot := 0.0
	var sy := 1.0
	if andando:
		y = -absf(sin(_t * 11.0)) * 6.0 * escala_prof
		rot = sin(_t * 11.0) * 0.04
	else:
		sy = 1.0 + sin(_t * 2.2) * 0.012
	if _pulo > 0.0:
		_pulo = maxf(0.0, _pulo - dt * 2.5)
		y -= sin((1.0 - _pulo) * PI) * 26.0 * escala_prof
	sprite.position.y = y
	_sombra_altura(y)
	sprite.rotation = rot
	var base := altura * escala_prof / _alt_quadro()
	sprite.scale.y = base * sy * deform.y
	sprite.scale.x = base * (-1.0 if (olhando_esq != espelhar_base) else 1.0) * (2.0 - sy) * deform.x
