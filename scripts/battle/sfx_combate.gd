class_name SfxCombate
extends Node
## Sons de impacto da luta, sintetizados no próprio jogo (o projeto ainda não tem arquivos de som).
## Cada som tem um tom levemente sorteado a cada repetição e os golpes físicos ganham uma camada
## grave por baixo ("thud"). Trocar por arquivos depois: basta pôr os .wav/.ogg em assets/sons/<nome>.

const TAXA := 22050
static var _cache := {}
var _vozes: Array = []
var _prox := 0


func _ready() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_vozes.append(p)


func tocar(nome: String, volume_db := 0.0) -> void:
	if not bool(GameData.cfg("batalha_campo", {}).get("nucleo", {}).get("som", true)):
		return
	var s := _som(nome)
	if s == null:
		return
	var p: AudioStreamPlayer = _vozes[_prox]
	_prox = (_prox + 1) % _vozes.size()
	p.stream = s
	p.pitch_scale = randf_range(0.9, 1.1)
	p.volume_db = volume_db
	p.play()
	if nome in ["leve", "pesado", "quebra", "parede"]:
		var g: AudioStreamPlayer = _vozes[_prox]
		_prox = (_prox + 1) % _vozes.size()
		g.stream = _som("grave")
		g.pitch_scale = randf_range(0.85, 1.05)
		g.volume_db = volume_db + (2.0 if nome != "leve" else -4.0)
		g.play()


static func _som(nome: String) -> AudioStreamWAV:
	if _cache.has(nome):
		return _cache[nome]
	var arq := "res://assets/sons/%s.wav" % nome
	if ResourceLoader.exists(arq):
		_cache[nome] = load(arq)
		return _cache[nome]
	var amostras := PackedFloat32Array()
	match nome:
		"leve":
			amostras = _ruido(0.09, 2200.0, 0.55)
		"pesado":
			amostras = _ruido(0.18, 1300.0, 0.75)
		"quebra":
			amostras = _mistura(_ruido(0.3, 900.0, 0.7), _tom([520.0, 780.0], 0.35, 0.35))
		"parry":
			amostras = _mistura(_tom([1320.0, 1980.0, 2640.0], 0.4, 0.5), _ruido(0.05, 4000.0, 0.4))
		"esquiva":
			amostras = _ruido(0.14, 5000.0, 0.22, true)
		"parede":
			amostras = _ruido(0.22, 700.0, 0.8)
		"grave":
			amostras = _tom([62.0, 94.0], 0.22, 0.9, 18.0)
		_:
			return null
	var dados := PackedByteArray()
	dados.resize(amostras.size() * 2)
	for i in amostras.size():
		dados.encode_s16(i * 2, int(clampf(amostras[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = TAXA
	w.stereo = false
	w.data = dados
	_cache[nome] = w
	return w


## Estalo de ruído filtrado (passa-baixa simples) com queda rápida; "sopro" sobe e desce (esquiva).
static func _ruido(dur: float, corte: float, vol: float, sopro := false) -> PackedFloat32Array:
	var n := int(dur * TAXA)
	var out := PackedFloat32Array()
	out.resize(n)
	var a := clampf(corte / TAXA * TAU, 0.01, 1.0)
	var y := 0.0
	for i in n:
		var t := float(i) / n
		y += a * (randf_range(-1.0, 1.0) - y)
		var env := sin(t * PI) if sopro else pow(1.0 - t, 3.0)
		out[i] = y * env * vol * 2.5
	return out


## Soma de senos com queda exponencial (metal do parry, grave do impacto).
static func _tom(freqs: Array, dur: float, vol: float, queda := 9.0) -> PackedFloat32Array:
	var n := int(dur * TAXA)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / TAXA
		var v := 0.0
		for f in freqs:
			v += sin(TAU * float(f) * t)
		out[i] = v / freqs.size() * exp(-t * queda) * vol
	return out


static func _mistura(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var n := maxi(a.size(), b.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = (a[i] if i < a.size() else 0.0) + (b[i] if i < b.size() else 0.0)
	return out
