import SwiftUI
import WebKit

struct NatiWebView: UIViewRepresentable {
    let url: URL
    var onNavigationChange: ((URL) -> Void)?
    var onVideoDetected: ((URL) -> Void)?
    var onTitleChange: ((String) -> Void)?
    @Binding var webViewRef: WKWebView?

    static let adDomains: Set<String> = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        "google-analytics.com", "adservice.google.com", "pagead2.googlesyndication.com",
        "adnxs.com", "adsrvr.org", "adform.net", "advertising.com",
        "taboola.com", "outbrain.com", "revcontent.com", "mgid.com",
        "popads.net", "popcash.net", "propellerads.com", "hilltopads.net",
        "exoclick.com", "trafficjunky.com", "juicyads.com",
        "clickadu.com", "pushance.com", "pushnami.com", "pushwoosh.com",
        "cdn.onesignal.com", "onesignal.com", "pusher.com",
        "adf.ly", "bc.vc", "sh.st", "linkbucks.com",
        "tracking.com", "tracker.com", "analytics.com",
        "facebook.net", "fbcdn.net", "connect.facebook.net",
        "amazon-adsystem.com", "media.net", "criteo.com", "criteo.net",
        "smartadserver.com", "pubmatic.com", "openx.net", "rubiconproject.com",
        "casalemedia.com", "indexexchange.com", "33across.com",
        "ad.plus", "adsterra.com", "a-ads.com", "bitmedia.io",
        "coinzilla.com", "cointraffic.io", "mellowads.com",
        "1fichier.com", "uptobox.com", "uploaded.net",
        "streamtape.com/ad", "doodstream.com/ad",
    ]

    static let adURLPatterns: [String] = [
        "/ads/", "/ad/", "/adserver", "/adclick", "/adframe",
        "/banner", "/popup", "/popunder", "/interstitial",
        "doubleclick", "googlesyndication", "googleads",
        "/prebid", "/vast/", "/vpaid/", "rtb",
        "track.php", "click.php", "redirect.php",
        "/compteur", "/pub/", "/publicite",
        "smartadserver", "delivery.php",
        ".min.js?ad", "loader.js?pub",
    ]

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsPictureInPictureMediaPlayback = true

        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        let rules = Self.buildContentRules()
        if let rules = rules {
            config.userContentController.add(rules)
        }

        let cleanupScript = WKUserScript(
            source: Self.masterInjectionScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        config.userContentController.addUserScript(cleanupScript)

        let postLoadScript = WKUserScript(
            source: Self.postLoadScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
        )
        config.userContentController.addUserScript(postLoadScript)

        config.userContentController.add(context.coordinator, name: "natiHandler")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.showsHorizontalScrollIndicator = false
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1"

        context.coordinator.webView = webView
        webView.load(URLRequest(url: url))

        DispatchQueue.main.async {
            self.webViewRef = webView
        }

        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    private static func buildContentRules() -> WKContentRuleList? {
        var rules: [[String: Any]] = []

        let blockDomains = adDomains.map { domain -> [String: Any] in
            [
                "trigger": ["url-filter": ".*", "if-domain": ["*.\(domain)", domain]],
                "action": ["type": "block"]
            ]
        }
        rules.append(contentsOf: blockDomains)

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
              let json = String(data: data, encoding: .utf8) else { return nil }

        var result: WKContentRuleList?
        let semaphore = DispatchSemaphore(value: 0)
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "NatiAdBlock",
            encodedContentRuleList: json
        ) { list, _ in
            result = list
            semaphore.signal()
        }
        semaphore.wait()
        return result
    }

    static var masterInjectionScript: String {
        """
        // === BLOCAGE TOTAL DES PUBS ET REDIRECTIONS ===

        // Bloquer window.open (popups / redirections pub)
        window.open = function() { return null; };

        // Bloquer les alertes et confirms (souvent utilisés par les pubs)
        window.alert = function() {};
        window.confirm = function() { return false; };
        window.prompt = function() { return null; };

        // Intercepter et bloquer les redirections via location
        (function() {
            var originalLocation = window.location.href;
            var allowedDomain = 'natistream.fr';

            // Bloquer les changements de location vers des domaines externes
            var locationProxy = new Proxy(window.location, {
                set: function(target, prop, value) {
                    if (prop === 'href' || prop === 'assign' || prop === 'replace') {
                        if (typeof value === 'string' && !value.includes(allowedDomain)) {
                            console.log('[NatiStream] Redirection bloquée: ' + value);
                            return true;
                        }
                    }
                    target[prop] = value;
                    return true;
                }
            });
        })();

        // Bloquer setTimeout/setInterval qui créent des pubs
        var _origSetTimeout = window.setTimeout;
        window.setTimeout = function(fn, delay) {
            var fnStr = typeof fn === 'string' ? fn : (fn ? fn.toString() : '');
            if (fnStr.includes('ad') || fnStr.includes('pop') || fnStr.includes('banner') ||
                fnStr.includes('modal') || fnStr.includes('overlay') || fnStr.includes('interstitial')) {
                return 0;
            }
            return _origSetTimeout.apply(this, arguments);
        };

        // Bloquer la création d'iframes publicitaires
        var _origCreate = document.createElement;
        document.createElement = function(tag) {
            var el = _origCreate.call(document, tag);
            if (tag.toLowerCase() === 'iframe') {
                var _origSetAttr = el.setAttribute;
                el.setAttribute = function(name, value) {
                    if (name === 'src' && typeof value === 'string') {
                        var lower = value.toLowerCase();
                        if (lower.includes('ad') || lower.includes('pop') || lower.includes('banner') ||
                            lower.includes('doubleclick') || lower.includes('syndication') ||
                            lower.includes('tracker') || lower.includes('analytics')) {
                            console.log('[NatiStream] Iframe pub bloquée: ' + value);
                            return;
                        }
                    }
                    _origSetAttr.call(el, name, value);
                };
            }
            return el;
        };

        // Bloquer les événements de clic qui ouvrent des onglets
        document.addEventListener('click', function(e) {
            var target = e.target;
            while (target && target !== document) {
                if (target.tagName === 'A') {
                    var href = target.getAttribute('href');
                    if (href && !href.includes('natistream.fr') && !href.startsWith('/') &&
                        !href.startsWith('#') && !href.startsWith('javascript:')) {
                        if (target.getAttribute('target') === '_blank') {
                            e.preventDefault();
                            e.stopPropagation();
                            console.log('[NatiStream] Lien externe bloqué: ' + href);
                            return false;
                        }
                    }
                }
                target = target.parentElement;
            }
        }, true);

        // Bloquer les notifications push
        if (window.Notification) {
            window.Notification.requestPermission = function() {
                return Promise.resolve('denied');
            };
        }

        // Désactiver le service worker des pubs
        if (navigator.serviceWorker) {
            navigator.serviceWorker.register = function() {
                return Promise.reject('blocked');
            };
        }

        console.log('[NatiStream] Protection anti-pub activée');
        """
    }

    static var postLoadScript: String {
        """
        // === NETTOYAGE VISUEL DU SITE ===
        (function() {
            // CSS pour masquer toutes les pubs et éléments indésirables
            var style = document.createElement('style');
            style.textContent = `
                /* Fond noir partout */
                body, html { background: #000 !important; }

                /* Masquer les pubs */
                .ads, .ad, .ad-container, .ad-wrapper, .ad-slot, .ad-banner,
                [class*="pub"], [class*="advert"], [class*="banner-ad"],
                [class*="ad-"], [class*="-ad"], [class*="ads-"],
                [id*="ad-"], [id*="ads-"], [id*="advert"],
                [id*="banner"], [id*="pub"],
                iframe[src*="ad"], iframe[src*="pop"], iframe[src*="banner"],
                iframe[src*="doubleclick"], iframe[src*="syndication"],
                .popup, .popover, .modal-backdrop, .overlay-ad,
                [class*="popup"], [class*="modal"][class*="ad"],
                [class*="overlay"][class*="ad"],
                [class*="cookie"], [class*="consent"], [class*="gdpr"],
                [class*="notification-bar"], [class*="push"],
                div[style*="z-index: 9999"], div[style*="z-index:9999"],
                div[style*="z-index: 99999"], div[style*="z-index:99999"],
                div[style*="position: fixed"][style*="z-index"],
                .sticky-ad, .floating-ad,
                /* Masquer les promos VIP et les bandeaux */
                [class*="promo"], [class*="upgrade"], [class*="premium-banner"],
                [class*="vip-banner"], [class*="subscription"],
                /* Masquer Telegram et liens sociaux intrusifs */
                [href*="t.me"], [href*="telegram"],
                /* Scrollbar invisible */
                ::-webkit-scrollbar { display: none !important; }
                * { scrollbar-width: none !important; }
            `;
            document.head.appendChild(style);

            // Supprimer les éléments pub du DOM
            function removeAds() {
                var selectors = [
                    'iframe[src*="ad"]', 'iframe[src*="pop"]',
                    'iframe[src*="doubleclick"]', 'iframe[src*="syndication"]',
                    '.ad', '.ads', '[class*="pub"]', '[class*="advert"]',
                    '[class*="popup"]', '[class*="modal-ad"]',
                    'div[id*="ad-"]', 'div[id*="ads"]',
                    'a[href*="ad."]', 'a[href*="tracker"]',
                ];
                selectors.forEach(function(sel) {
                    document.querySelectorAll(sel).forEach(function(el) {
                        el.remove();
                    });
                });

                // Supprimer les divs avec z-index très élevé (overlay pub)
                document.querySelectorAll('div').forEach(function(div) {
                    var style = window.getComputedStyle(div);
                    var zIndex = parseInt(style.zIndex);
                    if (zIndex > 9000 && style.position === 'fixed') {
                        var rect = div.getBoundingClientRect();
                        // Si c'est un overlay plein écran, c'est probablement une pub
                        if (rect.width > window.innerWidth * 0.5 && rect.height > window.innerHeight * 0.3) {
                            div.remove();
                        }
                    }
                });
            }

            removeAds();
            setInterval(removeAds, 2000);

            // Observer les nouveaux éléments ajoutés (pubs dynamiques)
            var observer = new MutationObserver(function(mutations) {
                mutations.forEach(function(m) {
                    m.addedNodes.forEach(function(node) {
                        if (node.nodeType !== 1) return;
                        var tag = (node.tagName || '').toLowerCase();
                        var cls = (node.className || '').toLowerCase();
                        var id = (node.id || '').toLowerCase();

                        // Supprimer les iframes publicitaires
                        if (tag === 'iframe') {
                            var src = (node.src || '').toLowerCase();
                            if (src.includes('ad') || src.includes('pop') || src.includes('banner') ||
                                src.includes('doubleclick') || src.includes('syndication') || src === '') {
                                node.remove();
                                return;
                            }
                        }

                        // Supprimer les divs pub
                        if (cls.includes('ad') || cls.includes('pub') || cls.includes('popup') ||
                            cls.includes('banner') || cls.includes('overlay') ||
                            id.includes('ad') || id.includes('pub') || id.includes('popup')) {
                            // Vérifier que ce n'est pas le contenu principal
                            if (!cls.includes('player') && !cls.includes('video') && !cls.includes('content')) {
                                node.remove();
                            }
                        }
                    });
                });
            });
            observer.observe(document.body || document.documentElement, {
                childList: true, subtree: true
            });

            // === DÉTECTION DES VIDÉOS ===
            // Intercepter les requêtes réseau pour trouver les sources vidéo
            var _origXHROpen = XMLHttpRequest.prototype.open;
            XMLHttpRequest.prototype.open = function(method, url) {
                if (typeof url === 'string') {
                    var lower = url.toLowerCase();
                    if (lower.includes('.m3u8') || lower.includes('.mp4') || lower.includes('.mkv') ||
                        lower.includes('.webm') || lower.includes('/manifest') || lower.includes('/playlist') ||
                        lower.includes('video') && (lower.includes('stream') || lower.includes('source'))) {
                        window.webkit.messageHandlers.natiHandler.postMessage({
                            type: 'videoSource', url: url, quality: 'auto'
                        });
                    }
                }
                _origXHROpen.apply(this, arguments);
            };

            // Intercepter fetch aussi
            var _origFetch = window.fetch;
            window.fetch = function(input) {
                var url = typeof input === 'string' ? input : (input && input.url ? input.url : '');
                if (url) {
                    var lower = url.toLowerCase();
                    if (lower.includes('.m3u8') || lower.includes('.mp4') || lower.includes('.mkv') ||
                        lower.includes('.webm') || lower.includes('/manifest') || lower.includes('/playlist')) {
                        window.webkit.messageHandlers.natiHandler.postMessage({
                            type: 'videoSource', url: url, quality: 'auto'
                        });
                    }
                }
                return _origFetch.apply(this, arguments);
            };

            // Observer les éléments vidéo
            function detectVideoElements() {
                document.querySelectorAll('video, source').forEach(function(el) {
                    var src = el.src || el.currentSrc || el.getAttribute('src');
                    if (src && src.length > 10) {
                        window.webkit.messageHandlers.natiHandler.postMessage({
                            type: 'videoElement', url: src
                        });
                    }
                });
            }

            var videoObserver = new MutationObserver(function(mutations) {
                detectVideoElements();
            });
            videoObserver.observe(document.body || document.documentElement, {
                childList: true, subtree: true, attributes: true, attributeFilter: ['src']
            });
            setInterval(detectVideoElements, 3000);

            // Envoyer le titre de la page
            window.webkit.messageHandlers.natiHandler.postMessage({
                type: 'pageInfo',
                title: document.title,
                url: window.location.href
            });

            console.log('[NatiStream] Interface nettoyée + détection vidéo active');
        })();
        """
    }

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var parent: NatiWebView
        weak var webView: WKWebView?
        private var allowedHosts: Set<String> = ["natistream.fr", "www.natistream.fr"]
        private var pendingNavigation: URL?

        init(_ parent: NatiWebView) {
            self.parent = parent
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any],
                  let type = body["type"] as? String else { return }

            switch type {
            case "videoSource", "videoElement":
                if let urlString = body["url"] as? String, let url = URL(string: urlString) {
                    DispatchQueue.main.async {
                        self.parent.onVideoDetected?(url)
                    }
                }
            case "pageInfo":
                if let title = body["title"] as? String {
                    DispatchQueue.main.async {
                        self.parent.onTitleChange?(title)
                    }
                }
            default: break
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            let urlStr = url.absoluteString.lowercased()
            let host = url.host?.lowercased() ?? ""

            // Bloquer les domaines publicitaires
            for adDomain in NatiWebView.adDomains {
                if host.contains(adDomain) {
                    decisionHandler(.cancel)
                    return
                }
            }

            // Bloquer les patterns d'URL publicitaires
            for pattern in NatiWebView.adURLPatterns {
                if urlStr.contains(pattern.lowercased()) {
                    decisionHandler(.cancel)
                    return
                }
            }

            // Bloquer les popups et redirections externes non désirées
            if navigationAction.navigationType == .other && navigationAction.targetFrame == nil {
                decisionHandler(.cancel)
                return
            }

            // Bloquer les schémas suspects
            if urlStr.hasPrefix("intent:") || urlStr.hasPrefix("market:") || urlStr.hasPrefix("fb:") {
                decisionHandler(.cancel)
                return
            }

            // Bloquer les data URIs suspects (souvent utilisés pour des redirections)
            if urlStr.hasPrefix("data:text/html") && urlStr.contains("script") {
                decisionHandler(.cancel)
                return
            }

            // Autoriser natistream et les hébergeurs vidéo légitimes
            let allowedVideoHosts = [
                "natistream.fr", "www.natistream.fr",
                "voe.sx", "filemoon.sx", "streamtape.com",
                "doodstream.com", "mixdrop.co", "upstream.to",
                "vidoza.net", "mp4upload.com", "streamsb.net",
                "embedsito.com", "uqload.to", "vudeo.ws",
                "supervideo.tv", "netu.tv", "hqq.tv",
                "cloudemb.com", "gdriveplayer.to",
            ]

            let isAllowed = allowedVideoHosts.contains(where: { host.contains($0) })
            let isNatistream = host.contains("natistream.fr")

            if !isAllowed && !isNatistream && navigationAction.navigationType == .linkActivated {
                // C'est un lien externe non vidéo — potentiellement une pub
                if !host.isEmpty && !urlStr.contains("player") && !urlStr.contains("embed") && !urlStr.contains("video") {
                    decisionHandler(.cancel)
                    return
                }
            }

            parent.onNavigationChange?(url)
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if let response = navigationResponse.response as? HTTPURLResponse {
                let url = response.url?.absoluteString.lowercased() ?? ""
                // Bloquer les redirections vers des pages de pub
                if response.statusCode == 302 || response.statusCode == 301 {
                    let location = response.value(forHTTPHeaderField: "Location")?.lowercased() ?? ""
                    for adDomain in NatiWebView.adDomains {
                        if location.contains(adDomain) {
                            decisionHandler(.cancel)
                            return
                        }
                    }
                }
            }
            decisionHandler(.allow)
        }

        // Bloquer les popups
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            guard let url = navigationAction.request.url else { return nil }
            let host = url.host?.lowercased() ?? ""

            // Si c'est un lien natistream ou un embed vidéo, le charger dans la même vue
            if host.contains("natistream.fr") || host.contains("player") || host.contains("embed") {
                webView.load(navigationAction.request)
            }
            // Sinon, bloquer le popup
            return nil
        }

        // Bloquer les alertes JavaScript des pubs
        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            completionHandler()
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            completionHandler(false)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.evaluateJavaScript(NatiWebView.postLoadScript)
        }
    }
}

// Version simplifiée sans binding
struct SimpleNatiWebView: UIViewRepresentable {
    let url: URL
    var onVideoDetected: ((URL) -> Void)?

    func makeCoordinator() -> NatiWebView.Coordinator {
        let wrapper = NatiWebView(
            url: url,
            onVideoDetected: onVideoDetected,
            webViewRef: .constant(nil)
        )
        return NatiWebView.Coordinator(wrapper)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsPictureInPictureMediaPlayback = true

        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        let script1 = WKUserScript(source: NatiWebView.masterInjectionScript, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        let script2 = WKUserScript(source: NatiWebView.postLoadScript, injectionTime: .atDocumentEnd, forMainFrameOnly: false)
        config.userContentController.addUserScript(script1)
        config.userContentController.addUserScript(script2)
        config.userContentController.add(context.coordinator, name: "natiHandler")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1"

        context.coordinator.webView = webView
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}
