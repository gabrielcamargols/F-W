"""Ícones do jogo (Drive/Icones): tira o fundo branco/xadrez falso, recorta e salva em assets/icones/.
uso: python3 tools/prep_icones.py <pasta_com_os_png>"""
import os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd

NOMES = {"boss": "chefe", "miniboss": "minichefe", "final_boss": "chefe_final", "habilidade_especial": "especial",
         "mapa": "mapa", "explorador": "explorador", "missoes": "missoes", "xp": "xp", "vinculo": "vinculo"}
src = sys.argv[1]
out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "icones")
for k, nome in NOMES.items():
    im = np.array(Image.open(os.path.join(src, k + ".png")).convert("RGBA")).astype(np.float32)
    rgb = im[..., :3]
    mx, mn = rgb.max(-1), rgb.min(-1)
    fundo_cor = (mn > 175) & (mx - mn < 30)          # branco ou cinza do xadrez
    lab, _ = nd.label(fundo_cor)
    borda = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    fundo = np.isin(lab, list(borda))
    fundo = nd.binary_closing(fundo, iterations=1)
    a = (~fundo).astype(np.float32)
    a = nd.binary_opening(a > 0.5, iterations=2).astype(np.float32)
    a = nd.gaussian_filter(a, 0.8)
    im[..., 3] = np.clip(a * 255 * 1.2, 0, 255) * (im[..., 3] / 255)
    ys, xs = np.where(im[..., 3] > 20)
    y0, y1, x0, x1 = ys.min(), ys.max(), xs.min(), xs.max()
    c = im[y0:y1 + 1, x0:x1 + 1]
    h, w = c.shape[:2]
    s = max(h, w) + 8
    q = np.zeros((s, s, 4), np.float32)
    q[(s - h) // 2:(s - h) // 2 + h, (s - w) // 2:(s - w) // 2 + w] = c
    Image.fromarray(q.astype(np.uint8), "RGBA").resize((256, 256), Image.LANCZOS).save(os.path.join(out, nome + ".png"))
    print("ok", nome, (w, h))
