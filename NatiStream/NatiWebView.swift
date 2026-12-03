import SwiftUI
import WebKit

class WebViewStore: ObservableObject {
    @Published var detectedVideoURL: URL?
    @Published var pageTitle: String = ""
    @Published var mediaTitle: String = ""
    @Published var videoResolution: String = ""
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
        "monetag.com", "profitablegatecpm.com", "highcpmrevenuegate.com",
        "highrevenuenetwork.com", "surfrivalry.com", "acscdn.com",
    ]

    private static var contentRuleJSON: String {
        var rules: [[String: Any]] = []
        // Block external ad domains but NEVER block natistream.fr resources
        // The site serves its own ad-gate from its domain — blocking those triggers detection
        for domain in adDomains {
            rules.append([
                "trigger": [
                    "url-filter": ".*",
                    "if-domain": ["*.\(domain)"],
                    "unless-domain": ["*natistream.fr"]
                ],
                "action": ["type": "block"]
            ])
        }
        rules.append([
            "trigger": [
                "url-filter": ".*",
                "resource-type": ["popup"],
                "unless-domain": ["*natistream.fr"]
            ],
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

        // === VIP SPOOF — bypass ad-gate completely ===
        // The site checks NsVip.active() to decide if ads are needed.
        // By spoofing VIP, the ad-gate never shows and no detection triggers.
        function spoofVIP() {
            if (window.NsVip) {
                window.NsVip.active = function() { return true; };
                window.NsVip.known = function() { return true; };
            }
        }
        spoofVIP();
        setInterval(spoofVIP, 300);

        // === Anti-adblock detection ===
        // Do NOT hide ad iframes — the site detects that.
        // Instead, ensure ad-gate elements stay loaded but the VIP check
        // prevents them from ever displaying via the site's own logic.
        // Only hide the gate if it somehow shows despite VIP spoof.
        function safeHideGate() {
            var gate = document.getElementById('adGate');
            if (gate && gate.classList.contains('show')) {
                // Check if it's showing the adblock detection message
                var note = gate.querySelector('.nsg-note');
                if (note) {
                    // Adblock detected — remove the show class so site thinks it's hidden
                    gate.classList.remove('show');
                    gate.style.pointerEvents = 'none';
                    gate.style.opacity = '0';
                    gate.style.position = 'absolute';
                    gate.style.left = '-9999px';
                }
                // Also try to dismiss via site's own logic
                var closeBtn = gate.querySelector('[class*="close"], [class*="dismiss"]');
                if (closeBtn) closeBtn.click();
            }
        }
        setInterval(safeHideGate, 500);

        // === Keep ad iframes "alive" to avoid detection ===
        // The site checks if iframes are blocked/hidden. We keep them
        // in the DOM but off-screen, with valid dimensions.
        function keepIframesAlive() {
            ['adFrame', 'adFrame2', 'adFrame3'].forEach(function(id) {
                var iframe = document.getElementById(id);
                if (iframe) {
                    // Ensure iframe reports non-zero dimensions
                    if (iframe.style.display === 'none' || iframe.style.visibility === 'hidden') {
                        iframe.style.display = '';
                        iframe.style.visibility = '';
                    }
                    // Move off-screen but keep "visible" to detection scripts
                    iframe.style.position = 'absolute';
                    iframe.style.left = '-9999px';
                    iframe.style.top = '-9999px';
                    iframe.style.width = '1px';
                    iframe.style.height = '1px';
                    iframe.style.opacity = '0.01';
                }
            });
        }
        setInterval(keepIframesAlive, 1000);

        // === Block popups and redirects ===
        window.open = function() { return null; };

        if (window.Notification) {
            window.Notification.requestPermission = function() {
                return Promise.resolve('denied');
            };
        }

        // === Block external link clicks ===
        document.addEventListener('click', function(e) {
            var t = e.target;
            while (t && t !== document) {
                if (t.tagName === 'A' && t.getAttribute('target') === '_blank') {
                    var href = t.getAttribute('href') || '';
                    if (href && !href.includes('natistream') && !href.startsWith('/') && !href.startsWith('#')) {
                        e.preventDefault();
                        e.stopPropagation();
                        return false;
                    }
                }
                t = t.parentElement;
            }
        }, true);

        // === Minimal CSS — only hide scrollbar ===
        var style = document.createElement('style');
        style.textContent = '::-webkit-scrollbar { display: none !important; }';
        document.head.appendChild(style);

        // === Intercept network for video URLs ===
        var origXHR = XMLHttpRequest.prototype.open;
        XMLHttpRequest.prototype.open = function(method, url) {
            if (typeof url === 'string') {
                var l = url.toLowerCase();
                if (l.includes('.m3u8') || l.includes('.mp4') || l.includes('.mkv') || l.includes('.webm')) {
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
                if (l.includes('.m3u8') || l.includes('.mp4') || l.includes('.mkv') || l.includes('.webm')) {
                    window.webkit.messageHandlers.nati.postMessage({t:'video', url:url});
                }
            }
            return origFetch.apply(this, arguments);
        };

        // === Intercept EventSource for stream sources ===
        var origES = window.EventSource;
        window.EventSource = function(url, opts) {
            var es = new origES(url, opts);
            var origAdd = es.addEventListener.bind(es);
            es.addEventListener = function(type, fn) {
                if (type === 'sources') {
                    origAdd(type, function(e) {
                        try {
                            var sources = JSON.parse(e.data);
                            sources.forEach(function(s) {
                                if (s.url) {
                                    window.webkit.messageHandlers.nati.postMessage({t:'video', url:s.url, host:s.host||'', type:s.type||''});
                                }
                            });
                        } catch(ex) {}
                        fn(e);
                    });
                } else {
                    origAdd(type, fn);
                }
            };
            return es;
        };
        window.EventSource.CONNECTING = origES.CONNECTING;
        window.EventSource.OPEN = origES.OPEN;
        window.EventSource.CLOSED = origES.CLOSED;

        // === Detect video elements ===
        function findVideos() {
            document.querySelectorAll('video, source').forEach(function(el) {
                var src = el.src || el.currentSrc;
                if (src && src.length > 10 && !src.startsWith('blob:')) {
                    window.webkit.messageHandlers.nati.postMessage({t:'video', url:src});
                }
            });
            // Report video resolution
            var v = document.querySelector('video');
            if (v && v.videoWidth > 0) {
                window.webkit.messageHandlers.nati.postMessage({t:'resolution', w:v.videoWidth, h:v.videoHeight});
            }
        }

        new MutationObserver(function(mutations) {
            spoofVIP();
            safeHideGate();
            keepIframesAlive();
            findVideos();
        }).observe(document.body || document.documentElement, {childList:true, subtree:true, attributes:true, attributeFilter:['src','class']});

        setInterval(findVideos, 3000);

        // === Report title ===
        window.webkit.messageHandlers.nati.postMessage({t:'title', title:document.title});

        // === Force HLS to pick highest quality ===
        function forceMaxQuality() {
            if (window.hls && window.hls.levels && window.hls.levels.length > 1) {
                var maxLevel = 0;
                var maxHeight = 0;
                window.hls.levels.forEach(function(l, i) {
                    if (l.height > maxHeight) { maxHeight = l.height; maxLevel = i; }
                });
                window.hls.currentLevel = maxLevel;
                window.hls.loadLevel = maxLevel;
                window.webkit.messageHandlers.nati.postMessage({t:'resolution', w:window.hls.levels[maxLevel].width || 0, h:maxHeight});
            }
        }
        setInterval(forceMaxQuality, 5000);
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
            "monetag.com", "profitablegatecpm.com",
        ])

        init(store: WebViewStore) {
            self.store = store
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any],
                  let type = body["t"] as? String else { return }
            DispatchQueue.main.async {
                switch type {
                case "video":
                    if let urlStr = body["url"] as? String, let url = URL(string: urlStr) {
                        self.store.detectedVideoURL = url
                    }
                case "title":
                    if let title = body["title"] as? String {
                        self.store.pageTitle = title
                    }
                case "resolution":
                    if let w = body["w"] as? Int, let h = body["h"] as? Int {
                        self.store.videoResolution = "\(w)x\(h)"
                    }
                default: break
                }
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            let host = url.host?.lowercased() ?? ""
            for blocked in blockedHosts {
                if host.contains(blocked) {
                    decisionHandler(.cancel)
                    return
                }
            }

            let urlStr = url.absoluteString.lowercased()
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
                if host.contains("natistream.fr") {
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
