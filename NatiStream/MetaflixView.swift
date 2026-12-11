import SwiftUI
import WebKit

struct MetaflixView: View {
    @StateObject private var store = MetaflixWebStore()
    @EnvironmentObject var downloadManager: DownloadManager
    @State private var showSourceAlert = false
    @State private var urlText = "https://metaflix.fr/"
    @State private var showToast = false
    @State private var toastMessage = ""
    @State private var isEditing = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar
                addressBar
                MetaflixWebViewRepresentable(url: URL(string: urlText)!, store: store)
                    .ignoresSafeArea(edges: .bottom)
                bottomBar
            }

            if showToast {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text(toastMessage)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Color(white: 0.12))
                    .clipShape(Capsule())
                    .padding(.bottom, 100)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(10)
            }

            if let detected = store.detectedVideoURL {
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Video detectee")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                            Text(detected.host ?? "")
                                .font(.system(size: 10))
                                .foregroundColor(Color(white: 0.5))
                                .lineLimit(1)
                            if !store.videoResolution.isEmpty {
                                Text(store.videoResolution)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                            }
                        }

                        Spacer()

                        Button {
                            let title = store.mediaTitle.isEmpty ? (store.pageTitle.isEmpty ? "Metaflix" : store.pageTitle) : store.mediaTitle
                            downloadManager.startDownload(url: detected, title: title, type: .film)
                            toast("Telechargement lance")
                        } label: {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 28))
                                .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                        }
                    }
                    .padding(14)
                    .background(Color(white: 0.08).opacity(0.95))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 12)
                    .padding(.bottom, 60)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var headerBar: some View {
        HStack {
            HStack(spacing: 0) {
                Text("META")
                    .font(.system(size: 20, weight: .black))
                    .foregroundColor(Color(red: 0.3, green: 0.6, blue: 1.0))
                Text("FLIX")
                    .font(.system(size: 20, weight: .light))
                    .foregroundColor(.white.opacity(0.9))
            }
            Spacer()
            HStack(spacing: 4) {
                Image(systemName: "shield.checkered")
                    .font(.system(size: 12))
                    .foregroundColor(Color(red: 0.27, green: 0.83, blue: 0.42))
                Text("Anti-Pub")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(red: 0.27, green: 0.83, blue: 0.42))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(red: 0.27, green: 0.83, blue: 0.42).opacity(0.15))
            .clipShape(Capsule())

            Text("\(store.blockedCount)")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color(red: 0.9, green: 0.04, blue: 0.05).opacity(0.15))
                .clipShape(Capsule())
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var addressBar: some View {
        HStack(spacing: 8) {
            Image(systemName: store.isSecure ? "lock.fill" : "lock.open")
                .font(.system(size: 11))
                .foregroundColor(store.isSecure ? Color(red: 0.27, green: 0.83, blue: 0.42) : Color(white: 0.4))

            if isEditing {
                TextField("URL", text: $urlText)
                    .foregroundColor(.white)
                    .font(.system(size: 13))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.go)
                    .onSubmit {
                        isEditing = false
                        if !urlText.hasPrefix("http") { urlText = "https://\(urlText)" }
                        store.navigate(to: URL(string: urlText)!)
                    }
            } else {
                Text(store.currentURL)
                    .font(.system(size: 13))
                    .foregroundColor(Color(white: 0.6))
                    .lineLimit(1)
                    .onTapGesture { isEditing = true }
            }

            Spacer()

            if store.isLoading {
                ProgressView().tint(Color(white: 0.4)).scaleEffect(0.7)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color(white: 0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            Button { store.goBack() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(store.canGoBack ? .white : Color(white: 0.3))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .disabled(!store.canGoBack)

            Button { store.goForward() } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(store.canGoForward ? .white : Color(white: 0.3))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .disabled(!store.canGoForward)

            Button {
                urlText = "https://metaflix.fr/"
                store.navigate(to: URL(string: "https://metaflix.fr/")!)
            } label: {
                Image(systemName: "house")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }

            Button { store.reload() } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }

            Button {
                store.detectedVideoURL = nil
                toast("Detecteur reinitialise")
            } label: {
                Image(systemName: "film")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(store.detectedVideoURL != nil ? Color(red: 0.9, green: 0.04, blue: 0.05) : .white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
        }
        .background(Color(white: 0.06))
    }

    private func toast(_ msg: String) {
        toastMessage = msg
        withAnimation(.easeInOut(duration: 0.3)) { showToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation(.easeInOut(duration: 0.3)) { showToast = false }
        }
    }
}

class MetaflixWebStore: ObservableObject {
    @Published var detectedVideoURL: URL?
    @Published var pageTitle: String = ""
    @Published var mediaTitle: String = ""
    @Published var videoResolution: String = ""
    @Published var currentURL: String = "metaflix.fr"
    @Published var isLoading: Bool = false
    @Published var isSecure: Bool = true
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var blockedCount: Int = 0
    var webView: WKWebView?

    func goBack() { webView?.goBack() }
    func goForward() { webView?.goForward() }
    func reload() { webView?.reload() }
    func navigate(to url: URL) { webView?.load(URLRequest(url: url)) }
}

struct MetaflixWebViewRepresentable: UIViewRepresentable {
    let url: URL
    let store: MetaflixWebStore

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
        "bidswitch.net", "casalemedia.com", "demdex.net",
        "moatads.com", "serving-sys.com", "sharethrough.com",
        "smaato.net", "spotxchange.com", "turn.com",
        "yieldmo.com", "zedo.com", "betweendigital.com",
        "richaudience.com", "revjet.com", "seedtag.com",
        "teads.tv", "triplelift.com", "yieldlab.net",
        "disquscdn.com", "pushwoosh.com", "pushcrew.com",
        "notix.io", "gravitec.net", "sendpulse.com",
        "ero-advertising.com", "tsyndicate.com", "vdo.ai",
        "vidoomy.com", "juicyads.com", "plugrush.com",
        "cpalead.com", "cpmstar.com", "revenuehits.com",
        "popadscdn.net", "popmyads.com", "richpush.co",
    ]

    private static let metaflixAdDomains: [String] = [
        "whos.amung.us", "widgets.outbrain.com", "cdn.onesignal.com",
        "pagead2.googlesyndication.com", "tpc.googlesyndication.com",
        "s7.addthis.com", "cdn.adsafeprotected.com", "cdn.taboola.com",
        "cdn.segment.com", "static.hotjar.com", "cdn.mxpnl.com",
        "cdn.jsdelivr.net/npm/hls-ads", "imasdk.googleapis.com",
    ]

    private static var contentRuleJSON: String {
        var rules: [[String: Any]] = []
        let allDomains = adDomains + metaflixAdDomains
        for domain in allDomains {
            rules.append([
                "trigger": [
                    "url-filter": ".*",
                    "if-domain": ["*.\(domain)"],
                    "unless-domain": ["*metaflix.fr"]
                ],
                "action": ["type": "block"]
            ])
        }
        rules.append([
            "trigger": [
                "url-filter": ".*",
                "resource-type": ["popup"],
                "unless-domain": ["*metaflix.fr"]
            ],
            "action": ["type": "block"]
        ])
        rules.append([
            "trigger": [
                "url-filter": ".*\\.(gif|png|jpg|jpeg|webp)",
                "if-domain": ["*doubleclick.net", "*googlesyndication.com", "*adnxs.com"]
            ],
            "action": ["type": "block"]
        ])
        guard let data = try? JSONSerialization.data(withJSONObject: rules),
              let json = String(data: data, encoding: .utf8) else { return "[]" }
        return json
    }

    private static let injectionJS: String = """
    (function() {
        if (window.__metaflixInjected) return;
        window.__metaflixInjected = true;

        var blockedCount = 0;
        function reportBlocked() {
            blockedCount++;
            window.webkit.messageHandlers.metaflix.postMessage({t:'blocked', count:blockedCount});
        }

        // === Block popups ===
        var origOpen = window.open;
        window.open = function(url) {
            if (url && (url.includes('metaflix') || url.startsWith('/'))) {
                return origOpen.apply(this, arguments);
            }
            reportBlocked();
            return null;
        };

        // === Remove ad overlays and banners ===
        function removeAds() {
            var selectors = [
                '[class*="ad-"]', '[class*="ads-"]', '[class*="adsbygoogle"]',
                '[class*="pub-"]', '[class*="banner"]', '[class*="popup"]',
                '[class*="overlay"][class*="ad"]', '[class*="modal-ad"]',
                '[id*="ad-"]', '[id*="ads-"]', '[id*="pub-"]',
                'iframe[src*="doubleclick"]', 'iframe[src*="googlesyndication"]',
                'iframe[src*="adnxs"]', 'iframe[src*="taboola"]',
                '.adsbygoogle', 'ins.adsbygoogle',
                '[data-ad]', '[data-ads]', '[data-ad-slot]',
                '.ad-container', '.ad-wrapper', '.ad-banner',
                '.pub-container', '.pub-wrapper',
            ];
            selectors.forEach(function(sel) {
                document.querySelectorAll(sel).forEach(function(el) {
                    if (el.closest('video') || el.closest('[class*="player"]')) return;
                    el.remove();
                    reportBlocked();
                });
            });
        }

        // === Hide cookie banners and consent modals ===
        function hideCookieBanners() {
            var selectors = [
                '[class*="cookie"]', '[class*="consent"]', '[class*="gdpr"]',
                '[id*="cookie"]', '[id*="consent"]', '[id*="gdpr"]',
                '.cc-banner', '.cc-window', '#cookieConsent',
            ];
            selectors.forEach(function(sel) {
                document.querySelectorAll(sel).forEach(function(el) {
                    el.style.display = 'none';
                });
            });
        }

        // === Neutralize anti-adblock ===
        function neutralizeAntiAdblock() {
            document.querySelectorAll('[class*="adblock"]').forEach(function(el) {
                el.style.display = 'none';
            });
            document.querySelectorAll('[class*="anti-ad"]').forEach(function(el) {
                el.style.display = 'none';
            });
            if (document.querySelector('.modal-backdrop') &&
                document.querySelector('[class*="adblock"]')) {
                document.querySelector('.modal-backdrop').remove();
                document.body.style.overflow = 'auto';
                document.body.classList.remove('modal-open');
            }
        }

        // === Block ad redirects ===
        document.addEventListener('click', function(e) {
            var t = e.target;
            while (t && t !== document) {
                if (t.tagName === 'A') {
                    var href = (t.getAttribute('href') || '').toLowerCase();
                    if (href && !href.includes('metaflix') && !href.startsWith('/') &&
                        !href.startsWith('#') && !href.startsWith('javascript') &&
                        t.getAttribute('target') === '_blank') {
                        e.preventDefault();
                        e.stopPropagation();
                        reportBlocked();
                        return false;
                    }
                }
                t = t.parentElement;
            }
        }, true);

        // === Block notification requests ===
        if (window.Notification) {
            window.Notification.requestPermission = function() {
                return Promise.resolve('denied');
            };
        }

        // === CSS to hide remaining ads ===
        var style = document.createElement('style');
        style.textContent = `
            .adsbygoogle, ins.adsbygoogle, [class*="ad-container"],
            [class*="ad-wrapper"], [class*="ad-banner"], [class*="pub-"],
            iframe[src*="doubleclick"], iframe[src*="googlesyndication"],
            [class*="adblock-detect"], [class*="anti-adb"],
            ::-webkit-scrollbar { display: none !important; }
            body { overflow-x: hidden !important; }
        `;
        document.head.appendChild(style);

        // === Intercept video URLs ===
        var origXHR = XMLHttpRequest.prototype.open;
        XMLHttpRequest.prototype.open = function(method, url) {
            if (typeof url === 'string') {
                var l = url.toLowerCase();
                if (l.includes('.m3u8') || l.includes('.mp4') || l.includes('.mkv') || l.includes('.webm')) {
                    window.webkit.messageHandlers.metaflix.postMessage({t:'video', url:url});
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
                    window.webkit.messageHandlers.metaflix.postMessage({t:'video', url:url});
                }
            }
            return origFetch.apply(this, arguments);
        };

        // === Detect video elements ===
        function findVideos() {
            document.querySelectorAll('video, source').forEach(function(el) {
                var src = el.src || el.currentSrc;
                if (src && src.length > 10 && !src.startsWith('blob:')) {
                    window.webkit.messageHandlers.metaflix.postMessage({t:'video', url:src});
                }
            });
            var v = document.querySelector('video');
            if (v && v.videoWidth > 0) {
                window.webkit.messageHandlers.metaflix.postMessage({t:'resolution', w:v.videoWidth, h:v.videoHeight});
            }
        }

        // === Intercept EventSource ===
        var origES = window.EventSource;
        if (origES) {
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
                                        window.webkit.messageHandlers.metaflix.postMessage({t:'video', url:s.url, host:s.host||''});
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
        }

        // === Report title and media info ===
        function reportInfo() {
            window.webkit.messageHandlers.metaflix.postMessage({t:'title', title:document.title});
            var h1 = document.querySelector('h1');
            if (h1) {
                window.webkit.messageHandlers.metaflix.postMessage({t:'mediaTitle', title:h1.textContent.trim()});
            }
        }

        // === MutationObserver ===
        new MutationObserver(function() {
            removeAds();
            hideCookieBanners();
            neutralizeAntiAdblock();
            findVideos();
            reportInfo();
        }).observe(document.body || document.documentElement, {childList:true, subtree:true, attributes:true, attributeFilter:['src','class']});

        setInterval(function() {
            removeAds();
            neutralizeAntiAdblock();
            findVideos();
        }, 3000);

        // === Force HLS max quality ===
        setInterval(function() {
            if (window.hls && window.hls.levels && window.hls.levels.length > 1) {
                var maxLevel = 0, maxH = 0;
                window.hls.levels.forEach(function(l, i) {
                    if (l.height > maxH) { maxH = l.height; maxLevel = i; }
                });
                window.hls.currentLevel = maxLevel;
                window.hls.loadLevel = maxLevel;
                window.webkit.messageHandlers.metaflix.postMessage({t:'resolution', w:window.hls.levels[maxLevel].width||0, h:maxH});
            }
        }, 5000);

        removeAds();
        hideCookieBanners();
        reportInfo();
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
            source: MetaflixWebViewRepresentable.injectionJS,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
        )
        config.userContentController.addUserScript(script)
        config.userContentController.add(context.coordinator, name: "metaflix")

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
            forIdentifier: "MetaflixAdBlock",
            encodedContentRuleList: MetaflixWebViewRepresentable.contentRuleJSON
        ) { ruleList, _ in
            if let ruleList = ruleList {
                webView.configuration.userContentController.add(ruleList)
            }
            webView.load(URLRequest(url: self.url))
        }

        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        let store: MetaflixWebStore
        weak var webView: WKWebView?

        private let blockedHosts: Set<String> = Set([
            "doubleclick.net", "googlesyndication.com", "googleadservices.com",
            "adnxs.com", "taboola.com", "outbrain.com", "popads.net",
            "popcash.net", "propellerads.com", "exoclick.com",
            "trafficjunky.com", "clickadu.com", "adsterra.com",
            "criteo.com", "criteo.net", "pubmatic.com", "openx.net",
            "monetag.com", "profitablegatecpm.com", "highcpmrevenuegate.com",
        ])

        init(store: MetaflixWebStore) {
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
                case "mediaTitle":
                    if let title = body["title"] as? String {
                        self.store.mediaTitle = title
                    }
                case "resolution":
                    if let w = body["w"] as? Int, let h = body["h"] as? Int {
                        self.store.videoResolution = "\(w)x\(h)"
                    }
                case "blocked":
                    if let count = body["count"] as? Int {
                        self.store.blockedCount = count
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
                    DispatchQueue.main.async { self.store.blockedCount += 1 }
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
                DispatchQueue.main.async { self.store.blockedCount += 1 }
                decisionHandler(.cancel)
                return
            }

            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.store.isLoading = true
                self.store.currentURL = webView.url?.host ?? "metaflix.fr"
                self.store.isSecure = webView.url?.scheme == "https"
                self.store.canGoBack = webView.canGoBack
                self.store.canGoForward = webView.canGoForward
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.evaluateJavaScript(MetaflixWebViewRepresentable.injectionJS, completionHandler: nil)
            DispatchQueue.main.async {
                self.store.isLoading = false
                self.store.pageTitle = webView.title ?? ""
                self.store.currentURL = webView.url?.host ?? "metaflix.fr"
                self.store.canGoBack = webView.canGoBack
                self.store.canGoForward = webView.canGoForward
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async { self.store.isLoading = false }
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url {
                let host = url.host?.lowercased() ?? ""
                if host.contains("metaflix") {
                    webView.load(navigationAction.request)
                }
            }
            DispatchQueue.main.async { self.store.blockedCount += 1 }
            return nil
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            completionHandler()
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            completionHandler(false)
        }
    }
}
