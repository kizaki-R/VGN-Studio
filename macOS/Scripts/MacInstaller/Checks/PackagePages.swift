import AppKit

// Read the actual HTML expanded from the packaged product. Exercise AppKit's
// HTML importer at two content widths without invoking a privileged installation.
_ = NSApplication.shared
let input = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let locales = ["zh-Hant": ["歡迎使用", "安裝完成"], "zh-Hans": ["欢迎使用", "安装完成"],
               "en": ["Welcome to", "Installation complete"]]
for (tag, headings) in locales {
    let lang = Bundle.preferredLocalizations(from: Array(locales.keys), forPreferences: [tag]).first
    precondition(lang == tag)
    for (index, page) in ["Welcome", "Conclusion"].enumerated() {
        let url = input.appendingPathComponent("\(tag).lproj/\(page).html")
        let content = try NSAttributedString(data: Data(contentsOf: url),
            options: [.documentType: NSAttributedString.DocumentType.html,
                      .characterEncoding: String.Encoding.utf8.rawValue], documentAttributes: nil)
        precondition(content.string.contains(headings[index]) && content.string.contains("KIZAKI WORKS"))
        precondition(!content.string.contains("�") && content.string.contains("Apple Silicon"))
        for width: CGFloat in [360, 440] {
            let view = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 320))
            view.appearance = NSAppearance(named: .aqua)
            view.backgroundColor = .white
            view.isEditable = false
            view.textContainerInset = NSSize(width: 10, height: 10)
            view.textStorage?.setAttributedString(content)
            let layout = view.layoutManager!, container = view.textContainer!
            layout.ensureLayout(for: container)
            let used = layout.usedRect(for: container)
            print(tag, page, width, "height", used.height)
            precondition(used.height <= 300 && used.width <= width - 20)
            precondition(layout.glyphRange(for: container).length == layout.numberOfGlyphs)
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let name = "pkg-\(page)-\(tag)" + (width < 400 ? "-compact" : "") + ".png"
            try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
        }
    }
}
