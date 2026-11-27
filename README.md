# WhatsApp Voice Transcriber for macOS

**English** · [Português (BR)](README.pt-BR.md)

Transcribe WhatsApp voice messages on your Mac **100% offline** — with a 📝 button right next to each voice message in the WhatsApp desktop app.

<p align="center">
  <img src="docs/demo.gif" alt="Demo: clicking the button next to a voice message in a mock chat app shows its transcription" width="800"><br>
  <sub>Demo with a <b>fictional</b> chat app drawn from scratch (<code>docs/gerar_demo_gif.py</code>); names and messages are made up.</sub>
</p>

- 🔒 **Private**: audio never leaves your machine. Whisper runs locally (ONNX via [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)); no API keys, no cloud.
- 🖱️ **One click**: a small floating button appears beside every voice message in the open chat. Click it and only *that* message is transcribed.
- 📋 The text shows up in a small window and is copied to the clipboard and saved to a `.txt` file.
- 🧠 Whisper **large-v3-turbo** by default (optionally **large-v3**), Silero VAD, cleanup of Whisper's repetition loops, and a custom word-correction list.

> Not affiliated with, endorsed by, or connected to WhatsApp or Meta. "WhatsApp" is a trademark of its respective owner.

## How it works

The official WhatsApp app for Mac is sandboxed and code-signed, so nothing can be injected into it. Instead:

1. **Transcritor WhatsApp.app** (a small Swift menu-bar app) reads the WhatsApp window through the macOS **Accessibility API**, finds the voice-message bubbles (`WAMessageBubbleTableViewCell` inside `ChatMessagesTableView`), and draws a floating button next to each one, following the scroll.
2. On click, it sends the chat name, time, duration and sender to `whatsapp-servico.py`. That script opens WhatsApp's local database (`ChatStorage.sqlite`) **read-only** and finds the matching `.opus` file.
3. `transcrever` decodes the audio with PyAV (no ffmpeg needed), splits it with Silero VAD and transcribes it with Whisper.

There is also a macOS **Service** (`⌃⌥T` in WhatsApp › Services) that lists recent voice messages so you can pick one or several, plus a plain CLI.

## Requirements

- macOS 13+ (developed on macOS 27 / Apple Silicon M2; Intel should work but is untested)
- WhatsApp for Mac (Mac App Store version, `net.whatsapp.WhatsApp`)
- Python 3.9+ and Xcode Command Line Tools (`xcode-select --install`, for `swiftc`)
- ~1.1 GB of disk for the turbo model (+1.7 GB if you also want large-v3)

## Installation

```bash
git clone https://github.com/pavarinodu/whatsapp-voice-transcriber.git
cd whatsapp-voice-transcriber
./setup.sh                 # the only step that needs internet: Python deps + turbo model + VAD
                           # ./setup.sh --large  also downloads large-v3
cp vocabulario.exemplo.txt vocabulario.txt   # optional: your own word corrections
./app/build.sh             # builds "app/Transcritor WhatsApp.app"
open "app/Transcritor WhatsApp.app"
```

Then grant two permissions in **System Settings › Privacy & Security**:

| Permission | Why |
|---|---|
| **Accessibility** → *Transcritor WhatsApp* | to see where the voice bubbles are in the WhatsApp window |
| **Full Disk Access** → *Transcritor WhatsApp* | macOS protects other apps' data; needed to read WhatsApp's database (read-only) |

Quit and reopen the app (menu-bar icon › Quit) after granting them.

Optional:

```bash
./app/instalar-login.sh              # start automatically at login (undo: --remover)
./servico/instalar-servico.sh        # install the "pick from list" Service with shortcut ⌃⌥T
```

> **Code signing:** `build.sh` signs with your *Apple Development* certificate when one exists, so the permissions survive rebuilds. Without one it signs ad-hoc, and you will have to grant the permissions again after each rebuild. Set a custom bundle ID with `BUNDLE_ID=... ./app/build.sh` or an `app/.bundle-id` file.

## Usage

- Open a chat in WhatsApp. A round button appears beside each voice message: on the right of received messages, on the left of sent ones.
- Click it. A spinner shows while it works. When it finishes the button turns green, and a window shows the text, which is already copied. Clicking a green button shows the text again. Several clicks are queued.
- The menu-bar icon lets you toggle the buttons, choose the model (Turbo / Large-v3), edit word corrections and open the transcripts folder.
- The voice message must already be downloaded in WhatsApp; tap it once if it isn't.

CLI:

```bash
./transcrever "audio.opus"                         # prints text with [mm:ss] markers
./transcrever *.opus --saida out/ --sem-tempo      # one .txt per file, chronological order
./transcrever audio.opus --modelo large-v3
```

## Models

| Model | Quality | Speed (M2, 1:34 of speech) |
|---|---|---|
| `turbo` (large-v3-turbo, default) | very good | ~45 s |
| `large-v3` | best | ~3 min |
| `medium` / `small` (legacy, `./setup.sh --medium/--small`) | noticeably worse in Portuguese | — |

Language defaults to Portuguese (`--lang pt`). The Whisper models are multilingual, so other languages can be set with `--lang`.

## Word corrections

`vocabulario.txt` holds one `wrong => right` pair per line (case-insensitive, whole words), applied after every transcription. Use it for names, drugs and other words Whisper keeps getting wrong.

## Limitations

- **UI language:** bubble detection parses WhatsApp's accessibility labels. It is tested with WhatsApp in **Brazilian Portuguese**. English labels (`Voice message`, `Duration:`, `Messages in chat with`) are partly handled but untested. Pull requests for other languages are welcome; see `app/WhatsAppReader.swift`.
- **WhatsApp updates** may rename internal UI identifiers or database columns and break detection.
- Matching uses chat + time (minute) + duration + sender. Two voice messages that share all four in the same chat would be ambiguous (very unlikely).
- Only works with the native WhatsApp app, not WhatsApp Web.

## Troubleshooting

| Symptom | Fix |
|---|---|
| "authorization denied" when transcribing | Give **Full Disk Access** to *Transcritor WhatsApp*, then quit and reopen it |
| No buttons appear | Check **Accessibility**; make sure WhatsApp is the frontmost app and the menu-bar toggle is on |
| "audio not downloaded" | Tap the voice message in WhatsApp once, then click the button again |
| Debugging | Log: `~/Library/Logs/TranscritorWhatsApp.log`. Dump the WhatsApp accessibility tree with `"app/Transcritor WhatsApp.app/Contents/MacOS/TranscritorWhatsApp" --dump tree.txt` (run it from the app, not Terminal, unless Terminal has Accessibility) |

## Project layout

```
transcrever / transcrever.py     offline transcription CLI (Whisper + VAD)
whatsapp-servico.py              finds voice messages in WhatsApp's DB; list picker or --json single mode
transcrever-servico              wrapper used by the macOS Service
setup.sh / requirements.txt      one-time install (venv per platform, models)
vocabulario.exemplo.txt          sample word-correction list
app/                             Swift menu-bar app (overlay buttons, result window)
servico/                         Automator Service template + installer
```

Code comments and UI strings are in Portuguese (the author's language); contributions in English are welcome.

## License

[MIT](LICENSE)
