"""Texturas do chão em estilo cartoon, 100% procedurais e repetíveis (sem emenda).

Referência: chão de jogo cartoon — cor chapada, manchas grandes de outro tom com borda nítida
e levemente recortada, tufinhos de capim desenhados, trilha de lajotas arredondadas com rejunte.
Saída: terreno3d/texturas/<bioma>_<linha>.png (RGBA, altura no alfa para a mistura do Terrain3D).
Linhas: 0 chão, 1 trilha, 2 capim, 3 topo (lava na caldeira), 4 paredão. A 5 (água) não é tocada.
Cores-base: data/paleta_biomas.json → texturas. uso: python3 tools/gerar_texturas_cartoon.py
"""
import json
import os

import numpy as np
from PIL import Image
from scipy import ndimage as nd
from scipy.spatial import cKDTree

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
N = 512
BIOMAS = ["floresta", "vale", "lagoa", "penhascos", "caldeira", "canion"]
LUM = np.array([0.3, 0.59, 0.11], np.float32)


# ---------------- utilidades ----------------
def hexrgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.float32)


def tom(c, f):
    """f > 0 clareia (para o amarelo-quente), f < 0 escurece (para o azul-frio): sombra cartoon."""
    c = np.asarray(c, np.float32)
    if f >= 0:
        alvo = np.array([255, 250, 215], np.float32)
        return c + (alvo - c) * f
    alvo = c * np.array([0.55, 0.62, 0.78], np.float32)
    return c + (alvo - c) * (-f)


def ruido(rng, sigma, n=N):
    """Ruído suave repetível (o filtro dá a volta nas bordas)."""
    r = nd.gaussian_filter(rng.standard_normal((n, n)).astype(np.float32), sigma, mode="wrap")
    return (r - r.mean()) / (r.std() + 1e-6)


def manchas(rng, sigma, limiar, recorte=0.35):
    """Máscara de manchas grandes com borda nítida e levemente ondulada (recortada)."""
    m = ruido(rng, sigma) + ruido(rng, sigma / 4.5) * recorte
    return m > limiar


def nuvens(rng, n, r_min, r_max, bolhas=(7, 14)):
    """Manchas em forma de nuvem (união de círculos): borda arredondada e 'gomada' como na referência."""
    m = np.zeros((N, N), bool)
    for _ in range(n):
        c = rng.random(2) * N
        for _ in range(int(rng.integers(*bolhas))):
            r = rng.uniform(r_min, r_max)
            p = c + rng.normal(0, r_max * 0.6, 2)
            R = int(np.ceil(r))
            yy, xx = np.mgrid[-R:R + 1, -R:R + 1]
            disco = yy * yy + xx * xx <= r * r
            ys = (np.arange(-R, R + 1) + int(p[0])) % N
            xs = (np.arange(-R, R + 1) + int(p[1])) % N
            m[np.ix_(ys, xs)] |= disco
    return m


def aa(mask):
    """Anti-serrilhado de 1 px na borda de uma máscara binária."""
    return nd.gaussian_filter(mask.astype(np.float32), 0.7, mode="wrap")


def pintar(img, mask, cor):
    a = aa(mask)[..., None] if mask.dtype == bool else mask[..., None]
    return img * (1 - a) + np.asarray(cor, np.float32) * a


def carimbo(img, alt, mask_fn, pontos, rng):
    """Desenha formas pequenas (tufo, pedrinha) em pontos, dando a volta nas bordas."""
    for (y, x) in pontos:
        forma, cor, h = mask_fn(rng)
        th, tw = forma.shape
        ys = (np.arange(th) + int(y) - th // 2) % N
        xs = (np.arange(tw) + int(x) - tw // 2) % N
        a = forma[..., None]
        bloco = img[np.ix_(ys, xs)]
        img[np.ix_(ys, xs)] = bloco * (1 - a) + cor * a
        alt[np.ix_(ys, xs)] = np.maximum(alt[np.ix_(ys, xs)], forma * h)


def pontos_espalhados(rng, n, dist_min):
    """Poisson-disk simples em toro."""
    pts = []
    tent = 0
    while len(pts) < n and tent < n * 60:
        tent += 1
        p = rng.random(2) * N
        ok = True
        for q in pts:
            d = np.abs(p - q)
            d = np.minimum(d, N - d)
            if d[0] * d[0] + d[1] * d[1] < dist_min * dist_min:
                ok = False
                break
        if ok:
            pts.append(p)
    return pts


# ---------------- formas ----------------
def forma_tufo(cor, escuro):
    """Tufo de capim de 3–5 folhas (como na referência): folhas em V, contorno escuro."""
    def f(rng):
        s = int(rng.integers(34, 46))
        yy, xx = np.mgrid[0:s, 0:s].astype(np.float32)
        base = np.array([s * 0.82, s * 0.5])
        m = np.zeros((s, s), np.float32)
        nf = int(rng.integers(3, 6))
        for k in range(nf):
            ang = np.pi / 2 + (k - (nf - 1) / 2) * 0.42 + rng.normal(0, 0.08)
            comp = s * rng.uniform(0.45, 0.68) * (1.0 - 0.25 * abs(k - (nf - 1) / 2) / max(1, nf / 2))
            ponta = base - np.array([np.sin(ang), -np.cos(ang)]) * comp
            # folha = triângulo fino da base à ponta
            d = ponta - base
            L = np.hypot(*d)
            u = ((yy - base[0]) * d[0] + (xx - base[1]) * d[1]) / (L * L)
            px = base[0] + np.clip(u, 0, 1)[..., None] * 0  # só para forma
            perp = np.abs((yy - base[0]) * d[1] - (xx - base[1]) * d[0]) / L
            larg = (1 - np.clip(u, 0, 1)) * s * 0.085 + 0.6
            folha = (u >= 0) & (u <= 1) & (perp < larg)
            m = np.maximum(m, folha.astype(np.float32))
        m = nd.gaussian_filter(m, 0.55)
        return np.clip(m * 1.6, 0, 1), cor * (0.92 + 0.1 * rng.random()), 0.85
    return f


def forma_pedrinha(cor):
    def f(rng):
        s = int(rng.integers(9, 17))
        yy, xx = np.mgrid[0:s, 0:s].astype(np.float32)
        c = (s - 1) / 2
        r = np.hypot((yy - c) / (s * rng.uniform(0.32, 0.42)), (xx - c) / (s * rng.uniform(0.4, 0.5)))
        m = np.clip((1.0 - r) * 3.0, 0, 1)
        return m, tom(cor, rng.uniform(-0.15, 0.15)), 0.7
    return f


# ---------------- tipos de chão ----------------
def chao(rng, base, estilo, densidade=1.0):
    img = np.zeros((N, N, 3), np.float32) + base
    alt = np.full((N, N), 0.35, np.float32)
    # manchas grandes mais claras e mais escuras (chapadas, borda nítida)
    claro = nuvens(rng, 5, 16, 42)
    escuro = nuvens(rng, 4, 14, 34) & ~nd.binary_dilation(claro, iterations=6)
    img = pintar(img, escuro, tom(base, -0.16))
    img = pintar(img, claro, tom(base, 0.13))
    alt += aa(claro) * 0.15 - aa(escuro) * 0.1
    # manchinhas pequenas, poucas
    img = pintar(img, nuvens(rng, 10, 4, 9, (2, 4)) & ~claro, tom(base, 0.07))
    if estilo == "capim":
        n = int(9 * densidade)
        carimbo(img, alt, forma_tufo(tom(base, -0.3), None), pontos_espalhados(rng, n, 120 / np.sqrt(densidade)), rng)
    elif estilo == "terra":
        # pedrinhas e rachaduras curtas
        carimbo(img, alt, forma_pedrinha(tom(base, -0.2)), pontos_espalhados(rng, int(30 * densidade), 40), rng)
        img = rachaduras(rng, img, alt, tom(base, -0.35), 7)
    elif estilo == "areia":
        # ondinhas de vento + pontinhos
        y = np.arange(N, dtype=np.float32)[:, None]
        x = np.arange(N, dtype=np.float32)[None, :]
        onda = np.sin((y * 2 * np.pi / N) * 9 + np.sin(x * 2 * np.pi / N * 2) * 1.6 + ruido(rng, 40) * 0.6)
        img = pintar(img, onda > 0.92, tom(base, -0.12))
        carimbo(img, alt, forma_pedrinha(tom(base, -0.25)), pontos_espalhados(rng, int(40 * densidade), 30), rng)
    elif estilo == "neve":
        brilho = rng.random((N, N)) > 0.9993
        brilho = nd.binary_dilation(brilho, iterations=1)
        img = pintar(img, brilho, np.array([255, 255, 255], np.float32))
    elif estilo == "basalto":
        img = rachaduras(rng, img, alt, tom(base, -0.45), 12, longas=True)
        carimbo(img, alt, forma_pedrinha(tom(base, 0.12)), pontos_espalhados(rng, int(24 * densidade), 46), rng)
    return img, alt


def rachaduras(rng, img, alt, cor, n, longas=False):
    for _ in range(n):
        p = rng.random(2) * N
        ang = rng.random() * np.pi * 2
        passos = int(rng.integers(30, 90 if longas else 50))
        m = np.zeros((N, N), bool)
        for _ in range(passos):
            ang += rng.normal(0, 0.35)
            p = (p + np.array([np.sin(ang), np.cos(ang)]) * 1.0) % N
            m[int(p[0]), int(p[1])] = True
        m = nd.binary_dilation(m, iterations=1)
        img = pintar(img, m, cor)
        alt[m] = 0.05
    return img


def trilha(rng, base, borda):
    """Lajotas arredondadas (Voronoi em toro) com rejunte, tom por pedra e luz na borda de cima."""
    nc = 30
    pts = np.array(pontos_espalhados(rng, nc, N / 7.2))
    viz = np.concatenate([pts + np.array([dy, dx]) * N for dy in (-1, 0, 1) for dx in (-1, 0, 1)])
    arv = cKDTree(viz)
    yy, xx = np.mgrid[0:N, 0:N]
    q = np.stack([yy.ravel(), xx.ravel()], 1).astype(np.float32)
    d, i = arv.query(q, k=2)
    d1 = d[:, 0].reshape(N, N)
    d2 = d[:, 1].reshape(N, N)
    cel = (i[:, 0] % nc).reshape(N, N)
    borda_d = (d2 - d1) / 2.0                      # distância até a junta
    # cantos arredondados: suaviza a distância e corta
    bd = nd.gaussian_filter(borda_d, 4.5, mode="wrap")
    pedra = bd > 4.5
    img = np.zeros((N, N, 3), np.float32) + borda    # rejunte
    tons = rng.uniform(-0.09, 0.09, nc)
    corp = np.array([tom(base, t) for t in tons], np.float32)[cel]
    a = aa(pedra)[..., None]
    img = img * (1 - a) + corp * a
    # luz na borda de cima, sombra na de baixo (relevo cartoon)
    sob = nd.shift(pedra.astype(np.float32), (3, 0), order=0, mode="wrap")
    luz = pedra & (sob < 0.5)
    som = pedra & (nd.shift(pedra.astype(np.float32), (-3, 0), order=0, mode="wrap") < 0.5)
    img = pintar(img, luz, tom(base, 0.18))
    img = pintar(img, som & ~luz, tom(base, -0.14))
    # manchinha clara dentro de algumas pedras
    img = pintar(img, pedra & manchas(rng, 6, 1.4, 0.2), tom(base, 0.08))
    alt = np.where(pedra, 0.55 + np.clip(bd / 30.0, 0, 0.3), 0.12).astype(np.float32)
    return img, nd.gaussian_filter(alt, 1.0, mode="wrap")


def paredao(rng, base):
    """Paredão em faixas horizontais (estratos) chapadas, com linha escura entre elas."""
    img = np.zeros((N, N, 3), np.float32) + base
    y = np.arange(N, dtype=np.float32)[:, None] + ruido(rng, 22) * 9 + ruido(rng, 5) * 1.5
    nf = 8
    faixa = np.floor(y / (N / nf)) % nf
    tons = np.array([0.0, -0.1, 0.06, -0.16, 0.1, -0.05, 0.03, -0.12])
    for k in range(nf):
        img = pintar(img, faixa == k, tom(base, tons[k]))
    frac = (y / (N / nf)) % 1.0
    linha = frac < 0.06
    img = pintar(img, linha, tom(base, -0.38))
    luz = (frac > 0.06) & (frac < 0.13)
    img = pintar(img, luz, tom(base, 0.16))
    # fendas verticais curtas
    for _ in range(14):
        x0 = rng.integers(N)
        y0 = rng.integers(N)
        h = rng.integers(14, 40)
        m = np.zeros((N, N), bool)
        xs = (x0 + np.cumsum(rng.integers(-1, 2, h))) % N
        m[(y0 + np.arange(h)) % N, xs] = True
        img = pintar(img, nd.binary_dilation(m), tom(base, -0.3))
    alt = (0.4 + 0.3 * (1 - frac)).astype(np.float32)
    alt = np.broadcast_to(alt, (N, N)).copy() if alt.shape != (N, N) else alt
    return img, alt


def lava(rng, base):
    img = np.zeros((N, N, 3), np.float32) + tom(base, -0.2)
    m = ruido(rng, 20) + ruido(rng, 6) * 0.4
    img = pintar(img, m > -0.2, base)
    img = pintar(img, m > 0.6, tom(base, 0.35))
    img = pintar(img, m > 1.3, np.array([255, 236, 150], np.float32))
    crosta = manchas(rng, 14, 1.0)
    img = pintar(img, crosta, np.array([60, 40, 50], np.float32))
    return img, (0.3 + np.clip(m, -1, 2) * 0.15).astype(np.float32)


# ---------------- por bioma ----------------
ESTILO = {
    "floresta": ("capim", "capim"),
    "vale": ("capim", "capim"),
    "lagoa": ("areia", "capim"),
    "penhascos": ("neve", "neve"),
    "caldeira": ("basalto", "basalto"),
    "canion": ("terra", "capim"),
}


def main():
    pal = json.load(open(os.path.join(RAIZ, "data", "paleta_biomas.json")))["texturas"]
    out = os.path.join(RAIZ, "terreno3d", "texturas")
    for bi, b in enumerate(BIOMAS):
        pb = pal[b]
        cor = {r: hexrgb(pb[str(r)]) for r in range(5)}
        if b == "canion":
            # briefing HUD/Cânion: trilha menos brilhante (puxa para o chão do bioma), sem perder a cor
            cor[1] = tom(cor[1] * 0.6 + cor[0] * 0.4, -0.1)
        e0, e2 = ESTILO[b]
        for row in range(5):
            rng = np.random.default_rng(1000 + bi * 10 + row)
            if row == 0:
                img, alt = chao(rng, cor[0], e0)
            elif row == 1:
                img, alt = trilha(rng, cor[1], tom(cor[1], -0.3))
            elif row == 2:
                img, alt = chao(rng, cor[2], e2, densidade=1.8 if e2 == "capim" else 1.0)
            elif row == 3:
                img, alt = lava(rng, cor[3]) if b == "caldeira" else chao(rng, cor[3], e0, densidade=0.7)
            else:
                img, alt = paredao(rng, cor[4])
            alt = (alt - alt.min()) / max(1e-5, alt.max() - alt.min())
            rgba = np.dstack([np.clip(img, 0, 255), 60 + alt * 170]).astype(np.uint8)
            Image.fromarray(rgba, "RGBA").save(os.path.join(out, "%s_%d.png" % (b, row)))
        print("ok", b)


if __name__ == "__main__":
    main()
