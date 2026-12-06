"""Monumento do Cânion (chefe Bräunt) em blocos de cor: mesma silhueta e escala, menos ruído de desgaste,
um pouco mais claro. Briefing "HUD universal e Cânion" §3. uso: python3 tools/simplificar_monumento.py"""
import os
import cv2
import numpy as np

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = os.path.join(RAIZ, "assets", "chefes", "braunt.png")
dst = os.path.join(RAIZ, "assets", "chefes", "braunt_blocos.png")
im = cv2.imread(src, cv2.IMREAD_UNCHANGED)
bgr, a = im[..., :3], im[..., 3]
# 1) tira a textura de desgaste preservando as arestas dos blocos
lis = bgr.copy()
for _ in range(4):
    lis = cv2.bilateralFilter(lis, 7, 22, 7)
lis = cv2.edgePreservingFilter(lis, flags=1, sigma_s=12, sigma_r=0.18)
# 2) poucas cores (blocos chapados)
labc = cv2.cvtColor(lis, cv2.COLOR_BGR2LAB)
px = labc[a > 20].reshape(-1, 3).astype(np.float32)
K = 16
_, lab, cent = cv2.kmeans(px, K, None, (cv2.TERM_CRITERIA_EPS + cv2.TERM_CRITERIA_MAX_ITER, 30, 0.5), 3, cv2.KMEANS_PP_CENTERS)
ql = labc.copy()
ql[a > 20] = cent[lab.flatten()].astype(np.uint8)
q = cv2.cvtColor(ql, cv2.COLOR_LAB2BGR)
q = cv2.medianBlur(q, 3)
# 3) um pouco mais claro e menos sombrio (sem mudar a cor de cada bloco)
hsv = cv2.cvtColor(q, cv2.COLOR_BGR2HSV).astype(np.float32)
hsv[..., 2] = np.clip(hsv[..., 2] * 1.12 + 10, 0, 255)
q = cv2.cvtColor(hsv.astype(np.uint8), cv2.COLOR_HSV2BGR)
# 4) contorno escuro das arestas (traço cartoon), e o contorno externo
bordas = cv2.Canny(cv2.cvtColor(lis, cv2.COLOR_BGR2GRAY), 60, 150)
bordas = cv2.dilate(bordas, np.ones((2, 2), np.uint8))
q[bordas > 0] = (q[bordas > 0] * 0.6).astype(np.uint8)
ext = cv2.morphologyEx((a > 20).astype(np.uint8), cv2.MORPH_GRADIENT, np.ones((5, 5), np.uint8))
q[ext > 0] = (35, 30, 30)
cv2.imwrite(dst, np.dstack([q, a]))
print("ok", dst)
