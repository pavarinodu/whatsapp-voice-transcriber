import Cocoa

let WA_BUNDLE = "net.whatsapp.WhatsApp"

/// Um balão de mensagem de voz visível na conversa aberta.
struct Bubble {
    let key: String        // identidade estável (não muda quando o áudio passa a "Ouvida")
    let frame: CGRect      // coordenadas de Acessibilidade (origem no canto superior esquerdo)
    let chat: String
    let fromMe: Bool
    let hora: String       // HH:MM
    let data: String?      // AAAA-MM-DD, quando o WhatsApp mostra a data no balão
    let duracao: Int       // segundos
}

func axA(_ e: AXUIElement, _ k: String) -> AnyObject? {
    var v: AnyObject?
    return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil
}

func axRect(pos: AnyObject?, size: AnyObject?) -> CGRect? {
    guard let p = pos, let s = size, CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
    var pt = CGPoint.zero, sz = CGSize.zero
    guard AXValueGetValue(p as! AXValue, .cgPoint, &pt), AXValueGetValue(s as! AXValue, .cgSize, &sz) else { return nil }
    return CGRect(origin: pt, size: sz)
}

func axFrame(_ e: AXUIElement) -> CGRect? { axRect(pos: axA(e, kAXPositionAttribute), size: axA(e, kAXSizeAttribute)) }

func limpar(_ s: String) -> String {
    s.replacingOccurrences(of: "\u{200E}", with: "").replacingOccurrences(of: "\u{200F}", with: "")
}

// MARK: - Interpretação da descrição do balão
// Ex.: "Mensagem de voz, Duração: 1 minuto e 34 segundos, 08:06, Ouvida"
//      "Sua mensagem de voz, Duração: 7 segundos, 25 de novembro de às 12:31, Entregue"

func regexMatches(_ pat: String, _ s: String) -> [[String]] {
    guard let re = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) else { return [] }
    let ns = s as NSString
    return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
        (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
    }
}

func parseDuracao(_ d: String) -> Int? {
    guard let r = d.range(of: "Duração:") ?? d.range(of: "Duration:") else { return nil }
    let parte = String(d[r.upperBound...]).split(separator: ",").first.map(String.init) ?? ""
    var total = 0, achou = false
    for (pat, mul) in [("(\\d+)\\s*(hora|hour)", 3600), ("(\\d+)\\s*(minuto|minute)", 60), ("(\\d+)\\s*(segundo|second)", 1)] {
        if let m = regexMatches(pat, parte).first, let n = Int(m[1]) { total += n * mul; achou = true }
    }
    return achou ? total : nil
}

let MESES = ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"]
let DIAS_SEMANA = ["domingo", "segunda", "terça", "quarta", "quinta", "sexta", "sábado"]

func parseData(_ d: String) -> String? {
    let cal = Calendar.current, hoje = cal.startOfDay(for: Date())
    let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
    let low = d.lowercased()
    if let m = regexMatches("(\\d{1,2}) de (" + MESES.joined(separator: "|") + ")(?: de (\\d{4}))?", low).first,
       let dia = Int(m[1]), let mes = MESES.firstIndex(of: m[2]) {
        var ano = Int(m[3]) ?? cal.component(.year, from: hoje)
        var comps = DateComponents(year: ano, month: mes + 1, day: dia)
        if m[3].isEmpty, let dt = cal.date(from: comps), dt > hoje { ano -= 1; comps.year = ano }
        return cal.date(from: comps).map { fmt.string(from: $0) }
    }
    if low.contains("ontem") { return cal.date(byAdding: .day, value: -1, to: hoje).map { fmt.string(from: $0) } }
    for (i, nome) in DIAS_SEMANA.enumerated() where low.contains(nome) {
        for volta in 1...7 {
            if let dt = cal.date(byAdding: .day, value: -volta, to: hoje), cal.component(.weekday, from: dt) == i + 1 {
                return fmt.string(from: dt)
            }
        }
    }
    return nil  // hoje
}

func parseBubble(desc raw: String, frame: CGRect, chat: String) -> Bubble? {
    let d = limpar(raw)
    let low = d.lowercased()
    guard low.contains("mensagem de voz") || low.hasPrefix("áudio") || low.contains("voice message"),
          let dur = parseDuracao(d) else { return nil }
    guard let h = regexMatches("\\b(\\d{1,2}):(\\d{2})\\b", d).last, let hh = Int(h[1]) else { return nil }
    let hora = String(format: "%02d:%@", hh, h[2])
    let fromMe = low.hasPrefix("sua ") || low.hasPrefix("your ")
    let data = parseData(d)
    let key = "\(chat)|\(fromMe)|\(data ?? "hoje")|\(hora)|\(dur)"
    return Bubble(key: key, frame: frame, chat: chat, fromMe: fromMe, hora: hora, data: data, duracao: dur)
}

// MARK: - Leitura da janela do WhatsApp

final class WhatsAppReader {
    private var pid: pid_t = 0
    private var appEl: AXUIElement?
    private var table: AXUIElement?
    private var navBars: [AXUIElement] = []
    private var composers: [AXUIElement] = []
    private var lastDiscover = Date.distantPast

    struct Snapshot { let chat: String; let visible: CGRect; let bubbles: [Bubble] }

    /// Lê a conversa aberta. Retorna nil se o WhatsApp não estiver em primeiro plano com uma conversa.
    func read(whatsApp: NSRunningApplication) -> Snapshot? {
        if whatsApp.processIdentifier != pid {
            pid = whatsApp.processIdentifier
            appEl = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(appEl!, 0.5)
            table = nil
        }
        if table == nil || Date().timeIntervalSince(lastDiscover) > 1.0 { discover() }
        guard let t = table, let tf = axFrame(t), let tdesc = axA(t, kAXDescriptionAttribute) as? String else {
            table = nil; return nil
        }
        var chat = limpar(tdesc)
        for pref in ["Mensagens na conversa com ", "Messages in chat with "] where chat.hasPrefix(pref) {
            chat = String(chat.dropFirst(pref.count))
        }
        var top = tf.minY, bottom = tf.maxY
        // só conta barras que estão sobre a coluna da conversa (a lista de conversas tem as suas)
        for n in navBars { if let f = axFrame(n), f.midX > tf.minX, f.midX < tf.maxX { top = max(top, f.maxY) } }
        for c in composers { if let f = axFrame(c), f.midX > tf.minX, f.midX < tf.maxX { bottom = min(bottom, f.minY - 4) } }
        let visible = CGRect(x: tf.minX, y: top, width: tf.width, height: max(0, bottom - top))

        var bubbles: [Bubble] = []
        let names = [kAXDescriptionAttribute, kAXIdentifierAttribute, kAXPositionAttribute, kAXSizeAttribute] as CFArray
        for c in (axA(t, kAXChildrenAttribute) as? [AXUIElement]) ?? [] {
            var vals: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(c, names, AXCopyMultipleAttributeOptions(rawValue: 0), &vals) == .success,
                  let v = vals as? [AnyObject], v.count == 4,
                  let desc = v[0] as? String, (v[1] as? String) == "WAMessageBubbleTableViewCell",
                  let f = axRect(pos: v[2], size: v[3]) else { continue }
            if let b = parseBubble(desc: desc, frame: f, chat: chat) { bubbles.append(b) }
        }
        return Snapshot(chat: chat, visible: visible, bubbles: bubbles)
    }

    private func discover() {
        lastDiscover = Date()
        table = nil; navBars = []; composers = []
        guard let a = appEl else { return }
        let win = (axA(a, kAXFocusedWindowAttribute) ?? axA(a, kAXMainWindowAttribute)).map { $0 as! AXUIElement }
        guard let w = win else { return }
        var n = 0
        func walk(_ e: AXUIElement, _ d: Int) {
            n += 1
            if n > 4000 || d > 30 { return }
            switch axA(e, kAXIdentifierAttribute) as? String {
            case "ChatMessagesTableView": table = e; return   // não desce nas células
            case "WDSNavigationBar": navBars.append(e)
            case "ChatBar_AttachMediaButton", "ChatBar_ComposerTextView": composers.append(e)
            default: break
            }
            for c in (axA(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { walk(c, d + 1) }
        }
        walk(w, 0)
    }
}
