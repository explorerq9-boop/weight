import UIKit
import WebKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private let privacyCover = UIView()

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = DiaryViewController()
        self.window = window
        window.makeKeyAndVisible()
    }

    // 遮住系统在后台拍摄的应用切换器快照。
    func sceneDidEnterBackground(_ scene: UIScene) {
        guard let window = window else { return }
        privacyCover.frame = window.bounds
        privacyCover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        privacyCover.backgroundColor = UIColor(named: "Backdrop") ?? .systemBackground
        window.addSubview(privacyCover)
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        privacyCover.removeFromSuperview()
    }
}

final class DiaryViewController: UIViewController, WKNavigationDelegate {
    private let entry = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "www")
    private lazy var web: WKWebView = {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.userContentController.add(BackupPicker(host: self), name: "diary")
        let browser = WKWebView(frame: .zero, configuration: config)
        browser.navigationDelegate = self
        browser.scrollView.contentInsetAdjustmentBehavior = .never
        browser.scrollView.backgroundColor = .clear
        browser.isOpaque = false
        browser.backgroundColor = .clear
        return browser
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(named: "Backdrop") ?? .systemBackground
        let footer = UIView()
        footer.backgroundColor = UIColor(named: "Footer") ?? .systemBackground
        footer.translatesAutoresizingMaskIntoConstraints = false
        web.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(footer)
        view.addSubview(web)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            footer.topAnchor.constraint(equalTo: safe.bottomAnchor),
            footer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            web.topAnchor.constraint(equalTo: safe.topAnchor),
            web.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            web.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
        ])

        // 先拦截远程子资源，再载入包内页面。
        let rules = """
        [
          {"trigger":{"url-filter":"^https?://"},"action":{"type":"block"}},
          {"trigger":{"url-filter":"^wss?://"},"action":{"type":"block"}}
        ]
        """
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "DiaryOffline", encodedContentRuleList: rules
        ) { [weak self] list, _ in
            guard let self = self else { return }
            guard let list = list, let file = self.entry else {
                self.showLoadError()
                return
            }
            self.web.configuration.userContentController.add(list)
            self.web.loadFileURL(file, allowingReadAccessTo: file.deletingLastPathComponent())
        }
    }

    private func showLoadError() {
        let label = UILabel(frame: view.bounds.insetBy(dx: 26, dy: 0))
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        label.textAlignment = .center
        label.numberOfLines = 0
        label.text = "无法载入轻轻。请重新打开应用，或检查安装包内的离线文件。"
        view.addSubview(label)
    }

    func allows(_ url: URL?) -> Bool {
        guard let url = url, let entry = entry, url.isFileURL else { return false }
        return url.resolvingSymlinksInPath().standardizedFileURL.path == entry.resolvingSymlinksInPath().standardizedFileURL.path
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let allow = navigationAction.targetFrame?.isMainFrame == true && allows(navigationAction.request.url)
        decisionHandler(allow ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { showLoadError() }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { showLoadError() }
    }

    #if DEBUG && targetEnvironment(simulator)
    // Only the automated test bundle on a disposable simulator may write a synthetic record.
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-QingQingSmoke"),
              Bundle.main.bundleIdentifier == "cn.qingqing.diary.citest",
              allows(webView.url) else { return }
        let seed = args.contains("-QingQingSeed")
        let script = """
        (() => {
            const id = key => document.getElementById(key);
            const records = () => JSON.parse(localStorage.getItem('weight-log-v1') || '{}');
            if (!document.querySelector('.version').textContent.includes('0.4.0') ||
                !id('loading').hidden || !id('storageWarn').hidden || !id('tuning').hidden) return false;
            if (\(seed ? "true" : "false")) {
                if (Object.keys(records()).length) return false;
                id('w').focus();
                id('w').value = '62.9';
                id('w').dispatchEvent(new Event('input', { bubbles: true }));
                if (id('tuning').hidden) return false;
                id('save').click();
            }
            const saved = records();
            return Object.keys(saved).length === 1 && Object.values(saved)[0] === 62.9 &&
                   id('tuning').hidden && id('sCnt').textContent === '1' &&
                   !!id('chart').querySelector('circle');
        })()
        """
        webView.evaluateJavaScript(script) { result, error in
            guard error == nil, (result as? Bool) == true else {
                print("QingQing simulator check failed", error?.localizedDescription ?? "page assertion")
                return
            }
            let name = seed ? "qq-seed.ok" : "qq-reopen.ok"
            do {
                let folder = try FileManager.default.url(for: .cachesDirectory, in: .userDomainMask,
                                                         appropriateFor: nil, create: true)
                try "OK".write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
            } catch { print("Could not save simulator result", error) }
        }
    }
    #endif

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    func reply(_ action: String, _ status: String, _ content: String = "") {
        guard allows(web.url) else { return }
        // 通过参数传值，备份中的字符串不参与构造 JavaScript。
        web.callAsyncJavaScript(
            "window.nativeResult(action, status, content)",
            arguments: ["action": action, "status": status, "content": content],
            in: nil, in: .page, completionHandler: nil
        )
    }
}
