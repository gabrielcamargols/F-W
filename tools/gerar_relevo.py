"""Gera o relevo 2,5D do mundo aberto (alturas, rios, cachoeiras, lagos, praias, mata densa).
Entrada : dump do mapa atual (JSON gerado por tools/relevo_dump.gd)
Saída   : pasta res://terreno3d/fonte (altura_512.f32, textura_512.u8 x3, cor_512.u8)
          res://terreno3d/relevo.json (nível do mar, alturas por bloco, água, cachoeiras, pontes, passagens,
          ajustes de terreno por bloco)
uso: python3 tools/gerar_relevo.py terreno3d/fonte/mapa_2d.json terreno3d
Tudo que é número de desenho fica no dicionário P (fácil de ajustar)."""
import sys, json, base64, os, heapq
import numpy as np
from scipy import ndimage as nd

P = dict(
    base=1.0, cidade=1.4,
    floresta=(1.1, 1.3), vale=(0.5, 0.5), lagoa=(0.6, 0.6),
    penhasco_base=1.3, penhasco_amp=4.2, penhasco_degrau=1.2,
    vulcao_alt=8.5, vulcao_raio=24, cratera=5,
    canion_degrau=2.4,
    crista=3.0, crista_largura=3.2, crista_cidade=2.0,
    passagem=(2.2, 4.8),
    praia=5.0, mar_fundo=-0.5,
    declive_max=0.62,
)
BIOMAS = ["cidade", "floresta", "vale", "lagoa", "penhascos", "caldeira", "canion", "mar"]
src, out = sys.argv[1], sys.argv[2]
d = json.load(open(src))
W = d["W"]
t = np.frombuffer(base64.b64decode(d["terreno"]), np.uint8).reshape(W, W).copy()
b = np.frombuffer(base64.b64decode(d["bioma"]), np.uint8).reshape(W, W).copy()
ch = lambda c: ord(c)
rng = np.random.default_rng(1234)
yy, xx = np.mgrid[0:W, 0:W].astype(np.float32)
land = b != 7
road = t == ch(",")


def fbm(seed, escala, oct=4):
    r = np.random.default_rng(seed)
    acc = np.zeros((W, W), np.float32); amp = 1.0; tot = 0
    for o in range(oct):
        n = max(2, int(W / escala * 2 ** o)) + 3
        g = r.uniform(-1, 1, (n, n)).astype(np.float32)
        z = nd.zoom(g, W / (n - 3), order=3)[:W, :W]
        acc += z * amp; tot += amp; amp *= 0.5
    return acc / tot


def sstep(a, b_, x):
    k = np.clip((x - a) / (b_ - a), 0, 1)
    return k * k * (3 - 2 * k)


d_mar = nd.distance_transform_edt(land)
d_terra = nd.distance_transform_edt(~land)
centros = {k: np.array(v) for k, v in d["centros"].items()}
cc = np.array(d["centro"])

# ---------------- relevo por bioma ----------------
rel = {}
f1 = fbm(11, 26); rel[1] = P["base"] + P["floresta"][0] + P["floresta"][1] * f1
rel[2] = P["base"] + P["vale"][0] + P["vale"][1] * fbm(12, 30)
rel[3] = P["base"] + P["lagoa"][0] + P["lagoa"][1] * fbm(13, 24)
m = 1 - np.abs(fbm(14, 30, 5)); m = np.clip(m, 0, 1) ** 2
hp = P["base"] + P["penhasco_base"] + P["penhasco_amp"] * m
hq = np.round(hp / P["penhasco_degrau"]) * P["penhasco_degrau"]
rel[4] = hp * 0.5 + hq * 0.5
# vulcão: um pouco para fora do centro do bioma
cv = centros["caldeira"] + (centros["caldeira"] - cc) * 0.12
dv = np.hypot(xx - cv[0], yy - cv[1])
cone = P["vulcao_alt"] * np.clip(1 - dv / P["vulcao_raio"], 0, 1) ** 1.3
borda_cr = P["vulcao_alt"] * (1 - P["cratera"] / P["vulcao_raio"]) ** 1.3
cone = np.where(dv < P["cratera"], borda_cr - 2.2 * np.sqrt(np.clip(1 - dv / P["cratera"], 0, 1)), cone)
rel[5] = P["base"] + 0.4 + 0.5 * fbm(15, 22) + cone
q = fbm(16, 22)
rel[6] = P["base"] + 0.4 + P["canion_degrau"] * sstep(-0.04, 0.04, q) + P["canion_degrau"] * sstep(0.30, 0.37, q) + 0.15 * fbm(17, 8)
rel[0] = np.full((W, W), P["cidade"], np.float32)

# mistura suave entre biomas (peso = máscara borrada)
h = np.zeros((W, W), np.float32); peso = np.zeros((W, W), np.float32)
for k in range(7):
    mk = nd.gaussian_filter((b == k).astype(np.float32), 1.6)
    h += mk * rel[k]; peso += mk
h = np.where(peso > 1e-4, h / np.maximum(peso, 1e-4), P["base"])

# ---------------- cristas entre biomas, com passagens nas estradas ----------------
d_estrada = nd.distance_transform_edt(~road)
crista = np.zeros((W, W), np.float32)
for k in range(7):
    mk = b == k
    dist = nd.distance_transform_edt(mk | ~land)  # distância até outro bioma de terra
    alt = P["crista_cidade"] if k == 0 else P["crista"]
    c = alt * np.clip(1 - dist / P["crista_largura"], 0, 1) ** 0.7
    crista = np.maximum(crista, np.where(mk, c, 0))
# o lado da cidade fica baixo (muro de sebe), quem sobe é o bioma
crista *= sstep(P["passagem"][0], P["passagem"][1], d_estrada)
crista *= sstep(1.0, 4.0, d_mar)
h = h + crista

# ---------------- costa e praias ----------------
praia = P["praia"]
c_costa = np.where(b == 4, sstep(0, 1.8, d_mar), sstep(0, praia, d_mar))
h = np.where(land, 0.18 + (h - 0.18) * c_costa, P["mar_fundo"] - 0.22 * np.minimum(d_terra, 8))

# ---------------- lagos e lava (água existente do mapa 2D) ----------------
agua0 = (t == ch("~")) & land
lava0 = agua0 & (b == 5)
cratera = (dv < P["cratera"] - 1.0) & (b == 5)
lava0 |= cratera
agua0 = agua0 & ~lava0

# ---------------- estradas: altura suave (rampas) ----------------
rf = road.astype(np.float32)
hr = h.copy()
for s in (6, 4, 3):
    num = nd.gaussian_filter(hr * rf, s); den = nd.gaussian_filter(rf, s)
    hr = np.where(road, num / np.maximum(den, 1e-5), hr)
_, ind = nd.distance_transform_edt(~road, return_indices=True)
hr_ext = hr[ind[0], ind[1]]
wcarve = 1 - sstep(1.2, 3.8, d_estrada)
h = np.where(land, h * (1 - wcarve) + hr_ext * wcarve, h)

# ---------------- lagos: nível e leito ----------------
corpos = []  # {tipo, nivel, celulas}
nivel = np.full((W, W), np.nan, np.float32)
tipo_agua = np.zeros((W, W), np.uint8)  # 1 água, 2 lava, 3 rio
for mask, tipo in ((agua0, 1), (lava0, 2)):
    lab, n = nd.label(mask)
    for i in range(1, n + 1):
        cel = lab == i
        if cel.sum() < 2:
            continue
        borda = nd.binary_dilation(cel, iterations=2) & ~cel & land
        if borda.sum() == 0:
            continue
        lvl = float(np.percentile(h[borda], 15)) - 0.25
        dentro = nd.distance_transform_edt(cel)
        h = np.where(cel, lvl - 0.35 - 0.12 * np.minimum(dentro, 5), h)
        # margem baixa até o nível (praia de lago)
        mg = nd.binary_dilation(cel, iterations=2) & ~cel & land & ~road
        h = np.where(mg, np.minimum(h, lvl + 0.35 + 0.25 * (nd.distance_transform_edt(~cel) - 1)), h)
        # a margem nunca fica abaixo da água (senão a água aparece em quadradinhos)
        anel = nd.binary_dilation(cel, iterations=1) & ~cel & land & ~road
        h = np.where(anel, np.maximum(h, lvl + 0.14), h)
        nivel[cel] = lvl; tipo_agua[cel] = tipo

# ---------------- rios ----------------
meandro = 1.0 + 1.6 * np.clip(fbm(41, 10, 3) + 0.5, 0, 1.5)  # rios fazem curvas


def caminho(origem, alvo_mask, evita):
    INF = 1e18
    dist = np.full((W, W), INF); prev = -np.ones((W, W, 2), np.int32)
    sx, sy = origem; dist[sy, sx] = 0; pq = [(0.0, sx, sy)]
    while pq:
        dd, x, y = heapq.heappop(pq)
        if dd > dist[y, x]: continue
        if alvo_mask[y, x]:
            path = [(x, y)]
            while prev[y, x][0] >= 0:
                x, y = prev[y, x]; path.append((int(x), int(y)))
            return path[::-1]
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if not (0 <= nx < W and 0 <= ny < W) or evita[ny, nx]: continue
            c = (1 + 5 * max(0.0, h[ny, nx] - h[y, x]) + 0.3 * h[ny, nx] + (3 if road[ny, nx] else 0)) * meandro[ny, nx]
            nd_ = dd + c
            if nd_ < dist[ny, nx]:
                dist[ny, nx] = nd_; prev[ny, nx] = (x, y); heapq.heappush(pq, (nd_, nx, ny))
    return None


def fonte_em(bio, perto_de, raio=26, dmin=8, longe=None):
    ok = (b == bio) & land & ~road & (d_estrada > 4) & (d_mar > dmin)
    if longe is not None:
        ok &= ~longe
    mk = ok & (np.hypot(xx - perto_de[0], yy - perto_de[1]) < raio)
    if mk.sum() == 0:
        mk = ok
    if mk.sum() == 0: return None
    hh = np.where(mk, h, -9)
    y, x = np.unravel_index(np.argmax(hh), hh.shape)
    return int(x), int(y)


evita = (b == 0) | (d_mar < 0)
mar = ~land
cachoeiras = []; rio = np.zeros((W, W), bool); pontes = []
rios_def = []
# 1) das montanhas (penhascos) atravessando a floresta até o mar
pf = centros["penhascos"] * 0.5 + centros["floresta"] * 0.5
rios_def.append(((4, centros["penhascos"] + (pf - centros["penhascos"]) * 0.6, 40, 50), mar))
# 2) lagoa: nasce num platô e cai no maior lago
lab_l, nl = nd.label(agua0 & (b == 3))
if nl:
    maior = np.argmax(nd.sum(agua0 & (b == 3), lab_l, range(1, nl + 1))) + 1
    lago = lab_l == maior
    ly, lx = np.argwhere(lago).mean(0)
    # platô com penhasco para a cachoeira
    dlg = nd.distance_transform_edt(~lago)
    alvo_pl = np.argwhere((dlg > 5) & (dlg < 8) & (b == 3) & ~road & (d_estrada > 5) & land)
    if len(alvo_pl):
        py, px = alvo_pl[len(alvo_pl) // 2]
        bump = 3.2 * np.exp(-((xx - px) ** 2 + (yy - py) ** 2) / (2 * 4.0 ** 2))
        plat = np.round(bump / 1.6) * 1.6
        h = np.where((b == 3) & ~agua0, h + plat * sstep(0, 2, nd.distance_transform_edt(~lago)), h)
        rios_def.append(((int(px), int(py)), lago))  # fonte já definida
# 3) cânion: do alto das mesas até o mar
rios_def.append(((6, centros["canion"], 40, 50), mar))
# 4-5) riachos estreitos: floresta e vale, até o rio/lago/mar mais próximo
rios_def.append(((1, centros["floresta"], 50, 46), None, 1))
rios_def.append(((2, centros["vale"], 40, 50), None, 1))

def suavizar(path, alvo):
    """Tira o jeito de escada do caminho em grade: suaviza, faz serpentear e rasteriza de volta."""
    P_ = np.array(path, np.float32)
    n = len(P_)
    sg = nd.gaussian_filter1d(P_, 3.0, axis=0, mode='nearest')
    tng = np.gradient(sg, axis=0); tng /= np.maximum(np.linalg.norm(tng, axis=1, keepdims=True), 1e-5)
    nrm = np.stack([-tng[:, 1], tng[:, 0]], 1)
    s_ = np.arange(n, dtype=np.float32)
    amp = np.minimum(1.0, np.minimum(s_, n - 1 - s_) / 6.0) * 1.8
    sg = sg + nrm * (np.sin(s_ / 7.0) * amp)[:, None]
    sg[0] = P_[0]
    out = [tuple(map(int, P_[0]))]
    for k in range(1, n):
        a, z = sg[k - 1], sg[k]
        for f in np.linspace(0, 1, 6)[1:]:
            q = a * (1 - f) + z * f
            c = (int(round(q[0])), int(round(q[1])))
            if not (0 <= c[0] < W and 0 <= c[1] < W): continue
            u = out[-1]
            if c == u: continue
            if c[0] != u[0] and c[1] != u[1]:
                out.append((c[0], u[1]))  # mantém 4-conexo
            out.append(c)
            if alvo[c[1], c[0]]: return out
    return out + [p for p in path[-3:] if p not in out]


for rd in rios_def:
    fonte, alvo = rd[0], rd[1]
    print("rio de", fonte)
    largura = rd[2] if len(rd) > 2 else 2
    if isinstance(fonte, tuple) and len(fonte) == 4:  # (bioma, perto de, raio, dist. mín. do mar)
        longe = nd.distance_transform_edt(~rio) < 28 if rio.any() else None
        fonte = fonte_em(*fonte, longe=longe)
    if fonte is None: continue
    if alvo is None:
        alvo = mar | rio
    path = caminho(fonte, alvo, evita)
    if path and len(path) > 8:
        path = suavizar(path, alvo)
    print("   comprimento", len(path) if path else None)
    if not path: continue
    h0 = h.copy()  # níveis calculados do relevo antes de cavar
    lvl = h0[fonte[1], fonte[0]] - 0.25
    prev_l = lvl
    queda = None
    for i, (x, y) in enumerate(path):
        if alvo[y, x]: break
        alvo_l = h0[y, x] - 0.25
        lvl = min(prev_l - 0.02, alvo_l)
        if i > 0 and prev_l - lvl > 0.7:
            px_, py_ = path[i - 1]
            if queda is not None and queda["para"] == [px_, py_]:
                queda["para"] = [x, y]; queda["base"] = round(float(lvl), 3)  # cascata contínua
            else:
                queda = {"de": [px_, py_], "para": [x, y], "topo": round(float(prev_l), 3), "base": round(float(lvl), 3)}
                cachoeiras.append(queda)
        for dx, dy in (((0, 0), (1, 0), (0, 1)) if largura > 1 else ((0, 0),)):
            X, Y = x + dx, y + dy
            if not (0 <= X < W and 0 <= Y < W) or b[Y, X] == 0 or not land[Y, X]: continue
            if np.isnan(nivel[Y, X]) or tipo_agua[Y, X] == 3:
                if road[Y, X]:
                    # ponte: a água passa por baixo e o leito é cavado; o tabuleiro fica na altura da estrada
                    pontes.append([X, Y, round(float(lvl), 3)])
                    nivel[Y, X] = lvl if np.isnan(nivel[Y, X]) else min(nivel[Y, X], lvl)
                    tipo_agua[Y, X] = 3
                    h[Y, X] = min(h[Y, X], lvl - 0.45)
                    continue
                nivel[Y, X] = lvl if np.isnan(nivel[Y, X]) else min(nivel[Y, X], lvl)
                tipo_agua[Y, X] = 3
                h[Y, X] = min(h[Y, X], lvl - 0.45)
                rio[Y, X] = True
        prev_l = lvl
    # margens do rio descem para perto do nível
    mg = nd.binary_dilation(rio, iterations=1) & ~rio & land & ~road
    h = np.where(mg, np.minimum(h, np.nan_to_num(nd.maximum_filter(np.nan_to_num(nivel, nan=-9), 3), nan=-9) + 0.45), h)
    nv_viz = nd.minimum_filter(np.where(np.isnan(nivel), 99.0, nivel), 3)
    h = np.where(mg & (nv_viz < 50), np.maximum(h, nv_viz + 0.12), h)

# ---------------- caminhabilidade ----------------
agua = ~np.isnan(nivel) & land
viz = [np.roll(h, s, a) for s, a in ((1, 0), (-1, 0), (1, 1), (-1, 1))]
declive = np.max([np.abs(v - h) for v in viz], axis=0)
ingreme = (declive > P["declive_max"]) & land & ~road
novo = t.copy()
TT = lambda c: np.uint8(ord(c))
novo[(t == ch("#")) & land] = TT(".")  # paredões 2D viram chão (o relevo decide)
novo[ingreme & ~np.isin(t, [ch("T"), ch("H")])] = TT("#")
novo[agua & ~road] = TT("~")
novo[road] = TT(",")
# mata densa na floresta
mata = (b == 1) & land & (novo == ch(".")) & (d_estrada > 2.5) & (fbm(21, 12) > -0.12) & (rng.random((W, W)) < 0.62)
mata &= ~nd.binary_dilation(agua, iterations=1)
novo[mata] = TT("T")
# nada de árvore/pedra no meio da passagem
novo[(d_estrada < 1.5) & np.isin(novo, [ch("T"), ch("o"), ch("b"), ch("*")]) & (b != 0)] = TT(".")
# acessível a partir da cidade
andavel = np.isin(novo, [ch(c) for c in ".,\"g"])
y0, x0 = d["inicio"][1], d["inicio"][0]
# pinguelas: onde o rio isola um pedaço de chão, abre uma travessia (ponte de madeira)
cruz = rio & ~road
for _ in range(40):
    lab, _n = nd.label(andavel)
    alc = lab == lab[y0, x0]
    com_rio = nd.label(andavel | cruz)[0]
    alvo_c = (com_rio == com_rio[y0, x0]) & andavel & ~alc
    tam = nd.sum(np.ones_like(lab), lab, range(_n + 1))
    alvo_c &= tam[lab] >= 25
    if not alvo_c.any(): break
    # escolhe o componente isolado maior e o atravessamento mais curto (1 ou 2 células de rio)
    comp = lab == np.bincount(lab[alvo_c]).argmax()
    A = cruz & nd.binary_dilation(comp, structure=np.array([[0,1,0],[1,1,1],[0,1,0]]))
    B = cruz & nd.binary_dilation(alc, structure=np.array([[0,1,0],[1,1,1],[0,1,0]]))
    feito = False
    ab = A & B
    if ab.any():
        ys_, xs_ = np.nonzero(ab); k = len(ys_) // 2
        cel = [(ys_[k], xs_[k])]
        feito = True
    else:
        for (yy_, xx_) in zip(*np.nonzero(A)):
            for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                Y, X = yy_ + dy, xx_ + dx
                if 0 <= Y < W and 0 <= X < W and B[Y, X]:
                    cel = [(yy_, xx_), (Y, X)]; feito = True; break
            if feito: break
    if not feito: break
    for (Y, X) in cel:
        andavel[Y, X] = True; cruz[Y, X] = False
        pontes.append([int(X), int(Y), round(float(nivel[Y, X]), 3)])
        novo[Y, X] = TT(".")
# rampas e trilhas: pedaço isolado (platô, clareira) ganha ligação — tira árvores e
# corta uma rampa suave no barranco até o chão já alcançável
rampas = np.zeros((W, W), bool)
proibido = agua | (novo == ch("H")) | ~land | (b == 0)
for _ in range(80):
    lab, _n = nd.label(andavel)
    alc = lab == lab[y0, x0]
    iso = andavel & ~alc & land
    if not iso.any(): break
    tam = np.bincount(lab[iso])
    tam[0] = 0
    if tam.max() < 20: break
    comp = lab == tam.argmax()
    INF = 1e18
    dist = np.full((W, W), INF); prev = -np.ones((W, W, 2), np.int32)
    pq = []
    for (yy_, xx_) in zip(*np.nonzero(comp)):
        dist[yy_, xx_] = 0; heapq.heappush(pq, (0.0, int(xx_), int(yy_)))
    fim = None
    while pq:
        dd, x, y = heapq.heappop(pq)
        if dd > dist[y, x]: continue
        if alc[y, x]: fim = (x, y); break
        if dd > 400: break
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if not (0 <= nx < W and 0 <= ny < W) or proibido[ny, nx]: continue
            dh = abs(h[ny, nx] - h[y, x])
            c = (1.0 if andavel[ny, nx] else 3.0) + 30 * dh * dh
            if dd + c < dist[ny, nx]:
                dist[ny, nx] = dd + c; prev[ny, nx] = (x, y); heapq.heappush(pq, (dd + c, nx, ny))
    if fim is None:
        andavel[comp] = False  # não tem como chegar: vira paredão
        continue
    path = [fim]
    x, y = fim
    while prev[y, x][0] >= 0:
        x, y = prev[y, x]; path.append((int(x), int(y)))
    # suaviza a altura do trecho novo (rampa) entre as pontas andáveis
    hs = np.array([h[y_, x_] for x_, y_ in path])
    novos = [not andavel[y_, x_] for x_, y_ in path]
    i = 0
    while i < len(path):
        if not novos[i]: i += 1; continue
        j = i
        while j < len(path) and novos[j]: j += 1
        a, z = max(i - 2, 0), min(j + 1, len(path) - 1)
        for k in range(a, z + 1):
            f = (k - a) / max(z - a, 1)
            x_, y_ = path[k]
            h[y_, x_] = hs[a] * (1 - f) + hs[z] * f
        i = j
    for k, (x_, y_) in enumerate(path):
        if not andavel[y_, x_]:
            andavel[y_, x_] = True; rampas[y_, x_] = True
            novo[y_, x_] = TT(".")
lab, _ = nd.label(andavel)
alc = lab == lab[y0, x0]
print("rampas/trilhas abertas:", int(rampas.sum()), "células")
novo[andavel & ~alc & land] = TT("#")
for k in range(1, 7):
    mk = b == k
    print("%-10s andável %.0f%%  isolado %.0f%%  mata %.0f%%  íngreme %.0f%%  agua %d" % (BIOMAS[k], 100 * (alc & mk).sum() / mk.sum(), 100 * (andavel & ~alc & mk).sum() / mk.sum(), 100 * (novo == ch("T"))[mk].mean(), 100 * (ingreme & mk).sum() / mk.sum(), (agua & mk).sum()))

# passagens (estrada cruzando para outro bioma)
passagens = []
for y in range(1, W - 1):
    for x in range(1, W - 1):
        if not road[y, x]: continue
        for dx, dy in ((1, 0), (0, 1)):
            if road[y + dy, x + dx] and b[y, x] != b[y + dy, x + dx] and land[y + dy, x + dx]:
                passagens.append({"de": [x, y], "para": [x + dx, y + dy], "biomas": [int(b[y, x]), int(b[y + dy, x + dx])]})

# ---------------- malha 512 (0,5 bloco por vértice) ----------------
jj, ii = np.mgrid[0:2 * W, 0:2 * W].astype(np.float32) * 0.5 - 0.5
H2 = nd.map_coordinates(h, [jj, ii], order=3, mode='nearest')  # vértice j fica em j/2 blocos; h[t] = centro do bloco t (t + 0,5)
det = nd.zoom(fbm(31, 3, 2), 2, order=1) * 0.05
road2 = nd.zoom(road.astype(np.float32), 2, order=1) > 0.3
H2 = H2 + np.where(road2, 0, det)
b2 = np.repeat(np.repeat(b, 2, 0), 2, 1)
t2 = np.repeat(np.repeat(novo, 2, 0), 2, 1)
gy, gx = np.gradient(H2, 0.5)
incl = np.hypot(gx, gy)
dm2 = nd.zoom(d_mar, 2, order=1)
agua2 = np.repeat(np.repeat(agua, 2, 0), 2, 1)
margem2 = (nd.distance_transform_edt(~agua2) < 3) & ~agua2
dr2 = nd.distance_transform_edt(~road2)

# ---------------- texturas: camadas suaves -> 2 texturas por vértice ----------------
# Cada camada (chão do bioma, capim, areia, trilha, neve, paredão) vira um "peso" contínuo com borda
# irregular (ruído). Em cada vértice ficam as 2 texturas de maior peso e a mistura entre elas, então
# toda fronteira vira um degradê de alguns blocos em vez de um corte reto.
idx = lambda bio, row: bio * 5 + row
NT = 30
V = H2.shape[0]
ruido2 = lambda seed, esc, amp: nd.zoom(fbm(seed, esc, 3), 2, order=1)[:V, :V] * amp
_wy = ruido2(61, 3, 1.0); _wx = ruido2(62, 3, 1.0)
_gy, _gx = np.mgrid[0:V, 0:V].astype(np.float32)
def torcer(mask, px):
    """Entorta a borda (ruído) para os contornos não seguirem a grade dos blocos."""
    return nd.map_coordinates(mask.astype(np.float32), [_gy + _wy * px, _gx + _wx * px], order=1, mode='nearest')
def suave(mask, sigma, seed, amp=0.18, torce=5.0):
    m = nd.gaussian_filter(torcer(mask, torce), sigma)
    return np.clip(m + ruido2(seed, 4, amp) * (m > 0.02) * (m < 0.98), 0, 1)
# pertença a cada bioma (degradê de ~3 blocos entre biomas)
bio_tex = {k: k - 1 for k in range(1, 7)}
bio_tex[0] = 0            # cidade: chão da floresta (o gramado vem por cima)
bio_tex[7] = 2            # fundo do mar: areia da lagoa
memb = {}
for k in range(8):
    mk = (b2 == k)
    if mk.any():
        memb[k] = nd.gaussian_filter(mk.astype(np.float32), 3.2) + ruido2(40 + k, 5, 0.12) * nd.gaussian_filter(mk.astype(np.float32), 6.0)
tot = np.maximum(sum(np.clip(m, 0, None) for m in memb.values()), 1e-4)
for k in memb:
    memb[k] = np.clip(memb[k], 0, None) / tot
PT = np.zeros((NT,) + H2.shape, np.float32)
for k, m in memb.items():
    PT[idx(bio_tex[k], 0)] += m
def camada(forca, tex_por_bioma):
    """Põe uma camada por cima: tira 'forca' do que havia e dá para a textura da camada."""
    global PT
    PT *= (1.0 - forca)[None]
    for k, m in memb.items():
        t = tex_por_bioma(k)
        if t is not None:
            PT[t] += forca * m
cap = (t2 == ch('"'))
camada(np.clip(suave(cap, 2.2, 51, 0.2, 7.0) * 1.3, 0, 1), lambda k: idx(bio_tex[k], 2) if k not in (7,) else None)
if False and (b2 == 2).any():  # (paleta: o chão do Vale já é a palha dourada)
    camada(np.clip(suave((b2 == 2) & (t2 == ch('.')), 3.0, 52, 0.2, 8.0) * 0.85, 0, 1), lambda k: idx(1, 2) if k == 2 else None)
cid = (b2 == 0)
camada(np.clip(suave(cid, 1.5, 53), 0, 1) * 0.9, lambda k: idx(0, 0) if k == 0 else None)
areia = ((dm2 < 3.2) | margem2) & (b2 != 4) & (b2 != 5) & (b2 != 7)
camada(np.clip(suave(areia, 2.0, 54) * 1.2, 0, 1), lambda k: idx(2, 0) if k != 7 else None)
trilha = (dr2 < 1.4) | (nd.zoom(nd.binary_dilation(rampas).astype(np.float32), 2, order=0) > 0.5) & (b2 != 0)
camada(np.clip(suave(trilha, 0.9, 55, 0.25) * 1.5, 0, 1), lambda k: idx(0, 1) if k == 0 else idx(bio_tex[k], 1))
neve = sstep(4.2, 5.4, H2) * (memb.get(4, 0) > 0.3)
camada(np.clip(neve + ruido2(56, 3, 0.15) * (neve > 0.05), 0, 1), lambda k: idx(3, 0) if k == 4 else None)
lava_topo = sstep(5.5, 6.5, H2) * (memb.get(5, 0) > 0.3)
camada(lava_topo, lambda k: idx(4, 3) if k == 5 else None)
ingreme = sstep(0.5, 1.05, incl) * (1 - np.clip(suave(trilha, 0.9, 55) * 1.5, 0, 1))
camada(ingreme, lambda k: idx(bio_tex[k], 4) if k != 7 else None)
# as 2 maiores
ordem = np.argsort(-PT, axis=0)
base = ordem[0].astype(np.uint8)
over = ordem[1].astype(np.uint8)
p1 = np.take_along_axis(PT, ordem[0:1], 0)[0]
p2 = np.take_along_axis(PT, ordem[1:2], 0)[0]
mix = (255 * np.clip(p2 / np.maximum(p1 + p2, 1e-5), 0, 0.5)).astype(np.uint8)
cor = np.full(H2.shape + (3,), 255, np.uint8)
# leve escurecimento nas encostas fundas e brilho nos topos
sh = np.clip(1.0 + 0.04 * (H2 - 1.5), 0.85, 1.12)
ao = np.clip(nd.gaussian_filter(H2, 4) - H2, 0, 1.5)  # fundo de vale / pé de encosta
sh = sh * (1.0 - 0.12 * ao)
cor = np.clip(cor * sh[..., None], 0, 255).astype(np.uint8)

os.makedirs(os.path.join(out, "fonte"), exist_ok=True)
H2.astype(np.float32).tofile(os.path.join(out, "fonte", "altura_512.f32"))
np.stack([base, over, mix], -1).astype(np.uint8).tofile(os.path.join(out, "fonte", "textura_512.u8"))
cor.tofile(os.path.join(out, "fonte", "cor_512.u8"))
# pontes: uma por bloco, tabuleiro na altura do chão firme vizinho (x, y, nível da água, altura do tabuleiro)
pontes_saida = []; vistos = set()
for X, Y, lv in pontes:
    if (X, Y) in vistos: continue
    vistos.add((X, Y))
    viz_h = [h[Y + dy, X + dx] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
             if 0 <= X + dx < W and 0 <= Y + dy < W and np.isnan(nivel[Y + dy, X + dx]) and land[Y + dy, X + dx]]
    deck = max(max(viz_h) if viz_h else lv + 0.45, lv + 0.35)
    pontes_saida.append([int(X), int(Y), round(float(lv), 3), round(float(deck), 3)])
agua_cel = []
ys, xs = np.nonzero(agua)
for y, x in zip(ys, xs):
    agua_cel.append([int(x), int(y), round(float(nivel[y, x]), 3), int(tipo_agua[y, x])])
rel = {
    "_nota": "Gerado por tools/gerar_relevo.py. Alturas em blocos (1 bloco = 64 px). nivel_mar = 0.",
    "W": W, "nivel_mar": 0.0, "declive_max": P["declive_max"],
    "alturas": base64.b64encode(h.astype(np.float32).tobytes()).decode(),
    "terreno": base64.b64encode(novo.tobytes()).decode(),
    "agua": agua_cel, "cachoeiras": cachoeiras, "pontes": pontes_saida, "passagens": passagens,
    "vulcao": [float(cv[0]), float(cv[1])],
}
json.dump(rel, open(os.path.join(out, "relevo.json"), "w"))
print("cachoeiras", len(cachoeiras), "pontes", len(pontes_saida), "passagens", len(passagens), "agua", len(agua_cel))
print("altura min %.2f max %.2f" % (h.min(), h.max()))
# prévia
from PIL import Image
pv = np.clip((H2 + 2) / 12, 0, 1)
img = np.stack([pv * 255] * 3, -1)
img[np.repeat(np.repeat(agua, 2, 0), 2, 1)] = [40, 110, 220]
img[np.repeat(np.repeat(lava0 & agua, 2, 0), 2, 1)] = [255, 90, 0]
img[b2 == 7] = [20, 50, 130]
img[road2] = [240, 210, 150]
img[np.repeat(np.repeat(novo == ch('#'), 2, 0), 2, 1)] *= 0.55
img[np.repeat(np.repeat(novo == ch('T'), 2, 0), 2, 1)] = [20, 90, 30]
for c in cachoeiras:
    x, y = c["de"]; img[y * 2 - 3:y * 2 + 4, x * 2 - 3:x * 2 + 4] = [255, 0, 255]
Image.fromarray(img.astype(np.uint8)).save(os.path.join(out, "fonte", "previa.png"))
