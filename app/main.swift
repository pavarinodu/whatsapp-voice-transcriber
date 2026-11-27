import Cocoa

// Transcritor WhatsApp — app de barra de menus que desenha um botão 📝 ao lado de cada
// mensagem de voz visível no app WhatsApp (via API de Acessibilidade) e transcreve só o
// áudio clicado, chamando ../whatsapp-servico.py (100% offline).
//
// Diagnóstico: "Transcritor WhatsApp.app/Contents/MacOS/TranscritorWhatsApp" --dump arquivo.txt

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--dump"), i + 1 < args.count { dumpTree(to: args[i + 1]); exit(0) }

// instância única: se já houver outra cópia rodando, sai
let meuPid = ProcessInfo.processInfo.processIdentifier
if NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
    .contains(where: { $0.processIdentifier != meuPid }) { exit(0) }

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
