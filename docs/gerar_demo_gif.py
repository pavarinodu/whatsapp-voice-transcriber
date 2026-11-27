#!/usr/bin/env python3
"""Gera docs/demo.gif: animação de demonstração com um app de mensagens FICTÍCIO.

Tudo é desenhado do zero com Pillow — contatos, mensagens e transcrição são inventados.
Nenhum dado real (nem captura de tela) é usado.

Uso:  python3 docs/gerar_demo_gif.py      (requer Pillow)
"""
import math
import os

from PIL import Image, ImageDraw, ImageFont

S = 2                      # renderiza em 2x e reduz (antisserrilhado)
W, H = 960, 600            # tamanho final do GIF
SAIDA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "demo.gif")

# ---------- fontes ----------
def fonte(tam, peso="Regular"):
    for caminho in ("/System/Library/Fonts/SFNS.ttf", "/System/Library/Fonts/Helvetica.ttc"):
        try:
            f = ImageFont.truetype(caminho, tam * S)
            try:
                f.set_variation_by_name(peso)
            except Exception:
                pass
            return f
        except OSError:
            continue
    return ImageFont.load_default()

F = {k: fonte(*v) for k, v in {
    "nome": (14, "Semibold"), "txt": (13, "Regular"), "peq": (11, "Regular"), "mini": (10, "Regular"),
    "titulo": (13, "Semibold"), "cab": (15, "Semibold"), "leg": (14, "Semibold"), "corpo": (14, "Regular"),
}.items()}

# ---------- cores ----------
FUNDO = (226, 232, 236)
SIDEBAR = (255, 255, 255)
SEL = (240, 242, 245)
CABEC = (240, 242, 245)
PAPEL = (239, 234, 226)
RECEB = (255, 255, 255)
ENVIA = (217, 253, 211)
VERDE = (37, 211, 102)
CINZA = (102, 119, 129)
TEXTO = (17, 27, 33)
AZUL = (10, 132, 255)
OK = (52, 199, 89)

def s(*v):
    return [int(round(x * S)) for x in v]

def rrect(d, box, r, fill=None, outline=None, width=1):
    d.rounded_rectangle(s(*box), radius=r * S, fill=fill, outline=outline, width=width * S)

def text(d, xy, t, f, fill=TEXTO, anchor="la"):
    d.text(s(*xy), t, font=F[f], fill=fill, anchor=anchor)

# ---------- layout ----------
WX, WY, WW, WH = 24, 20, 912, 560          # janela do app fictício
SBW = 280                                  # largura da lista de conversas
CX = WX + SBW                              # início da área da conversa
CW = WW - SBW
VOZ = (CX + 30, 300, CX + 300, 352)        # balão de voz recebido
BTN_C = (VOZ[2] + 8 + 14, (VOZ[1] + VOZ[3]) / 2)   # centro do botão de transcrever

CONVERSAS = [
    ("Ana Souza", "Mensagem de voz (0:18)", "10:42", (255, 179, 102), True),
    ("Grupo do Vôlei", "Carlos: sábado às 9h?", "10:15", (120, 190, 255), False),
    ("Marcos Lima", "Fechado, obrigado!", "09:58", (160, 220, 160), False),
    ("Condomínio Jardim", "Síndica: aviso da portaria", "ontem", (210, 170, 240), False),
    ("Paulo Mendes", "Te envio o relatório", "ontem", (250, 150, 160), False),
]

TRANSCRICAO = ("Oi! Tudo bem? Passando pra avisar que a reunião de amanhã\n"
               "mudou pras três da tarde, na sala dois. Leva o notebook,\n"
               "tá? Qualquer coisa me chama. Beijo!")


def avatar(d, cx, cy, r, cor, iniciais):
    d.ellipse(s(cx - r, cy - r, cx + r, cy + r), fill=cor)
    text(d, (cx, cy), iniciais, "nome", fill=(255, 255, 255), anchor="mm")


def onda(d, x0, y0, largura, progresso=0.0):
    alturas = [4, 8, 12, 7, 14, 10, 5, 9, 15, 11, 6, 13, 8, 4, 10, 14, 7, 12, 9, 5, 11, 6, 8, 13, 7, 4, 9]
    passo = largura / len(alturas)
    for i, h in enumerate(alturas):
        x = x0 + i * passo
        cor = (83, 189, 235) if i / len(alturas) < progresso else (174, 186, 193)
        d.rounded_rectangle(s(x, y0 - h / 2, x + 2.2, y0 + h / 2), radius=1 * S, fill=cor)


def icone_balao(d, cx, cy, cor):
    """Ícone 'balão com linhas' (equivalente ao SF Symbol text.bubble)."""
    rrect(d, (cx - 7, cy - 6, cx + 7, cy + 4), 3, outline=cor, width=2)
    d.polygon(s(cx - 4, cy + 3, cx - 5, cy + 8, cx + 1, cy + 3), fill=cor)
    d.line(s(cx - 4, cy - 2.5, cx + 4, cy - 2.5), fill=cor, width=int(1.6 * S))
    d.line(s(cx - 4, cy + 0.5, cx + 2, cy + 0.5), fill=cor, width=int(1.6 * S))


def botao(d, estado, giro=0.0, hover=False):
    cx, cy = BTN_C
    r = 14 + (1 if hover else 0)
    if estado == "pronto":
        d.ellipse(s(cx - r, cy - r, cx + r, cy + r), fill=OK)
        icone_balao(d, cx, cy, (255, 255, 255))
        return
    d.ellipse(s(cx - r - 1, cy - r + 1, cx + r + 1, cy + r + 3), fill=(0, 0, 0, 30))  # sombra
    d.ellipse(s(cx - r, cy - r, cx + r, cy + r), fill=(255, 255, 255), outline=(200, 205, 210), width=S)
    if estado == "girando":
        for k in range(8):
            a = giro + k * math.pi / 4
            alpha = int(60 + 195 * (k / 7))
            x1, y1 = cx + 4 * math.cos(a), cy + 4 * math.sin(a)
            x2, y2 = cx + 8 * math.cos(a), cy + 8 * math.sin(a)
            d.line(s(x1, y1, x2, y2), fill=(120, 120, 120, alpha), width=int(2 * S))
    else:
        icone_balao(d, cx, cy, AZUL)


def cursor(d, x, y, clicando=False):
    pts = [(0, 0), (0, 17), (4.5, 13), (7.5, 20), (10, 19), (7, 12.5), (12.5, 12.5)]
    if clicando:
        d.ellipse(s(x - 12, y - 12, x + 12, y + 12), outline=(10, 132, 255, 160), width=2 * S)
    d.polygon([tuple(s(x + px + 0.8, y + py + 1)) for px, py in pts], fill=(0, 0, 0, 70))
    d.polygon([tuple(s(x + px, y + py)) for px, py in pts], fill=(0, 0, 0), outline=(255, 255, 255))
    d.line([tuple(s(x + px, y + py)) for px, py in pts + [pts[0]]], fill=(255, 255, 255), width=int(1.3 * S))


def cena_base():
    img = Image.new("RGBA", s(W, H), FUNDO)
    d = ImageDraw.Draw(img, "RGBA")
    # sombra + janela
    for k, a in ((10, 6), (6, 9), (3, 12)):  # sombra suave
        rrect(d, (WX - k / 2, WY + k / 2, WX + WW + k / 2, WY + WH + k), 12 + k, fill=(0, 0, 0, a))
    rrect(d, (WX, WY, WX + WW, WY + WH), 12, fill=SIDEBAR)
    # barra de título
    for i, cor in enumerate([(255, 95, 87), (254, 188, 46), (40, 200, 64)]):
        cx = WX + 18 + i * 20
        d.ellipse(s(cx - 6, WY + 16 - 6, cx + 6, WY + 16 + 6), fill=cor)
    text(d, (WX + SBW / 2 + 20, WY + 16), "Mensagens (app fictício)", "peq", CINZA, "mm")
    # lista de conversas
    rrect(d, (WX + 14, WY + 40, WX + SBW - 14, WY + 72), 8, fill=SEL)
    text(d, (WX + 30, WY + 56), "Pesquisar", "txt", CINZA, "lm")
    y = WY + 86
    for nome, ultima, hora, cor, sel in CONVERSAS:
        if sel:
            d.rectangle(s(WX, y, WX + SBW, y + 66), fill=SEL)
        avatar(d, WX + 40, y + 33, 22, cor, "".join(p[0] for p in nome.split()[:2]).upper())
        text(d, (WX + 74, y + 22), nome, "nome")
        text(d, (WX + 74, y + 44), ultima, "peq", CINZA)
        text(d, (WX + SBW - 14, y + 22), hora, "mini", CINZA, "ra")
        d.line(s(WX + 74, y + 66, WX + SBW, y + 66), fill=(233, 237, 239), width=S)
        y += 66
    # área da conversa
    d.rectangle(s(CX, WY, CX + CW - 12, WY + WH), fill=PAPEL)
    rrect(d, (CX + CW - 24, WY, CX + CW, WY + WH), 12, fill=PAPEL)
    d.line(s(CX, WY, CX, WY + WH), fill=(209, 215, 219), width=S)
    # cabeçalho
    d.rectangle(s(CX, WY, CX + CW - 12, WY + 60), fill=CABEC)
    rrect(d, (CX + CW - 24, WY, CX + CW, WY + 60), 12, fill=CABEC)
    avatar(d, CX + 34, WY + 32, 19, (255, 179, 102), "AS")
    text(d, (CX + 64, WY + 22), "Ana Souza", "cab")
    text(d, (CX + 64, WY + 42), "online", "peq", CINZA)
    # mensagens
    rrect(d, (CX + 30, 126, CX + 292, 162), 8, fill=RECEB)
    text(d, (CX + 42, 144), "Oi! Vou te mandar um áudio rapidinho", "txt", anchor="lm")
    text(d, (CX + 284, 156), "10:41", "mini", CINZA, "rm")
    rrect(d, (CX + CW - 184, 172, CX + CW - 30, 208), 8, fill=ENVIA)
    text(d, (CX + CW - 172, 190), "Pode mandar!", "txt", anchor="lm")
    text(d, (CX + CW - 40, 202), "10:41 ✓✓", "mini", (83, 189, 235), "rm")
    rrect(d, (CX + 30, 222, CX + 250, 258), 8, fill=RECEB)
    text(d, (CX + 42, 240), "É sobre a reunião de amanhã", "txt", anchor="lm")
    text(d, (CX + 242, 252), "10:41", "mini", CINZA, "rm")
    text(d, (CX + CW / 2, 282), "HOJE", "mini", CINZA, "mm")
    # balão de voz
    rrect(d, VOZ, 8, fill=RECEB)
    x0, y0, x1, y1 = VOZ
    avatar(d, x0 + 26, (y0 + y1) / 2, 17, (255, 179, 102), "AS")
    px, py = x0 + 58, (y0 + y1) / 2
    d.polygon(s(px - 5, py - 8, px - 5, py + 8, px + 8, py), fill=CINZA)
    onda(d, px + 18, py - 4, 170)
    text(d, (px + 18, y1 - 9), "0:18", "mini", CINZA, "lm")
    text(d, (x1 - 8, y1 - 9), "10:42", "mini", CINZA, "rm")
    # barra de digitação
    d.rectangle(s(CX, WY + WH - 56, CX + CW - 12, WY + WH - 12), fill=CABEC)
    rrect(d, (CX, WY + WH - 56, CX + CW, WY + WH), 12, fill=CABEC)
    d.rectangle(s(CX, WY + WH - 56, CX + CW, WY + WH - 40), fill=CABEC)
    rrect(d, (CX + 50, WY + WH - 46, CX + CW - 60, WY + WH - 14), 16, fill=(255, 255, 255))
    text(d, (CX + 66, WY + WH - 30), "Mensagem", "txt", CINZA, "lm")
    text(d, (CX + 26, WY + WH - 30), "+", "cab", CINZA, "mm")
    d.ellipse(s(CX + CW - 46, WY + WH - 46, CX + CW - 14, WY + WH - 14), fill=VERDE)
    return img


def legenda(d, t):
    if not t:
        return
    larg = d.textlength(t, font=F["leg"]) / S + 28
    cx, y = CX + CW / 2, WY + 86   # logo abaixo do cabeçalho da conversa
    rrect(d, (cx - larg / 2, y - 16, cx + larg / 2, y + 16), 16, fill=(17, 27, 33, 225))
    text(d, (cx, y), t, "leg", (255, 255, 255), "mm")


def janela_resultado(img, alpha=1.0):
    camada = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(camada, "RGBA")
    x0, y0, x1, y1 = 455, 368, 915, 556
    rrect(d, (x0 + 2, y0 + 6, x1 + 2, y1 + 8), 10, fill=(0, 0, 0, 50))
    rrect(d, (x0, y0, x1, y1), 10, fill=(246, 246, 246), outline=(200, 200, 200))
    d.rectangle(s(x0 + 1, y0 + 24, x1 - 1, y0 + 25), fill=(220, 220, 220))
    for i, cor in enumerate([(255, 95, 87), (200, 200, 200), (200, 200, 200)]):
        d.ellipse(s(x0 + 10 + i * 16 - 5, y0 + 12 - 5, x0 + 10 + i * 16 + 5, y0 + 12 + 5), fill=cor)
    text(d, ((x0 + x1) / 2, y0 + 12), "Transcrição", "peq", (80, 80, 80), "mm")
    text(d, (x0 + 14, y0 + 36), "12/03 10:42  ·  Ana Souza  ·  0:18", "titulo")
    rrect(d, (x0 + 14, y0 + 56, x1 - 14, y1 - 44), 4, fill=(255, 255, 255), outline=(210, 210, 210))
    for i, linha in enumerate(TRANSCRICAO.split("\n")):
        text(d, (x0 + 24, y0 + 64 + i * 21), linha, "corpo")
    text(d, (x0 + 14, y1 - 23), "✓ Copiado para a área de transferência", "peq", CINZA, "lm")
    bx = x1 - 14
    for rot, prim in (("Fechar", False), ("Copiar", True), ("Abrir arquivo", False)):
        lw = d.textlength(rot, font=F["peq"]) / S + 22
        rrect(d, (bx - lw, y1 - 34, bx, y1 - 12), 6, fill=AZUL if prim else (255, 255, 255),
              outline=None if prim else (200, 200, 200))
        text(d, (bx - lw / 2, y1 - 23), rot, "peq", (255, 255, 255) if prim else TEXTO, "mm")
        bx -= lw + 8
    if alpha < 1:
        camada.putalpha(camada.getchannel("A").point(lambda v: int(v * alpha)))
    img.alpha_composite(camada)


def quadro(estado="ocioso", cur=None, clicando=False, hover=False, giro=0.0, resultado=0.0, leg=""):
    img = cena_base()
    d = ImageDraw.Draw(img, "RGBA")
    botao(d, estado, giro, hover)
    if resultado > 0:
        janela_resultado(img, resultado)
        d = ImageDraw.Draw(img, "RGBA")
    if cur:
        cursor(d, *cur, clicando=clicando)
    legenda(d, leg)
    return img.resize((W, H), Image.LANCZOS).convert("RGB")


def suave(t):
    return t * t * (3 - 2 * t)


def main():
    quadros, duracoes = [], []

    def add(img, ms):
        quadros.append(img)
        duracoes.append(ms)

    inicio, alvo = (720, 470), (BTN_C[0] + 7, BTN_C[1] + 8)
    leg1 = "Um botão aparece ao lado de cada mensagem de voz"
    add(quadro(cur=inicio, leg=leg1), 1600)
    for i in range(1, 15):
        t = suave(i / 14)
        add(quadro(cur=(inicio[0] + (alvo[0] - inicio[0]) * t, inicio[1] + (alvo[1] - inicio[1]) * t), leg=leg1), 45)
    leg2 = "Clique para transcrever só esse áudio"
    add(quadro(cur=alvo, hover=True, leg=leg2), 700)
    add(quadro(cur=alvo, hover=True, clicando=True, leg=leg2), 160)
    leg3 = "Transcrevendo… 100% offline (Whisper local)"
    for i in range(18):
        add(quadro("girando", cur=alvo, giro=i * math.pi / 4, leg=leg3), 85)
    leg4 = "Pronto: texto na tela e já copiado"
    for a in (0.25, 0.5, 0.75):
        add(quadro("pronto", cur=alvo, resultado=a, leg=leg4), 60)
    add(quadro("pronto", cur=alvo, resultado=1.0, leg=leg4), 4200)

    # paleta única (adaptativa) para manter cores estáveis entre quadros
    base = quadros[-1].quantize(colors=255, method=Image.MEDIANCUT)
    pal = [q.quantize(palette=base, dither=Image.Dither.NONE) for q in quadros]
    pal[0].save(SAIDA, save_all=True, append_images=pal[1:], duration=duracoes, loop=0, optimize=True, disposal=1)
    print("OK:", SAIDA, "%.0f KB" % (os.path.getsize(SAIDA) / 1024), len(quadros), "quadros")


if __name__ == "__main__":
    main()
