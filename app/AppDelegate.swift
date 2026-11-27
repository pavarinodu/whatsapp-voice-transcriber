import Cocoa

// MARK: - Botão flutuante ao lado do balão

enum EstadoAudio { case ocioso, naFila, transcrevendo, pronto, erro }

final class BadgeView: NSView {
    var onClick: (() -> Void)?
    private let icone = NSImageView()
    private let spinner = NSProgressIndicator()
    var estado: EstadoAudio = .ocioso { didSet { if estado != oldValue { atualizar() } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = frame.height / 2
        layer?.borderWidth = 1
        icone.frame = bounds.insetBy(dx: 6, dy: 6)
        icone.imageScaling = .scaleProportionallyUpOrDown
        addSubview(icone)
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.frame = bounds.insetBy(dx: 6, dy: 6)
        spinner.isHidden = true
        addSubview(spinner)
        atualizar()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }

    private func atualizar() {
        let (simbolo, fundo, cor, dica): (String, NSColor, NSColor, String) = {
            switch estado {
            case .ocioso: return ("text.bubble", .windowBackgroundColor, .controlAccentColor, "Transcrever este áudio")
            case .naFila: return ("clock", .windowBackgroundColor, .secondaryLabelColor, "Na fila para transcrever…")
            case .transcrevendo: return ("", .windowBackgroundColor, .controlAccentColor, "Transcrevendo… (offline)")
            case .pronto: return ("text.bubble.fill", .systemGreen, .white, "Transcrito — clique para ver o texto")
            case .erro: return ("exclamationmark.triangle.fill", .systemOrange, .white, "Erro — clique para ver")
            }
        }()
        layer?.backgroundColor = fundo.cgColor
        layer?.borderColor = NSColor.separatorColor.cgColor
        icone.image = simbolo.isEmpty ? nil : NSImage(systemSymbolName: simbolo, accessibilityDescription: dica)
        icone.contentTintColor = cor
        toolTip = dica
        if estado == .transcrevendo { spinner.isHidden = false; spinner.startAnimation(nil) }
        else { spinner.stopAnimation(nil); spinner.isHidden = true }
    }
}

final class BadgePanel: NSPanel {
    let badge: BadgeView
    static let lado: CGFloat = 28
    init() {
        badge = BadgeView(frame: NSRect(x: 0, y: 0, width: Self.lado, height: Self.lado))
        super.init(contentRect: badge.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        contentView = badge
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
    }
    override var canBecomeKey: Bool { false }
}

// MARK: - Janela com o resultado

final class ResultadoJanela: NSObject, NSWindowDelegate {
    private let janela: NSPanel
    private let titulo = NSTextField(labelWithString: "")
    private let texto = NSTextView()
    private let aviso = NSTextField(labelWithString: "")
    private var arquivo: String?

    override init() {
        janela = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 340),
                         styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered, defer: true)
        super.init()
        janela.title = "Transcrição"
        janela.level = .floating
        janela.isReleasedWhenClosed = false
        janela.hidesOnDeactivate = false
        janela.delegate = self
        janela.minSize = NSSize(width: 320, height: 200)

        titulo.font = .boldSystemFont(ofSize: 12)
        titulo.lineBreakMode = .byTruncatingTail
        aviso.font = .systemFont(ofSize: 11)
        aviso.textColor = .secondaryLabelColor

        let rolagem = NSScrollView()
        rolagem.hasVerticalScroller = true
        rolagem.borderType = .bezelBorder
        texto.isEditable = false
        texto.isSelectable = true
        texto.font = .systemFont(ofSize: 14)
        texto.textContainerInset = NSSize(width: 6, height: 6)
        texto.isVerticallyResizable = true
        texto.autoresizingMask = [.width]
        texto.textContainer?.widthTracksTextView = true
        rolagem.documentView = texto

        let copiar = NSButton(title: "Copiar", target: self, action: #selector(copiar))
        let abrir = NSButton(title: "Abrir arquivo", target: self, action: #selector(abrirArquivo))
        let fechar = NSButton(title: "Fechar", target: self, action: #selector(fecharJanela))
        fechar.keyEquivalent = "\u{1b}"
        copiar.keyEquivalent = "\r"
        let botoes = NSStackView(views: [aviso, NSView(), abrir, copiar, fechar])
        botoes.orientation = .horizontal

        let pilha = NSStackView(views: [titulo, rolagem, botoes])
        pilha.orientation = .vertical
        pilha.alignment = .leading
        pilha.spacing = 8
        pilha.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        pilha.translatesAutoresizingMaskIntoConstraints = false
        janela.contentView = NSView()
        janela.contentView!.addSubview(pilha)
        NSLayoutConstraint.activate([
            pilha.leadingAnchor.constraint(equalTo: janela.contentView!.leadingAnchor),
            pilha.trailingAnchor.constraint(equalTo: janela.contentView!.trailingAnchor),
            pilha.topAnchor.constraint(equalTo: janela.contentView!.topAnchor),
            pilha.bottomAnchor.constraint(equalTo: janela.contentView!.bottomAnchor),
            rolagem.widthAnchor.constraint(equalTo: pilha.widthAnchor, constant: -24),
            botoes.widthAnchor.constraint(equalTo: pilha.widthAnchor, constant: -24),
        ])
    }

    func mostrar(titulo t: String, texto x: String, arquivo a: String?, erro: Bool, perto: CGRect?, ativar: Bool) {
        titulo.stringValue = t
        texto.string = x
        texto.textColor = erro ? .systemOrange : .labelColor
        arquivo = a
        if !erro { copiarTexto(); aviso.stringValue = "✓ Copiado para a área de transferência" } else { aviso.stringValue = "" }
        if !janela.isVisible {
            if let r = perto, let tela = NSScreen.screens.first {
                // ao lado da janela do WhatsApp (coordenadas AX → Cocoa)
                let y = tela.frame.height - r.midY - janela.frame.height / 2
                janela.setFrameOrigin(NSPoint(x: r.maxX + 16, y: y))
                if !(NSScreen.screens.contains { $0.visibleFrame.contains(janela.frame) }) { janela.center() }
            } else { janela.center() }
        }
        if ativar { NSApp.activate(ignoringOtherApps: true); janela.makeKeyAndOrderFront(nil) }
        else { janela.orderFrontRegardless() }
    }

    private func copiarTexto() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(texto.string, forType: .string)
    }
    @objc private func copiar() { copiarTexto(); aviso.stringValue = "✓ Copiado" }
    @objc private func abrirArquivo() { if let a = arquivo { NSWorkspace.shared.open(URL(fileURLWithPath: a)) } }
    @objc private func fecharJanela() { janela.close() }

    func windowWillClose(_ notification: Notification) {
        NSRunningApplication.runningApplications(withBundleIdentifier: WA_BUNDLE).first?.activate()
    }
}

// MARK: - App

func logar(_ m: String) {
    let url = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Logs/TranscritorWhatsApp.log")
    let linha = "\(Date()) \(m)\n"
    if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data(linha.utf8)); try? h.close() }
    else { try? linha.write(to: url, atomically: true, encoding: .utf8) }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var ultimoLog = ""
    private let leitor = WhatsAppReader()
    private var paineis: [String: BadgePanel] = [:]
    private var estados: [String: EstadoAudio] = [:]
    private var resultados: [String: (titulo: String, texto: String, arquivo: String?, erro: Bool)] = [:]
    private var fila: [Bubble] = []
    private var ocupado = false
    private var ativo = true
    private var ultimoFrameJanela: CGRect?
    private let resultado = ResultadoJanela()
    private var statusItem: NSStatusItem!
    private var itemAtivo: NSMenuItem!
    private var itemPermissao: NSMenuItem!
    private var itensModelo: [NSMenuItem] = []
    private let modelos = [("turbo", "Modelo: Turbo (rápido, recomendado)"), ("large-v3", "Modelo: Large-v3 (mais preciso, ~3× mais lento)")]
    private var modelo: String {
        get { UserDefaults.standard.string(forKey: "modelo") ?? "turbo" }
        set { UserDefaults.standard.set(newValue, forKey: "modelo") }
    }

    private lazy var base: URL = {
        // .../transcricao-whatsapp/app/Transcritor WhatsApp.app → .../transcricao-whatsapp
        let b = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        if FileManager.default.fileExists(atPath: b.appendingPathComponent("whatsapp-servico.py").path) { return b }
        return b  // app fora da pasta do projeto: erros aparecerão ao transcrever
    }()

    func applicationDidFinishLaunching(_ n: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "text.bubble", accessibilityDescription: "Transcritor WhatsApp")
        let menu = NSMenu()
        menu.addItem(withTitle: "Transcritor WhatsApp", action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        itemAtivo = menu.addItem(withTitle: "Mostrar botões no WhatsApp", action: #selector(alternar), keyEquivalent: "")
        itemAtivo.target = self
        itemAtivo.state = .on
        menu.addItem(.separator())
        for (id, titulo) in modelos {
            let it = menu.addItem(withTitle: titulo, action: #selector(escolherModelo(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = id
            it.state = id == modelo ? .on : .off
            itensModelo.append(it)
        }
        let vocab = menu.addItem(withTitle: "Editar correções de palavras…", action: #selector(editarVocabulario), keyEquivalent: "")
        vocab.target = self
        menu.addItem(.separator())
        let pasta = menu.addItem(withTitle: "Abrir pasta de transcrições", action: #selector(abrirPasta), keyEquivalent: "")
        pasta.target = self
        itemPermissao = menu.addItem(withTitle: "⚠️ Conceder permissão de Acessibilidade…", action: #selector(pedirPermissao), keyEquivalent: "")
        itemPermissao.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Sair", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu

        logar("iniciado; acessibilidade=\(AXIsProcessTrusted())")
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        let t = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
    }

    @objc private func alternar() { ativo.toggle(); itemAtivo.state = ativo ? .on : .off; if !ativo { esconderTodos() } }
    @objc private func escolherModelo(_ item: NSMenuItem) {
        guard let id = item.representedObject as? String else { return }
        modelo = id
        for it in itensModelo { it.state = (it.representedObject as? String) == id ? .on : .off }
        // áudios já transcritos com o modelo anterior voltam a poder ser transcritos com o novo
        for (k, e) in estados where e == .pronto { estados[k] = .ocioso; resultados[k] = nil }
    }
    @objc private func editarVocabulario() {
        NSWorkspace.shared.open(base.appendingPathComponent("vocabulario.txt"))
    }
    @objc private func abrirPasta() {
        let p = base.appendingPathComponent("transcricoes")
        try? FileManager.default.createDirectory(at: p, withIntermediateDirectories: true)
        NSWorkspace.shared.open(p)
    }
    @objc private func pedirPermissao() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    private func esconderTodos() { for p in paineis.values where p.isVisible { p.orderOut(nil) } }

    private func tick() {
        let confiavel = AXIsProcessTrusted()
        itemPermissao.isHidden = confiavel
        guard ativo, confiavel,
              let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == WA_BUNDLE,
              let snap = leitor.read(whatsApp: front) else { esconderTodos(); return }

        let resumo = "conversa=\(snap.chat) audios=" + snap.bubbles.map { "\($0.hora)/\($0.duracao)s/\($0.fromMe ? "eu" : "ele")" }.joined(separator: " ")
        if resumo != ultimoLog { ultimoLog = resumo; logar(resumo) }
        let alturaTela = NSScreen.screens.first?.frame.height ?? 0
        let lado = BadgePanel.lado
        var vistos = Set<String>()
        ultimoFrameJanela = snap.visible
        for b in snap.bubbles {
            // recebidos (à esquerda): botão à direita do balão; enviados (à direita): à esquerda
            let x = b.fromMe ? b.frame.minX - lado - 8 : b.frame.maxX + 8
            let yAX = b.frame.midY - lado / 2
            guard yAX >= snap.visible.minY, yAX + lado <= snap.visible.maxY else { continue }
            vistos.insert(b.key)
            let painel = paineis[b.key] ?? criarPainel(b)
            let f = NSRect(x: x, y: alturaTela - yAX - lado, width: lado, height: lado)
            if painel.frame != f { painel.setFrame(f, display: false) }
            painel.badge.estado = estados[b.key] ?? .ocioso
            if !painel.isVisible { painel.orderFrontRegardless() }
        }
        for (k, p) in paineis where !vistos.contains(k) && p.isVisible { p.orderOut(nil) }
        // limita a memória: descarta painéis ocultos se houver muitos
        if paineis.count > 200 {
            for (k, p) in paineis where !p.isVisible { p.close(); paineis[k] = nil }
        }
    }

    private func criarPainel(_ b: Bubble) -> BadgePanel {
        let p = BadgePanel()
        let key = b.key
        p.badge.onClick = { [weak self] in self?.clicou(b, key: key) }
        paineis[key] = p
        return p
    }

    private func clicou(_ b: Bubble, key: String) {
        switch estados[key] ?? .ocioso {
        case .pronto, .erro:
            if let r = resultados[key] { resultado.mostrar(titulo: r.titulo, texto: r.texto, arquivo: r.arquivo, erro: r.erro, perto: ultimoFrameJanela, ativar: true) }
        case .naFila, .transcrevendo:
            NSSound.beep()
        case .ocioso:
            estados[key] = .naFila
            fila.append(b)
            proximo()
        }
    }

    private func proximo() {
        guard !ocupado, !fila.isEmpty else { return }
        ocupado = true
        let b = fila.removeFirst()
        estados[b.key] = .transcrevendo

        var arch = utsname(); uname(&arch)
        let maquina = withUnsafePointer(to: &arch.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 256) { String(cString: $0) } }
        let py = base.appendingPathComponent(".venv-Darwin-\(maquina)/bin/python").path
        var a = [base.appendingPathComponent("whatsapp-servico.py").path, "--json",
                 "--chat", b.chat, "--hora", b.hora, "--duracao", String(b.duracao), "--de-mim", b.fromMe ? "1" : "0", "--modelo", modelo]
        if let d = b.data { a += ["--data", d] }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: py)
        p.arguments = a
        let saida = Pipe()
        p.standardOutput = saida
        p.standardError = FileHandle.nullDevice
        DispatchQueue.global().async { [weak self] in
            var dados = Data()
            do { try p.run(); dados = saida.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit() }
            catch { dados = Data("{\"ok\":false,\"erro\":\"Não consegui rodar o Python em \(py)\"}".utf8) }
            DispatchQueue.main.async { self?.terminou(b, dados) }
        }
    }

    private func terminou(_ b: Bubble, _ dados: Data) {
        ocupado = false
        let linha = String(decoding: dados, as: UTF8.self).split(separator: "\n").last.map(String.init) ?? ""
        let json = (try? JSONSerialization.jsonObject(with: Data(linha.utf8))) as? [String: Any]
        let ok = json?["ok"] as? Bool ?? false
        let titulo = (json?["rotulo"] as? String) ?? "\(b.chat) · \(b.hora)"
        let texto = ok ? (json?["texto"] as? String ?? "") : (json?["erro"] as? String ?? "Falha desconhecida na transcrição.")
        resultados[b.key] = (titulo, texto, json?["arquivo"] as? String, !ok)
        estados[b.key] = ok ? .pronto : .erro
        // erro "não baixado": permite tentar de novo depois de baixar
        let frente = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let ativar = frente == WA_BUNDLE || frente == Bundle.main.bundleIdentifier
        resultado.mostrar(titulo: titulo, texto: texto, arquivo: json?["arquivo"] as? String, erro: !ok, perto: ultimoFrameJanela, ativar: ativar)
        if !ok { estados[b.key] = .ocioso; resultados[b.key] = nil }
        proximo()
    }
}
