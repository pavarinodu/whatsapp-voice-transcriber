# Transcritor de Áudios do WhatsApp para macOS

[English](README.md) · **Português (BR)**

Transcreva mensagens de voz do WhatsApp no Mac **100% offline**, com um botão 📝 ao lado de cada áudio no próprio app WhatsApp.

<p align="center">
  <img src="docs/demo.gif" alt="Demonstração: clique no botão ao lado de uma mensagem de voz num app de conversa fictício mostra a transcrição" width="800"><br>
  <sub>Demonstração com um app de conversa <b>fictício</b> desenhado do zero (<code>docs/gerar_demo_gif.py</code>); nomes e mensagens são inventados.</sub>
</p>

- 🔒 **Privado**: o áudio nunca sai do seu computador. O Whisper roda localmente (ONNX via [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)), sem chave de API e sem nuvem.
- 🖱️ **Um clique**: um botãozinho flutuante aparece ao lado de cada mensagem de voz da conversa aberta. Clique e só *aquele* áudio é transcrito.
- 📋 O texto aparece numa janelinha, já copiado para a área de transferência, e é salvo em `.txt`.
- 🧠 Whisper **large-v3-turbo** por padrão (opcionalmente **large-v3**), VAD Silero, limpeza das repetições em loop do Whisper e lista própria de correções de palavras.

> Projeto independente, sem vínculo com o WhatsApp ou a Meta. "WhatsApp" é marca registrada de seu respectivo dono.

## Como funciona

O WhatsApp oficial para Mac roda em sandbox e é assinado digitalmente, então não dá para injetar nada nele. Em vez disso:

1. O **Transcritor WhatsApp.app** (um pequeno app Swift na barra de menus) lê a janela do WhatsApp pela **API de Acessibilidade** do macOS. Ele acha os balões de voz (`WAMessageBubbleTableViewCell` dentro de `ChatMessagesTableView`) e desenha um botão flutuante ao lado de cada um, acompanhando a rolagem.
2. No clique, ele envia conversa, horário, duração e remetente ao `whatsapp-servico.py`. O script abre o banco local do WhatsApp (`ChatStorage.sqlite`) **somente para leitura** e encontra o arquivo `.opus` correspondente.
3. O `transcrever` decodifica o áudio com PyAV (sem precisar de ffmpeg), segmenta com o VAD Silero e transcreve com o Whisper.

Há também um **Serviço** do macOS (`⌃⌥T` em WhatsApp › Serviços), que lista os áudios recentes para você escolher um ou vários, e uma linha de comando simples.

## Requisitos

- macOS 13 ou superior (desenvolvido no macOS 27 / Apple Silicon M2; Intel deve funcionar, mas não foi testado)
- WhatsApp para Mac (versão da Mac App Store, `net.whatsapp.WhatsApp`)
- Python 3.9+ e Xcode Command Line Tools (`xcode-select --install`, para o `swiftc`)
- ~1,1 GB de disco para o modelo turbo (+1,7 GB se quiser também o large-v3)

## Instalação

```bash
git clone https://github.com/pavarinodu/whatsapp-voice-transcriber.git
cd whatsapp-voice-transcriber
./setup.sh                 # única etapa com internet: dependências Python + modelo turbo + VAD
                           # ./setup.sh --large  baixa também o large-v3
cp vocabulario.exemplo.txt vocabulario.txt   # opcional: suas correções de palavras
./app/build.sh             # gera "app/Transcritor WhatsApp.app"
open "app/Transcritor WhatsApp.app"
```

Depois conceda duas permissões em **Ajustes do Sistema › Privacidade e Segurança**:

| Permissão | Para quê |
|---|---|
| **Acessibilidade** → *Transcritor WhatsApp* | ver onde estão os balões de áudio na janela do WhatsApp |
| **Acesso Total ao Disco** → *Transcritor WhatsApp* | o macOS protege os dados de outros apps; é preciso para ler o banco do WhatsApp (só leitura) |

Depois de conceder, saia do app e abra de novo (ícone na barra de menus › Sair).

Opcional:

```bash
./app/instalar-login.sh              # abrir sozinho no login (desfazer: --remover)
./servico/instalar-servico.sh        # instala o Serviço "escolher da lista" com atalho ⌃⌥T
```

> **Assinatura de código:** o `build.sh` assina com seu certificado *Apple Development*, se houver um, e assim as permissões sobrevivem a recompilações. Sem certificado, a assinatura é ad-hoc e será preciso conceder as permissões de novo a cada build. Para um bundle ID próprio, use `BUNDLE_ID=... ./app/build.sh` ou o arquivo `app/.bundle-id`.

## Uso

- Abra uma conversa no WhatsApp. Aparece um botão redondo ao lado de cada mensagem de voz: à direita nas recebidas, à esquerda nas enviadas.
- Clique nele. Um indicador gira enquanto transcreve. No fim, o botão fica verde e uma janela mostra o texto, já copiado. Clicar num botão verde mostra o texto de novo. Vários cliques entram numa fila.
- O ícone na barra de menus permite ligar e desligar os botões, escolher o modelo (Turbo / Large-v3), editar as correções de palavras e abrir a pasta de transcrições.
- O áudio precisa já ter sido baixado no WhatsApp; se não foi, toque nele uma vez.

Linha de comando:

```bash
./transcrever "audio.opus"                         # texto com marcadores [mm:ss]
./transcrever *.opus --saida saida/ --sem-tempo    # um .txt por arquivo, em ordem cronológica
./transcrever audio.opus --modelo large-v3
```

## Modelos

| Modelo | Qualidade | Velocidade (M2, 1:34 de fala) |
|---|---|---|
| `turbo` (large-v3-turbo, padrão) | muito boa | ~45 s |
| `large-v3` | a melhor | ~3 min |
| `medium` / `small` (antigos, `./setup.sh --medium/--small`) | bem pior em português | — |

O idioma padrão é português (`--lang pt`). Os modelos Whisper são multilíngues, então dá para escolher outro idioma com `--lang`.

## Correções de palavras

O `vocabulario.txt` tem um par `errado => certo` por linha (sem diferenciar maiúsculas, palavra inteira), aplicado depois de cada transcrição. Use para nomes, remédios e outras palavras que o Whisper erra com frequência.

## Limitações

- **Idioma da interface:** a detecção dos balões lê os rótulos de acessibilidade do WhatsApp. Foi testada com o WhatsApp em **português do Brasil**. Os rótulos em inglês (`Voice message`, `Duration:`, `Messages in chat with`) são parcialmente tratados, mas não foram testados. Contribuições para outros idiomas são bem-vindas; veja `app/WhatsAppReader.swift`.
- **Atualizações do WhatsApp** podem renomear identificadores internos da interface ou colunas do banco e quebrar a detecção.
- A correspondência usa conversa + horário (minuto) + duração + remetente. Dois áudios iguais nesses quatro critérios, na mesma conversa, seriam ambíguos (muito improvável).
- Só funciona com o app nativo do WhatsApp, não com o WhatsApp Web.

## Problemas comuns

| Sintoma | Solução |
|---|---|
| "authorization denied" ao transcrever | Dê **Acesso Total ao Disco** ao *Transcritor WhatsApp*, saia e abra de novo |
| Os botões não aparecem | Confira a **Acessibilidade**; o WhatsApp precisa estar em primeiro plano e a opção do menu ligada |
| "áudio ainda não foi baixado" | Toque no áudio no WhatsApp uma vez e clique no botão de novo |
| Depuração | Log: `~/Library/Logs/TranscritorWhatsApp.log`. Árvore de acessibilidade do WhatsApp: `"app/Transcritor WhatsApp.app/Contents/MacOS/TranscritorWhatsApp" --dump arvore.txt` (rodando pelo app; pelo Terminal só funciona se ele tiver Acessibilidade) |

## Estrutura

```
transcrever / transcrever.py     linha de comando de transcrição offline (Whisper + VAD)
whatsapp-servico.py              acha os áudios no banco do WhatsApp; lista para escolher ou modo --json
transcrever-servico              wrapper usado pelo Serviço do macOS
setup.sh / requirements.txt      instalação única (venv por plataforma, modelos)
vocabulario.exemplo.txt          exemplo de lista de correções
app/                             app Swift de barra de menus (botões flutuantes, janela de resultado)
servico/                         modelo do Serviço do Automator + instalador
```

## Licença

[MIT](LICENSE)
