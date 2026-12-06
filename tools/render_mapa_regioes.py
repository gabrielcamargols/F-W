"""Ilustração do Mapa das Regiões (lab) a partir de data/mapa_desenho.png → assets/mapa_regioes.png (1280×720)
e posições das etiquetas em data/mapa_desenho.json ("etiquetas"). uso: python3 tools/render_mapa_regioes.py"""
import json, os
import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage as nd

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
g = np.array(Image.open(os.path.join(RAIZ, "data", "mapa_desenho.png")))
pal = json.load(open(os.path.join(RAIZ, "data", "paleta_biomas.json")))["texturas"]
hexc = lambda h: np.array([int(h.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)], np.float32)
COR = {0: np.array([240, 238, 230], np.float32), 1: np.array([109, 181, 73], np.float32), 2: np.array([231, 193, 82], np.float32),
       3: np.array([118, 166, 108], np.float32), 4: np.array([181, 217, 251], np.float32), 5: np.array([236, 100, 60], np.float32),
       6: np.array([200, 142, 96], np.float32), 7: np.array([73, 133, 203], np.float32), 8: np.array([60, 120, 200], np.float32),
       9: np.array([231, 220, 174], np.float32), 10: np.array([76, 75, 73], np.float32)}   # cores do desenho do Gah
# recorte do desenho (o resto é mar) e escala para 1080×720, centrado em 1280×720
x0, y0, x1, y1 = 8, 48, 248, 208
sub = g[y0:y1, x0:x1]
S = 4.5
Hh, Ww = int(sub.shape[0] * S), int(sub.shape[1] * S)
# classe suave: borra cada máscara e pega a maior (bordas arredondadas)
yy, xx = np.mgrid[0:Hh, 0:Ww].astype(np.float32) / S - 0.5
best = np.full((Hh, Ww), -1.0); cls = np.zeros((Hh, Ww), np.int16)
for k in range(11):
    m = nd.gaussian_filter((sub == k).astype(np.float32), 0.9)
    up = nd.map_coordinates(m, [yy, xx], order=1, mode='nearest')
    sel = up > best
    best = np.where(sel, up, best); cls = np.where(sel, k, cls)
img = np.zeros((Hh, Ww, 3), np.float32)
for k, c in COR.items():
    img[cls == k] = c
rng = np.random.default_rng(3)
ruido = nd.gaussian_filter(rng.standard_normal((Hh, Ww)), 6) * 40
terra = (cls != 7) & (cls != 8)
img += (ruido * terra)[..., None] * 0.35
# sombra suave da costa e contorno escuro nas divisas
borda = np.zeros((Hh, Ww), bool)
for dy, dx in ((1, 0), (0, 1)):
    borda |= (cls != np.roll(np.roll(cls, dy, 0), dx, 1))
borda = nd.binary_dilation(borda, iterations=1)
img[borda] = img[borda] * 0.35 + np.array([40, 30, 25]) * 0.65
agua = ~terra
onda = (np.sin(xx * 1.3 + np.sin(yy * 0.4) * 2) > 0.97) & agua & (nd.distance_transform_edt(agua) > 6)
img[onda] = img[onda] * 0.7 + 255 * 0.3
out = np.zeros((720, 1280, 3), np.float32) + COR[7]
oy, ox = (720 - Hh) // 2, (1280 - Ww) // 2
out[oy:oy + Hh, ox:ox + Ww] = img
Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)).save(os.path.join(RAIZ, "assets", "mapa_regioes.png"))
# etiquetas: miolo da maior mancha de cada bioma
nomes = {1: "floresta", 2: "vale", 3: "lagoa", 4: "penhascos", 5: "caldeira", 6: "canion"}
pj = os.path.join(RAIZ, "data", "mapa_desenho.json")
pts = json.load(open(pj))
et = {}
for k, n in nomes.items():
    lab, nn = nd.label(g == k)
    if nn == 0: continue
    maior = 1 + np.argmax(nd.sum(np.ones_like(lab), lab, range(1, nn + 1)))
    dt = nd.distance_transform_edt(lab == maior)
    ty, tx = np.unravel_index(np.argmax(dt), dt.shape)   # ponto mais "dentro"
    et[n] = [round(ox + (tx - x0 + 0.5) * S), round(oy + (ty - y0 + 0.5) * S)]
pts["etiquetas"] = et
json.dump(pts, open(pj, "w"), ensure_ascii=False, indent=1)
print("ok", et)
