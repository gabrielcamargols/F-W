"""Prepara as folhas de sprites dos Fauns (Drive: FAUN WORLD → Sprite Sheet → Fauns).

uso: python3 tools/prep_sprites_fauns.py <pasta com os PNGs baixados do Drive>

Cada folha é cortada na grade, as sobras soltas (pontinhos) são limpas, todos os quadros de uma folha
ganham a mesma caixa (pés embaixo, corpo centralizado) e cada Faun/forma é reduzido numa escala única,
para os golpes e reações terem o mesmo tamanho da caminhada. Saída:
  assets/fauns/sprites/<faun>_<forma>_<anim>.png  e  data/sprites_fauns.json
Os nomes dos arquivos de origem são os do Drive (veja FOLHAS abaixo).
"""
import json, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd

SRC = sys.argv[1] if len(sys.argv) > 1 else "/tmp/spr"
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(RAIZ, "assets", "fauns", "sprites")
os.makedirs(OUT, exist_ok=True)

# altura (px) do quadro da caminhada depois de reduzir; o resto da folha usa a mesma escala
ALVO = {"padrao": 200, "Adulto": 240, "chefe": 280}

# (arquivo, colunas, linhas, [animações por linha] ou "andar"/"parado" por direção)
DIR = ["S", "SE", "L", "NE", "N", "NO", "O", "SO"]
GOLPES6 = ["basico", "hab_0", "hab_1", "hab_2", "especial", "esquiva"]
GOLPES4 = ["hab_0", "hab_1", "hab_2", "especial"]          # folhas "Habilidades"/"Combate" com 4 linhas
REACOES = ["parado", "alegre", "dano", "derrota"]           # folhas "Reações": 4 linhas
FOLHAS = {
    ("bullmor", "Bebê"): [("bullmor_bebe_caminhada", 6, 8, "andar"),
                          ("bullmor_bebe_ataque", 5, 1, ["basico"]), ("bullmor_bebe_investida", 5, 1, ["hab_0"]),
                          ("bullmor_bebe_chifre", 5, 1, ["hab_1"]), ("bullmor_bebe_firmar", 5, 1, ["hab_2"]),
                          ("bullmor_bebe_cabecada", 5, 1, ["especial"]), ("bullmor_bebe_esquiva", 5, 1, ["esquiva"]),
                          ("bullmor_bebe_reacoes", 5, 4, REACOES)],
    ("bullmor", "Jovem"): [("bullmor_jovem_caminhada", 6, 8, "andar"), ("bullmor_jovem_combate", 5, 6, GOLPES6)],
    ("bullmor", "Adulto"): [("bullmor_adulto_caminhada", 6, 8, "andar")],
    ("piglek", "Bebê"): [("piglek_bebe_caminhada", 6, 8, "andar"), ("piglek_bebe_habilidades", 5, 4, GOLPES4),
                         ("piglek_bebe_reacoes", 5, 4, REACOES)],
    ("nimbaru", "Bebê"): [("nimbaru_bebe_voo", 4, 8, "andar"), ("nimbaru_bebe_pairar", 4, 8, "parado"),
                          ("nimbaru_bebe_habilidades", 5, 4, GOLPES4)],
    ("nimbaru", "Jovem"): [("nimbaru_jovem_voo", 4, 8, "andar"), ("nimbaru_jovem_pairar", 4, 8, "parado"),
                           ("nimbaru_jovem_habilidades", 5, 4, GOLPES4)],
    ("nimbaru", "Adulto"): [("nimbaru_adulto_voo", 4, 8, "andar"), ("nimbaru_adulto_pairar", 4, 8, "parado"),
                            ("nimbaru_adulto_combate", 4, 4, GOLPES4)],
    ("pearlum", "Bebê"): [("pearlum_bebe_saltinho", 4, 8, "andar"), ("pearlum_bebe_combate", 4, 4, GOLPES4)],
    ("tyrex", "chefe"): [("tyrex_caminhada", 4, 8, "andar"), ("tyrex_combate", 4, 4, GOLPES4),
                         ("tyrex_reacoes", 4, 4, REACOES)],
}
FPS = {"andar": 9, "parado": 7, "esquiva": 14, "dano": 12, "derrota": 8, "alegre": 8}


def slug(s):
    return s.lower().replace("ê", "e").replace("á", "a")


def limpar(cel):
    """Tira pontinhos soltos: fica só o que é grande perto do maior pedaço."""
    a = cel[..., 3]
    m = a > 40
    lab, n = nd.label(m)
    if n <= 1:
        cel[..., 3] = np.where(m | (a > 0), a, 0)
        return cel
    tam = nd.sum(np.ones_like(lab), lab, range(1, n + 1))
    manter = np.zeros(n + 1, bool)
    manter[1:] = tam >= max(30, tam.max() * 0.02)
    corpo = nd.binary_dilation(manter[lab], iterations=2)
    cel[..., 3] = np.where(corpo, a, 0)
    return cel


def celulas(img, cols, rows):
    arr = np.array(img.convert("RGBA"))
    H, W = arr.shape[:2]
    ch, cw = H // rows, W // cols
    return [[limpar(arr[r * ch:(r + 1) * ch, c * cw:(c + 1) * cw].copy()) for c in range(cols)] for r in range(rows)], ch, cw


def caixa(linhas):
    """União das caixas de todos os quadros (mesma grade); centro horizontal simétrico."""
    y0 = x0 = 10 ** 9; y1 = x1 = -1
    cw = linhas[0][0].shape[1]
    for lin in linhas:
        for cel in lin:
            ys, xs = np.nonzero(cel[..., 3] > 40)
            if len(ys):
                y0 = min(y0, ys.min()); y1 = max(y1, ys.max())
                x0 = min(x0, xs.min()); x1 = max(x1, xs.max())
    meio = cw / 2.0
    meia = max(meio - x0, x1 + 1 - meio)
    return int(y0), int(y1) + 1, int(max(0, np.floor(meio - meia))), int(min(cw, np.ceil(meio + meia)))


def montar(linhas, bx, escala):
    y0, y1, x0, x1 = bx
    h, w = y1 - y0, x1 - x0
    nh, nw = max(1, round(h * escala)), max(1, round(w * escala))
    cols = len(linhas[0])
    folha = Image.new("RGBA", (nw * cols, nh * len(linhas)), (0, 0, 0, 0))
    for r, lin in enumerate(linhas):
        for c, cel in enumerate(lin):
            q = Image.fromarray(cel[y0:y1, x0:x1]).resize((nw, nh), Image.LANCZOS)
            folha.paste(q, (c * nw, r * nh))
    return folha, nw, nh


dados = {"_nota": "Gerado por tools/prep_sprites_fauns.py a partir das folhas do Drive (Sprite Sheet → Fauns). "
         "Mapeamento das linhas de golpes e reações é PROVISÓRIO (ver docs). px_ref = altura do quadro da caminhada.",
         "direcoes": DIR}
for (faun, forma), folhas in FOLHAS.items():
    # escala pela caminhada
    arq, cols, rows, _ = folhas[0]
    linhas, ch, cw = celulas(Image.open(os.path.join(SRC, arq + ".png")), cols, rows)
    bx = caixa(linhas)
    escala = ALVO.get(forma, ALVO["padrao"]) / float(bx[1] - bx[0])
    escala = min(escala, 1.0)
    ent = {"anims": {}}
    for arq, cols, rows, papel in folhas:
        linhas, ch, cw = celulas(Image.open(os.path.join(SRC, arq + ".png")), cols, rows)
        if isinstance(papel, str):
            grupos = [(papel, linhas, True)]
        else:
            grupos = [(nome, [linhas[i]], False) for i, nome in enumerate(papel) if i < len(linhas)]
        for nome, lin, por_dir in grupos:
            b = caixa(lin)
            folha, nw, nh = montar(lin, b, escala)
            destino = "%s_%s_%s.png" % (faun, slug(forma), nome)
            folha.save(os.path.join(OUT, destino), optimize=True)
            # deslocamento dos pés: quanto o fundo desta caixa fica abaixo do fundo da caixa da caminhada
            ent["anims"][nome] = {"arquivo": "res://assets/fauns/sprites/" + destino, "cols": len(lin[0]), "rows": len(lin),
                                 "por_dir": por_dir, "fps": FPS.get(nome, 12), "px": [nw, nh]}
            if nome == "andar":
                ent["px_ref"] = nh
    dados.setdefault(faun, {})[forma] = ent
    print("%-8s %-6s escala %.2f  %s" % (faun, forma, escala, ", ".join(ent["anims"])))
json.dump(dados, open(os.path.join(RAIZ, "data", "sprites_fauns.json"), "w"), ensure_ascii=False, indent=1)
