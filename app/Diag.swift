import Cocoa
// Modo diagnóstico: grava a árvore de acessibilidade do WhatsApp em um arquivo.
func dumpTree(to path: String) {
  var out = "trusted: \(AXIsProcessTrusted())\n"
  if let app = NSRunningApplication.runningApplications(withBundleIdentifier: "net.whatsapp.WhatsApp").first {
    let ax = AXUIElementCreateApplication(app.processIdentifier)
    var n = 0
    func walk(_ e: AXUIElement, _ d: Int) {
      n += 1; if n > 6000 || d > 60 { return }
      let role = axA(e, kAXRoleAttribute) as? String ?? ""
      let sub = axA(e, kAXSubroleAttribute) as? String ?? ""
      let txt = [axA(e, kAXDescriptionAttribute), axA(e, kAXTitleAttribute), axA(e, kAXValueAttribute), axA(e, kAXIdentifierAttribute), axA(e, "AXHelp"), axA(e, "AXRoleDescription")]
        .map { ($0 as? String) ?? (($0 as? NSNumber)?.stringValue ?? "") }.joined(separator: " | ")
      var pos = ""
      if let p = axA(e, kAXPositionAttribute), let s = axA(e, kAXSizeAttribute) {
        var pt = CGPoint.zero, sz = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &pt); AXValueGetValue(s as! AXValue, .cgSize, &sz)
        pos = " @\(Int(pt.x)),\(Int(pt.y)) \(Int(sz.width))x\(Int(sz.height))"
      }
      var names: CFArray?; AXUIElementCopyActionNames(e, &names)
      let acts = (names as? [String])?.joined(separator: ",") ?? ""
      out += String(repeating: " ", count: d) + "\(role)/\(sub) [\(txt.prefix(200))]\(pos) {\(acts)}\n"
      for c in (axA(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { walk(c, d + 1) }
    }
    walk(ax, 0)
  } else { out += "WhatsApp não está aberto\n" }
  try? out.write(toFile: path, atomically: true, encoding: .utf8)
}
