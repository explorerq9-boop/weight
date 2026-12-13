import UIKit
import UniformTypeIdentifiers
import WebKit

private enum BackupFile {
    static let limit = 1_048_576

    static func write(_ content: String, filename: String) throws -> URL {
        let clean = filename.range(of: #"^[\p{L}\p{N}_ -]{1,64}\.json$"#, options: .regularExpression) != nil
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let file = folder.appendingPathComponent(clean ? filename : "轻轻备份.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        do {
            try Data(content.utf8).write(to: file, options: [.atomic, .completeFileProtection])
            return file
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    // 有些文件提供方按块返回内容。总计最多读 1 MiB 加一个用于判断超限的字节。
    static func read(_ url: URL) -> String? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var value: String?
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { source in
            guard let handle = try? FileHandle(forReadingFrom: source) else { return }
            defer { try? handle.close() }
            var data = Data()
            do {
                while let bytes = try handle.read(upToCount: limit + 1 - data.count), !bytes.isEmpty {
                    data.append(bytes)
                    guard data.count <= limit else { return }
                }
                value = String(data: data, encoding: .utf8)
            } catch { return }
        }
        return error == nil ? value : nil
    }
}

@MainActor
final class BackupPicker: NSObject, WKScriptMessageHandler, UIDocumentPickerDelegate {
    private weak var host: DiaryViewController?
    private var pending: String?
    private var preparedFile: URL?

    init(host: DiaryViewController) {
        self.host = host
        super.init()
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let host = host, message.frameInfo.isMainFrame, host.allows(message.webView?.url),
              let payload = message.body as? [String: String], let action = payload["action"],
              action == "import" || action == "export", pending == nil else { return }
        pending = action
        guard host.presentedViewController == nil else {
            finish("error", "请先关闭当前窗口再试。")
            return
        }
        let picker: UIDocumentPickerViewController
        if action == "import" {
            picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json], asCopy: false)
            picker.allowsMultipleSelection = false
        } else {
            guard let content = payload["content"], content.utf8.count <= BackupFile.limit else {
                finish("error", "单个备份文件不能超过 1 MB。")
                return
            }
            do {
                let file = try BackupFile.write(content, filename: payload["filename"] ?? "")
                preparedFile = file
                picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
            } catch {
                finish("error", "无法创建备份，请检查可用存储空间。")
                return
            }
        }
        picker.delegate = self
        picker.modalPresentationStyle = .fullScreen
        host.present(picker, animated: true)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        finish("cancel")
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        if pending == "export" {
            finish("ok")
            return
        }
        guard let url = urls.first, url.isFileURL else {
            finish("cancel")
            return
        }
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                BackupFile.read(url)
            }.value
            if let content = result {
                finish("ok", content)
            } else {
                finish("error", "无法读取备份。请选择不超过 1 MB 的 UTF-8 JSON 文件。")
            }
        }
    }

    private func finish(_ status: String, _ content: String = "") {
        guard let action = pending else { return }
        if let file = preparedFile {
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
            preparedFile = nil
        }
        pending = nil
        host?.reply(action, status, content)
    }
}
