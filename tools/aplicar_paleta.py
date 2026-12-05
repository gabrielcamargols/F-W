"""Leva capim, pedras, cristais e arbustos de cada bioma às cores da paleta (data/paleta_biomas.json → sprites).

Mantém tamanho, alfa, contornos e sombreado: só o matiz vai para o do alvo e a saturação/brilho médios
são escalados até o alvo. Rodar de novo dá o mesmo resultado (é idempotente).
uso: python3 tools/aplicar_paleta.py
"""
import colorsys, glob, json, os
import numpy as np
from PIL import Image

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
pal = json.load(open(os.path.join(RAIZ, "data", "paleta_biomas.json")))["sprites"]


def rgb2hsv(a):
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mx = a.max(-1); mn = a.min(-1); d = mx - mn
    h = np.zeros_like(mx)
    m = d > 1e-6
    rc = np.where(m, (mx - r) / np.where(m, d, 1), 0); gc = np.where(m, (mx - g) / np.where(m, d, 1), 0); bc = np.where(m, (mx - b) / np.where(m, d, 1), 0)
    h = np.where(r == mx, bc - gc, np.where(g == mx, 2.0 + rc - bc, 4.0 + gc - rc))
    h = (h / 6.0) % 1.0
    h = np.where(m, h, 0)
    s = np.where(mx > 1e-6, d / np.where(mx > 1e-6, mx, 1), 0)
    return h, s, mx


def hsv2rgb(h, s, v):
    i = np.floor(h * 6).astype(int) % 6
    f = h * 6 - np.floor(h * 6)
    p = v * (1 - s); q = v * (1 - s * f); t = v * (1 - s * (1 - f))
    out = np.zeros(h.shape + (3,))
    for k, (r, g, b) in enumerate([(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)]):
        m = i == k
        out[m, 0] = r[m]; out[m, 1] = g[m]; out[m, 2] = b[m]
    return out


for nome, alvo in pal.items():
    th, ts, tv = colorsys.rgb_to_hsv(*[int(alvo[i:i + 2], 16) / 255 for i in (1, 3, 5)])
    for arq in sorted(glob.glob(os.path.join(RAIZ, "assets", "mundo", nome + "*.png"))):
        base = os.path.basename(arq)[:-4]
        if base != nome and not base[len(nome):].lstrip("_").isdigit():
            continue
        im = Image.open(arq).convert("RGBA")
        a = np.array(im).astype(np.float64) / 255.0
        op = a[..., 3] > 0.5
        if op.sum() == 0:
            continue
        h, s, v = rgb2hsv(a[..., :3])
        # pixels "de cor" (não os contornos escuros nem brilhos brancos)
        cor = op & (s > 0.18) & (v > 0.2)
        if cor.sum() < 10:
            continue
        # média circular do matiz
        ang = h[cor] * 2 * np.pi
        mh = (np.arctan2(np.sin(ang).mean(), np.cos(ang).mean()) / (2 * np.pi)) % 1.0
        ms, mv = s[cor].mean(), v[cor].mean()
        dh = ((h - mh + 0.5) % 1.0) - 0.5
        nh = (th + dh * 0.5) % 1.0                    # mantém metade da variação de matiz
        ns = np.clip(s * (ts / max(ms, 1e-3)), 0, 1)
        nv = np.clip(v * (tv / max(mv, 1e-3)), 0, 1)
        w = np.clip((s - 0.08) / 0.15, 0, 1)[..., None] * (a[..., 3:4] > 0)   # contornos e cinzas mudam pouco
        rgb = hsv2rgb(nh, ns, nv)
        a[..., :3] = a[..., :3] * (1 - w) + rgb * w
        Image.fromarray(np.clip(a * 255, 0, 255).round().astype(np.uint8), "RGBA").save(arq)
        print("ok", base)
