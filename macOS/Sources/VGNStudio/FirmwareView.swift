import SwiftUI
import AppKit
import UniformTypeIdentifiers
import VGNKit

@MainActor
final class FirmwareUIState: ObservableObject {
    @Published var fileName: String = ""
    @Published var package: FirmwarePackage?
    @Published var parseError: String?
    @Published var onlineMessage: String?
    @Published var checkingOnline = false
    @Published var confirmRisk = false
    @Published var showConfirmDialog = false
    @Published var resultMessage: String?
    @Published var resultIsError = false
    @Published var logs: [String] = []
}

struct FirmwareTabView: View {
    @ObservedObject var model: DeviceViewModel
    @StateObject private var state = FirmwareUIState()

    private var lang: AppLanguage { model.language }

    private var matchesMode: String? {
        guard let pkg = state.package, let r = model.reading else { return nil }
        return pkg.matchMode(forVendorID: vgnVendorID, productID: r.productID)
    }

    private var canFlash: Bool {
        model.canStartFirmware && matchesMode == "normal" && state.confirmRisk
    }


    var body: some View {
        VStack(spacing: 14) {
            // Current versions
            Card(model.tr("fwCardCurrent"), icon: "cpu") {
                HStack(spacing: 28) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(model.tr("lblFw")).font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                        Text(model.reading?.deviceVersion ?? "—")
                            .font(.system(size: 24, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(Theme.textPrimary)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(model.tr("lblDongleFw")).font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                        Text(model.reading?.dongleVersion ?? "—")
                            .font(.system(size: 24, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(Theme.textPrimary)
                    }
                    Spacer()
                    Button {
                        checkOnlineFirmware()
                    } label: {
                        Label(state.checkingOnline ? model.tr("fwChecking") : model.tr("fwCheckOnline"), systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(CapsuleButtonStyle())
                    .disabled(state.checkingOnline || model.isFlashingFirmware)

                    Button {
                        NSWorkspace.shared.open(URL(string: "https://hub.vgnlab.com")!)
                    } label: {
                        Label(model.tr("fwOpenOfficialHub"), systemImage: "safari")
                    }
                    .buttonStyle(CapsuleButtonStyle())
                    .disabled(model.isFlashingFirmware)
                }
                if let msg = state.onlineMessage {
                    Text(msg)
                        .font(.system(size: 11))
                        .foregroundStyle(msg.hasPrefix("✓") ? Theme.mint : Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            // Choose file + validation
            Card(model.tr("fwCardFile"), icon: "shippingbox.fill") {
                HStack(spacing: 12) {
                    Button {
                        pickBinFile()
                    } label: {
                        Label(model.tr("fwChooseBin"), systemImage: "folder.badge.plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .disabled(model.isFlashingFirmware)

                    Text(state.fileName.isEmpty ? model.tr("fwNoFile") : state.fileName)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    HintCircle(hint: Hints.fwOnline, lang: lang)
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4])).foregroundStyle(Theme.accent.opacity(0.35))
                    Text(model.tr("fwDropHint"))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textFaint)
                }
                .frame(height: 42)
                .onDrop(of: [UTType.fileURL.identifier], isTargeted: nil) { providers in
                    guard let p = providers.first else { return false }
                    _ = p.loadObject(ofClass: URL.self) { url, _ in
                        if let url {
                            DispatchQueue.main.async { loadBin(url: url) }
                        }
                    }
                    return true
                }

                if let pkg = state.package {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 10) {
                        InfoTile(label: model.tr("fwFileSize"), value: "\(pkg.master.firmwareLength) bytes", monospaced: true)
                        InfoTile(label: model.tr("fwChipMode"), value: pkg.slave == nil ? model.tr("fwSingleChip") : model.tr("fwDualChip"))
                        InfoTile(label: model.tr("fwNormalTarget"), value: pkg.master.normalDevice.description, monospaced: true)
                        InfoTile(label: model.tr("fwBootTarget"), value: pkg.master.bootDevice.description, monospaced: true)
                    }
                    if matchesMode != nil {
                        Label(model.tr("fwMatchOK"), systemImage: "checkmark.shield.fill")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.mint)
                    } else {
                        Label(model.tr("fwMatchFail"), systemImage: "xmark.shield.fill")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.danger)
                    }
                } else if let err = state.parseError {
                    Text(String(format: L10n.text("fwInvalid", lang: lang), err))
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // Safety box
                VStack(alignment: .leading, spacing: 5) {
                    Text(model.tr("fwSafetyTitle")).font(.system(size: 11.5, weight: .bold)).foregroundStyle(Theme.amber)
                    Text(model.tr("fwSafetyBody")).font(.system(size: 10.5)).foregroundStyle(Theme.textSecondary).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.amber.opacity(0.09)))

                if model.reading?.allowsFirmwareUpdate != true {
                    Label(model.tr("firmwareRequiresCable"), systemImage: "cable.connector")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.amber)
                }
                Toggle(isOn: $state.confirmRisk) {
                    Text(model.tr("fwConfirmLabel")).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.textPrimary)
                }
                .toggleStyle(.checkbox)
                .disabled(!model.editingEnabled || model.reading?.allowsFirmwareUpdate != true)
                .onChange(of: model.isOffline) { if $0 { state.confirmRisk = false } }
                .onChange(of: model.reading?.productID) { _ in state.confirmRisk = false }

                HStack(spacing: 14) {
                    Button {
                        state.showConfirmDialog = true
                    } label: {
                        Label(model.tr("fwStartBtn"), systemImage: "bolt.shield.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(canFlash ? Theme.danger : Theme.textFaint)
                    .disabled(!canFlash)

                    if model.isFlashingFirmware || model.firmwareProgress > 0 {
                        VStack(alignment: .leading, spacing: 3) {
                            ProgressView(value: model.firmwareProgress, total: 100).frame(width: 170)
                            Text(String(format: L10n.text("fwProgressFmt", lang: lang), Int(model.firmwareProgress)))
                                .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    Spacer()
                }
                .alert(model.tr("fwStartBtn"), isPresented: $state.showConfirmDialog) {
                    Button(model.tr("cancelBtn"), role: .cancel) {}
                    Button(model.tr("fwStartBtn"), role: .destructive) { startFlash() }
                } message: {
                    Text(model.tr("fwSafetyBody"))
                }

                if let res = state.resultMessage {
                    Text(res)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(state.resultIsError ? Theme.danger : Theme.mint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func pickBinFile() {
        let panel = NSOpenPanel()
        panel.title = model.tr("fwChooseBin")
        panel.allowedContentTypes = [UTType(filenameExtension: "bin") ?? .data]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            loadBin(url: url)
        }
    }

    private func loadBin(url: URL, nameOverride: String? = nil) {
        do {
            let data = try Data(contentsOf: url)
            let pkg = try FirmwarePackage(data: Array(data))
            state.package = pkg
            state.parseError = nil
            state.resultMessage = nil
            state.fileName = nameOverride ?? url.lastPathComponent
            state.confirmRisk = false
        } catch {
            state.package = nil
            state.parseError = String(describing: error)
            state.fileName = url.lastPathComponent
        }
    }

    private func checkOnlineFirmware() {
        guard !state.checkingOnline else { return }
        state.checkingOnline = true
        state.onlineMessage = model.tr("fwChecking")
        let pid = model.reading?.productID ?? 6661
        let mid = Int(model.reading?.fingerprint.mid ?? 43)
        let cid = Int(model.reading?.fingerprint.cid ?? 118)
        let product = model.reading?.productString.replacingOccurrences(of: " ", with: "") ?? "Dragonfly3Master"

        Task {
            defer { state.checkingOnline = false }
            do {
                if let (data, urlString) = try await fetchOfficialFirmwareURL(pid: pid, vid: vgnVendorID, mid: mid, cid: cid, product: product) {
                    // Download .bin (URL from VGN official response, validated by parser + VID/PID check below).
                    let (binData, resp) = try await URLSession.shared.data(from: urlString)
                    if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
                        state.onlineMessage = model.tr("fwOnlineNone")
                        return
                    }
                    let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("VGN_\(Int(Date().timeIntervalSince1970)).bin")
                    try binData.write(to: tempURL)
                    loadBin(url: tempURL, nameOverride: urlString.lastPathComponent)
                    if state.package != nil {
                        state.onlineMessage = "✓ " + model.tr("fwOnlineOK") + " (\(data) bytes)"
                    } else {
                        state.onlineMessage = model.tr("fwOnlineNone")
                    }
                } else {
                    state.onlineMessage = model.tr("fwOnlineNone")
                }
            } catch {
                state.onlineMessage = model.tr("fwOnlineNone")
            }
        }
    }

    private func fetchOfficialFirmwareURL(pid: Int, vid: Int, mid: Int, cid: Int, product: String) async throws -> (Int, URL)? {
        let url = URL(string: "https://www.vgnlab.com.cn/api/vhub/path")!
        // Try JSON body first, then form-urlencoded (web hub uses form-urlencoded header).
        let payloads: [(Data, String)] = [
            (try JSONSerialization.data(withJSONObject: ["pid": pid, "vid": vid, "mid": mid, "cid": cid, "product": product]), "application/json"),
            (formEncode(["pid": "\(pid)", "vid": "\(vid)", "mid": "\(mid)", "cid": "\(cid)", "product": product]), "application/x-www-form-urlencoded"),
        ]
        for (body, contentType) in payloads {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.httpBody = body
            req.timeoutInterval = 12
            req.setValue(contentType, forHTTPHeaderField: "Content-Type")
            req.setValue("https://hub.vgnlab.com", forHTTPHeaderField: "Origin")
            let (data, _) = try await URLSession.shared.data(for: req)
            if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let payload = root["data"] as? [String: Any] {
                // API can return {url: "..."} or {url: ..., size: ...} or a list
                if let uStr = payload["url"] as? String, let u = URL(string: uStr) {
                    let size = (payload["size"] as? Int) ?? 0
                    return (size, u)
                }
            }
            if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let arr = root["data"] as? [[String: Any]],
               let first = arr.first,
               let uStr = first["url"] as? String,
               let u = URL(string: uStr) {
                return (0, u)
            }
        }
        return nil
    }

    private func formEncode(_ params: [String: String]) -> Data {
        var comps = URLComponents()
        comps.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        return (comps.percentEncodedQuery ?? "").data(using: .utf8) ?? Data()
    }

    private func startFlash() {
        guard canFlash, let pkg = state.package, let r = model.reading else { return }
        state.resultMessage = nil
        state.resultIsError = false
        model.isFlashingFirmware = true
        model.firmwareProgress = 0
        let pid = r.productID

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try FirmwareFlasher.flash(package: pkg, connectedVendorID: vgnVendorID, connectedProductID: pid,
                    progress: { p in
                        Task { @MainActor in
                            model.firmwareProgress = p
                        }
                    },
                    log: { line in
                        Task { @MainActor in
                            state.logs.append(line)
                        }
                    })
                DispatchQueue.main.async {
                    Task { @MainActor in
                        model.isFlashingFirmware = false
                        model.firmwareProgress = 100
                        state.resultIsError = false
                        state.resultMessage = model.tr("fwDone")
                        // Reconnect automatically once mouse re-enumerates.
                        model.refresh()
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    Task { @MainActor in
                        model.isFlashingFirmware = false
                        state.resultIsError = true
                        state.resultMessage = String(format: model.tr("fwFailed"), String(describing: error))
                        model.refresh()
                    }
                }
            }
        }
    }
}
