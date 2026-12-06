"""Desenho do mapa (tools/desenho/mapa_desenho_gah.jpg) → grade de blocos do mundo.

Saída:
  data/mapa_desenho.png  — 256×256, cada pixel = uma classe (canal R = índice da classe)
  data/mapa_desenho.json — pontos marcados no desenho (cais do porto, cais das ilhas, cachoeira)
Classes: 0 cidade, 1 floresta, 2 vale, 3 lagoa (capim), 4 penhascos, 5 caldeira, 6 canion,
         7 mar, 8 rio/lago (água dentro da terra), 9 areia (praia da lagoa), 10 rocha
O desenho é encaixado sem distorcer (proporção 3:2), com mar em volta.
uso: python3 tools/mapa_do_desenho.py
"""
import json
import os

import numpy as np
from PIL import Image
from scipy import ndimage as nd

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(RAIZ, "tools", "desenho", "mapa_desenho_gah.jpg")
TELA = (219, 147, 2089, 1393)          # área da tela de desenho no print (x0, y0, x1, y1)
W = 256
LARG = 240                              # largura do desenho no mapa (blocos)

CORES = {   # cor de referência → classe
    1: (109, 181, 73),     # floresta (verde)
    4: (181, 217, 251),    # penhascos (azul claro)
    5: (236, 100, 60),     # caldeira (vermelho)
    2: (231, 193, 82),     # vale (amarelo)
    6: (200, 142, 96),     # cânion (marrom)
    0: (255, 255, 255),    # cidade (branco)
    7: (73, 133, 203),     # água
    3: (118, 166, 108),    # lagoa (verde das ilhas)
    9: (231, 220, 174),    # areia
    10: (76, 75, 73),      # rocha
}


def main():
    im = np.array(Image.open(SRC).convert("RGB")).astype(np.float32)
    x0, y0, x1, y1 = TELA
    im = im[y0:y1, x0:x1]
    h, w = im.shape[:2]
    ks = list(CORES.keys())
    ref = np.array([CORES[k] for k in ks], np.float32)
    d = np.linalg.norm(im[:, :, None, :] - ref[None, None], axis=-1)
    cls = np.array(ks)[np.argmin(d, -1)]
    dmin = d.min(-1)
    lum = im @ np.array([0.3, 0.59, 0.11], np.float32)
    # traços pretos (contornos, letras) e borrões: viram a classe vizinha
    ruim = (lum < 60) | (dmin > 60)
    # branco fora da mancha grande da cidade (cachoeira, píer, letras) também é traço
    branco = cls == 0
    lab, n = nd.label(branco & ~ruim)
    if n:
        maior = 1 + np.argmax(nd.sum(np.ones_like(lab), lab, range(1, n + 1)))
        ruim |= branco & (lab != maior)
    # rocha só onde é mancha grande escura (borda cinza de traço e letras não contam)
    lab, n = nd.label(cls == 10)
    if n:
        tam = nd.sum(np.ones_like(lab), lab, range(1, n + 1))
        pequenas = np.isin(lab, 1 + np.where(tam < 900)[0])
        ruim |= pequenas
    cls = np.where(ruim, -1, cls)
    _, ind = nd.distance_transform_edt(cls < 0, return_indices=True)
    cls = cls[ind[0], ind[1]]
    # para a grade: escala sem distorcer + moda por bloco
    esc = LARG / w
    alt = int(round(h * esc))
    ox, oy = (W - LARG) // 2, (W - alt) // 2
    grade = np.full((W, W), 7, np.int16)
    ys = ((np.arange(alt) + 0.5) / esc).astype(int).clip(0, h - 1)
    xs = ((np.arange(LARG) + 0.5) / esc).astype(int).clip(0, w - 1)
    # moda em janela (evita serrilhado): para cada bloco, a classe mais comum numa amostra 5×5
    sub = []
    for dy in (-3, -1, 0, 1, 3):
        for dx in (-3, -1, 0, 1, 3):
            sub.append(cls[(ys[:, None] + dy).clip(0, h - 1), (xs[None, :] + dx).clip(0, w - 1)])
    sub = np.stack(sub, 0)
    cont = np.stack([(sub == k).sum(0) for k in range(11)], 0)
    grade[oy:oy + alt, ox:ox + LARG] = np.argmax(cont, 0)
    # água: mar = ligada à borda por um canal largo; o resto (rios estreitos, lagos) = água de terra
    agua = grade == 7
    larga = nd.binary_opening(agua, structure=np.ones((3, 3)), iterations=2)
    lab, n = nd.label(larga)
    borda = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    mar = np.isin(lab, list(borda))
    mar = nd.binary_dilation(mar, iterations=2) & agua
    grade[agua & ~mar] = 8
    # manchinhas soltas (resto de letra/traço): viram o que está em volta. Rochas no mar ficam.
    for _ in range(2):
        for k in range(11):
            if k in (7, 8):
                continue
            lab, n = nd.label(grade == k)
            for i in range(1, n + 1):
                cel = lab == i
                tam = int(cel.sum())
                anel = nd.binary_dilation(cel, iterations=1) & ~cel
                viz = grade[anel]
                if k == 10:   # rocha: fica se estiver no mar
                    if tam >= 3 and (viz == 7).mean() > 0.5:
                        continue
                elif k == 9:  # areia: só como praia das ilhas
                    if (viz == 3).any() and tam >= 6:
                        continue
                elif tam >= (40 if k == 4 else 14):
                    continue
                viz = viz[viz != k]
                if len(viz):
                    grade[cel] = np.bincount(viz).argmax()
    # areia do canto de cima (borda do print) não é praia de verdade
    Image.fromarray(grade.astype(np.uint8), "L").save(os.path.join(RAIZ, "data", "mapa_desenho.png"))

    def bloco(px, py):
        return [int(round(ox + (px - x0) * esc)), int(round(oy + (py - y0) * esc))]

    pontos = {
        "_nota": "Pontos tirados do desenho do Gah (pixels do print → blocos). Ajuste à vontade.",
        "porto": bloco(1185, 905),           # píer hachurado ao lado da cidade
        "cais_domini": bloco(1645, 1228),    # píer da Ilha Domini
        "cachoeira": bloco(1132, 1200),      # cachoeira na costa do cânion
        "nomes": {"domini": bloco(1560, 1280), "lagoa": bloco(1350, 1080), "ilhota": bloco(1865, 1285)},
    }
    # sem rocha no caminho dos cais e da cachoeira (era o desenho do píer)
    yy, xx = np.mgrid[0:W, 0:W]
    for k in ("porto", "cais_domini", "cachoeira"):
        x, y = pontos[k]
        perto = (np.hypot(xx - x, yy - y) < 5) & (grade == 10)
        grade[perto] = 7
    Image.fromarray(grade.astype(np.uint8), "L").save(os.path.join(RAIZ, "data", "mapa_desenho.png"))
    json.dump(pontos, open(os.path.join(RAIZ, "data", "mapa_desenho.json"), "w"), ensure_ascii=False, indent=1)
    # prévia colorida
    pal = np.array([(235, 235, 235), CORES[1], CORES[2], CORES[3], CORES[4], CORES[5], CORES[6], CORES[7], (40, 90, 200), CORES[9], CORES[10]], np.uint8)
    prev = pal[grade]
    for k in ("porto", "cais_domini", "cachoeira"):
        x, y = pontos[k]
        prev[max(0, y - 1):y + 2, max(0, x - 1):x + 2] = (255, 0, 255)
    Image.fromarray(prev).resize((768, 768), Image.NEAREST).save("/tmp/mapa_desenho_prev.png")
    print("ok", grade.shape, "desenho", LARG, "x", alt, "offset", ox, oy)


main()
