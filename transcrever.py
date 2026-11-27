#!/usr/bin/env python3
"""Transcrição 100% offline de áudios do WhatsApp (Whisper medium via sherpa-onnx + VAD Silero).

Nenhuma conexão de rede é feita: modelos e bibliotecas ficam nesta pasta (rode setup.sh uma vez).

Uso:
  transcrever.py AUDIO [AUDIO ...] [--modelo turbo|large-v3|medium|small] [--lang pt] [--sem-tempo] [--saida DIR]

Saída: texto bruto com marcadores [mm:ss] por segmento (stdout). Com --saida, grava também
<nome_do_audio>.txt na pasta indicada. Vários áudios são processados em ordem cronológica
pelo nome padrão do WhatsApp ("WhatsApp Audio AAAA-MM-DD at HH.MM.SS").
"""
import argparse
import os
import re
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
MODELOS = os.path.join(AQUI, "models")
SR = 16000

# Garante que nenhuma lib tente rede.
for k in ("HF_HUB_OFFLINE", "TRANSFORMERS_OFFLINE"):
    os.environ.setdefault(k, "1")

try:
    import numpy as np
    import av
    import sherpa_onnx
except ImportError as e:
    sys.exit(f"Dependência ausente ({e.name}). Rode ./setup.sh nesta pasta e use ./transcrever (wrapper).")


def carregar_audio(caminho):
    """Decodifica qualquer formato (opus/ogg/m4a/mp3/wav/aac) para float32 mono 16 kHz, sem ffmpeg externo."""
    pedacos = []
    with av.open(caminho) as cont:
        stream = cont.streams.audio[0]
        res = av.AudioResampler(format="flt", layout="mono", rate=SR)
        for frame in cont.decode(stream):
            for f in res.resample(frame):
                pedacos.append(f.to_ndarray().reshape(-1))
        for f in res.resample(None):
            pedacos.append(f.to_ndarray().reshape(-1))
    return np.concatenate(pedacos).astype(np.float32) if pedacos else np.zeros(0, np.float32)


def arq(pref, parte):
    for suf in (".int8.onnx", ".onnx"):
        p = f"{pref}-{parte}{suf}"
        if os.path.exists(p):
            return p
    sys.exit(f"Modelo não encontrado: {pref}-{parte}.onnx — rode ./setup.sh")


def criar_reconhecedor(modelo, lang):
    d = os.path.join(MODELOS, f"sherpa-onnx-whisper-{modelo}")
    pref = os.path.join(d, modelo)
    return sherpa_onnx.OfflineRecognizer.from_whisper(
        encoder=arq(pref, "encoder"), decoder=arq(pref, "decoder"), tokens=pref + "-tokens.txt",
        language=lang, task="transcribe", num_threads=os.cpu_count() or 2)


def segmentar(amostras):
    vad_path = os.path.join(MODELOS, "silero_vad.onnx")
    if not os.path.exists(vad_path):
        sys.exit("silero_vad.onnx não encontrado — rode ./setup.sh")
    cfg = sherpa_onnx.VadModelConfig()
    cfg.silero_vad.model = vad_path
    cfg.silero_vad.min_silence_duration = 0.4
    cfg.silero_vad.max_speech_duration = 25  # Whisper aceita no máx. 30 s por janela
    cfg.sample_rate = SR
    vad = sherpa_onnx.VoiceActivityDetector(cfg, buffer_size_in_seconds=max(120, len(amostras) / SR + 10))
    segs, w = [], cfg.silero_vad.window_size

    def drenar():
        while not vad.empty():
            segs.append((vad.front.start / SR, np.array(vad.front.samples)))
            vad.pop()

    for i in range(0, len(amostras), w):
        vad.accept_waveform(amostras[i:i + w])
        drenar()
    vad.flush()
    drenar()
    return segs


def carregar_vocabulario():
    """vocabulario.txt: uma correção por linha no formato  errado => certo  (# comenta)."""
    pares = []
    caminho = os.path.join(AQUI, "vocabulario.txt")
    if os.path.exists(caminho):
        with open(caminho, encoding="utf-8") as f:
            for linha in f:
                linha = linha.split("#", 1)[0].strip()
                if "=>" in linha:
                    errado, certo = (x.strip() for x in linha.split("=>", 1))
                    if errado:
                        pares.append((re.compile(r"(?<!\w)%s(?!\w)" % re.escape(errado), re.IGNORECASE), certo))
    return pares


REPETICAO = re.compile(r"(?<!\w)(\w\S*(?:\s+\S+)+?)(?:\s+\1){2,}(?!\w)", re.IGNORECASE)


def limpar_repeticoes(txt):
    """Whisper às vezes entra em loop ("Vamos lá. Vamos lá. Vamos…"): colapsa repetições seguidas
    e remove o pedaço truncado de repetição que sobra no fim."""
    txt = REPETICAO.sub(r"\1", txt)
    palavras = txt.split()
    if not palavras or palavras[-1][-1] in ".!?,…":  # terminou normalmente: nada truncado
        return txt
    for n in range(min(4, len(palavras) // 2), 0, -1):  # fim = início truncado de uma frase anterior
        cauda = " ".join(palavras[-n:]).lower().strip(".,!?")
        anterior = " ".join(palavras[:-n]).lower()
        if len(cauda) >= 3 and re.search(r"(?:^|[.!?]\s+)" + re.escape(cauda), anterior):
            return " ".join(palavras[:-n])
    return txt


def corrigir(txt, vocab):
    txt = limpar_repeticoes(txt)
    for padrao, certo in vocab:
        txt = padrao.sub(certo, txt)
    return txt


def chave_cronologica(caminho):
    m = re.search(r"(\d{4}-\d{2}-\d{2}) at (\d{2})\.(\d{2})\.(\d{2})", os.path.basename(caminho))
    return (0, m.groups()) if m else (1, os.path.basename(caminho))


def mmss(t):
    return f"{int(t // 60):02d}:{int(t % 60):02d}"


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("audios", nargs="+")
    ap.add_argument("--modelo", default="turbo", choices=["medium", "small", "turbo", "large-v3"])
    ap.add_argument("--lang", default="pt")
    ap.add_argument("--sem-tempo", action="store_true", help="omite os marcadores [mm:ss]")
    ap.add_argument("--saida", help="pasta onde gravar um .txt por áudio")
    a = ap.parse_args()

    rec = criar_reconhecedor(a.modelo, a.lang)
    vocab = carregar_vocabulario()
    audios = sorted(a.audios, key=chave_cronologica)
    for caminho in audios:
        t_ini = time.time()
        amostras = carregar_audio(caminho)
        dur = len(amostras) / SR
        linhas = []
        for t0, s in segmentar(amostras):
            st = rec.create_stream()
            st.accept_waveform(SR, s)
            rec.decode_stream(st)
            txt = corrigir(st.result.text.strip(), vocab)
            if txt:
                linhas.append(txt if a.sem_tempo else f"[{mmss(t0)}] {txt}")
        cab = f"=== {os.path.basename(caminho)} | duração {mmss(dur)} | modelo {a.modelo} | {time.time() - t_ini:.0f}s ==="
        corpo = "\n".join(linhas) if linhas else "[sem fala detectada]"
        print(cab + "\n" + corpo + "\n", flush=True)
        if a.saida:
            os.makedirs(a.saida, exist_ok=True)
            destino = os.path.join(a.saida, os.path.splitext(os.path.basename(caminho))[0] + ".txt")
            with open(destino, "w", encoding="utf-8") as f:
                f.write(corpo + "\n")


if __name__ == "__main__":
    main()
