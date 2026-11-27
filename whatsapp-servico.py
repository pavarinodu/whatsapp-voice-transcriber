#!/usr/bin/env python3
"""Transcrição de áudios do app WhatsApp para Mac (100% offline, via ./transcrever).

Lê (somente leitura) o banco do WhatsApp para achar o arquivo do áudio.

Modos:
  whatsapp-servico.py                      lista os áudios recentes e deixa escolher (serviço ⌃⌥T)
  whatsapp-servico.py --json --chat NOME --hora HH:MM --duracao SEG --de-mim 0|1 [--data AAAA-MM-DD]
                                           transcreve UM áudio específico (usado pelo botão 📝 do
                                           app "Transcritor WhatsApp") e devolve JSON no stdout
Opções: --modelo turbo|large-v3|medium|small, --limite N
"""
import argparse
import json
import os
import sqlite3
import subprocess
import sys
from datetime import datetime

AQUI = os.path.dirname(os.path.abspath(__file__))
TRANSCREVER = os.path.join(AQUI, "transcrever")
SAIDA = os.path.join(AQUI, "transcricoes")
WA = os.path.expanduser("~/Library/Group Containers/group.net.whatsapp.WhatsApp.shared")
DB = os.path.join(WA, "ChatStorage.sqlite")
EPOCA_APPLE = 978307200  # 2001-01-01 UTC em segundos Unix
TITULO = "Transcrição WhatsApp"
MODO_JSON = False


def osa(script, *args):
    """Roda AppleScript passando textos por argv (sem problemas de aspas)."""
    r = subprocess.run(["osascript", "-e", script, *args], capture_output=True, text=True)
    return r.returncode, r.stdout.strip()


def avisar(msg):
    if not MODO_JSON:
        osa('on run a\ndisplay notification (item 1 of a) with title "%s"\nend run' % TITULO, msg)


def erro(msg):
    if MODO_JSON:
        print(json.dumps({"ok": False, "erro": msg}, ensure_ascii=False))
        sys.exit(1)
    osa('on run a\nactivate\ndisplay alert "%s" message (item 1 of a) as critical\nend run' % TITULO, msg)
    sys.exit(msg)


def consultar(filtro="", params=(), limite=200):
    """Áudios (mais recentes primeiro) cujo arquivo já foi baixado pelo app."""
    if not os.path.exists(DB):
        erro("Banco do WhatsApp não encontrado. O app WhatsApp para Mac está instalado e conectado?")
    try:
        con = sqlite3.connect("file:%s?mode=ro" % DB, uri=True, timeout=5)
        linhas = con.execute("""
            SELECT m.ZMESSAGEDATE, c.ZPARTNERNAME, c.ZSESSIONTYPE, m.ZISFROMME,
                   coalesce(gm.ZCONTACTNAME, gm.ZFIRSTNAME, ''), i.ZMOVIEDURATION, i.ZMEDIALOCALPATH
              FROM ZWAMESSAGE m
              JOIN ZWAMEDIAITEM i ON i.Z_PK = m.ZMEDIAITEM
              JOIN ZWACHATSESSION c ON c.Z_PK = m.ZCHATSESSION
              LEFT JOIN ZWAGROUPMEMBER gm ON gm.Z_PK = m.ZGROUPMEMBER
             WHERE m.ZMESSAGETYPE = 3 %s
             ORDER BY m.ZMESSAGEDATE DESC LIMIT ?""" % filtro, tuple(params) + (limite,)).fetchall()
        con.close()
    except sqlite3.Error as e:
        dica = ""
        if "authorization" in str(e) or "permission" in str(e).lower():
            dica = ("\n\nO macOS bloqueou o acesso aos dados do WhatsApp. Em Ajustes do Sistema › Privacidade e "
                    "Segurança › Acesso Total ao Disco, ative “Transcritor WhatsApp” e depois saia e reabra o "
                    "Transcritor pelo ícone na barra de menus.")
        erro("Não consegui ler o banco do WhatsApp (%s).%s" % (e, dica))

    itens = []
    for data, chat, tipo, de_mim, membro, dur, rel in linhas:
        quando = datetime.fromtimestamp((data or 0) + EPOCA_APPLE)  # horário local
        chat = chat or "?"
        if de_mim:
            quem = "%s (você)" % chat if tipo != 1 else "%s — você" % chat
        else:
            quem = "%s — %s" % (chat, membro) if tipo == 1 and membro else chat
        dur = int(dur or 0)
        caminho = os.path.join(WA, "Message", rel) if rel else ""
        itens.append({
            "rotulo": "%s  ·  %s  ·  %d:%02d" % (quando.strftime("%d/%m %H:%M"), quem, dur // 60, dur % 60),
            "caminho": caminho, "baixado": bool(caminho) and os.path.exists(caminho),
            "quando": quando, "chat": chat, "duracao": dur, "de_mim": bool(de_mim)})
    return itens


def localizar(chat, hora, duracao, de_mim, data=None):
    """Acha o áudio que corresponde a um balão da tela (conversa + horário + duração + remetente)."""
    cands = [i for i in consultar("AND c.ZPARTNERNAME = ?", (chat,), 2000)
             if i["de_mim"] == de_mim and abs(i["duracao"] - duracao) <= 1]
    if not cands:  # nome exibido na tela pode diferir do salvo no banco: busca em todas as conversas
        cands = [i for i in consultar(limite=3000) if i["de_mim"] == de_mim and abs(i["duracao"] - duracao) <= 1]
    if not cands:
        erro("Não achei esse áudio no banco do WhatsApp (conversa “%s”)." % chat)
    exatos = [i for i in cands if i["quando"].strftime("%H:%M") == hora
              and (not data or i["quando"].strftime("%Y-%m-%d") == data)]
    if not exatos:
        exatos = [i for i in cands if i["quando"].strftime("%H:%M") == hora]
    if not exatos:
        erro("Não achei no banco um áudio de %d s às %s em “%s”." % (duracao, hora, chat))
    item = exatos[0]
    if not item["baixado"]:
        erro("Esse áudio ainda não foi baixado. Toque nele no WhatsApp para baixar e tente de novo.")
    return item


def escolher(itens):
    script = '''on run a
activate
set r to choose from list a with title "%s" with prompt "Escolha o(s) áudio(s) para transcrever (⌘-clique para vários):" default items {item 1 of a} OK button name "Transcrever" cancel button name "Cancelar" with multiple selections allowed
if r is false then return ""
set AppleScript's text item delimiters to linefeed
return r as text
end run''' % TITULO
    cod, saida = osa(script, *[i["rotulo"] for i in itens])
    if cod != 0 or not saida:
        return []
    escolhidos = set(saida.split("\n"))
    return [i for i in itens if i["rotulo"] in escolhidos]


def transcrever(item, modelo):
    """Transcreve (com cache por arquivo de mídia) e devolve o texto."""
    base = os.path.splitext(os.path.basename(item["caminho"]))[0]
    cache = os.path.join(SAIDA, ".cache", "%s-%s.txt" % (base, modelo))
    if os.path.exists(cache):
        with open(cache, encoding="utf-8") as f:
            return f.read().strip()
    r = subprocess.run([TRANSCREVER, item["caminho"], "--sem-tempo", "--modelo", modelo],
                       capture_output=True, text=True)
    if r.returncode != 0:
        erro("Falha na transcrição:\n" + (r.stderr.strip()[-800:] or "erro desconhecido"))
    texto = "\n".join(l for l in r.stdout.splitlines() if not l.startswith("=== ")).strip()
    os.makedirs(os.path.dirname(cache), exist_ok=True)
    with open(cache, "w", encoding="utf-8") as f:
        f.write(texto + "\n")
    return texto


def salvar(escolhidos, resultado):
    os.makedirs(SAIDA, exist_ok=True)
    ult = escolhidos[-1]
    nome = "%s - %s.txt" % (ult["quando"].strftime("%Y-%m-%d %H%M%S"), ult["chat"].replace("/", "-")[:60])
    arquivo = os.path.join(SAIDA, nome)
    with open(arquivo, "w", encoding="utf-8") as f:
        f.write(resultado + "\n")
    return arquivo


def main():
    global MODO_JSON
    ap = argparse.ArgumentParser()
    ap.add_argument("--limite", type=int, default=25)
    ap.add_argument("--modelo", default=os.environ.get("TRANSCRICAO_MODELO", "turbo"), choices=["medium", "small", "turbo", "large-v3"])
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--chat")
    ap.add_argument("--hora")
    ap.add_argument("--duracao", type=int)
    ap.add_argument("--de-mim", type=int, choices=[0, 1])
    ap.add_argument("--data")
    a = ap.parse_args()
    MODO_JSON = a.json

    if a.chat:  # um áudio específico (botão 📝)
        item = localizar(a.chat, a.hora, a.duracao, bool(a.de_mim), a.data)
        texto = transcrever(item, a.modelo) or "[sem fala detectada]"
        arquivo = salvar([item], "▶ %s\n%s" % (item["rotulo"], texto))
        print(json.dumps({"ok": True, "rotulo": item["rotulo"], "texto": texto, "arquivo": arquivo},
                         ensure_ascii=False))
        return

    itens = [i for i in consultar() if i["baixado"]][:a.limite]
    if not itens:
        erro("Nenhum áudio baixado encontrado no WhatsApp. Toque no áudio no app para baixá-lo e tente de novo.")
    escolhidos = escolher(itens)
    if not escolhidos:
        return
    escolhidos.sort(key=lambda i: i["quando"])  # ordem cronológica

    avisar("Transcrevendo %d áudio(s)… (offline)" % len(escolhidos))
    resultado = "\n\n".join("▶ %s\n%s" % (i["rotulo"], transcrever(i, a.modelo) or "[sem fala detectada]")
                            for i in escolhidos)
    subprocess.run(["pbcopy"], input=resultado, text=True)
    arquivo = salvar(escolhidos, resultado)

    mostrar = resultado if len(resultado) <= 1800 else resultado[:1800] + "…\n\n[texto completo no arquivo]"
    script = '''on run a
activate
set r to display dialog (item 1 of a) with title "%s — copiado para a área de transferência" buttons {"Abrir arquivo", "OK"} default button "OK" giving up after 600
if button returned of r is "Abrir arquivo" then do shell script "open -e " & quoted form of (item 2 of a)
end run''' % TITULO
    osa(script, mostrar, arquivo)


if __name__ == "__main__":
    main()
