import SwiftUI
import WebKit

class WebViewStore: ObservableObject {
    @Published var detectedVideoURL: URL?
    @Published var pageTitle: String = ""
    var webView: WKWebView?

    func goBack() { webView?.goBack() }
    func reload() { webView?.reload() }
    func navigate(to url: URL) { webView?.load(URLRequest(url: url)) }

    func evaluateJS(_ js: String) {
        webView?.evaluateJavaScript(js, completionHandler: nil)
    }
}

struct NatiWebView: UIViewRepresentable {
    let url: URL
    let store: WebViewStore

    private static let adDomains: [String] = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        "google-analytics.com", "adservice.google.com",
        "adnxs.com", "adsrvr.org", "adform.net",
        "taboola.com", "outbrain.com", "revcontent.com", "mgid.com",
        "popads.net", "popcash.net", "propellerads.com", "hilltopads.net",
        "exoclick.com", "trafficjunky.com", "juicyads.com",
        "clickadu.com", "pushance.com", "pushnami.com",
        "onesignal.com", "adf.ly", "bc.vc", "sh.st",
        "amazon-adsystem.com", "media.net", "criteo.com", "criteo.net",
        "smartadserver.com", "pubmatic.com", "openx.net", "rubiconproject.com",
        "adsterra.com", "a-ads.com", "bitmedia.io",
        "coinzilla.com", "cointraffic.io",
    ]

    private static let adURLPatterns: [String] = [
        "/ads/", "/ad/", "/adserver", "/adclick",
        "/banner", "/popup", "/popunder",
        "doubleclick", "googlesyndication",
        "/prebid", "/vast/", "/vpaid/",
        "track.php", "click.php", "redirect.php",
        "/pub/", "/publicite", "smartadserver",
    ]

    private static var contentRuleJSON: String {
        var rules: [[String: Any]] = []
        for domain in adDomains {
            rules.append([
                "trigger": ["url-filter": ".*", "if-domain": ["*.\(domain)"]],
                "action": ["type": "block"]
            ])
        }
        for pattern in adURLPatterns {
            let escaped = NSRegularExpression.escapedPattern(for: pattern)
            rules.append([
                "trigger": ["url-filter": escaped],
                "action": ["type": "block"]
            ])
        }
        rules.append([
            "trigger": ["url-filter": ".*", "resource-type": ["popup"]],
            "action": ["type": "block"]
        ])
        guard let data = try? JSONSerialization.data(withJSONObject: rules),
              let json = String(data: data, encoding: .utf8) else { return "[]" }
        return json
    }

    private static let injectionJS: String = """
    (function() {
        if (window.__natiInjected) return;
        window.__natiInjected = true;

        window.open = function() { return null; };
        window.alert = function() {};
        window.confirm = function() { return false; };
        window.prompt = function() { return null; };

        if (window.Notification) {
            window.Notification.requestPermission = function() {
                return Promise.resolve('denied');
            };
        }

        document.addEventListener('click', function(e) {
            var t = e.target;
            while (t && t !== document) {
                if (t.tagName === 'A' && t.getAttribute('target') === '_blank') {
                    var href = t.getAttribute('href') || '';
                    if (href && !href.includes('natistream.fr') && !href.startsWith('/') && !href.startsWith('#')) {
                        e.preventDefault();
                        e.stopPropagation();
                        return false;
                    }
                }
                t = t.parentElement;
            }
        }, true);

        var style = document.createElement('style');
        style.textContent = `
            body, html { background: #000 !important; }
            .ads, .ad, .ad-container, [class*="pub"], [class*="advert"],
            [class*="banner-ad"], [id*="ad-"], [id*="ads-"],
            iframe[src*="ad"], iframe[src*="pop"], iframe[src*="banner"],
            .popup, .popover, [class*="popup"],
            [class*="cookie"], [class*="consent"],
            div[style*="z-index: 9999"], div[style*="z-index:9999"],
            div[style*="z-index: 99999"], div[style*="z-index:99999"],
            ::-webkit-scrollbar { display: none !important; }
        `;
        document.head.appendChild(style);

        function cleanAds() {
            document.querySelectorAll('div').forEach(function(div) {
                var s = window.getComputedStyle(div);
                var z = parseInt(s.zIndex);
                if (z > 9000 && s.position === 'fixed') {
                    var r = div.getBoundingClientRect();
                    if (r.width > window.innerWidth * 0.5 && r.height > window.innerHeight * 0.3) {
                        div.remove();
                    }
                }
            });
        }
        setInterval(cleanAds, 3000);

        var origXHR = XMLHttpRequest.prototype.open;
        XMLHttpRequest.prototype.open = function(method, url) {
            if (typeof url === 'string') {
                var l = url.toLowerCase();
                if (l.includes('.m3u8') || l.includes('.mp4') || l.includes('.mkv') ||
                    l.includes('.webm') || l.includes('/manifest') || l.includes('/playlist')) {
                    window.webkit.messageHandlers.nati.postMessage({t:'video', url:url});
                }
            }
            origXHR.apply(this, arguments);
        };

        var origFetch = window.fetch;
        window.fetch = function(input) {
            var url = typeof input === 'string' ? input : (input && input.url ? input.url : '');
            if (url) {
                var l = url.toLowerCase();
                if (l.includes('.m3u8') || l.includes('.mp4') || l.includes('.mkv') ||
                    l.includes('.webm') || l.includes('/manifest') || l.includes('/playlist')) {
                    window.webkit.messageHandlers.nati.postMessage({t:'video', url:url});
                }
            }
            return origFetch.apply(this, arguments);
        };

        function findVideos() {
            document.querySelectorAll('video, source').forEach(function(el) {
                var src = el.src || el.currentSrc;
                if (src && src.length > 10) {
                    window.webkit.messageHandlers.nati.postMessage({t:'video', url:src});
                }
            });
        }
        new MutationObserver(function() { findVideos(); })
            .observe(document.body || document.documentElement, {childList:true, subtree:true, attributes:true, attributeFilter:['src']});
        setInterval(findVideos, 4000);

        window.webkit.messageHandlers.nati.postMessage({t:'title', title:document.title});
    })();
    """

    func makeCoordinator() -> Coordinator {
        Coordinator(store: store)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsPictureInPictureMediaPlayback = true

        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        let script = WKUserScript(
            source: NatiWebView.injectionJS,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
        )
        config.userContentController.addUserScript(script)
        config.userContentController.add(context.coordinator, name: "nati")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1"

        context.coordinator.webView = webView
        store.webView = webView

        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "NatiAdBlock",
            encodedContentRuleList: NatiWebView.contentRuleJSON
        ) { ruleList, error in
            if let ruleList = ruleList {
                webView.configuration.userContentController.add(ruleList)
            }
            webView.load(URLRequest(url: self.url))
        }

        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        let store: WebViewStore
        weak var webView: WKWebView?

        private let blockedHosts: Set<String> = Set([
            "doubleclick.net", "googlesyndication.com", "googleadservices.com",
            "adnxs.com", "taboola.com", "outbrain.com", "popads.net",
            "popcash.net", "propellerads.com", "exoclick.com",
            "trafficjunky.com", "clickadu.com", "adsterra.com",
            "criteo.com", "criteo.net", "pubmatic.com", "openx.net",
        ])

        init(store: WebViewStore) {
            self.store = store
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any],
                  let type = body["t"] as? String else { return }
            DispatchQueue.main.async {
                if type == "video", let urlStr = body["url"] as? String, let url = URL(string: urlStr) {
                    self.store.detectedVideoURL = url
                } else if type == "title", let title = body["title"] as? String {
                    self.store.pageTitle = title
                }
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            let host = url.host?.lowercased() ?? ""
            let urlStr = url.absoluteString.lowercased()

            for blocked in blockedHosts {
                if host.contains(blocked) {
                    decisionHandler(.cancel)
                    return
                }
            }

            if urlStr.hasPrefix("intent:") || urlStr.hasPrefix("market:") || urlStr.hasPrefix("fb:") {
                decisionHandler(.cancel)
                return
            }

            if navigationAction.navigationType == .other && navigationAction.targetFrame == nil {
                decisionHandler(.cancel)
                return
            }

            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url {
                let host = url.host?.lowercased() ?? ""
                if host.contains("natistream.fr") || host.contains("player") || host.contains("embed") {
                    webView.load(navigationAction.request)
                }
            }
            return nil
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            completionHandler()
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            completionHandler(false)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.evaluateJavaScript(NatiWebView.injectionJS, completionHandler: nil)
            DispatchQueue.main.async {
                self.store.pageTitle = webView.title ?? ""
            }
        }
    }
}
