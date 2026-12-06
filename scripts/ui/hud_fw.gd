class_name HudFW
extends RefCounted
## Linguagem visual do HUD — TEMA ÚNICO para o jogo inteiro (exploração, batalha, menus do HUD).
## Base fria azul-petróleo (a do botão Esquiva), texto creme, turquesa para foco, âmbar só como
## acento funcional (carga, recompensa). Nada de paleta por bioma: muda a informação, não o estilo.
## (Briefing "HUD universal e Cânion"; valores iniciais, ajuste aqui e vale para tudo.)

const TINTA := Color("0b2227")        # contorno
const PAINEL := Color("17383f")       # fundo dos painéis e botões
const SUPERFICIE := Color("224a52")   # superfície secundária / foco
const PRESSIONADO := Color("2c5f69")  # hover / pressionado
const CREME := Color("fff3d8")        # texto e ícones
const SUAVE := Color("b8d4cf")        # texto secundário
const FILETE := Color("3d7f80")       # filete interno (discreto)
const BORDA := Color("0e2a30")
const FOCO := Color("63d6c5")         # turquesa: foco, seleção, aliado
const VIDA := Color("96d26f")
const CARGA := Color("f3b85a")        # âmbar: carga / recompensa
const ESQUIVA := Color("63d6c5")
const PERIGO := Color("ffab9d")       # salmão: alerta, inimigo
const TRILHO := Color("0a1c20")
const SOMBRA := Color(0.02, 0.07, 0.09, 0.6)
const DESATIVADO := Color("1d3236")

const CORES_CARTA := {"carta_verde": Color("96d26f"), "carta_vermelha": Color("f48a78"), "carta_azul": Color("79c6f3"), "carta_amarela": Color("f5b559")}


static var _cache := {}


## Ícones do HUD (assets/hud). Ficam em cache: carregar textura dentro de um _draw falha no
## renderizador de compatibilidade (aparece um quadrado), então precarregue no início.
static func icone(nome: String) -> Texture2D:
	if _cache.has(nome):
		return _cache[nome]
	var p := "res://assets/hud/%s.png" % nome
	if not ResourceLoader.exists(p):
		p = "res://assets/icones/%s.png" % nome   # ícones coloridos feitos para o jogo (chefe, xp, vínculo...)
	var t: Texture2D = load(p) if ResourceLoader.exists(p) else null
	_cache[nome] = t
	return t


static func precarregar() -> void:
	var d := DirAccess.open("res://assets/hud")
	if d == null:
		return
	for f in d.get_files():
		var n := f.trim_suffix(".import")
		if n.ends_with(".png"):
			icone(n.trim_suffix(".png"))


## Ícones coloridos do jogo (assets/icones): desenhar sem tingir.
const ICONES_JOGO := ["chefe", "minichefe", "chefe_final", "especial", "mapa", "explorador", "missoes", "xp", "vinculo"]


## BBCode de um ícone do jogo no meio do texto ([img]), ex.: HudFW.bb_icone("xp", 22) + " +5 XP".
static func bb_icone(nome: String, tam := 22) -> String:
	return "[img=%dx%d]res://assets/icones/%s.png[/img]" % [tam, tam, nome]


static func icone_elemento(el: String) -> Texture2D:
	return icone("el_" + el)


## Ícone de golpe pelo tipo de efeito (mesma linguagem para todos os Fauns).
static func icone_golpe(tipo: String) -> String:
	match tipo:
		"investida":
			return "impact"
		"quebra", "corpo":
			return "split"
		"projetil":
			return "orb"
		"feixe":
			return "beam"
		"area":
			return "ring"
		"proprio":
			return "shield"
	return "impact"


## Painel padrão (leitura de status, bandejas): fundo PAINEL, contorno TINTA, filete interno FILETE.
static func painel(raios := Vector4(16, 5, 16, 16), fundo := PAINEL) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fundo
	s.border_color = TINTA
	s.set_border_width_all(2)
	s.corner_radius_top_left = int(raios.x)
	s.corner_radius_top_right = int(raios.y)
	s.corner_radius_bottom_right = int(raios.z)
	s.corner_radius_bottom_left = int(raios.w)
	s.shadow_color = SOMBRA
	s.shadow_offset = Vector2(0, 3)
	s.shadow_size = 1
	s.content_margin_left = 13
	s.content_margin_right = 13
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


## Botão retangular (utilidades, opções): mesmo contorno, fundo muda ao passar/pressionar.
static func estilizar_botao(b: Button, raio := 8, tam_fonte := 14) -> void:
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var s := StyleBoxFlat.new()
		s.bg_color = {"normal": PAINEL, "hover": PRESSIONADO, "pressed": PRESSIONADO, "focus": SUPERFICIE, "disabled": DESATIVADO}[st]
		s.border_color = TINTA
		s.set_border_width_all(2)
		s.set_corner_radius_all(raio)
		s.shadow_color = SOMBRA
		s.shadow_offset = Vector2(0, 2) if st != "pressed" else Vector2.ZERO
		s.shadow_size = 1
		s.content_margin_left = 9
		s.content_margin_right = 9
		s.content_margin_top = 4
		s.content_margin_bottom = 4
		b.add_theme_stylebox_override(st, s)
	b.add_theme_color_override("font_color", CREME)
	b.add_theme_color_override("font_hover_color", CREME)
	b.add_theme_color_override("font_pressed_color", CREME)
	b.add_theme_color_override("font_focus_color", CREME)
	b.add_theme_color_override("font_disabled_color", Color(SUAVE, 0.6))
	b.add_theme_color_override("icon_normal_color", CREME)
	b.add_theme_font_size_override("font_size", tam_fonte)
	b.add_theme_constant_override("icon_max_width", 18)
	b.add_theme_constant_override("h_separation", 6)


## Botão de utilidade com ícone (Itens, Cartinhas, Fugir, Faunpedia, Menu).
static func botao_util(texto: String, ic: String, altura := 40.0) -> Button:
	var b := Button.new()
	b.text = texto
	b.icon = icone(ic)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(altura if texto == "" else 0.0, altura)
	estilizar_botao(b, 8, 14)
	b.add_theme_constant_override("icon_max_width", 20 if texto == "" else 18)
	if texto == "":
		b.expand_icon = true   # ícone cabe no botão quadrado (não estica a altura)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	return b


## Filete interno (o "inset box-shadow" da referência) por cima de um painel/botão já desenhado.
static func filete(ci: CanvasItem, r: Rect2, raio: float, cor := FILETE) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = cor
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(int(maxf(0, raio - 2)))
	ci.draw_style_box(sb, r.grow(-2))


## Botão redondo da referência (Ataque, Esquiva, habilidades, Interagir) desenhado num CanvasItem.
static func circulo_acao(ci: CanvasItem, c: Vector2, r: float, fundo: Color, aro: Color, pressionado := false) -> void:
	var dy := 2.0 if pressionado else 0.0
	if not pressionado:
		ci.draw_circle(c + Vector2(0, 3), r, SOMBRA)
	ci.draw_circle(c + Vector2(0, dy), r, TINTA)
	ci.draw_circle(c + Vector2(0, dy), r - 2.0, fundo)
	ci.draw_arc(c + Vector2(0, dy), r - 3.2, 0, TAU, 64, aro, 1.3, true)


## Ícone centrado (textura branca é tingida; ícones coloridos usam branco).
static func desenhar_icone(ci: CanvasItem, nome: String, c: Vector2, tam: float, cor := CREME) -> void:
	var t := icone(nome)
	if t == null:
		return
	if nome in ICONES_JOGO:   # ícone colorido: mantém as cores, só a transparência vem de 'cor'
		cor = Color(1, 1, 1, cor.a)
	ci.draw_texture_rect(t, Rect2(c - Vector2(tam, tam) / 2.0, Vector2(tam, tam)), false, cor)


static func texto(ci: CanvasItem, f: Font, p: Vector2, t: String, tam: int, cor := CREME, sombra := true) -> void:
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	var q := Vector2(p.x - w / 2.0, p.y)
	if sombra:
		ci.draw_string_outline(f, q + Vector2(0, 1), t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 4, Color(0.02, 0.07, 0.08, 0.85 * cor.a))
	ci.draw_string(f, q, t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, cor)


static func label(t: String, tam := 14, cor := CREME) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Barra fina arredondada (Vida/Carga/Fôlego). Devolve o preenchimento (ajuste size.x).
static func medidor(pai: Control, cor: Color, larg := 190.0, alt := 8.0) -> Panel:
	var trilho := Panel.new()
	var st := StyleBoxFlat.new()
	st.bg_color = TRILHO
	st.set_corner_radius_all(int(alt))
	st.border_color = Color(0.39, 0.84, 0.77, 0.25)
	st.set_border_width_all(1)
	trilho.add_theme_stylebox_override("panel", st)
	trilho.custom_minimum_size = Vector2(larg, alt)
	trilho.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	trilho.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trilho.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pai.add_child(trilho)
	var cheio := Panel.new()
	var sc := StyleBoxFlat.new()
	sc.bg_color = cor
	sc.set_corner_radius_all(int(alt))
	cheio.add_theme_stylebox_override("panel", sc)
	cheio.size = Vector2(larg, alt)
	cheio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trilho.add_child(cheio)
	return cheio
