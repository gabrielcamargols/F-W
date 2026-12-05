"""Texturas do relevo sem emendas (terreno3d/texturas/<bioma>_<linha>.png, 256 px, altura no alfa).

As grades 2D (assets/mundo/grade_<bioma>.png: 4 variações × 6 linhas de 64 px) têm bordas que,
repetidas lado a lado, desenham um quadriculado no chão. Aqui cada textura é "pintada" com muitos
recortes do miolo dessas peças, girados/espelhados e com bordas bem suaves, sobre a cor média —
e já sai repetível (as peças dão a volta nas bordas). uso: python3 tools/gerar_texturas_relevo.py
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as nd

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIOMAS = ["floresta", "vale", "lagoa", "penhascos", "caldeira", "canion"]
N = 256          # tamanho final
P = 40           # miolo usado de cada peça (64 px, sem a borda)
rng = np.random.default_rng(7)


def mascara(tam):
    y, x = np.mgrid[0:tam, 0:tam].astype(np.float32)
    r = np.hypot(x - (tam - 1) / 2, y - (tam - 1) / 2) / (tam / 2)
    return np.clip(1.0 - r, 0, 1) ** 1.5


def pintar(pecas):
    media = np.mean([p.reshape(-1, 3).mean(0) for p in pecas], axis=0)
    acc = np.zeros((N, N, 3), np.float32)
    pes = np.zeros((N, N), np.float32)
    tam = P
    m = mascara(tam)
    for _ in range(560):
        p = pecas[rng.integers(len(pecas))]
        o = rng.integers(8, 64 - P - 8 + 1, 2)
        c = p[o[0]:o[0] + P, o[1]:o[1] + P].astype(np.float32)
        # contornos pretos soltos (traço de desenho) viram a cor em volta
        escuro = (c @ np.array([0.3, 0.59, 0.11])) < 0.45 * c.reshape(-1, 3).mean(0).mean()
        if escuro.any():
            viz = np.stack([nd.median_filter(c[..., k], 7) for k in range(3)], -1)
            c[escuro] = viz[escuro]
        # brilho de cada recorte puxado para a média (sem manchas claras/escuras)
        c = c - c.reshape(-1, 3).mean(0) + media
        c = np.rot90(c, rng.integers(4))
        if rng.random() < 0.5:
            c = c[:, ::-1]
        y0, x0 = rng.integers(0, N, 2)
        ys = (np.arange(tam) + y0) % N
        xs = (np.arange(tam) + x0) % N
        w = (m * (0.6 + 0.4 * rng.random())) ** 3  # um recorte domina, borda curta e suave
        acc[np.ix_(ys, xs)] += c * w[..., None]
        pes[np.ix_(ys, xs)] += w
    eps = 2e-3  # onde quase nenhum recorte chega, vai suavemente para a cor média (sem buracos)
    img = (acc + media[None, None] * eps) / (pes + eps)[..., None]
    return np.clip(img, 0, 255)


def hexrgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.float32)


def recolorir(img, alvo, contraste):
    """Leva a cor média ao alvo da paleta e mantém a variação (o claro é comprimido para não estourar)."""
    m = img.reshape(-1, 3).mean(0)
    dev = (img - m) * contraste
    lum_alvo = alvo @ np.array([0.3, 0.59, 0.11])
    if lum_alvo > 200:  # neve/areia clara: detalhe vai para o lado da sombra
        dev = np.where(dev > 0, dev * 0.35, dev * 1.9)
    return np.clip(alvo + dev, 0, 255)


def main():
    import json
    pal = json.load(open(os.path.join(RAIZ, "data", "paleta_biomas.json")))["texturas"]
    out = os.path.join(RAIZ, "terreno3d", "texturas")
    for b in BIOMAS:
        g = np.array(Image.open(os.path.join(RAIZ, "assets", "mundo", "grade_%s.png" % b)).convert("RGB"))
        for row in range(6):
            pecas = [g[row * 64:(row + 1) * 64, v * 64:(v + 1) * 64] for v in range(4)]
            if row == 4:   # paredão: as faixas de rocha são horizontais, sem girar
                img = np.tile(np.concatenate(pecas, 1), (4, 1, 1))
                img = np.array(Image.fromarray(img.astype(np.uint8)).resize((N, N), Image.BICUBIC), np.float32)
            else:
                img = pintar(pecas)
            pb = pal.get(b, {})
            if str(row) in pb:
                img = recolorir(img, hexrgb(pb[str(row)]), float(pb.get("contraste", 0.85)))
            lum = img @ np.array([0.3, 0.59, 0.11])
            alt = nd.gaussian_filter(lum, 1.2)
            alt = (alt - alt.min()) / max(1e-5, alt.max() - alt.min())
            rgba = np.dstack([img, 70 + alt * 150]).astype(np.uint8)
            Image.fromarray(rgba, "RGBA").save(os.path.join(out, "%s_%d.png" % (b, row)))
        print("ok", b)


main()
