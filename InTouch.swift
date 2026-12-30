import UIKit
import WebKit
import Security
import ImageIO
import ObjectiveC.runtime
import AVFoundation
import Metal
import CoreMotion
import PhotosUI
import Photos
import Contacts
import UniformTypeIdentifiers
import CoreImage
import AudioToolbox
import QuickLook
#if canImport(WebRTC)
import WebRTC
#endif

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        nativeWarmWall()
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = InTouchViewController()
        window = w
        w.makeKeyAndVisible()
        return true
    }
}

final class InTouchViewController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, UIGestureRecognizerDelegate, PHPickerViewControllerDelegate {
    private var dialogCancel = "Cancel"
    private var web: WKWebView!
    private var ready = false
    private var nativeChat: NativeChatController?
    private var nativeSuppressed = false
    private var chatUnderlay: UIView?
    private var pendingUnderlay: UIView?,pendingSince:CFTimeInterval=0
    private var savedListUnderlay:UIView?
    private var profileReturnPending=false
    // While the app holds the chat under its profile, the back swipe is the app's own: the page must not move a second copy.
    private var retainedProfileChat:NativeChatController? {
        didSet {if (oldValue == nil) != (retainedProfileChat == nil) {web.evaluateJavaScript("window.itNativeProfile=\(retainedProfileChat != nil);0",completionHandler:nil)}}
    }
    private var profilePopInProgress=false
    private var profileTransitionRunning=false
    private var webIsChatProfile=false
    private var webBottom: NSLayoutConstraint!
    private var offsetObservation: NSKeyValueObservation?
    private var keyboardInset: CGFloat = 0
    private var lastTarget: CGFloat = -1
    private var keyboardDisplayLink: CADisplayLink?
    private let keyboardDriver = UIView(frame: CGRect(x: 0, y: -2, width: 1, height: 1))
    private var keyboardGeneration = 0
    private var keyboardTo: CGFloat = 0
    // On the lists the page glides the tabs itself, on the render server, and changes its height once, out of sight.
    private var webTabs = false, riding = false, rideStart: CFTimeInterval = 0, rideFrom: CGFloat = 0, rideLength = 0.0
    private var rideSeen: [(Double, Double)] = []
    private var rideCurve = UserDefaults.standard.array(forKey: "itKeyboardCurve") as? [Double] ?? []
    private var dark = UserDefaults.standard.object(forKey:"itDarkMode") as? Bool ?? (UITraitCollection.current.userInterfaceStyle == .dark)
    private var lastGeometry = ""
    override var preferredStatusBarStyle: UIStatusBarStyle { dark && ink != "dark" || ink == "light" || viewerOn || desk.screen?.covers == true ? .lightContent : .darkContent }
    private var ink = ""
    override var prefersStatusBarHidden: Bool { false }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = dark ? .dark : .light
        view.backgroundColor = dark ? UIColor(white:0.07,alpha:1):.white
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.preferredContentMode = .mobile
        config.applicationNameForUserAgent = "InTouchNative/400"
        config.userContentController.addUserScript(WKUserScript(source: Self.languageScript(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        if CallLine.there {config.userContentController.addUserScript(WKUserScript(source:"window.itCallLine=true",injectionTime:.atDocumentStart,forMainFrameOnly:true))}
        let bridge = """
        (() => {
          const send = () => window.webkit.messageHandlers.intouch.postMessage({
            type: 'theme', dark: document.documentElement.classList.contains('itx-dark')
          });
          let prev;
          const sync = () => {
            const next = document.documentElement.classList.contains('itx-dark');
            if (next !== prev) { prev = next; send(); }
          };
          new MutationObserver(sync).observe(document.documentElement, {attributes:true, attributeFilter:['class']});
          sync();
        })();
        """
        config.userContentController.addUserScript(WKUserScript(source:"window.itMelt472=true;window.itPals483=true;window.itView487=true;window.itCam490=true;window.itCam493=true;window.itShare494=true;window.itStory496=true",injectionTime:.atDocumentStart,forMainFrameOnly:true))
        config.userContentController.addUserScript(WKUserScript(source:"window.itSF492={"+PageSigns.all.map {"'\($0)':'\($1)'"}.joined(separator:",")+"}",injectionTime:.atDocumentStart,forMainFrameOnly:true))
        let plate=UISwitch().frame.size
        config.userContentController.addUserScript(WKUserScript(source:"window.itTone478=true;window.itPads478={w:\(plate.width),h:\(plate.height)}",injectionTime:.atDocumentStart,forMainFrameOnly:true))
        if nativeSystemBars {config.userContentController.addUserScript(WKUserScript(source:"window.itSystemBars=true",injectionTime:.atDocumentStart,forMainFrameOnly:true))}
        config.userContentController.addUserScript(WKUserScript(source: bridge, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        config.userContentController.add(self, name: "intouch")
        config.userContentController.addUserScript(WKUserScript(source: Self.chatBridge, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque=false;web.backgroundColor=view.backgroundColor;web.scrollView.backgroundColor=view.backgroundColor;web.underPageBackgroundColor=view.backgroundColor
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.contentInset = .zero
        web.scrollView.bounces = false
        web.scrollView.alwaysBounceVertical = false
        web.scrollView.alwaysBounceHorizontal = false
        web.scrollView.showsVerticalScrollIndicator = false
        web.scrollView.showsHorizontalScrollIndicator = false
        web.scrollView.keyboardDismissMode = .none
        web.scrollView.isScrollEnabled = false
        web.scrollView.scrollsToTop = false
        offsetObservation = web.scrollView.observe(\.contentOffset, options: [.new]) { scroll, _ in
            if abs(scroll.contentOffset.x) > 0.5 || abs(scroll.contentOffset.y) > 0.5 {
                scroll.setContentOffset(.zero, animated: false)
            }
        }
        web.scrollView.setContentOffset(.zero, animated: false)
        web.inputAssistantItem.leadingBarButtonGroups = []
        web.inputAssistantItem.trailingBarButtonGroups = []
        web.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(web)
        let profilePan=UIPanGestureRecognizer(target:self,action:#selector(profilePanBack(_:)))
        profilePan.delegate=self;profilePan.maximumNumberOfTouches=1;web.addGestureRecognizer(profilePan)
        keyboardDriver.isUserInteractionEnabled = false
        keyboardDriver.accessibilityElementsHidden = true
        keyboardDriver.alpha = 0.01
        view.addSubview(keyboardDriver)
        webBottom = web.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        NSLayoutConstraint.activate([
            web.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            web.topAnchor.constraint(equalTo: view.topAnchor),
            webBottom
        ])
        let keys=CameraKeys(frame:view.bounds);keys.autoresizingMask=[.flexibleWidth,.flexibleHeight];view.insertSubview(keys,aboveSubview:web);cameraKeys=keys
        keys.say={[weak self] what,id in self?.web.evaluateJavaScript("window.it492&&it492('\(what)','\(id)');0",completionHandler:nil)}
        if nativeSystemBars {bars=SystemBars(web:web,host:view);bars?.tap={[weak self] what,at in self?.meltAway();self?.web.evaluateJavaScript("window.it461&&it461('\(what)',\(at));0",completionHandler:nil)}}
        removeFormAccessory(in: web)
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(refreshLanguages), name: UIApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardWillChange(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardWillChange(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardDidChange(_:)), name: UIResponder.keyboardDidChangeFrameNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardDidChange(_:)), name: UIResponder.keyboardDidHideNotification, object: nil)
        loadLocal()
    }
    // WebKit's actual text responder owns the accessory.
    private func removeFormAccessory(in node: UIView) {
        if let cls = object_getClass(node) {
            let name = NSStringFromClass(cls)
            if name == "WKContentView" || name.hasSuffix(".WKContentView") {
                let selector = #selector(getter: UIResponder.inputAccessoryView)
                let subclassName = name.replacingOccurrences(of: ".", with: "_") + "_InTouchNoAccessory"
                if let existing = NSClassFromString(subclassName) {
                    object_setClass(node, existing)
                } else if let subclass = objc_allocateClassPair(cls, subclassName, 0) {
                    let block: @convention(block) (AnyObject) -> UIView? = { _ in nil }
                    let imp = imp_implementationWithBlock(block)
                    if class_addMethod(subclass, selector, imp, "@@:") {
                        objc_registerClassPair(subclass)
                        object_setClass(node, subclass)
                    } else {
                        imp_removeBlock(imp)
                        objc_disposeClassPair(subclass)
                    }
                }
                node.inputAssistantItem.leadingBarButtonGroups = []
                node.inputAssistantItem.trailingBarButtonGroups = []
                return
            }
        }
        for child in node.subviews { removeFormAccessory(in: child) }
    }
    private func loadLocal() {
        removeNativeChat(animated: false);barsSeen(1)
        if let chat=retainedProfileChat {chat.willMove(toParent:nil);chat.view.removeFromSuperview();chat.removeFromParent();retainedProfileChat=nil};savedListUnderlay?.removeFromSuperview();savedListUnderlay=nil;profileReturnPending=false;profilePopInProgress=false;web.transform = .identity
        nativeSuppressed = false
        guard let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Web") else { return }
        ready = false
        lastGeometry = ""
        web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }
    private lazy var strip:TopStrip={let s=TopStrip();s.up={[weak self] in self?.toBeginning()};return s}()
    fileprivate func toBeginning(){
        guard presentedViewController==nil else{return}
        // Whoever stands in the middle of the screen is the one that is being read.
        if let chat=nativeChat,let hit=view.hitTest(CGPoint(x:view.bounds.midX,y:view.bounds.midY),with:nil),hit.isDescendant(of:chat.view) {chat.toBeginning();return}
        web.evaluateJavaScript("window.it476Top&&it476Top();0",completionHandler:nil)
    }
    private func layStrip(){
        guard let w=view.window else{return}
        if strip.superview !== view {view.addSubview(strip)} else if view.subviews.last !== strip {view.bringSubviewToFront(strip)}
        let frame=CGRect(x:0,y:0,width:view.bounds.width,height:max(20,w.safeAreaInsets.top));if strip.frame != frame {strip.frame=frame}
    }
    override func viewDidLayoutSubviews() {
        layStrip()
        super.viewDidLayoutSubviews()
        sendGeometry()
        if keyboardDisplayLink == nil { removeFormAccessory(in: web) }
    }
    private func sendGeometry() {
        guard ready, web.bounds.height > 100 else { return }
        let insets = view.safeAreaInsets
        let geometry = "\(Int(insets.top)):\(Int(insets.bottom))"
        guard geometry != lastGeometry else { return }
        lastGeometry = geometry
        let js = "document.documentElement.style.setProperty('--it-native-top','\(insets.top)px');document.documentElement.style.setProperty('--it-native-bottom','\(insets.bottom)px');window.v573Layout?.();"
        web.evaluateJavaScript(js, completionHandler: nil)
    }
    private func sendKeyboard(_ duration: Double, curve: Int) {
        guard ready, web.bounds.height > 100 else { return }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let glide = riding && duration > 10 ? "[" + rideCurve.map{String(format:"%.4f",$0)}.joined(separator:",") + "]" : "null"
        let js = "window.itKeyboardFrame?.(\(keyboardInset),\(duration),\(web.bounds.height),\(now),\(curve),\(glide));"
        web.evaluateJavaScript(js, completionHandler: nil)
    }
    private func updateInset(_ n: Notification) -> Bool {
        guard let info = n.userInfo else { return false }
        if let local = info[UIResponder.keyboardIsLocalUserInfoKey] as? NSNumber, !local.boolValue { return false }
        if n.name == UIResponder.keyboardWillHideNotification || n.name == UIResponder.keyboardDidHideNotification {
            keyboardInset = 0
            return true
        }
        guard let rect = info[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue,
              let window = view.window else { return false }
        let frame = view.convert(rect.cgRectValue, from: window.screen.coordinateSpace)
        let overlap = view.bounds.intersection(frame)
        keyboardInset = overlap.isNull || frame.maxY < view.bounds.maxY - 1 ? 0 : max(0, overlap.height)
        return true
    }
    // UIKit drives an invisible position using the keyboard's own animation transaction.
    // Sample its presentation layer, not a separately estimated spring.
    private func setKeyboardViewport(_ inset: CGFloat) {
        let scale = view.window?.screen.scale ?? 2
        let next = -(max(0, inset) * scale).rounded() / scale
        guard abs(webBottom.constant - next) > 0.001 else { return }
        webBottom.constant = next
        UIView.performWithoutAnimation {
            self.view.layoutIfNeeded()
            if self.web.scrollView.contentOffset != .zero {
                self.web.scrollView.setContentOffset(.zero, animated: false)
            }
        }
    }
    private func finishKeyboard(_ generation: Int) {
        guard generation == keyboardGeneration else { return }
        keyboardDisplayLink?.invalidate()
        keyboardDisplayLink = nil
        if riding { riding = false; learnKeyboard() }
        setKeyboardViewport(keyboardTo)
        sendKeyboard(0, curve: 0)
    }
    // The system's own curve as it was seen on this phone: the next glide follows it exactly.
    private func learnKeyboard() {
        let seen = rideSeen; rideSeen = []
        guard rideLength > 0.1, seen.count > 9, let last = seen.last, last.0 > 0.8, last.1 > 0.97 else { return }
        var curve: [Double] = [], at = 0
        for i in 0...24 {
            let t = Double(i) / 24
            while at < seen.count && seen[at].0 < t { at += 1 }
            let a = at == 0 ? (0.0, 0.0) : seen[at-1], b = at < seen.count ? seen[at] : (1.0, 1.0)
            curve.append(min(1, max(curve.last ?? 0, b.0 - a.0 < 0.0001 ? b.1 : a.1 + (b.1 - a.1) * (t - a.0) / (b.0 - a.0))))
        }
        curve[0] = 0; curve[24] = 1; rideCurve = curve
        UserDefaults.standard.set(curve, forKey: "itKeyboardCurve")
    }
    @objc private func keyboardTick(_ link: CADisplayLink) {
        guard let position = keyboardDriver.layer.presentation()?.position.y else { return }
        if riding {
            if web.scrollView.contentOffset != .zero { web.scrollView.setContentOffset(.zero, animated: false) }
            let t = (CACurrentMediaTime() - rideStart) / max(0.01, rideLength), way = keyboardTo - rideFrom
            if t > 0, t <= 1, abs(way) > 100 { rideSeen.append((t, Double((position - rideFrom) / way))) }
            return
        }
        setKeyboardViewport(position)
    }
    @objc private func keyboardWillChange(_ n: Notification) {
        guard nativeChat == nil || editing495 else { return }
        guard updateInset(n) else { return }
        guard abs(lastTarget - keyboardInset) > 0.5 else { return }
        lastTarget = keyboardInset
        let duration = (n.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0.25
        let curve = (n.userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? NSNumber)?.intValue ?? 7
        keyboardGeneration += 1
        let generation = keyboardGeneration
        keyboardDisplayLink?.invalidate()
        keyboardDisplayLink = nil
        let from = riding ? keyboardDriver.layer.presentation()?.position.y ?? -webBottom.constant : -webBottom.constant
        keyboardDriver.layer.removeAllAnimations()
        UIView.performWithoutAnimation {
            self.keyboardDriver.center.y = from
        }
        keyboardTo = keyboardInset
        riding = webTabs && duration > 0.01 && !UIAccessibility.isReduceMotionEnabled && abs(from - keyboardTo) >= 0.5 && (webBottom.constant > -0.5 || keyboardTo < 0.5)
        rideSeen = []; rideStart = CACurrentMediaTime(); rideFrom = from; rideLength = duration
        // The page hears of it first and is ready when it gets its full height back under the leaving keyboard.
        sendKeyboard(duration * 1000, curve: curve)
        if riding && keyboardTo < 0.5 { setKeyboardViewport(0) }
        if duration <= 0.01 || UIAccessibility.isReduceMotionEnabled || abs(from - keyboardTo) < 0.5 {
            keyboardDriver.center.y = keyboardTo
            finishKeyboard(generation)
            return
        }
        let link = CADisplayLink(target: self, selector: #selector(keyboardTick(_:)))
        let fps = Float(view.window?.screen.maximumFramesPerSecond ?? 60)
        // WebKit layout is a cross-process operation; avoid forcing 120 layouts/second.
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, fps), maximum: min(60, fps), preferred: min(60, fps))
        keyboardDisplayLink = link
        link.add(to: .main, forMode: .common)
        let options = UIView.AnimationOptions(rawValue: UInt(max(0, curve)) << 16).union([.beginFromCurrentState, .allowUserInteraction])
        UIView.animate(withDuration: duration, delay: 0, options: options, animations: {
            self.keyboardDriver.center.y = self.keyboardTo
        }, completion: { [weak self] _ in
            self?.finishKeyboard(generation)
        })
    }
    @objc private func keyboardDidChange(_ n: Notification) {
        guard nativeChat == nil else { return }
        guard updateInset(n) else { return }
        if keyboardDisplayLink != nil {
            // Ignore obsolete notifications from an interrupted show/hide.
            if abs(keyboardInset - keyboardTo) > 0.5 { keyboardInset = keyboardTo }
            return
        }
        lastTarget = keyboardInset
        keyboardTo = keyboardInset
        setKeyboardViewport(keyboardInset)
        sendKeyboard(0, curve: 0)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        removeFormAccessory(in: web)
        sendGeometry()
        sendKeyboard(0, curve: 0)
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { loadLocal() }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "intouch", message.frameInfo.isMainFrame, let body = message.body as? [String: Any] else { return }
        if body["type"] as? String == "sessionVault" {
            guard message.frameInfo.request.url?.isFileURL==true,let requestID=body["id"] as? String,let op=body["op"] as? String else{return}
            let key:[String:Any]=[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"com.itx.mobile.session",kSecAttrAccount as String:"intouch-v258"]
            var value="", status:OSStatus=errSecSuccess
            if op=="load" {
                var query=key;query[kSecReturnData as String]=true;query[kSecMatchLimit as String]=kSecMatchLimitOne
                var item:CFTypeRef?;status=SecItemCopyMatching(query as CFDictionary,&item)
                if let data=item as? Data {value=String(data:data,encoding:.utf8) ?? ""}
                if status==errSecItemNotFound {status=errSecSuccess}
            } else if op=="save",let payload=body["value"] as? String,payload.utf8.count<65536 {
                let bytes=Data(payload.utf8);status=SecItemUpdate(key as CFDictionary,[kSecValueData as String:bytes] as CFDictionary)
                if status==errSecItemNotFound {var item=key;item[kSecValueData as String]=bytes;item[kSecAttrAccessible as String]=kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;status=SecItemAdd(item as CFDictionary,nil)}
            } else if op=="clear" {status=SecItemDelete(key as CFDictionary);if status==errSecItemNotFound{status=errSecSuccess}}
            else {status=errSecParam}
            if let data=try? JSONSerialization.data(withJSONObject:[requestID,Int(status),value]),let json=String(data:data,encoding:.utf8){web.evaluateJavaScript("window.it258VaultResult?.apply(null,\(json))")}
            return
        }
        if body["type"] as? String == "locale", let cancel = body["cancel"] as? String {
            dialogCancel = cancel
            return
        }
        if body["type"] as? String == "nativeChatPreview" {
            if nativeChat == nil { pendingUnderlay = pageSeen();pendingSince=CACurrentMediaTime() }
            return
        }
        if body["type"] as? String == "wall480" {
            let wall=(body["wall"] as? NSNumber)?.intValue ?? 0,hour=body["hour"] as? String ?? "",soft=body["soft"] as? Bool == true,name="\(body["dark"] as? Bool == true ? "dark":"light")-\(wall)-1"
            LiveWallpaperView.warm(wall,hour+(soft ? "~":"")){
                if soft || !hour.isEmpty {return nativePhotoWall(name,hour:hour,soft:false,small:soft)?.cgImage}
                return nativeWallpaper(name).flatMap{UIImage(contentsOfFile:$0.path)?.cgImage}
            }
            return
        }
        if body["type"] as? String == "nativeChat" { receiveNativeChat(body); return }
        if body["type"] as? String == "call" { desk.show(body,in:view.window); return }
        if body["type"] as? String == "rtc" { line(body); return }
        if body["type"] as? String == "sysUnder" { bars?.under((body["v"] as? NSNumber)?.doubleValue ?? 1,soft:body["soft"] as? Bool == true); return }
        if body["type"] as? String == "melt",body["off"] as? Bool == true { meltAway();return }
        if body["type"] as? String == "melt" { melt(body["at"] as? [Double],dark:body["dark"] as? Bool); return }
        if body["type"] as? String == "switches" {
            if body["go"] as? Bool == true {melting?.removeFromSuperview();melting=nil;pads.leave()}
            pads.lay(body["list"] as? [[String:Any]] ?? [],over:web,dark:dark); return
        }
        if body["type"] as? String == "under" { takeUnder();return }
        if body["type"] as? String == "viewer" { photoKeys(body);return }
        if body["type"] as? String == "bar491" {
            ink=body["ink"] as? String ?? "";UIView.animate(withDuration:0.2){self.setNeedsStatusBarAppearanceUpdate()};return
        }
        if body["type"] as? String == "edit495" {editor(body["on"] as? Bool == true);return}
        if body["type"] as? String == "edit495send" {editorDone(photo:body["photo"] as? String ?? "",text:body["text"] as? String ?? "");return}
        if body["type"] as? String == "edit495gone" {editorDone(photo:"",text:body["text"] as? String ?? "");return}
        if body["type"] as? String == "lastPhoto496" {LastPhoto.look{[weak self] v in self?.web.evaluateJavaScript("window.it496Last&&it496Last('\(v)');0",completionHandler:nil)};return}
        if body["type"] as? String == "shield496" {shield(body["on"] as? Bool == true);return}
        if body["type"] as? String == "savePhoto",body["own"] as? Bool == true {
            let told:(Bool)->Void={[weak self] ok in self?.web.evaluateJavaScript("window.saved491&&saved491(\(ok));0",completionHandler:nil)}
            guard let raw=body["data"] as? String,let cut=raw.firstIndex(of:","),let data=Data(base64Encoded:String(raw[raw.index(after:cut)...])) else{told(false);return}
            if body["video"] as? Bool == true {NativePhotoSaver.film(data,told)} else if let image=UIImage(data:data) {NativePhotoSaver.save(image,told)} else {told(false)}
            return
        }
        if body["type"] as? String == "savePhoto" {
            let keys=viewerKeys
            guard let raw=body["data"] as? String,let cut=raw.firstIndex(of:","),let data=Data(base64Encoded:String(raw[raw.index(after:cut)...])),let image=UIImage(data:data) else{keys?.saved(false);return}
            NativePhotoSaver.save(image){[weak keys] ok in keys?.saved(ok)};return
        }
        if body["type"] as? String == "tone" { if nativeChat?.recorder == nil {tones.play(body)}; return }
        if body["type"] as? String == "file" { files.take(body,from:self); return }
        if body["type"] as? String == "fileGo" { nativeChat?.fileGo(body); return }
        if body["type"] as? String == "painted",let id=(body["id"] as? NSNumber)?.intValue { webPainted(id); return }
        if body["type"] as? String == "tabs" { webTabs = body["on"] as? Bool == true; return }
        if body["type"] as? String == "profileClose" { closeProfile(); return }
        if body["type"] as? String == "pickWall" { pickWall(); return }
        if body["type"] as? String == "contacts" { phonebook(ask:body["ask"] as? Bool == true); return }
        if body["type"] as? String == "appSettings" { if let url=URL(string:UIApplication.openSettingsURLString) {UIApplication.shared.open(url)}; return }
        if body["type"] as? String == "shareFile" {
            // A film, a voice or the card of a post, lent to another app as a file.
            guard presentedViewController == nil,let raw=body["data"] as? String,let cut=raw.firstIndex(of:","),let data=Data(base64Encoded:String(raw[raw.index(after:cut)...])) else{return}
            let name=(body["name"] as? String ?? "InTouch.jpg").replacingOccurrences(of:"/",with:"_"),home=FileManager.default.temporaryDirectory.appendingPathComponent("share-"+UUID().uuidString,isDirectory:true),file=home.appendingPathComponent(name)
            do {try FileManager.default.createDirectory(at:home,withIntermediateDirectories:true);try data.write(to:file)} catch {return}
            let sheet=UIActivityViewController(activityItems:[file],applicationActivities:nil)
            sheet.completionWithItemsHandler={_,_,_,_ in try? FileManager.default.removeItem(at:home)}
            sheet.popoverPresentationController?.sourceView=view;sheet.popoverPresentationController?.sourceRect=CGRect(x:view.bounds.midX,y:view.bounds.midY,width:1,height:1)
            present(sheet,animated:true);return
        }
        if body["type"] as? String == "share", let text=body["text"] as? String, presentedViewController == nil {
            let sheet=UIActivityViewController(activityItems:[text],applicationActivities:nil)
            sheet.popoverPresentationController?.sourceView=view;sheet.popoverPresentationController?.sourceRect=CGRect(x:view.bounds.midX,y:view.bounds.midY,width:1,height:1)
            present(sheet,animated:true);return
        }
        if body["type"] as? String == "sms" {
            var parts=URLComponents();parts.scheme="sms";parts.path=body["to"] as? String ?? ""
            if let text=(body["text"] as? String)?.addingPercentEncoding(withAllowedCharacters:.alphanumerics),let start=parts.string,let url=URL(string:start+"&body="+text) {UIApplication.shared.open(url)}
            return
        }
        if body["type"] as? String == "sysBars" {bars?.show(body,still:nativeChat != nil || !web.transform.isIdentity || retainedProfileChat != nil);return}
        if body["type"] as? String == "sysDrag" {bars?.drag(body);cameraKeys?.drag(body);return}
        if body["type"] as? String == "cam492" {cameraKeys?.show(body);return}
        if body["type"] as? String == "cam492pop" {UIImpactFeedbackGenerator(style:.soft).impactOccurred();return}
        if body["type"] as? String == "sysAsk" {ask(body);return}
        if body["type"] as? String == "tilt" { tilt(body["on"] as? Bool == true); return }
        if body["type"] as? String == "ownWall" {
            if let stamp=body["stamp"] as? String,let text=body["data"] as? String,let photo=Data(base64Encoded:text) {nativeKeepOwnWall(stamp,photo,body["keep"] as? [String] ?? [])}
            return
        }
        if body["type"] as? String == "wallReady" {
            if body["photo"] as? Bool == true {
                let key=body["key"] as? String ?? "",soft=body["blur"] as? Bool == true,hour=body["hour"] as? String ?? ""
                if soft || !hour.isEmpty {nativeWallDesk.async{_=nativePhotoWall(key,hour:hour,soft:soft)}}
                return
            }
            if let draw=body["draw"] as? [String:Any],let wall=(body["wall"] as? NSNumber)?.intValue {let dark=body["dark"] as? Bool == true;nativeWallDesk.async{_=nativeDrawnWall(draw,wall:wall,dark:dark)}}
            return
        }
        if body["type"] as? String == "profileState" { webIsChatProfile=body["active"] as? Bool == true;if body["left"] as? Bool == true {dropRetained()};return }
        if body["type"] as? String == "knock" {UIImpactFeedbackGenerator(style:.light).impactOccurred();return}
        if body["type"] as? String == "pals" {
            var over:UIViewController=self;while let next=over.presentedViewController,!next.isBeingDismissed {over=next}
            let sheet=NativePals(body);sheet.sent={[weak self] ids,text in guard let d=try? JSONSerialization.data(withJSONObject:[ids,text]),let j=String(data:d,encoding:.utf8) else{return};self?.web.evaluateJavaScript("it483Pals(...\(j));0",completionHandler:nil)};sheet.over={[weak self] in self?.web.evaluateJavaScript("window.it498Pals?.();0",completionHandler:nil)}
            over.present(sheet,animated:true);return
        }
        guard body["type"] as? String == "theme", let value = body["dark"] as? Bool else { return }
        guard dark != value else{return}
        dark = value;UserDefaults.standard.set(value,forKey:"itDarkMode")
        overrideUserInterfaceStyle = dark ? .dark : .light
        view.backgroundColor=dark ? UIColor(white:0.07,alpha:1):.white;web.backgroundColor=view.backgroundColor;web.scrollView.backgroundColor=view.backgroundColor;web.underPageBackgroundColor=view.backgroundColor
        setNeedsStatusBarAppearanceUpdate()
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url, let scheme = url.scheme?.lowercased(), ["http","https"].contains(scheme), navigationAction.navigationType == .linkActivated {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
        } else { decisionHandler(.allow) }
    }
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(frame.isMainFrame ? .grant : .deny)   // the phone itself has asked already
    }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(alert, animated: true)
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: dialogCancel, style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        present(alert, animated: true)
    }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: dialogCancel, style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak alert] _ in completionHandler(alert?.textFields?.first?.text) })
        present(alert, animated: true)
    }

    private static let chatBridge = """
    (() => {
      if (window.it211Installed) return;
      window.it211Installed = true;
      let scheduled = false, previous = '', previousScreen = '';
      const sendNative = value => window.webkit.messageHandlers.intouch.postMessage(value);
      function publish() {
        scheduled = false;
        try {
          if(screen!==previousScreen){previousScreen=screen;sendNative({type:'profileState',active:screen==='profile'});}
          const c = screen === 'chat' ? get() : null;
          // Web group chat uses participant identity, per-author runs, and the same actions as Android.
          if (!c || c.group || db.blocked.includes(c.id)) {
            if (previous !== '') { previous = ''; sendNative({type:'nativeChat',active:false,screen:screen}); }
            return;
          }
          const color = (selector, property, fallback) => {
            const node = document.querySelector(selector);
            return node ? getComputedStyle(node)[property] || fallback : fallback;
          };
          const selfName=typeof db.me==='string'?db.me:db.me?.name||itxT('You');
          const photoLabel=typeof it251PhotoLabel==='function'?it251PhotoLabel():itxT('Photo');
          const rows = c.m.map((m,i)=>({i, author:m.mine?selfName:(c.group?groupSender(c,m)?.name||c.name:c.name), text:m.system==='group-created'?itxT('Group created'):typeof it268Body==='function'?it268Body(m):String(m.t||''), time:String(m.at||''), mine:!!m.mine, read:!!m.mine&&(m.read===true||(!m.local&&m.read!==false)),
            date:String(m.date||''), day:demoDateLabel(m.date||'2013-08-14'), system:m.system||'',
            photo:typeof m.image==='string'?m.image:'', quoteImage:typeof m.quote?.image==='string'?m.quote.image:'', quoteOwn:!!m.quote?.self296, quote:m.quote?String(m.quote.name||'')+': '+String(m.quote.image?photoLabel:typeof it268Quote==='function'?it268Quote(m.quote):(m.quote.text||'')):''}));
          const v = {type:'nativeChat',active:true,uiLanguage:itxLanguage,
            uiWords:{reply:itxT('Reply'),copy:itxT('Copy'),forward:itxT('Forward'),delete:itxT('Delete'),cancel:itxT('Cancel'),camera:itxT('Camera'),photos:itxT('Gallery'),more:itxT('More'),view:itxT('View Photo'),remove:itxT('Remove photo'),close:itxT('Close')},
            id:c.id,name:c.name,status:presence(c),typing:typeof it268Active==='function'?it268Active(c):typing.has(c.id),live:presenceIsLive(c,presence(c)),
            selfName,photoLabel,today:demoDateLabel(localCalendarDate()),dark:!!db.prefs.darkMode, liveWall:db.prefs.liveWall!==false, wall:Number(db.prefs.wallpaper)||0, wallIcons:hasIcons(Number(db.prefs.wallpaper)||0), draft:c.draft||'', placeholder:itxT('Message'), back:itxT('Back'),
            rows, inColor:color('.message:not(.mine) .bubble','backgroundColor',''),outColor:color('.message.mine .bubble','backgroundColor',''),
            textColor:getComputedStyle(document.documentElement).getPropertyValue('--ink').trim(), fieldColor:color('.itx-composer-field','backgroundColor',''),
            accent: getComputedStyle(document.documentElement).getPropertyValue('--blue').trim(),
            avatarColor:Array.isArray(c.color)?c.color[0]:'#7296bd',avatarImage:document.querySelector('#nav .avatar img')?.src||''};
          const key = JSON.stringify([v.uiLanguage,v.id,v.name,v.status,v.avatarImage.length,v.avatarImage.slice(-56),v.typing,v.dark,v.wall,v.wallIcons,v.draft,v.rows.map(m=>[m.i,m.text,m.time,m.mine,m.read,m.date,m.photo.length,m.quote,m.quoteImage.length])]);
          if (key !== previous) { previous = key; sendNative(v); }
        } catch(e) { console.error('Native chat bridge',e); }
      }
      function schedule(){ if(!scheduled){scheduled=true;setTimeout(publish,0);} }
      document.addEventListener('pointerdown',e=>{const item=e.target.closest('[data-go=chat],[data-chat],[data-open],.row[data-id]');if(!item||screen==='chat')return;const id=item.dataset.open||item.dataset.chat||item.dataset.id;if(id&&db.chats.some(x=>x.group&&String(x.id)===id))return;sendNative({type:'nativeChatPreview'});},{capture:true,passive:true});
      window.addEventListener('click',e=>{if(screen!=='profile'||get()?.group||!e.target.closest('#nav .barbtn.back[data-act=chat]'))return;e.preventDefault();e.stopImmediatePropagation();sendNative({type:'profileClose'});},true);
      const root=document.getElementById('app');
      if(root)new MutationObserver(schedule).observe(root,{childList:true,subtree:true,characterData:true});
      const originalRender=render;render=function(){originalRender();schedule();};
      window.it211Action = (action,payload) => {
        if(action==='mention'&&screen==='chat'){window.it282Open?.(String(payload));publish();return;}
        if(action==='profileBack'&&screen==='profile'){if(groupProfileState?.mention){returnGroupAuthor();publish();return;}const was=hsSkip;hsSkip=true;try{go('chat')}finally{hsSkip=was}publish();return;}
        const c = screen==='chat'?get():null;
        if(!c)return;
        if(action==='typing'){window.it264Typing?.(c,payload===true);return;}
        if(action==='send'||action==='photo'||action==='reply'){
          const draft=document.getElementById('draft');
          const focus=draft?.focus;
          if(draft)draft.focus=()=>{};
          try {
            if(action==='send'){window.itNativeSendFast=true;window.itNativeOutgoing=typeof payload==='object'?payload:null;try{send(String(window.itNativeOutgoing?.text??payload??''),String(window.itNativeOutgoing?.photo||''))}finally{window.itNativeSendFast=false;window.itNativeOutgoing=null}}
            if(action==='photo')send('',String(payload||''));
            if(action==='reply')v57SetReply(c,c.m[Number(payload)]);
          } finally { if(draft&&focus)draft.focus=focus; }
        } else if(action==='draft'){c.draft=String(payload||'');itQueueSave();}
        else if(action==='back'||action==='profile'){const was=typeof hsSkip!=='undefined'?hsSkip:false;try{if(typeof hsSkip!=='undefined')hsSkip=true;nav.querySelector(action==='back'?'[data-act=back]':'[data-act=profile]')?.click();}finally{if(typeof hsSkip!=='undefined')hsSkip=was;}}
        else if(action==='forward'){msgIndex=Number(payload);if(c.m[msgIndex])openForward();}
        else if(action==='delete'){if(c.m[Number(payload)]){c.m.splice(Number(payload),1);save();render();}}
        else if(action==='cancelReply'){window.v57PendingReply=null;v57ShowReply();}
        else if(action==='legacy'||action==='sync'){previous='';}
        publish();
      };
      schedule();
    })();
    """
    private static func languageScript() -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: Array(Locale.preferredLanguages.prefix(24))),
              let json = String(data: data, encoding: .utf8) else { return "" }
        return "window.it266DeviceLanguages=" + json + ";"
    }

    @objc private func refreshLanguages() {
        web.evaluateJavaScript(Self.languageScript() + "if(window.it266RefreshLanguage)window.it266RefreshLanguage();", completionHandler: nil)
    }

    private func nativeAction(_ action: String, _ payload: Any = "") {
        guard let data = try? JSONSerialization.data(withJSONObject: [action,payload]),
              let json = String(data:data,encoding:.utf8) else { return }
        web.evaluateJavaScript("window.it211Action?.(...\(json));", completionHandler:nil)
    }
    func gestureRecognizerShouldBegin(_ gestureRecognizer:UIGestureRecognizer)->Bool {
        guard webIsChatProfile,retainedProfileChat != nil,!profileTransitionRunning,let pan=gestureRecognizer as? UIPanGestureRecognizer else{return false}
        let v=pan.velocity(in:view);return v.x>abs(v.y)*1.5 && v.x>0
    }
    private func closeProfile(){
        guard let chat=retainedProfileChat else {nativeAction("profileBack");return}
        guard !profileTransitionRunning,!profilePopInProgress else{return}
        profileTransitionRunning=true
        let width=max(1,view.bounds.width)
        if UIAccessibility.isReduceMotionEnabled {web.transform=CGAffineTransform(translationX:width,y:0);pose(chat,0,1);profilePopInProgress=true;nativeAction("profileBack");return}
        let animator=UIViewPropertyAnimator(duration:nativeWay,controlPoint1:CGPoint(x:0.38,y:0.7),controlPoint2:CGPoint(x:0.125,y:1)) {self.web.transform=CGAffineTransform(translationX:width,y:0);self.pose(chat,0,1)}
        animator.addCompletion{[weak self] _ in guard let self=self else{return};self.chatOnTop(chat);self.profilePopInProgress=true;self.nativeAction("profileBack")}
        animator.startAnimation()
    }
    @objc private func profilePanBack(_ g:UIPanGestureRecognizer){
        guard let chat=retainedProfileChat else{return}
        let w=max(1,view.bounds.width),x=min(w,max(0,g.translation(in:view).x)),v=g.velocity(in:view).x
        switch g.state {
        case .began,.changed:
            web.transform=CGAffineTransform(translationX:x,y:0);pose(chat,(x-w)*nativeDeep,x/w)
        case .ended,.cancelled,.failed:
            let commit=g.state == .ended && x>22 && x+max(0,v)*0.12>w*0.32
            let end=commit ? w:0;profileTransitionRunning=true
            nativeGlide(end-x,v,{self.web.transform=CGAffineTransform(translationX:end,y:0);self.pose(chat,(end-w)*nativeDeep,end/w)}){[weak self] _ in guard let self=self else{return};if commit{self.chatOnTop(chat);self.profilePopInProgress=true;self.nativeAction("profileBack")}else{self.profileTransitionRunning=false}}
        default:break
        }
    }
    // ---- a photo for the native chat is worked on in the page, which lies under the chat: the chat steps aside until it is done
    private var editing495=false,editAsk=0,editPicker:UIViewController?,editElse:(()->Void)?
    fileprivate func edit(_ photo:String,_ text:String,_ name:String,_ picker:UIViewController?,_ other:@escaping()->Void){
        guard let data=try? JSONSerialization.data(withJSONObject:[photo,text,name]),let json=String(data:data,encoding:.utf8) else{other();return}
        editAsk += 1;let n=editAsk;editPicker=picker;editElse=other
        web.evaluateJavaScript("(a=>window.it495Native?(void it495Native(...a),true):false)(\(json))"){[weak self] v,_ in if v as? Bool != true,let self=self,self.editAsk==n {self.editor(false)}}
        DispatchQueue.main.asyncAfter(deadline:.now()+6){[weak self] in guard let self=self,self.editAsk==n,!self.editing495 else{return};self.editor(false)}
    }
    private func editor(_ on:Bool){
        guard editElse != nil else{return};let other=editElse,picker=editPicker;editElse=nil;editPicker=nil
        guard on,let chat=nativeChat else{editAsk += 1;other?();return}
        editing495=true;chat.view.endEditing(true);chat.view.isUserInteractionEnabled=false;NativeVoicePlayer.shared.stop()
        let calm=picker != nil || UIAccessibility.isReduceMotionEnabled
        UIView.animate(withDuration:calm ? 0:0.2,animations:{chat.view.alpha=0;self.chatUnderlay?.alpha=0;self.bars?.top?.alpha=0});bars?.top?.isUserInteractionEnabled=false
        picker?.dismiss(animated:true)
    }
    private func editorDone(photo:String,text:String){
        guard editing495 else{return};editing495=false;web.endEditing(true);keyboardInset=0;lastTarget = -1;setKeyboardViewport(0)
        guard let chat=nativeChat else{chatUnderlay?.alpha=1;return}
        chat.view.isUserInteractionEnabled=true;chat.edited(photo,text)
        UIView.animate(withDuration:UIAccessibility.isReduceMotionEnabled ? 0:0.22,delay:0,options:[.curveEaseOut,.allowUserInteraction],animations:{chat.view.alpha=1;self.bars?.top?.alpha=1}){[weak self] _ in self?.chatUnderlay?.alpha=1}
        bars?.top?.isUserInteractionEnabled=true
    }
    // ---- a story that may not be photographed: the page is shown inside the field the system itself leaves out of screenshots and recordings
    private var secret:UITextField?
    private func shield(_ on:Bool){
        if !on {guard let f=secret else{return};secret=nil;view.layer.insertSublayer(web.layer,below:f.layer);f.removeFromSuperview();return}
        guard secret==nil,web.superview===view else{return}
        let f=UITextField(frame:view.bounds);f.isSecureTextEntry=true;f.isUserInteractionEnabled=false;f.borderStyle = .none;f.backgroundColor = .clear;view.insertSubview(f,aboveSubview:web);f.layoutIfNeeded()
        guard let canvas=f.layer.sublayers?.first(where:{$0.delegate.map{String(describing:type(of:$0)).contains("Canvas")} ?? false}) else{f.removeFromSuperview();return}
        let at=canvas.frame.origin;f.transform=CGAffineTransform(translationX:-at.x,y:-at.y);canvas.masksToBounds=false;canvas.addSublayer(web.layer);secret=f
    }
    fileprivate var bars:SystemBars?
    fileprivate var cameraKeys:CameraKeys?
    private let files=FileDesk()
    // x: where the chat is, on: how much of its own bar is seen. The bar of the list is the rest.
    private func pose(_ chat:NativeChatController,_ x:CGFloat,_ on:CGFloat){
        chat.view.transform=x==0 ? .identity:CGAffineTransform(translationX:x,y:0);chat.stay(x,on);barsSeen(1-on)
    }
    private func barsSeen(_ v:CGFloat){
        guard let b=bars else{return}
        guard let top=b.top else{b.box.alpha=v;b.box.isUserInteractionEnabled=v>0.5;return}
        // The words and the blur stand still and give way to each other, as before. The buttons are the system's bar: it is told only where one is going.
        if view.subviews.last !== top {view.bringSubviewToFront(top)};b.box.alpha=v;b.box.isUserInteractionEnabled=v>0.5;if v<=0 {b.wear(nativeChat ?? retainedProfileChat ?? goingChat)} else if v>=1 {b.wear(nil)}
    }
    private func chatOnTop(_ chat:NativeChatController){view.bringSubviewToFront(chat.view);if let b=bars {view.bringSubviewToFront(b.box);if let top=b.top {view.bringSubviewToFront(top)}}}
    fileprivate var lookPads:SwitchPads {pads}
    private func webOnTop(){view.bringSubviewToFront(web);if let b=bars {b.dropTabs();view.bringSubviewToFront(b.tabs);view.bringSubviewToFront(b.box);if let top=b.top {view.bringSubviewToFront(top)}}}
    // The old picture of the whole screen melts over the new colours: the page, the buttons and the glass at once.
    private var melting:UIView?
    private let tones=Tones()
    private lazy var pads:SwitchPads={
        let p=SwitchPads();p.say={[weak self] name,k,on in let t=(try? JSONSerialization.data(withJSONObject:[k])).flatMap{String(data:$0,encoding:.utf8)} ?? "[\"\"]";self?.web.evaluateJavaScript("window.\(name)&&\(name)(\(t)[0],\(on));0",completionHandler:nil)}
        p.melts={[weak self] in self?.melting?.superview != nil};p.painted={[weak self] run in self?.whenWebPainted(0.7,run)};return p
    }()
    // A switch under the finger first goes over, then the colours follow. It is not in the picture: it lies above and stays alive.
    // Under a finger the glass first goes over, the colours follow a moment later: taking the picture of the screen would hold the glass up on its way.
    private var meltTurn=0
    // Whoever goes on takes the old picture away at once.
    private func meltAway(){meltTurn += 1;melting?.layer.removeAllAnimations();melting?.removeFromSuperview();melting=nil}
    private func melt(_ at:[Double]?=nil,dark:Bool?=nil){let turn=meltTurn;if pads.live {DispatchQueue.main.asyncAfter(deadline:.now()+0.12){[weak self] in guard let self=self else{return};if self.meltTurn==turn {self.melted(at,dark)} else if let d=dark {self.pads.dress(d)}}} else {melted(at,dark)}}
    private func melted(_ at:[Double]?,_ dark:Bool?){
        let live=pads.live
        guard let w=view.window,!UIAccessibility.isReduceMotionEnabled,let shot=(live ? view:w).snapshotView(afterScreenUpdates:false) else{if let d=dark {pads.dress(d)};web.evaluateJavaScript("window.it472Melt&&it472Melt();0",completionHandler:nil);return}
        let old=UIView(frame:w.bounds);shot.frame=old.bounds;old.addSubview(shot);if live {pads.patch(old)}
        // A switch turned by its row slides in the page: in its place the old picture has a hole, and there the real one goes on sliding.
        if !live,let a=at,a.count==4 {
            let hole=web.convert(CGRect(x:a[0],y:a[1],width:a[2],height:a[3]),to:w),m=CAShapeLayer(),p=UIBezierPath(rect:old.bounds);p.append(UIBezierPath(roundedRect:hole,cornerRadius:hole.height/2))
            m.path=p.cgPath;m.fillRule = .evenOdd;old.layer.mask=m
        }
        melting?.removeFromSuperview();melting=old;old.isUserInteractionEnabled=false;if pads.superview === w {w.insertSubview(old,belowSubview:pads)} else {w.addSubview(old)}
        web.evaluateJavaScript("window.it472Melt&&it472Melt();0",completionHandler:nil)
        whenWebPainted {[weak self] in if let d=dark {self?.pads.dress(d)};UIView.animate(withDuration:0.18,delay:0,options:[.curveEaseInOut],animations:{old.alpha=0},completion:{_ in old.removeFromSuperview()})}
    }
    // A photo of the page on the whole screen: the buttons over it are the system's.
    private var viewerKeys:NativePhotoKeys?,viewerOn=false
    private func photoKeys(_ v:[String:Any]){
        let on=v["on"] as? Bool==true
        if on,viewerKeys==nil {
            let k=NativePhotoKeys(frame:view.bounds);k.autoresizingMask=[.flexibleWidth,.flexibleHeight];k.alpha=0;view.addSubview(k);viewerKeys=k
            k.tap={[weak self] what in self?.web.evaluateJavaScript("window.it487View&&it487View('\(what)');0",completionHandler:nil)}
        }
        guard let k=viewerKeys else{return}
        if on {view.bringSubviewToFront(k);k.say(v["words"] as? [String] ?? [],save:v["save"] as? Bool==true,erase:false)}
        guard on != viewerOn else{return};viewerOn=on;setNeedsStatusBarAppearanceUpdate()
        UIView.animate(withDuration:on ? 0.25:0.18,delay:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{k.alpha=on ? 1:0},completion:{[weak self] _ in guard let self=self,!self.viewerOn else{return};self.viewerKeys?.removeFromSuperview();self.viewerKeys=nil})
    }
    // The page as it is now comes softly into an older picture of it, wherever that is on its way.
    private func renew(_ picture:UIView?){
        guard nativeChat==nil,let v=picture,v.superview != nil,let now=pageSeen() else{return}
        now.frame=v.bounds;now.autoresizingMask=[.flexibleWidth,.flexibleHeight];now.alpha=0;v.addSubview(now)
        UIView.animate(withDuration:0.12,delay:0,options:[.curveEaseOut,.overrideInheritedDuration]){now.alpha=1}
    }
    // The chat was opened from another screen than the one it goes back to: the page shows that one for a moment under the chat, and it becomes the picture.
    private func takeUnder(){
        defer{web.evaluateJavaScript("window.it486Under&&it486Under();0",completionHandler:nil)}
        guard nativeChat != nil,let old=chatUnderlay,let now=pageSeen() else{return}
        let shift=old.transform;old.transform = .identity
        now.frame=view.bounds;now.autoresizingMask=[.flexibleWidth,.flexibleHeight];view.insertSubview(now,belowSubview:old);now.transform=shift;old.removeFromSuperview();chatUnderlay=now
    }
    // The picture of the list gives way to the living list only when that is really drawn.
    private func dissolve(_ picture:UIView?){
        guard let v=picture else{return};v.isUserInteractionEnabled=false
        whenWebPainted(1.5) {UIView.animate(withDuration:0.16,delay:0,options:[.curveEaseOut],animations:{v.alpha=0},completion:{_ in v.removeFromSuperview()})}
    }
    // A question of the page asked by the system.
    private func ask(_ body:[String:Any]){
        guard let list=body["list"] as? [[String:Any]],presentedViewController==nil else{bars?.tap?("ask",-1);return}
        let sheet=body["style"] as? String == "sheet",title=body["title"] as? String ?? "",text=body["body"] as? String ?? ""
        let box=UIAlertController(title:title.isEmpty ? nil:title,message:text.isEmpty ? nil:text,preferredStyle:sheet ? .actionSheet:.alert)
        for (i,one) in list.enumerated() {
            let style:UIAlertAction.Style=one["cancel"] as? Bool == true ? .cancel:one["red"] as? Bool == true ? .destructive:.default
            let action=UIAlertAction(title:one["text"] as? String,style:style){[weak self] _ in self?.bars?.tap?("ask",i)};box.addAction(action)
            if !sheet && style == .default {box.preferredAction=action}
        }
        if traitCollection.userInterfaceIdiom == .pad,let place=box.popoverPresentationController {place.sourceView=view;place.sourceRect=CGRect(x:view.bounds.midX,y:view.bounds.maxY-40,width:1,height:1)}
        present(box,animated:true)
    }
    // Calls: the page decides, the app shows them and carries the sound.
    private lazy var desk:CallDesk={
        let d=CallDesk();d.tap={[weak self] k in self?.web.evaluateJavaScript("window.it470&&it470('\(k)');0",completionHandler:nil)}
        return d
    }()
    private func line(_ body:[String:Any]){
        func text(_ v:Any)->String {(try? JSONSerialization.data(withJSONObject:[v])).flatMap{String(data:$0,encoding:.utf8)}.map{String($0.dropFirst().dropLast())} ?? "null"}
        let n=(body["n"] as? NSNumber)?.intValue ?? 0
        CallLine.shared.event={[weak self] v in self?.web.evaluateJavaScript("window.itRtcEvent&&itRtcEvent(\(text(v)));0",completionHandler:nil)}
        CallLine.shared.ask(body){[weak self] v,e in self?.web.evaluateJavaScript("window.itRtc&&itRtc(\(n),\(v.map(text) ?? "null"),\(e.map(text) ?? "null"));0",completionHandler:nil)}
    }
    private var motion:CMMotionManager?
    // The address book: only when the person lets the app read it, and only handed to the page.
    private func phonebook(ask:Bool){
        func tell(_ state:String,_ list:[[String:Any]]=[]){
            guard let data=try? JSONSerialization.data(withJSONObject:["state":state,"region":Locale.current.regionCode ?? "","list":list] as [String:Any]),let json=String(data:data,encoding:.utf8) else{return}
            DispatchQueue.main.async{self.web.evaluateJavaScript("window.it463Book&&it463Book(\(json));0",completionHandler:nil)}
        }
        guard Bundle.main.object(forInfoDictionaryKey:"NSContactsUsageDescription") != nil else{tell("none");return}
        let now=CNContactStore.authorizationStatus(for:.contacts)
        if now == .denied || now == .restricted {tell("denied");return}
        if now == .notDetermined && !ask {tell("ask");return}
        let store=CNContactStore()
        store.requestAccess(for:.contacts){ok,_ in
            guard ok else{tell("denied");return}
            DispatchQueue.global(qos:.userInitiated).async{
                let wish=CNContactFetchRequest(keysToFetch:[CNContactFormatter.descriptorForRequiredKeys(for:.fullName),CNContactPhoneNumbersKey as CNKeyDescriptor]);var list:[[String:Any]]=[]
                try? store.enumerateContacts(with:wish){one,stop in
                    let phones=one.phoneNumbers.map{$0.value.stringValue}.filter{$0.count>4}
                    if !phones.isEmpty {list.append(["n":CNContactFormatter.string(from:one,style:.fullName) ?? "","p":phones])}
                    if list.count>=3000 {stop.pointee=true}
                }
                tell("ok",list)
            }
        }
    }
    // The system's own gallery, without a menu before it; it needs no permission.
    private func pickWall(){
        guard presentedViewController==nil else{return}
        var wish=PHPickerConfiguration();wish.filter = .images;wish.selectionLimit=1
        let sheet=PHPickerViewController(configuration:wish);sheet.delegate=self;present(sheet,animated:true)
    }
    func picker(_ picker:PHPickerViewController,didFinishPicking results:[PHPickerResult]){
        picker.dismiss(animated:true)
        guard let found=results.first?.itemProvider,found.hasItemConformingToTypeIdentifier(UTType.image.identifier) else{return}
        found.loadDataRepresentation(forTypeIdentifier:UTType.image.identifier){[weak self] data,_ in
            var text=""
            if let data,let source=CGImageSourceCreateWithData(data as CFData,nil),let small=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:3600] as CFDictionary),let photo=UIImage(cgImage:small).jpegData(compressionQuality:0.9) {text=photo.base64EncodedString()}
            DispatchQueue.main.async{self?.web.evaluateJavaScript("window.it460Take&&window.it460Take('"+text+"');0",completionHandler:nil)}
        }
    }
    private func tilt(_ on:Bool){
        guard on,!UIAccessibility.isReduceMotionEnabled else{motion?.stopDeviceMotionUpdates();motion=nil;return}
        guard motion==nil else{return}
        let sense=CMMotionManager();guard sense.isDeviceMotionAvailable else{return}
        motion=sense;sense.deviceMotionUpdateInterval=1/60
        sense.startDeviceMotionUpdates(to:.main){[weak self] now,_ in
            guard let self=self,let g=now?.gravity,UIApplication.shared.applicationState == .active else{return}
            let x=asin(max(-1,min(1,g.x))),y=asin(max(-1,min(1,-g.z)))
            self.web.evaluateJavaScript(String(format:"window.it460Lean&&it460Lean(%.4f,%.4f)",x,y),completionHandler:nil)
        }
    }

    // The page as it is on the screen now, without the bars: those are not a part of it.
    private func pageSeen()->UIView? {
        web.snapshotView(afterScreenUpdates:false)
    }
    private func receiveNativeChat(_ body: [String:Any]) {
        guard body["active"] as? Bool == true, let id = (body["id"] as? NSNumber)?.intValue else {
            nativeSuppressed = false
            let screen=body["screen"] as? String ?? ""
            if screen=="chat" {fadeNativeChat();return}
            removeNativeChat(animated:true,profile:["profile","wallpapers"].contains(screen))
            return
        }
        guard !nativeSuppressed else { return }
        if let chat = nativeChat, chat.chatID == id { chat.apply(body); return }
        if pendingUnderlay != nil,CACurrentMediaTime()-pendingSince>1.5 {pendingUnderlay=nil}
        if let chat=retainedProfileChat,chat.chatID==id {
            retainedProfileChat=nil;chat.wallpaperRests=false;nativeChat=chat;profileReturnPending=false;profileTransitionRunning=true
            chatUnderlay=savedListUnderlay;chatUnderlay?.isHidden=false;savedListUnderlay=nil;pendingUnderlay=nil
            chat.apply(body)
            if profilePopInProgress {profilePopInProgress=false;UIView.performWithoutAnimation{self.view.sendSubviewToBack(self.web);self.chatOnTop(chat);self.pose(chat,0,1);self.web.transform = .identity;self.bars?.bring()};profileTransitionRunning=false;return}
            let come=UIViewPropertyAnimator(duration:nativeWay,controlPoint1:CGPoint(x:0.38,y:0.7),controlPoint2:CGPoint(x:0.125,y:1)){self.web.transform=CGAffineTransform(translationX:self.view.bounds.width,y:0);self.pose(chat,0,1)};come.addCompletion{_ in self.view.sendSubviewToBack(self.web);self.chatOnTop(chat);self.web.transform = .identity;self.bars?.bring();self.profileTransitionRunning=false};come.startAnimation();return
        }
        if let prior=retainedProfileChat,prior.chatID != id {
            prior.willMove(toParent:nil);prior.view.removeFromSuperview();prior.removeFromParent()
            retainedProfileChat=nil;profileReturnPending=false;profilePopInProgress=false
            pendingUnderlay=savedListUnderlay;pendingUnderlay?.isHidden=false;savedListUnderlay=nil
        }
        removeNativeChat(animated:false)
        keyboardDisplayLink?.invalidate(); keyboardDisplayLink = nil
        web.endEditing(true)
        keyboardInset = 0; lastTarget = -1
        setKeyboardViewport(0)
        let chat = NativeChatController(id:id)
        chat.overrideUserInterfaceStyle=(body["dark"] as? Bool ?? dark) ? .dark:.light
        chat.action = { [weak self] action,payload in
            guard let self = self else { return }
            if action == "back" || action == "profile" {
                self.nativeAction(action,payload)
            } else { self.nativeAction(action,payload) }
        }
        nativeChat = chat
        chat.edit={[weak self] photo,text,name,picker,other in guard let self=self else{other();return};self.edit(photo,text,name,picker,other)}
        chat.barTurned={[weak self] in self?.bars?.turned()}
        let returningFromProfile=profileReturnPending
        // The page has been showing this very chat (it was blocked): the native one takes its place without a slide.
        let still=body["still"] as? Bool == true && !returningFromProfile
        if still,let list=savedListUnderlay {pendingUnderlay=list;savedListUnderlay=nil}
        // Opened by something other than a tap on a row: the page has not drawn its own chat yet, so this is still the screen before it.
        if pendingUnderlay==nil && !returningFromProfile {pendingUnderlay=pageSeen()}
        let profilePreview=returningFromProfile ? pendingUnderlay:nil
        let listPreview=returningFromProfile ? savedListUnderlay:pendingUnderlay;listPreview?.isHidden=false
        profileReturnPending=false;savedListUnderlay=nil
        if returningFromProfile {barsSeen(0);bars?.bring()} else if !still {bars?.keep()}
        if let preview = listPreview {
            // Taken while the keyboard was up, the picture is shorter than the screen: it keeps its size and a full one follows.
            let short = preview.bounds.height < view.bounds.height-1
            preview.frame = short ? CGRect(origin:.zero,size:preview.bounds.size):view.bounds
            preview.autoresizingMask = short ? [.flexibleWidth]:[.flexibleWidth,.flexibleHeight]
            view.addSubview(preview);if let b=bars {view.bringSubviewToFront(b.tabs)}
            chatUnderlay = preview
            if short {
                DispatchQueue.main.asyncAfter(deadline:.now()+0.8) { [weak self,weak preview,weak chat] in
                    guard let self=self,let old=preview,let chat=chat,self.nativeChat===chat,self.chatUnderlay===old,let full=self.web.snapshotView(afterScreenUpdates:false) else{return}
                    let shift=old.transform;old.transform = .identity
                    full.frame=self.view.bounds;full.autoresizingMask=[.flexibleWidth,.flexibleHeight]
                    self.view.insertSubview(full,belowSubview:old);full.transform=shift;old.removeFromSuperview();self.chatUnderlay=full
                }
            }
        }
        pendingUnderlay = nil
        chat.onPanProgress = { [weak self] fraction in
            guard let self = self else { return }
            self.chatUnderlay?.transform = CGAffineTransform(translationX: -self.view.bounds.width * nativeDeep * (1-fraction), y:0)
            if let chat=self.nativeChat ?? self.goingChat {chat.stay(self.view.bounds.width*fraction,1-fraction);self.barsSeen(fraction)}
        }
        addChild(chat)
        chat.view.frame = view.bounds
        chat.view.autoresizingMask = [.flexibleWidth,.flexibleHeight]
        view.addSubview(chat.view);chatOnTop(chat)
        chat.didMove(toParent:self)
        chat.apply(body);goingChat=chat;chat.settle()
        let width = view.bounds.width
        if returningFromProfile && !UIAccessibility.isReduceMotionEnabled {
            if let profilePreview=profilePreview {profilePreview.frame=view.bounds;view.addSubview(profilePreview)}
            pose(chat,-width*nativeDeep,1)
            let animator=UIViewPropertyAnimator(duration:nativeWay,controlPoint1:CGPoint(x:0.38,y:0.7),controlPoint2:CGPoint(x:0.125,y:1)){self.pose(chat,0,1);profilePreview?.transform=CGAffineTransform(translationX:width,y:0)};animator.addCompletion{_ in profilePreview?.removeFromSuperview()};animator.startAnimation()
        } else if still {
            chatUnderlay?.transform=CGAffineTransform(translationX:-width*nativeDeep,y:0)
            chat.view.alpha=0;UIView.animate(withDuration:0.2){chat.view.alpha=1;self.barsSeen(0)};bars?.bring()
        } else if !UIAccessibility.isReduceMotionEnabled {
            pose(chat,width,0)
            let animator = UIViewPropertyAnimator(duration:nativeWay,controlPoint1:CGPoint(x:0.38,y:0.7),controlPoint2:CGPoint(x:0.125,y:1)) {
                self.pose(chat,0,1)
                self.chatUnderlay?.transform = CGAffineTransform(translationX:-width*nativeDeep,y:0)
            }
            animator.startAnimation()
        } else {pose(chat,0,1)}
    }
    // Calls back when the page has drawn its current content, or after a short limit.
    // The page reports by a message: WebKit's Swift call for this would add a system library to the launch of the app.
    private weak var goingChat:NativeChatController?
    private var paintWaits:[Int:()->Void]=[:],paintCount=0
    private func whenWebPainted(_ limit:Double=0.7,_ run:@escaping()->Void){
        paintCount += 1
        let id=paintCount
        paintWaits[id]=run
        if limit>0 {DispatchQueue.main.asyncAfter(deadline:.now()+limit){[weak self] in self?.webPainted(id)}}
        web.evaluateJavaScript("requestAnimationFrame(()=>requestAnimationFrame(()=>setTimeout(()=>window.webkit.messageHandlers.intouch.postMessage({type:'painted',id:\(id)}),0)));0",completionHandler:nil)
    }
    private func webPainted(_ id:Int){paintWaits.removeValue(forKey:id)?()}
    // The page draws this chat itself from now on (the person is blocked): both look alike, so one gives way to the other in place.
    private func fadeNativeChat(){
        guard let chat=nativeChat else{return}
        nativeChat=nil;chat.view.endEditing(true)
        savedListUnderlay?.removeFromSuperview();savedListUnderlay=chatUnderlay;savedListUnderlay?.isHidden=true;chatUnderlay=nil
        web.transform = .identity;profileTransitionRunning=false
        whenWebPainted {UIView.animate(withDuration:0.2,delay:0,options:[.curveEaseOut],animations:{chat.view.alpha=0;self.barsSeen(1)},completion:{_ in chat.willMove(toParent:nil);chat.view.removeFromSuperview();chat.removeFromParent()})}
    }
    // From the profile or the wallpapers the page went on to something else than this chat.
    private func dropRetained(){
        if nativeChat==nil,retainedProfileChat==nil {savedListUnderlay?.removeFromSuperview();savedListUnderlay=nil}
        guard let chat=retainedProfileChat else{return}
        retainedProfileChat=nil;profileReturnPending=false;profilePopInProgress=false;profileTransitionRunning=false
        savedListUnderlay?.removeFromSuperview();savedListUnderlay=nil
        let covers = !web.transform.isIdentity
        if covers {chatOnTop(chat)}
        web.transform = .identity
        let gone:(Bool)->Void={_ in chat.willMove(toParent:nil);chat.view.removeFromSuperview();chat.removeFromParent()}
        if covers {whenWebPainted {UIView.animate(withDuration:0.2,animations:{chat.view.alpha=0;self.barsSeen(1)},completion:gone)}} else {barsSeen(1);gone(true)}
    }
    private func removeNativeChat(animated: Bool,profile:Bool=false) {
        guard let chat = nativeChat else { return }
        nativeChat = nil
        chat.view.endEditing(true)
        let underlay = chatUnderlay
        chatUnderlay = nil
        let done: (Bool)->Void = { _ in chat.willMove(toParent:nil);chat.view.removeFromSuperview(); chat.removeFromParent();if self.nativeChat==nil {self.barsSeen(1)};if animated {self.dissolve(underlay)} else {underlay?.removeFromSuperview()} }
        if profile {
            retainedProfileChat=chat;chat.wallpaperRests=true;profileReturnPending=true;savedListUnderlay=underlay;underlay?.isHidden=true
            let width=view.bounds.width,target=CGAffineTransform(translationX:-width*nativeDeep,y:0)
            profileTransitionRunning=true
            // The page still shows its previous screen for a few frames. It slides in only once the profile is really on it.
            whenWebPainted {[weak self] in
                guard let self=self,self.retainedProfileChat===chat else{self?.profileTransitionRunning=false;return}
                self.webOnTop()
                guard animated,!UIAccessibility.isReduceMotionEnabled else {self.web.transform = .identity;self.pose(chat,target.tx,0);self.profileTransitionRunning=false;return}
                self.web.transform=CGAffineTransform(translationX:width,y:0)
                let animator=UIViewPropertyAnimator(duration:nativeWay,controlPoint1:CGPoint(x:0.38,y:0.7),controlPoint2:CGPoint(x:0.125,y:1)){self.web.transform = .identity;self.pose(chat,target.tx,0)};animator.addCompletion{_ in self.profileTransitionRunning=false};animator.startAnimation()
            }
            return
        } else if animated && !UIAccessibility.isReduceMotionEnabled {
            underlay?.isUserInteractionEnabled=false;chat.view.isUserInteractionEnabled=false
            if let picture=underlay {whenWebPainted(0) {[weak self,weak picture] in self?.renew(picture)}}
            if chat.leaving {if chat.left {done(true)} else {chat.whenLeft={done(true)}};return}
            let animator=UIViewPropertyAnimator(duration:nativeWay,controlPoint1:CGPoint(x:0.38,y:0.7),controlPoint2:CGPoint(x:0.125,y:1)){
                self.pose(chat,self.view.bounds.width,0)
                underlay?.transform = .identity
            }
            animator.addCompletion{_ in done(true)};animator.startAnimation()
        } else { done(true) }
    }
}

private func nativeColor(_ value: String?, _ fallback: UIColor) -> UIColor {
    guard let value = value?.trimmingCharacters(in:.whitespacesAndNewlines), !value.isEmpty else { return fallback }
    if value.hasPrefix("#") {
        let h=String(value.dropFirst())
        if h.count == 6, let x=UInt32(h,radix:16) {
            return UIColor(red:CGFloat((x>>16)&255)/255,green:CGFloat((x>>8)&255)/255,blue:CGFloat(x&255)/255,alpha:1)
        }
    }
    if value.hasPrefix("rgb"), let a=value.firstIndex(of:"("), let b=value.lastIndex(of:")") {
        let p=value[value.index(after:a)..<b].split(separator:",").compactMap{Double($0.trimmingCharacters(in:.whitespaces))}
        if p.count>=3 && (p.count<4 || p[3]>0.05) { return UIColor(red:p[0]/255,green:p[1]/255,blue:p[2]/255,alpha:p.count>3 ? p[3] : 1) }
    }
    return fallback
}
private func nativeImage(_ raw:String?) -> UIImage? {
    guard let raw=raw, raw.hasPrefix("data:image/"),let i=raw.firstIndex(of:","),let d=Data(base64Encoded:String(raw[raw.index(after:i)...])) else{return nil}
    return UIImage(data:d)
}
private func nativeIsDark(_ color:UIColor)->Bool {
    var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
    return color.getRed(&r,green:&g,blue:&b,alpha:&a) && 0.2126*r+0.7152*g+0.0722*b<0.56
}
// The same shade as the page's quotes: 72% of the colour, the rest a cool grey.
private func nativeMuted(_ color:UIColor)->UIColor {
    var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
    guard color.getRed(&r,green:&g,blue:&b,alpha:&a) else {return color}
    return UIColor(red:r*0.72+138/255*0.28,green:g*0.72+151/255*0.28,blue:b*0.72+165/255*0.28,alpha:1)
}
private func nativePill(_ dark:Bool)->UIColor {
    dark ? UIColor(red:66/255,green:68/255,blue:74/255,alpha:0.8):UIColor(red:112/255,green:124/255,blue:137/255,alpha:0.78)
}
// The pill of the date lets the wallpaper through; the page says how dark or light it has to be there.
private func nativeDateTint(_ value:Any?,_ dark:Bool)->UIColor {
    guard let v=value as? [NSNumber],v.count==4 else{return nativePill(dark)}
    return UIColor(red:CGFloat(v[0].doubleValue)/255,green:CGFloat(v[1].doubleValue)/255,blue:CGFloat(v[2].doubleValue)/255,alpha:CGFloat(v[3].doubleValue))
}
// The line over a post lies on the same pill, only denser, so that the pattern does not run through its words.
private func nativeDense(_ top:UIColor,_ dark:Bool)->UIColor {
    var r=CGFloat(0),g=CGFloat(0),b=CGFloat(0),a=CGFloat(0);guard top.getRed(&r,green:&g,blue:&b,alpha:&a) else{return top}
    let u:[CGFloat]=dark ? [34.0/255.0,36.0/255.0,41.0/255.0,0.72]:[62.0/255.0,74.0/255.0,86.0/255.0,0.4],k=a+u[3]*(1-a);guard k>0 else{return top}
    let mix:(CGFloat,CGFloat)->CGFloat={x,y in (x*a+y*u[3]*(1-a))/k}
    return UIColor(red:mix(r,u[0]),green:mix(g,u[1]),blue:mix(b,u[2]),alpha:k)
}
// One movement for all pages, the one of the system (and of the page itself, ease510): half a second, the page under it goes back by three tenths.
private let nativeWay:TimeInterval=0.5,nativeDeep:CGFloat=0.3
// The finger lets go and the page goes on with the very same speed, then settles softly, without a jerk.
private func nativeGlide(_ way:CGFloat,_ velocity:CGFloat,_ move:@escaping()->Void,_ done:@escaping(Bool)->Void){
    if UIAccessibility.isReduceMotionEnabled {move();done(true);return}
    let start=abs(way)<1 ? 0:max(-2,min(14,velocity/way))
    UIView.animate(withDuration:0.44,delay:0,usingSpringWithDamping:1,initialSpringVelocity:start,options:[.beginFromCurrentState,.allowUserInteraction],animations:move,completion:done)
}
// The paper plane of the send button, the same drawing as in the Android version (20x20 box).
// A rectangle with its own radius in each corner: top left, top right, bottom right, bottom left.
private func nativeRounded(_ b:CGRect,_ r:(CGFloat,CGFloat,CGFloat,CGFloat))->UIBezierPath {
    let most=min(b.width,b.height)/2,a=min(r.0,most),c=min(r.1,most),d=min(r.2,most),e=min(r.3,most),p=UIBezierPath()
    p.move(to:CGPoint(x:b.minX+a,y:b.minY));p.addLine(to:CGPoint(x:b.maxX-c,y:b.minY))
    p.addArc(withCenter:CGPoint(x:b.maxX-c,y:b.minY+c),radius:c,startAngle:-.pi/2,endAngle:0,clockwise:true)
    p.addLine(to:CGPoint(x:b.maxX,y:b.maxY-d));p.addArc(withCenter:CGPoint(x:b.maxX-d,y:b.maxY-d),radius:d,startAngle:0,endAngle:.pi/2,clockwise:true)
    p.addLine(to:CGPoint(x:b.minX+e,y:b.maxY));p.addArc(withCenter:CGPoint(x:b.minX+e,y:b.maxY-e),radius:e,startAngle:.pi/2,endAngle:.pi,clockwise:true)
    p.addLine(to:CGPoint(x:b.minX,y:b.minY+a));p.addArc(withCenter:CGPoint(x:b.minX+a,y:b.minY+a),radius:a,startAngle:.pi,endAngle:.pi*1.5,clockwise:true)
    p.close();return p
}
// The paper plane of VK Icons (https://github.com/VKCOM/icons, MIT License, Copyright (c) 2017-present, VK LLC; the full text is in LICENSE-VK-ICONS).
private func nativePlane(_ side:CGFloat)->UIImage {
    let curves:[(CGFloat,CGFloat,CGFloat,CGFloat,CGFloat,CGFloat)]=[
        (6.171,20.167,5.692,21.603,5.496,22.430),
        (4.881,25.029,4.434,25.614,6.725,24.379),
        (9.017,23.144,20.110,17.027,22.585,15.668),
        (25.812,13.896,25.855,14.034,22.412,12.152),
        (19.790,10.719,8.827,4.762,6.725,3.592),
        (4.624,2.422,4.881,2.942,5.496,5.541),
        (5.694,6.379,6.181,7.828,6.955,9.887),
        (6.955,9.887,6.955,9.887,6.955,9.887),
        (7.495,11.320,8.741,12.370,10.245,12.659),
        (12.389,13.070,14.533,13.481,16.677,13.892),
        (16.738,13.904,16.777,13.962,16.765,14.022),
        (16.756,14.065,16.721,14.099,16.677,14.108),
        (14.528,14.519,12.379,14.929,10.230,15.340),
        (8.721,15.629,7.472,16.683,6.934,18.123)
    ]
    let path=UIBezierPath();path.move(to:CGPoint(x:6.934,y:18.123))
    for c in curves {path.addCurve(to:CGPoint(x:c.4,y:c.5),controlPoint1:CGPoint(x:c.0,y:c.1),controlPoint2:CGPoint(x:c.2,y:c.3))}
    path.close();path.apply(CGAffineTransform(scaleX:side/28,y:side/28))
    return UIGraphicsImageRenderer(size:CGSize(width:side,height:side)).image{_ in UIColor.black.setFill();path.fill()}.withRenderingMode(.alwaysTemplate)
}
// An arrow with round ends and a rounded corner.
private func nativeSoftArrow(right:Bool,side:CGFloat,line:CGFloat)->UIImage {
    let p=UIBezierPath();p.move(to:CGPoint(x:14.6,y:5.2));p.addLine(to:CGPoint(x:8.9,y:10.9))
    p.addQuadCurve(to:CGPoint(x:8.9,y:13.1),controlPoint:CGPoint(x:7.8,y:12));p.addLine(to:CGPoint(x:14.6,y:18.8))
    if right {p.apply(CGAffineTransform(a:-1,b:0,c:0,d:1,tx:24,ty:0))}
    p.apply(CGAffineTransform(scaleX:side/24,y:side/24));p.lineWidth=line;p.lineCapStyle = .round;p.lineJoinStyle = .round
    return UIGraphicsImageRenderer(size:CGSize(width:side,height:side)).image{_ in UIColor.black.setStroke();p.stroke()}.withRenderingMode(.alwaysTemplate)
}
// Apple's own Liquid Glass where the system has it (iOS 26 and later); older systems keep the blurred plates.
private let nativeHasGlass:Bool={
    #if compiler(>=6.2)
    if #available(iOS 26.0,*) {return true}
    #endif
    return false
}()
// The system's own soft blur under the bars: it follows the bar and dies away without a line.
private func nativeSoftEdges(_ list:UIScrollView,top:UIView)->Bool {
    #if compiler(>=6.2)
    if #available(iOS 26.0,*) {
        // Below, the system takes its shade away as soon as the last message is reached: there the chat has its own, always the same.
        list.topEdgeEffect.style = .soft;list.bottomEdgeEffect.isHidden=true
        let tie=UIScrollEdgeElementContainerInteraction();tie.scrollView=list;tie.edge = .top;top.addInteraction(tie)
        return true
    }
    #endif
    return false
}
private func nativeLiquid(_ glass:UIVisualEffectView,radius:CGFloat,tint:UIColor?=nil)->Bool {
    #if compiler(>=6.2)
    if #available(iOS 26.0,*) {
        let look=UIGlassEffect(style:.regular);look.tintColor=tint
        glass.effect=look;glass.cornerConfiguration = .corners(radius:.fixed(radius));glass.contentView.backgroundColor = .clear
        glass.superview?.clipsToBounds=false
        return true
    }
    #endif
    return false
}
private func nativeLiquid(_ button:UIButton,_ glyph:UIImageView)->Bool {
    #if compiler(>=6.2)
    if #available(iOS 26.0,*) {
        var look=UIButton.Configuration.glass()
        look.image=glyph.image;look.baseForegroundColor=glyph.tintColor;look.cornerStyle = .capsule;look.contentInsets = .zero
        button.configuration=look;button.clipsToBounds=false;glyph.isHidden=true
        return true
    }
    #endif
    return false
}
// The system's own small cross: white on a round grey ground.
private func nativeCross(_ side:CGFloat,_ dark:Bool)->UIImage {
    let sign=UIImage(systemName:"xmark",withConfiguration:UIImage.SymbolConfiguration(pointSize:side*0.42,weight:.bold))?.withTintColor(.white,renderingMode:.alwaysOriginal)
    return UIGraphicsImageRenderer(size:CGSize(width:side,height:side)).image{_ in
        UIColor(white:dark ? 0.36:0.56,alpha:0.95).setFill();UIBezierPath(ovalIn:CGRect(x:0,y:0,width:side,height:side)).fill()
        if let sign=sign {sign.draw(at:CGPoint(x:(side-sign.size.width)/2,y:(side-sign.size.height)/2))}
    }.withRenderingMode(.alwaysOriginal)
}
// Search does not care about capitals or about the two dots of the letter ё.
private func nativeFold(_ s:String)->String {s.lowercased().replacingOccurrences(of:"ё",with:"е")}
// The pill with the picture and the name: it swells a little under the finger, as the system's glass does.
private final class NativeCrest:UIControl {
    init(){super.init(frame:.zero);isAccessibilityElement=true;accessibilityTraits = .button}
    required init?(coder:NSCoder){fatalError()}
    override var isHighlighted:Bool {didSet{
        guard isHighlighted != oldValue else{return}
        UIView.animate(withDuration:isHighlighted ? 0.18:0.45,delay:0,usingSpringWithDamping:isHighlighted ? 1:0.55,initialSpringVelocity:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{self.transform=self.isHighlighted ? CGAffineTransform(scaleX:1.04,y:1.04):.identity})
    }}
}
private struct NativeMessage {
    let index:Int, key:String,text:String,time:String,date:String,day:String,photo:String,quote:String,quoteImage:String,system:String,author:String
    let voice:String,wave:String,secs:Double,call:String,callSub:String,callMiss:Bool
    let file:String,fileKey:String,fileSub:String,fileSt:String,fileP:Double
    let mine:Bool,read:Bool,quoteOwn:Bool,fresh:Bool
    let re:[String],reMine:String,can:Bool,to:String,fwd:String
    // A post of the feed that was forwarded: what it is, who it is by.
    let pub:String,pubName:String,pubFace:String,postFwd:Bool
    let when:String,ext:String,tone:String,clip:String,links:[[String]]
    // An answer to a moment of the feed: the line above it and the words of a moment without a picture.
    let post:String,postText:String
    // An answer to a story: its quote says so; a mere sign stands large, without a bubble, the quote beside it.
    let tale:Bool,big:Bool
    func parted(from before:NativeMessage)->Bool {date != before.date}
    init(_ d:[String:Any]) {
        re=d["re"] as? [String] ?? [];reMine=d["reMine"] as? String ?? "";can=d["can"] as? Bool ?? false;to=d["to"] as? String ?? "";fwd=d["fwd"] as? String ?? "";pub=d["pub"] as? String ?? "";pubName=d["pubName"] as? String ?? "";pubFace=NativePhotoCache.keep(d["pubFace"] as? String ?? "");postFwd=(d["postFwd"] as? NSNumber)?.boolValue ?? false
        post=d["post"] as? String ?? "";postText=d["postText"] as? String ?? "";tale=(d["tale"] as? NSNumber)?.boolValue ?? false;big=(d["big"] as? NSNumber)?.boolValue ?? false
        when=d["when"] as? String ?? "";ext=d["ext"] as? String ?? "";tone=d["tone"] as? String ?? "";clip=d["clip"] as? String ?? "";links=(d["links"] as? [[String]] ?? []).filter{$0.count==6}
        key=d["key"] as? String ?? "";file=d["file"] as? String ?? "";fileKey=d["fileKey"] as? String ?? "";fileSub=d["fileSub"] as? String ?? "";fileSt=d["fileSt"] as? String ?? "";fileP=(d["fileP"] as? NSNumber)?.doubleValue ?? 0
        call=d["call"] as? String ?? "";callSub=d["callSub"] as? String ?? "";callMiss=d["callMiss"] as? Bool ?? false
        quoteOwn=d["quoteOwn"] as? Bool ?? false;fresh=d["fresh"] as? Bool ?? false;voice=NativeVoices.keep(d["voice"] as? String ?? "");wave=d["wave"] as? String ?? "";secs=(d["secs"] as? NSNumber)?.doubleValue ?? 0
        index=(d["i"] as? NSNumber)?.intValue ?? 0; text=d["text"] as? String ?? ""; time=d["time"] as? String ?? ""
        date=d["date"] as? String ?? ""; day=d["day"] as? String ?? ""; photo=NativePhotoCache.keep(d["photo"] as? String ?? "")
        quote=d["quote"] as? String ?? "";quoteImage=NativePhotoCache.keep(d["quoteImage"] as? String ?? "");system=d["system"] as? String ?? "";mine=d["mine"] as? Bool ?? false;read=d["read"] as? Bool ?? false;author=d["author"] as? String ?? ""
    }
}

private final class NativeTickView: UIView {
    private let first = CAShapeLayer(), second = CAShapeLayer()
    private var wasRead = false
    override init(frame: CGRect) {
        super.init(frame:frame)
        for l in [first,second] {
            l.fillColor=nil; l.lineWidth=1.55; l.lineCap = .round; l.lineJoin = .round
            layer.addSublayer(l)
        }
    }
    required init?(coder:NSCoder){fatalError()}
    func configure(read:Bool,color:UIColor,animated:Bool) {
        let p=UIBezierPath();p.move(to:CGPoint(x:1,y:6));p.addLine(to:CGPoint(x:4.5,y:9.5));p.addLine(to:CGPoint(x:11.5,y:2.5))
        let q=UIBezierPath();q.move(to:CGPoint(x:8.5,y:9.5));q.addLine(to:CGPoint(x:15.5,y:2.5))
        first.path=p.cgPath;second.path=q.cgPath
        CATransaction.begin();CATransaction.setDisableActions(true)
        first.strokeColor=color.cgColor;second.strokeColor=color.cgColor;first.strokeEnd=1;second.strokeEnd=read ? 1:0;CATransaction.commit()
        if animated && read && !wasRead && !UIAccessibility.isReduceMotionEnabled {
            let a=CABasicAnimation(keyPath:"strokeEnd");a.fromValue=0;a.toValue=1;a.duration=0.16;a.timingFunction=CAMediaTimingFunction(name:.easeOut);second.add(a,forKey:"read")
        }
        wasRead=read
    }
}
// One to three signs and nothing else.
private func nativeSigns(_ s:String)->Bool {let t=s.filter{!$0.isWhitespace};return (1...3).contains(t.count) && t.allSatisfy{c in guard let u=c.unicodeScalars.first else{return false};return u.properties.isEmoji && u.value>0xA8}}
private struct NativeBubbleLayout {
    let bubble:CGRect, text:CGRect, meta:CGRect, quote:CGRect, photo:CGRect, date:CGRect
    let height:CGFloat
    var voice=CGRect.zero,call=CGRect.zero,file=CGRect.zero,chip=CGRect.zero,post=CGRect.zero,postCard=CGRect.zero
    static let signFont=UIFont.systemFont(ofSize:58),nameFont=UIFont.systemFont(ofSize:14,weight:.semibold),quoteFont=UIFont.systemFont(ofSize:14)
    static let postFont=UIFont.systemFont(ofSize:13,weight:.medium),postInk=UIFont.systemFont(ofSize:14)
    // How far the signs under a message reach below it.
    static let chipRoom:CGFloat=20
    static let font=UIFont.systemFont(ofSize:17)
    static let timeFont=UIFont.systemFont(ofSize:11),fwdFont=UIFont.systemFont(ofSize:12.5)
    // On a picture the time is larger and its plate sits closer around it.
    static let photoTimeFont=UIFont.systemFont(ofSize:13)
    static func tickRoom(_ over:Bool)->CGFloat {over ? 19:22}
    static let dayFont=UIFont.systemFont(ofSize:14,weight:.semibold)
    static let dayRow:CGFloat=36,dayPill:CGFloat=24
    static func calculate(_ m:NativeMessage,width:CGFloat,showDay:Bool,start:Bool)->NativeBubbleLayout {
        let w=max(100,width), maxBubble=min(w-28,w*0.83), side:CGFloat=m.fwd.isEmpty ? 10:15, maxText=maxBubble-side*2
        let photo=NativePhotoCache.size(m.photo)
        let system = !m.system.isEmpty
        let value=m.text
        let textNatural=ceil((value as NSString).size(withAttributes:[.font:font]).width)
        let over=m.big || photo != nil && (value.isEmpty || !m.pub.isEmpty)
        let timeW=ceil((m.time as NSString).size(withAttributes:[.font:over ? photoTimeFont:timeFont]).width)+(over ? 1:4)+(m.mine ? tickRoom(over):0)
        // A forwarded message has no quote; its mark is as tall as one line of small words.
        let quoteH:CGFloat = !m.fwd.isEmpty ? (photo != nil ? 24:m.voice.isEmpty && m.file.isEmpty ? 17:19):m.quote.isEmpty ? 0:48
        let least:CGFloat=m.fwd.isEmpty ? 205:min(maxBubble,ceil((m.fwd as NSString).size(withAttributes:[.font:fwdFont]).width)+48)
        let dayH:CGFloat=showDay ? dayRow:0
        let inline=photo == nil && !value.contains("\n") && textNatural+6+timeW<=maxText
        var bw:CGFloat=0,bh:CGFloat=0,tr=CGRect.zero,mr=CGRect.zero,qr=CGRect.zero,pr=CGRect.zero
        var vr=CGRect.zero,cr=CGRect.zero,fr=CGRect.zero
        if m.big {
            let size=(value as NSString).size(withAttributes:[.font:signFont]),ew=ceil(size.width),eh=ceil(size.height),cut=m.quote.components(separatedBy:": "),wide=max(ceil(((cut.first ?? "") as NSString).size(withAttributes:[.font:nameFont]).width),ceil((cut.dropFirst().joined(separator:": ") as NSString).size(withAttributes:[.font:quoteFont]).width)+22)
            let qw=min(maxBubble-ew-10,wide+(m.quoteImage.isEmpty ? 12:52)+12)
            bw=max(ew+10+qw,timeW+12);bh=eh+24;tr=CGRect(x:m.mine ? bw-ew:0,y:0,width:ew,height:eh);qr=CGRect(x:m.mine ? bw-ew-10-qw:ew+10,y:max(0,((eh-43)/2).rounded()),width:qw,height:43);mr=CGRect(x:m.mine ? bw-6-timeW:6,y:eh+5,width:timeW,height:16)
        } else if !m.call.isEmpty {
            bw=min(maxBubble,NativeCallCard.width(m));bh=58;cr=CGRect(x:0,y:0,width:bw,height:bh)
        } else if !m.file.isEmpty {
            bw=min(maxBubble,max(NativeFileCard.width(m,timeW),quoteH>0 ? least:0));bh=quoteH+66
            if quoteH>0 {qr=CGRect(x:7,y:5,width:bw-14,height:quoteH-5)}
            fr=CGRect(x:0,y:quoteH,width:bw,height:66);mr=CGRect(x:bw-10-timeW,y:bh-20,width:timeW,height:16)
        } else if !m.voice.isEmpty {
            // Longer words, a longer wave.
            bw=min(maxBubble,max(167+CGFloat(min(m.secs,40))*3.6,quoteH>0 ? least:0));bh=quoteH+66
            if quoteH>0 {qr=CGRect(x:7,y:5,width:bw-14,height:quoteH-5)}
            vr=CGRect(x:0,y:quoteH,width:bw,height:66);mr=CGRect(x:bw-10-timeW,y:bh-22,width:timeW,height:16)
        } else if !m.pub.isEmpty,let img=photo {
            // A post of the feed stands by itself, without a bubble, in its own shape: tall ones narrower and higher, wide ones wider and lower.
            let r=max(0.56,min(1.9,img.width/max(1,img.height)))
            bw=min(264,(w*0.68).rounded(),sqrt(60000*r).rounded());bh=(bw/r).rounded()
            pr=CGRect(x:0,y:0,width:bw,height:bh);mr=CGRect(x:bw-13-timeW,y:bh-25,width:timeW,height:16)
        } else if let img=photo {
            // The whole picture is shown: a tall one gets narrower instead of losing its top and bottom.
            let limit=min(maxBubble,min(242,w*0.67)),iw=max(1,img.width),ih=max(1,img.height)
            let k=min(limit/iw,max(340/ih,min(460/ih,80/iw)))
            let edge:CGFloat=2
            let pw=max(1,(iw*k).rounded()),ph=max(1,(ih*k).rounded())
            bw=max(pw+edge*2,timeW+26)
            if quoteH>0 {bw=max(bw,min(limit,least))}
            if !value.isEmpty {bw=max(bw,min(limit,max(textNatural,timeW)+20))}
            if quoteH>0 {qr=CGRect(x:7,y:5,width:bw-14,height:quoteH-5)}
            pr=CGRect(x:((bw-pw)/2).rounded(),y:quoteH+edge+(m.fwd.isEmpty ? 0:4),width:pw,height:ph)
            bh=max(pr.maxY+edge,quoteH+30)
            if !value.isEmpty {
                let tw=bw-20
                let h=max(22,ceil((value as NSString).boundingRect(with:CGSize(width:tw,height:10000),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:[.font:font],context:nil).height))
                tr=CGRect(x:10,y:pr.maxY+6,width:tw,height:h);bh=tr.maxY+20
                mr=CGRect(x:bw-10-timeW,y:bh-18,width:timeW,height:16)
            } else {mr=CGRect(x:bw-12-timeW,y:bh-24,width:timeW,height:16)}
        } else {
            let tw=inline ? textNatural:min(maxText,max(1,textNatural))
            let h=inline ? 22:max(22,ceil((value as NSString).boundingRect(with:CGSize(width:tw,height:10000),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:[.font:font],context:nil).height))
            bw=min(maxBubble,max(42,inline ? tw+6+timeW+side*2:max(tw,timeW)+side*2))
            if quoteH>0 {bw=max(bw,min(maxBubble,least));qr=CGRect(x:7,y:5,width:bw-14,height:quoteH-5)}
            tr=CGRect(x:side,y:6+quoteH,width:min(tw,bw-side*2),height:h)
            mr=CGRect(x:bw-(m.fwd.isEmpty ? 10:11)-timeW,y:inline ? tr.maxY-16:tr.maxY+3,width:timeW,height:16)
            bh=max(tr.maxY,mr.maxY)+6
        }
        // Tight inside a run, a wider step between authors.
        let gap:CGFloat=showDay ? 0:(start ? 6:2)
        let x=system ? (w-bw)/2:(m.mine ? w-10-bw:10)
        // The moment stands above the words as a card; the bubble covers its lower edge a little.
        var post=CGRect.zero,shot=CGRect.zero,above:CGFloat=0
        if !m.post.isEmpty {
            let lw=min(w-28,ceil((m.post as NSString).size(withAttributes:[.font:postFont]).width)+(m.postFwd ? 40:20)),top=dayH+gap+3
            post=CGRect(x:m.mine ? w-14-lw:14,y:top,width:lw,height:23);above=m.postFwd ? 3+23+6:3+23+4
            if !m.quoteImage.isEmpty || !m.postText.isEmpty {
                let cw:CGFloat=m.quoteImage.isEmpty ? 150:132
                let ch:CGFloat=m.quoteImage.isEmpty ? min(176,max(78,ceil((m.postText as NSString).boundingRect(with:CGSize(width:cw-28,height:140),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:[.font:postInk],context:nil).height)+38)):176
                shot=CGRect(x:m.mine ? w-14-cw:14,y:top+28,width:cw,height:ch);above=3+28+ch-14
            }
        }
        let dateW=min(w-40,ceil((m.day as NSString).size(withAttributes:[.font:dayFont]).width)+20)
        return NativeBubbleLayout(bubble:CGRect(x:x,y:dayH+gap+above,width:bw,height:bh),text:tr,meta:mr,quote:qr,photo:pr,date:showDay ? CGRect(x:(w-dateW)/2,y:6,width:dateW,height:dayPill):.zero,height:dayH+gap+above+bh+(m.re.isEmpty ? 0:chipRoom),voice:vr,call:cr,file:fr,chip:m.re.isEmpty ? .zero:CGRect(x:m.mine ? 8:14,y:bh-6,width:NativeChip.width(m.re),height:26),post:post,postCard:shot)
    }
}
// Photos of the chat. The page gives every picture once and later only names it ("k:…"); a picture that is
// still on its way is "wait:width,height,colour". The files live as long as the app is open.
private enum NativePhotoCache {
    private static let cache:NSCache<NSString,UIImage>={let c=NSCache<NSString,UIImage>();c.totalCostLimit=160*1024*1024;return c}()
    private static var sizes:[String:CGSize]=[:],fresh:[String:Data]=[:],files:[String:URL]=[:],said:[String:Double]=[:]
    private static let queue=DispatchQueue(label:"intouch.photos",qos:.utility)
    private static let folder:URL={
        let u=FileManager.default.temporaryDirectory.appendingPathComponent("chat-photos",isDirectory:true)
        try? FileManager.default.removeItem(at:u);try? FileManager.default.createDirectory(at:u,withIntermediateDirectories:true);return u
    }()
    // Its length and three thousand letters spread over it name a picture without walking all of it. The page counts it the same way.
    static func name(_ raw:String)->String {
        let n=raw as NSString,length=n.length
        guard length>400 else{return "k:"+raw}
        var h:UInt32=7
        for i in 0..<3000 {h=h &* 31 &+ UInt32(n.character(at:i<2000 ? i*length/2000:min(length-1,i-1200)))}
        return "k:\(length):"+String(h,radix:16)+n.substring(from:length-24)
    }
    static func keep(_ raw:String)->String {
        guard raw.hasPrefix("data:") else{return raw}
        let key=name(raw)
        if sizes[key] != nil {return key}
        guard raw.hasPrefix("data:image/"),let i=raw.firstIndex(of:","),let data=Data(base64Encoded:String(raw[raw.index(after:i)...])),
              let source=CGImageSourceCreateWithData(data as CFData,nil),let info=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let w=(info[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,let h=(info[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,w>0,h>0 else{return ""}
        let turned=((info[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1)>4
        sizes[key]=turned ? CGSize(width:h,height:w):CGSize(width:w,height:h);fresh[key]=data;if let v=spoken(data) {said[key]=v.1}
        let url=folder.appendingPathComponent("\(sizes.count)")
        queue.async{if (try? data.write(to:url)) != nil {DispatchQueue.main.async{files[key]=url;fresh[key]=nil}}}
        return key
    }
    // A photo may carry a voice: it lies behind the end of the picture, then come its length in bytes, its tenths of a second and a mark.
    private static func spoken(_ d:Data)->(Range<Int>,Double)? {
        let n=d.count;guard n>200,d.suffix(8)==Data("ITvoice1".utf8) else{return nil}
        let b=[UInt8](d.suffix(14)),size=Int(b[0])<<24|Int(b[1])<<16|Int(b[2])<<8|Int(b[3]),from=n-14-size;guard size>0,from>100 else{return nil}
        return (from..<n-14,Double(Int(b[4])<<8|Int(b[5]))/10)
    }
    static func secs(_ photo:String)->Double {said[photo] ?? 0}
    static func voice(_ photo:String)->(Data,Double,[CGFloat])? {
        guard said[photo] != nil,let d=fresh[photo] ?? files[photo].flatMap({try? Data(contentsOf:$0)}),let v=spoken(d) else{return nil}
        let one=d.subdata(in:d.startIndex+v.0.lowerBound..<d.startIndex+v.0.upperBound),mark=Data("freeInTouch:".utf8);var wave:[CGFloat]=[]
        if let r=one.range(of:mark,options:.backwards,in:max(one.startIndex,one.endIndex-420)..<one.endIndex) {wave=one[r.upperBound...].map{CGFloat(Int(String(UnicodeScalar($0)),radix:32) ?? 0)/31}}
        return (one,v.1,wave)
    }
    private static let little:NSCache<NSString,UIImage>={let c=NSCache<NSString,UIImage>();c.totalCostLimit=48*1024*1024;return c}()
    private static let maker=DispatchQueue(label:"intouch.little",qos:.userInitiated)
    static func small(_ photo:String,_ side:CGFloat,_ done:@escaping(UIImage)->Void)->UIImage? {
        guard sizes[photo] != nil else{return nil}
        if let v=little.object(forKey:photo as NSString) {return v}
        let raw=fresh[photo],url=files[photo]
        maker.async{
            guard let data=raw ?? url.flatMap({try? Data(contentsOf:$0)}),let source=CGImageSourceCreateWithData(data as CFData,nil),
                  let picture=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:side,kCGImageSourceShouldCacheImmediately:true] as CFDictionary) else{return}
            let v=UIImage(cgImage:picture);little.setObject(v,forKey:photo as NSString,cost:picture.bytesPerRow*picture.height);DispatchQueue.main.async{done(v)}
        }
        return nil
    }
    static func waiting(_ photo:String)->(CGSize,UIColor)? {
        guard photo.hasPrefix("wait:") else{return nil}
        let p=photo.dropFirst(5).split(separator:",");guard p.count==3,let w=Double(p[0]),let h=Double(p[1]),w>0,h>0 else{return nil}
        return (CGSize(width:w,height:h),nativeColor("#"+p[2],.systemGray))
    }
    static func size(_ photo:String)->CGSize? {photo.isEmpty ? nil:sizes[photo] ?? waiting(photo)?.0}
    static func image(_ photo:String)->UIImage? {
        guard sizes[photo] != nil else{return nil}
        if let v=cache.object(forKey:photo as NSString){return v}
        guard let data=fresh[photo] ?? files[photo].flatMap({try? Data(contentsOf:$0)}),let source=CGImageSourceCreateWithData(data as CFData,nil),
              let picture=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:1600,kCGImageSourceShouldCacheImmediately:true] as CFDictionary) else{return nil}
        let v=UIImage(cgImage:picture);cache.setObject(v,forKey:photo as NSString,cost:picture.bytesPerRow*picture.height);return v
    }
}
// The sign on a photo that speaks.
private final class NativeSaidMark:UIView {
    private let sign=UIImageView(image:UIImage(systemName:"waveform",withConfiguration:UIImage.SymbolConfiguration(pointSize:10.5,weight:.semibold))),words=UILabel();private(set) var wide:CGFloat=0
    override init(frame:CGRect){super.init(frame:frame);isHidden=true;isUserInteractionEnabled=false;backgroundColor=UIColor(red:0.08,green:0.09,blue:0.1,alpha:0.52);layer.cornerRadius=11;sign.tintColor = .white;sign.contentMode = .center;words.textColor = .white;words.font = .monospacedDigitSystemFont(ofSize:12,weight:.semibold);addSubview(sign);addSubview(words)}
    required init?(coder:NSCoder){nil}
    static func clock(_ s:Double)->String {let n=max(0,Int(s));return "\(n/60):"+String(format:"%02d",n%60)}
    func set(_ secs:Double){isHidden=secs<=0;guard secs>0 else{return};words.text=Self.clock(secs);wide=ceil(words.intrinsicContentSize.width)+32}
    override func layoutSubviews(){super.layoutSubviews();sign.frame=CGRect(x:7,y:4,width:14,height:14);words.frame=CGRect(x:24,y:0,width:bounds.width-24,height:22)}
}
// The voice of a photo on the whole screen: it speaks by itself and cannot be made silent. A white line runs along the lower edge of the photo; a tap there lets it speak again.
private final class NativeSaidLine:UIControl,AVAudioPlayerDelegate {
    private let dim=UIView(),lit=UIView();private var player:AVAudioPlayer?,link:CADisplayLink?,at:CGFloat=0;private let secs:Double
    init?(_ v:(Data,Double,[CGFloat])){
        secs=v.1;super.init(frame:.zero);guard let p=try? AVAudioPlayer(data:v.0) else{return nil};player=p;p.delegate=self
        dim.backgroundColor=UIColor(white:1,alpha:0.36);lit.backgroundColor = .white;for v in [dim,lit] {v.isUserInteractionEnabled=false;addSubview(v)}
        addTarget(self,action:#selector(again),for:.touchUpInside);isAccessibilityElement=true;accessibilityTraits = .startsMediaSession
    }
    required init?(coder:NSCoder){nil}
    override func layoutSubviews(){super.layoutSubviews();dim.frame=CGRect(x:0,y:bounds.height-3,width:bounds.width,height:3);lit.frame=CGRect(x:0,y:bounds.height-3,width:bounds.width*at,height:3)}
    private func draw(_ t:Double){at=CGFloat(secs>0 ? min(1,t/secs):0);lit.frame=CGRect(x:0,y:bounds.height-3,width:bounds.width*at,height:3)}
    @objc private func again(){UIImpactFeedbackGenerator(style:.light).impactOccurred();player?.currentTime=0;begin()}
    func begin(){
        guard !CallDesk.on,let p=player else{return};NativeVoicePlayer.shared.stop();let s=AVAudioSession.sharedInstance();try? s.setCategory(.playback,mode:.spokenAudio);try? s.setActive(true);p.play()
        UIView.animate(withDuration:0.2){self.dim.alpha=1;self.lit.alpha=1};if link==nil {link=CADisplayLink(target:self,selector:#selector(beat));link?.add(to:.main,forMode:.common)}
    }
    @objc private func beat(){if let p=player,p.isPlaying {draw(p.currentTime)}}
    func stop(){link?.invalidate();link=nil;guard let p=player else{return};player=nil;p.stop();try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)}
    func audioPlayerDidFinishPlaying(_ p:AVAudioPlayer,successfully:Bool){link?.invalidate();link=nil;draw(secs);UIView.animate(withDuration:0.35,delay:0.25){self.dim.alpha=0;self.lit.alpha=0}}
}
// While a row is being inserted the table cuts every cell to its own frame. The bubbles are gliding from their
// old places at that moment, so short ones vanished for a few frames. These cells can not be cut.
private final class NativeOpenLayer:CALayer {
    override var masksToBounds:Bool {get{false} set{}}
}
// What the two have put under a message.
private final class NativeChip:UIView {
    private let words=UILabel();private var shown:[String]=[],dim:Bool?
    static func width(_ re:[String])->CGFloat {re.count<2 ? 35:re[0]==re[1] ? 47:56}
    override init(frame:CGRect){
        super.init(frame:frame);isHidden=true;layer.cornerRadius=13;layer.shadowColor=UIColor.black.cgColor;layer.shadowOffset=CGSize(width:0,height:1);layer.shadowRadius=2.5;layer.borderWidth=0.5
        words.textAlignment = .center;addSubview(words);isAccessibilityElement=true;accessibilityTraits = .button
    }
    required init?(coder:NSCoder){nil}
    override func layoutSubviews(){super.layoutSubviews();words.frame=bounds;layer.shadowPath=UIBezierPath(roundedRect:bounds,cornerRadius:13).cgPath}
    func set(_ re:[String],dark:Bool,soft:Bool){
        if dim != dark {dim=dark;backgroundColor=dark ? UIColor(red:0.17,green:0.18,blue:0.2,alpha:1):.white;layer.borderColor=(dark ? UIColor.white.withAlphaComponent(0.12):UIColor.black.withAlphaComponent(0.08)).cgColor;layer.shadowOpacity=dark ? 0.4:0.16}
        guard re != shown else{return};let was=shown;shown=re;accessibilityLabel=re.joined(separator:" ");layer.removeAnimation(forKey:"pop")
        if re.isEmpty {
            guard soft,window != nil,!UIAccessibility.isReduceMotionEnabled else{isHidden=true;return}
            UIView.animate(withDuration:0.16,delay:0,options:[.curveEaseIn,.beginFromCurrentState],animations:{self.alpha=0;self.transform=CGAffineTransform(scaleX:0.3,y:0.3)},completion:{_ in self.alpha=1;self.transform = .identity;if self.shown.isEmpty {self.isHidden=true}});return
        }
        let t=NSMutableAttributedString(),faces=re.count==2 && re[0]==re[1] ? [re[0]]:re
        for (i,e) in faces.enumerated() {t.append(NSAttributedString(string:(i>0 ? " ":"")+e,attributes:[.font:UIFont.systemFont(ofSize:15)]))}
        if faces.count<re.count {t.append(NSAttributedString(string:" 2",attributes:[.font:UIFont.systemFont(ofSize:12,weight:.semibold),.foregroundColor:dark ? UIColor(white:0.85,alpha:1):UIColor(white:0.3,alpha:1),.baselineOffset:1.2]))}
        words.attributedText=t;isHidden=false;alpha=1;transform = .identity
        guard soft,window != nil,!UIAccessibility.isReduceMotionEnabled else{return}
        let a=CAKeyframeAnimation(keyPath:"transform.scale");a.values=was.isEmpty ? [0.1,1.24,0.93,1.03,1]:[0.7,1.18,0.95,1];a.duration=was.isEmpty ? 0.46:0.34
        a.timingFunctions=Array(repeating:CAMediaTimingFunction(name:.easeOut),count:a.values!.count-1);layer.add(a,forKey:"pop")
    }
}
private final class NativeBubbleCell:UITableViewCell {
    override class var layerClass:AnyClass {NativeOpenLayer.self}
    override var clipsToBounds:Bool {get{false} set{}}
    static var dayTint:UIColor?
    let bubble=UIView(), bodyLabel=UILabel(), timeLabel=UILabel(), quoteLabel=UILabel(), dayLabel=UILabel(), imageBox=UIImageView(), tick=NativeTickView(), metaPill=UIView(), voice=NativeVoiceView(), card=NativeCallCard(),paper=NativeFileCard(),chip=NativeChip()
    let quoteBox=UIView(), quoteRail=UIView(), quoteName=UILabel(), quoteThumbnail=UIImageView(), fwdSign=UIImageView(), fwdWord=UILabel()
    let postLine=UILabel(),postCard=UIImageView(),postWords=UILabel(),face=NativePostFace(),saidMark=NativeSaidMark()
    private let photoShape=CAShapeLayer()
    private let tail=CAShapeLayer(), gradientMask=CAShapeLayer()
    private let outgoingGradient=CAGradientLayer(),plate=CAGradientLayer()
    private var item:NativeMessage?, showDay=false, runEnd=true, runStart=true
    var ready:(CGFloat,NativeBubbleLayout)?
    private(set) var outline:UIBezierPath?
    override init(style:UITableViewCell.CellStyle,reuseIdentifier:String?) {
        super.init(style:style,reuseIdentifier:reuseIdentifier)
        backgroundColor = .clear;selectionStyle = .none;contentView.backgroundColor = .clear;clipsToBounds=false;contentView.clipsToBounds=false
        postLine.font=NativeBubbleLayout.postFont;postLine.textColor = .white;postLine.textAlignment = .center;postLine.lineBreakMode = .byTruncatingTail;postLine.layer.cornerRadius=11.5;postLine.clipsToBounds=true
        postCard.contentMode = .scaleAspectFill;postCard.clipsToBounds=true;postCard.layer.cornerRadius=18;postCard.layer.cornerCurve = .continuous;postCard.addSubview(postWords);postWords.font=NativeBubbleLayout.postInk;postWords.textColor = .white;postWords.textAlignment = .center;postWords.numberOfLines=0
        for v in [postLine,postCard] as [UIView] {v.isHidden=true;contentView.addSubview(v)}
        contentView.addSubview(bubble);contentView.addSubview(dayLabel);bubble.layer.insertSublayer(tail,at:0);bubble.layer.insertSublayer(outgoingGradient,above:tail);outgoingGradient.mask=gradientMask;plate.isHidden=true;bubble.layer.insertSublayer(plate,at:0);bubble.clipsToBounds=false
        bubble.addSubview(imageBox);bubble.addSubview(saidMark);bubble.addSubview(face);bubble.addSubview(quoteBox);bubble.addSubview(fwdSign);bubble.addSubview(fwdWord);fwdWord.font=NativeBubbleLayout.fwdFont;fwdWord.lineBreakMode = .byTruncatingTail;fwdSign.contentMode = .center;fwdSign.image=UIImage(systemName:"arrowshape.turn.up.right.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:10.5,weight:.regular));quoteBox.addSubview(quoteRail);quoteBox.addSubview(quoteThumbnail);quoteBox.addSubview(quoteName);quoteBox.addSubview(quoteLabel);bubble.addSubview(bodyLabel);bubble.addSubview(voice);bubble.addSubview(card);bubble.addSubview(paper);bubble.addSubview(metaPill);bubble.addSubview(timeLabel);bubble.addSubview(tick);bubble.addSubview(chip)
        bubble.backgroundColor = .clear
        bodyLabel.font=NativeBubbleLayout.font;bodyLabel.numberOfLines=0;bodyLabel.lineBreakMode = .byWordWrapping
        quoteBox.layer.cornerRadius=6;quoteBox.clipsToBounds=true;quoteThumbnail.contentMode = .scaleAspectFill;quoteThumbnail.clipsToBounds=true;quoteThumbnail.layer.cornerRadius=5;quoteThumbnail.isUserInteractionEnabled=false;quoteRail.isUserInteractionEnabled=false;quoteName.font = .systemFont(ofSize:14,weight:.semibold);quoteName.lineBreakMode = .byTruncatingTail;quoteLabel.font = .systemFont(ofSize:14);quoteLabel.numberOfLines=1;quoteLabel.lineBreakMode = .byTruncatingTail
        timeLabel.font=NativeBubbleLayout.timeFont;timeLabel.textAlignment = .right;timeLabel.lineBreakMode = .byClipping;timeLabel.numberOfLines=1
        dayLabel.font = NativeBubbleLayout.dayFont;dayLabel.textAlignment = .center;dayLabel.textColor = .white;dayLabel.layer.cornerRadius=12;dayLabel.clipsToBounds=true
        imageBox.contentMode = .scaleAspectFill;imageBox.clipsToBounds=true;imageBox.layer.mask=photoShape
        metaPill.layer.cornerRadius=10;metaPill.backgroundColor=UIColor.black.withAlphaComponent(0.3)
    }
    required init?(coder:NSCoder){fatalError()}
    // The line over a forwarded post: the arrow and the words.
    static func sentOn(_ text:String)->NSAttributedString {
        let line=NSMutableAttributedString()
        if let sign=UIImage(systemName:"arrowshape.turn.up.right.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:10.5,weight:.regular))?.withTintColor(.white,renderingMode:.alwaysOriginal) {let a=NSTextAttachment();a.image=sign;a.bounds=CGRect(x:0,y:-0.5,width:sign.size.width,height:sign.size.height);line.append(NSAttributedString(attachment:a));line.append(NSAttributedString(string:"  "))}
        line.append(NSAttributedString(string:text));line.addAttributes([.font:NativeBubbleLayout.postFont,.foregroundColor:UIColor.white],range:NSRange(location:0,length:line.length));return line
    }
    // Keeps the plain words readable over the drawings of a wallpaper.
    private static let handles = try? NSRegularExpression(pattern:#"(?<![\p{L}\p{M}\p{N}_@/])@[A-Za-z0-9_]+(?:\.[A-Za-z0-9_]+)*(?![\p{L}\p{M}\p{N}_])"#)
    private static let webs = try? NSRegularExpression(pattern:#"(?<![\p{L}\p{N}_@./-])(?:https?://|www\.)[^\s<>"'`«»]+|(?<![\p{L}\p{N}_@./-])(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+(?:com|net|org|ru|lv|lt|ee|ua|by|kz|de|fr|pl|io|app|dev|me|tv|info|eu|uk|us|gg|ai|be|ly|shop|site|online|store)(?![\p{L}\p{N}_-])(?:/[^\s<>"'`«»]*)?"#,options:.caseInsensitive)
    private static func addresses(_ text:String,_ range:NSRange)->[NSRange] {
        guard text.contains("."),let l=webs?.matches(in:text,range:range) else{return []}
        return l.compactMap{m in
            let t=(text as NSString).substring(with:m.range);var n=t
            while let c=n.last,".,;:!?…".contains(c) || c==")" && !t.contains("(") {n.removeLast()}
            return n.count>3 ? NSRange(location:m.range.location,length:(n as NSString).length):nil
        }
    }
    private var mentionRanges:[NSRange]=[],webRanges:[NSRange]=[]
    // The round arrow and the word for a story.
    static func ofTale(_ word:String,_ ink:UIColor)->NSAttributedString {
        let line=NSMutableAttributedString()
        if let sign=UIImage(systemName:"arrowshape.turn.up.left.circle",withConfiguration:UIImage.SymbolConfiguration(pointSize:13,weight:.medium))?.withTintColor(ink,renderingMode:.alwaysOriginal) {let a=NSTextAttachment(image:sign);a.bounds=CGRect(x:0,y:-2.5,width:sign.size.width,height:sign.size.height);line.append(NSAttributedString(attachment:a));line.append(NSAttributedString(string:" "))}
        line.append(NSAttributedString(string:word));line.addAttributes([.font:NativeBubbleLayout.quoteFont,.foregroundColor:ink],range:NSRange(location:0,length:line.length));return line
    }
    private func renderBody(_ text:String,ink:UIColor,blue:UIColor,now:Bool=false){
        let range=NSRange(location:0,length:(text as NSString).length)
        mentionRanges=text.contains("@") ? (Self.handles?.matches(in:text,range:range).map{$0.range} ?? []) : []
        webRanges=Self.addresses(text,range);if !webRanges.isEmpty {mentionRanges.removeAll{m in webRanges.contains{NSIntersectionRange($0,m).length>0}}}
        bodyLabel.attributedText=nil
        bodyLabel.textColor=ink
        let q=NativeBubbleCell.hunted,folded=q.isEmpty ? "":nativeFold(text)
        var marks:[NSRange]=[]
        if !q.isEmpty,folded.utf16.count==range.length {
            var at=0
            while at<range.length {
                let r=(folded as NSString).range(of:q,options:.literal,range:NSRange(location:at,length:range.length-at))
                if r.location==NSNotFound {break}
                marks.append(r);at=r.location+max(1,r.length)
            }
        }
        guard !mentionRanges.isEmpty || !marks.isEmpty || !webRanges.isEmpty else {bodyLabel.text=text;return}
        let style=NSMutableParagraphStyle()
        style.lineBreakMode = .byWordWrapping
        style.alignment = .natural
        let rich=NSMutableAttributedString(string:text,attributes:[.font:NativeBubbleLayout.font,.foregroundColor:ink,.paragraphStyle:style])
        for r in mentionRanges {rich.addAttribute(.foregroundColor,value:blue,range:r)}
        for r in webRanges {rich.addAttribute(.underlineStyle,value:NSUnderlineStyle.single.rawValue,range:r)}
        // Only the words are marked: strongly in the message found now, faintly in the others.
        for r in marks {rich.addAttributes(now ? [.backgroundColor:UIColor(red:1,green:0.80,blue:0.20,alpha:1),.foregroundColor:UIColor.black]:[.backgroundColor:UIColor(red:1,green:0.80,blue:0.20,alpha:0.36)],range:r)}
        bodyLabel.attributedText=rich
    }
    func mention(at point:CGPoint)->String? {touched(mentionRanges,point)}
    func address(at point:CGPoint)->URL? {touched(webRanges,point).flatMap{URL(string:$0.lowercased().hasPrefix("http") ? $0:"https://"+$0) ?? URL(string:("https://"+$0).addingPercentEncoding(withAllowedCharacters:.urlFragmentAllowed) ?? "")}}
    private func touched(_ ranges:[NSRange],_ point:CGPoint)->String?{
        guard !ranges.isEmpty,!bodyLabel.isHidden,bodyLabel.bounds.contains(point),let rich=bodyLabel.attributedText else{return nil}
        let storage=NSTextStorage(attributedString:rich)
        let layout=NSLayoutManager()
        let box=NSTextContainer(size:CGSize(width:bodyLabel.bounds.width,height:CGFloat.greatestFiniteMagnitude))
        box.lineFragmentPadding=0
        box.lineBreakMode = .byWordWrapping
        layout.addTextContainer(box)
        storage.addLayoutManager(layout)
        layout.ensureLayout(for:box)
        let used=layout.usedRect(for:box)
        let hit=CGPoint(x:point.x,y:point.y-(bodyLabel.bounds.height-used.height)/2)
        guard layout.numberOfGlyphs>0 else{return nil}
        let g=layout.glyphIndex(for:hit,in:box)
        guard g<layout.numberOfGlyphs else{return nil}
        let index=layout.characterIndexForGlyph(at:g)
        for r in ranges where NSLocationInRange(index,r){
            let span=layout.glyphRange(forCharacterRange:r,actualCharacterRange:nil)
            var found=false
            layout.enumerateEnclosingRects(forGlyphRange:span,withinSelectedGlyphRange:NSRange(location:NSNotFound,length:0),in:box){rect,_ in
                if rect.insetBy(dx:-1,dy:-2).contains(hit){found=true}
            }
            if found{return (rich.string as NSString).substring(with:r)}
        }
        return nil
    }
    // Sending: the bubble grows out of the input field while the text and the quote travel from where they were.
    // Only presentation is animated, the bubble itself already has its final layout.
    func grow(from field:CGRect,text:CGPoint,quote:CGPoint?,duration:TimeInterval,vertical:CAMediaTimingFunction,horizontal:CAMediaTimingFunction){
        let size=bubble.bounds.size
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer {CATransaction.commit()}
        func run(_ layer:CALayer,_ key:String,_ from:Any,_ to:Any,_ timing:CAMediaTimingFunction,_ time:TimeInterval?=nil,additive:Bool=false){
            let a=CABasicAnimation(keyPath:key);a.fromValue=from;a.toValue=to;a.duration=time ?? duration;a.timingFunction=timing;a.isAdditive=additive
            a.preferredFrameRateRange=CAFrameRateRange(minimum:80,maximum:120,preferred:120);layer.add(a,forKey:"grow-"+key)
        }
        let even=CAMediaTimingFunction(name:.linear),zero=CGFloat(0),one=CGFloat(1)
        plate.backgroundColor=outgoingGradient.isHidden ? tail.fillColor:nil
        plate.colors=outgoingGradient.isHidden ? nil:outgoingGradient.colors;plate.locations=outgoingGradient.locations;plate.startPoint=outgoingGradient.startPoint;plate.endPoint=outgoingGradient.endPoint;plate.cornerRadius=min(16,min(size.width,size.height)/2);plate.frame=CGRect(origin:.zero,size:size);plate.isHidden=false
        run(plate,"cornerRadius",CGFloat(20),plate.cornerRadius,horizontal)
        run(plate,"bounds.size.width",field.width,size.width,horizontal);run(plate,"position.x",field.midX,size.width/2,horizontal)
        run(plate,"bounds.size.height",field.height,size.height,vertical);run(plate,"position.y",field.midY,size.height/2,vertical)
        run(plate,"opacity",zero,one,even,duration*0.4)
        // The outline with the tail joins at the very end; the plate below it has the same colour.
        let shape=CAKeyframeAnimation(keyPath:"opacity");shape.values=[0,0,1];shape.keyTimes=[0,0.55,1];shape.duration=duration;tail.add(shape,forKey:"grow-opacity");outgoingGradient.add(shape,forKey:"grow-opacity")
        func travel(_ v:UIView,_ from:CGPoint){
            if abs(from.x)>0.25 {run(v.layer,"position.x",from.x,zero,horizontal,additive:true)}
            if abs(from.y)>0.25 {run(v.layer,"position.y",from.y,zero,vertical,additive:true)}
        }
        travel(bodyLabel,text);if !card.isHidden {run(card.layer,"opacity",zero,one,even,duration*0.8)};if !paper.isHidden {run(paper.layer,"opacity",zero,one,even,duration*0.8)};if !voice.isHidden {run(voice.layer,"opacity",zero,one,even,duration*0.8)}
        if !quoteBox.isHidden {
            travel(quoteBox,quote ?? CGPoint(x:field.minX-quoteBox.frame.minX,y:0))
            let wash=quoteBox.backgroundColor ?? .clear,clear=wash.withAlphaComponent(0).cgColor
            let a=CAKeyframeAnimation(keyPath:"backgroundColor");a.values=[clear,clear,wash.cgColor];a.keyTimes=[0,0.3,1];a.duration=duration;quoteBox.layer.add(a,forKey:"grow-backgroundColor")
            if quote==nil {run(quoteBox.layer,"opacity",zero,one,even,duration*0.4)}
        }
        for v in [fwdSign as UIView,fwdWord as UIView] where !v.isHidden {run(v.layer,"opacity",zero,one,even,duration*0.8)}
        for v in [timeLabel as UIView,tick as UIView] {travel(v,CGPoint(x:field.maxX-size.width,y:0));run(v.layer,"opacity",zero,one,even,duration*0.8)}
    }
    // One light blue to blue wash lies over the whole screen; the bubble shows its part of it.
    weak var washSpace:UIView?
    // Standing still: the colours go down and back up again along the list, so a message keeps its own shade while it is scrolled.
    var washRest:(()->CGFloat?)?,washAll:[CGColor]=[]
    func paintWash(){
        guard !outgoingGradient.isHidden,bubble.bounds.height>1,let space=washSpace,space.bounds.height>1 else{return}
        let height=space.bounds.height
        if let rest=washRest {
            guard let at=rest() else{return}
            let part=(at/height).rounded(.down),size=bubble.bounds.height,back=Array(washAll.reversed()),odd=Int(part)%2 != 0
            CATransaction.begin();CATransaction.setDisableActions(true)
            outgoingGradient.locations=nil;outgoingGradient.colors=odd ? back+washAll:washAll+back
            outgoingGradient.startPoint=CGPoint(x:0.5,y:(part*height-at)/size);outgoingGradient.endPoint=CGPoint(x:0.5,y:((part+2)*height-at)/size)
            CATransaction.commit();return
        }
        let top=bubble.convert(CGPoint.zero,to:space).y,h=bubble.bounds.height
        CATransaction.begin();CATransaction.setDisableActions(true)
        outgoingGradient.startPoint=CGPoint(x:0.5,y:-top/h);outgoingGradient.endPoint=CGPoint(x:0.5,y:(height-top)/h)
        CATransaction.commit()
    }
    // The list moves up by some distance: the wash of a bubble glides with it instead of jumping to its new part at once.
    func glideWash(by shift:CGFloat,duration:TimeInterval,timing:CAMediaTimingFunction){
        guard !outgoingGradient.isHidden,washRest==nil,bubble.bounds.height>1,abs(shift)>0.25 else{return}
        let step=shift/bubble.bounds.height
        for (key,point) in [("startPoint",outgoingGradient.startPoint),("endPoint",outgoingGradient.endPoint)] {
            let a=CABasicAnimation(keyPath:key);a.fromValue=NSValue(cgPoint:CGPoint(x:point.x,y:point.y-step));a.toValue=NSValue(cgPoint:point);a.duration=duration;a.timingFunction=timing
            outgoingGradient.add(a,forKey:"wash-"+key)
        }
    }
    // An empty place for a photo that is still loading: its main colour and a turning ring.
    private var waitRing:UIView?
    private func showWait(_ on:Bool){
        guard on else{waitRing?.removeFromSuperview();waitRing=nil;return}
        if waitRing == nil {
            let v=UIView(frame:CGRect(x:0,y:0,width:46,height:46));v.backgroundColor=UIColor(white:0,alpha:0.34);v.layer.cornerRadius=23;v.isUserInteractionEnabled=false
            let ring=CAShapeLayer();ring.frame=v.bounds;ring.path=UIBezierPath(arcCenter:CGPoint(x:23,y:23),radius:16.5,startAngle:0,endAngle:.pi*1.5,clockwise:true).cgPath
            ring.fillColor=nil;ring.strokeColor=UIColor.white.cgColor;ring.lineWidth=2.5;ring.lineCap = .round;v.layer.addSublayer(ring)
            imageBox.addSubview(v);waitRing=v
        }
        guard let ring=waitRing?.layer.sublayers?.first,ring.animation(forKey:"turn")==nil else{return}
        let a=CABasicAnimation(keyPath:"transform.rotation.z");a.fromValue=0;a.toValue=Double.pi*2;a.duration=0.9;a.repeatCount = .infinity;a.isRemovedOnCompletion=false;ring.add(a,forKey:"turn")
    }
    func stopWash(){for key in ["wash-startPoint","wash-endPoint"] {outgoingGradient.removeAnimation(forKey:key)}}
    func endGrow(){
        guard !plate.isHidden else{return}
        CATransaction.begin();CATransaction.setDisableActions(true)
        plate.isHidden=true
        for l in [plate,tail,outgoingGradient,bodyLabel.layer,voice.layer,card.layer,paper.layer,quoteBox.layer,fwdSign.layer,fwdWord.layer,timeLabel.layer,tick.layer] {for key in l.animationKeys() ?? [] where key.hasPrefix("grow-") {l.removeAnimation(forKey:key)}}
        CATransaction.commit()
    }
    func restoreBubble(growing:Bool=false){
        if !growing {endGrow()}
        if bubble.superview !== contentView {bubble.removeFromSuperview();contentView.insertSubview(bubble,belowSubview:dayLabel)}
        bubble.alpha=1;bubble.transform = .identity;setNeedsLayout();layoutIfNeeded()
    }
    // The words being searched for, already folded; empty when nobody searches.
    static var hunted="",huntedAt = -1
    // The colour of the theme for the round button in the other person's messages.
    static var voiceTint:UIColor?,mineTint:UIColor?
    func drift(_ y:CGFloat){
        let t=y==0 ? CGAffineTransform.identity:CGAffineTransform(translationX:0,y:y)
        if bubble.superview === contentView {bubble.transform=t}
        dayLabel.transform=t;postLine.transform=t;postCard.transform=t
    }
    override func prepareForReuse(){super.prepareForReuse();item=nil;ready=nil;showWait(false);imageBox.layer.removeAnimation(forKey:"come");contentView.layer.removeAllAnimations();contentView.transform = .identity;dayLabel.transform = .identity;postLine.transform = .identity;postCard.transform = .identity;bubble.layer.removeAllAnimations();stopWash();restoreBubble()}
    func configure(_ m:NativeMessage,day:Bool,start:Bool,end:Bool,inColor:UIColor,outColor:UIColor,ink:UIColor,accent:UIColor,outgoingMeta:UIColor,dark:Bool,wash:[CGColor]=[],animatedRead:Bool=false) {
        let same=item?.index==m.index
        item=m;showDay=day;runStart=start;runEnd=end
        // The detached flying cell must use the chat theme, not the device's inherited trait.
        let traits=UITraitCollection(userInterfaceStyle:dark ? .dark:.light)
        let fill=(m.mine ? outColor : inColor).resolvedColor(with:traits)
        let stableAccent=accent.resolvedColor(with:traits)
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer {CATransaction.commit()}
        outgoingGradient.isHidden = !m.mine || wash.count<2 || !m.pub.isEmpty || m.big;outgoingGradient.colors=wash;outgoingGradient.locations=wash.count==3 ? [0.38,0.65,0.92]:nil;tail.isHidden = !outgoingGradient.isHidden || !m.pub.isEmpty || m.big
        var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
        let resolved=fill
        let rgb=resolved.getRed(&r,green:&g,blue:&b,alpha:&a)
        let darkFill=rgb ? (0.2126*r+0.7152*g+0.0722*b < 0.56) : dark
        let stableInk:UIColor=m.mine ? (darkFill ? .white:nativeColor("#171B20",.black)):ink.resolvedColor(with:traits),lit=m.mine && darkFill
        let meta:UIColor = m.mine ? outgoingMeta.resolvedColor(with:traits) : (darkFill ? UIColor.white.withAlphaComponent(0.55) : nativeColor("#8E8E93",.secondaryLabel))
        CATransaction.begin();CATransaction.setDisableActions(true);tail.fillColor=fill.cgColor;CATransaction.commit()
        bodyLabel.font=m.big ? NativeBubbleLayout.signFont:NativeBubbleLayout.font
        renderBody(m.text,ink:stableInk,blue:darkFill ? UIColor(red:0.43,green:0.83,blue:1,alpha:1):UIColor(red:0,green:0.38,blue:0.77,alpha:1),now:m.index==NativeBubbleCell.huntedAt)
        let quoted=m.quote.components(separatedBy:": ");// The stripe, the name and the quiet wash behind them are one colour: blue for my words, grey for the other person's own, a muted shade of the bubble's ink in mine.
        let qColor:UIColor=m.big ? .white:m.mine ? (lit ? .white:nativeMuted(meta)):m.quoteOwn ? nativeColor(dark ? "#6DBDF7":"#1A74B8",stableAccent):nativeColor(dark ? "#B4BAC2":"#5F6B78",stableAccent)
        quoteName.text=quoted.count>1 ? quoted[0]:"Reply";quoteLabel.attributedText=nil;quoteLabel.font=NativeBubbleLayout.quoteFont;quoteLabel.text=quoted.count>1 ? quoted.dropFirst().joined(separator:": "):m.quote;quoteName.textColor=qColor;quoteLabel.textColor=m.big ? .white:stableInk;if m.tale {quoteLabel.attributedText=Self.ofTale(quoteLabel.text ?? "",m.big ? .white:stableInk)};quoteBox.layer.cornerRadius=m.big ? 11:6;quoteRail.backgroundColor=qColor;quoteBox.backgroundColor=m.big ? nativeDense(NativeBubbleCell.dayTint ?? nativePill(dark),dark):qColor.withAlphaComponent(m.mine && lit ? 0.14:dark ? 0.11:0.09);quoteBox.isHidden=m.quote.isEmpty;quoteThumbnail.image=NativePhotoCache.image(m.quoteImage);quoteThumbnail.isHidden=quoteThumbnail.image==nil
        // The time of a voice and of a file is as clear as the words, on any wallpaper.
        let clear=m.voice.isEmpty && m.file.isEmpty ? meta:stableInk.withAlphaComponent(m.mine ? 0.88:0.72)
        for v in [fwdSign,fwdWord] as [UIView] {v.isHidden=m.fwd.isEmpty};if !m.fwd.isEmpty {fwdWord.text=m.fwd;fwdWord.textColor=stableInk.withAlphaComponent(0.62);fwdSign.tintColor=stableInk.withAlphaComponent(0.62)}
        timeLabel.text=m.time;timeLabel.textColor=clear
        dayLabel.text=m.day;dayLabel.isHidden = !day;dayLabel.backgroundColor=NativeBubbleCell.dayTint ?? nativePill(dark)
        postLine.isHidden=m.post.isEmpty;postCard.isHidden=m.post.isEmpty || m.quoteImage.isEmpty && m.postText.isEmpty
        if !m.post.isEmpty {if m.postFwd {postLine.attributedText=Self.sentOn(m.post)} else {postLine.attributedText=nil;postLine.text=m.post};postLine.backgroundColor=nativeDense(NativeBubbleCell.dayTint ?? nativePill(dark),dark);postCard.image=NativePhotoCache.image(m.quoteImage);postCard.backgroundColor=m.quoteImage.isEmpty ? nativeColor("#262C36",.darkGray):UIColor(white:0.5,alpha:0.3);postWords.text=m.quoteImage.isEmpty ? m.postText:""}
        else {postCard.image=nil}
        let image=NativePhotoCache.image(m.photo),empty=image==nil ? NativePhotoCache.waiting(m.photo):nil,shown=image != nil || empty != nil
        if same && waitRing != nil && image != nil {let come=CATransition();come.type = .fade;come.duration=0.22;imageBox.layer.add(come,forKey:"come")}
        imageBox.image=image;imageBox.isHidden = !shown;imageBox.backgroundColor=empty?.1;showWait(empty != nil);saidMark.set(image != nil && m.pub.isEmpty ? NativePhotoCache.secs(m.photo):0)
        voice.isHidden=m.voice.isEmpty;if !m.voice.isEmpty {voice.set(m,ink:stableInk,accent:m.mine ? Self.mineTint ?? stableInk:Self.voiceTint ?? stableAccent,mark:m.mine ? Self.mineTint ?? stableInk:Self.voiceTint ?? stableAccent)}
        card.isHidden=m.call.isEmpty;if !m.call.isEmpty {card.set(m,ink:stableInk,faint:meta)}
        paper.isHidden=m.file.isEmpty;if !m.file.isEmpty {paper.set(m,ink:stableInk,accent:m.mine ? Self.mineTint ?? stableInk:Self.voiceTint ?? stableAccent,live:same)}
        bodyLabel.isHidden = !m.pub.isEmpty || m.text.isEmpty && (shown || !m.voice.isEmpty || !m.call.isEmpty || !m.file.isEmpty);metaPill.isHidden = !m.big && (!shown || !m.text.isEmpty && m.pub.isEmpty);metaPill.backgroundColor=m.big ? nativeDense(NativeBubbleCell.dayTint ?? nativePill(dark),dark):UIColor.black.withAlphaComponent(0.3)
        face.isHidden=m.pub.isEmpty || !shown;if !face.isHidden {face.set(m,dark:dark,ready:image != nil)}
        timeLabel.font=metaPill.isHidden ? NativeBubbleLayout.timeFont:NativeBubbleLayout.photoTimeFont
        if !metaPill.isHidden {timeLabel.textColor = .white}
        tick.isHidden = !m.mine || !m.call.isEmpty;timeLabel.isHidden = !m.call.isEmpty;tick.configure(read:m.read,color:metaPill.isHidden ? clear:.white,animated:animatedRead && same)
        chip.set(m.re,dark:dark,soft:same)
        setNeedsLayout()
    }
    override func layoutSubviews(){
        // Rows enter the screen while the list rides with the keyboard; their own geometry must not animate.
        UIView.performWithoutAnimation {self.place()}
    }
    private func place(){
        super.layoutSubviews()
        guard let m=item else{return}
        let l:NativeBubbleLayout
        if let ready=ready,abs(ready.0-contentView.bounds.width)<0.5 {l=ready.1}
        else {l=NativeBubbleLayout.calculate(m,width:contentView.bounds.width,showDay:showDay,start:runStart)}
        dayLabel.bounds=CGRect(origin:.zero,size:l.date.size);dayLabel.center=CGPoint(x:l.date.midX,y:l.date.midY)
        for (v,r) in [(postLine,l.post),(postCard,l.postCard)] as [(UIView,CGRect)] {v.bounds=CGRect(origin:.zero,size:r.size);v.center=CGPoint(x:r.midX,y:r.midY)}
        postWords.frame=CGRect(x:14,y:12,width:max(0,l.postCard.width-28),height:max(0,l.postCard.height-38))
        // A live bubble may be temporarily hosted above the table during its send transition.
        // Leave its already-laid-out geometry alone until it returns to this cell.
        guard bubble.superview === contentView else{return}
        bubble.bounds=CGRect(origin:.zero,size:l.bubble.size);bubble.center=CGPoint(x:l.bubble.midX,y:l.bubble.midY);bodyLabel.frame=l.text;voice.frame=l.voice;card.frame=l.call;paper.frame=l.file;if l.chip.width>0 {chip.bounds=CGRect(origin:.zero,size:l.chip.size);chip.center=CGPoint(x:l.chip.midX,y:l.chip.midY)};quoteBox.frame=l.quote;quoteRail.frame=CGRect(x:0,y:0,width:4,height:l.quote.height);quoteBox.bringSubviewToFront(quoteRail);if !m.fwd.isEmpty {let row:CGFloat=l.photo.width>0 ? 8:6;fwdSign.frame=CGRect(x:15,y:row+1,width:14,height:15);fwdWord.frame=CGRect(x:33,y:row,width:max(0,l.bubble.width-47),height:17)};let quoteX:CGFloat=quoteThumbnail.isHidden ? 12:52;quoteThumbnail.frame=CGRect(x:10,y:4,width:35,height:35);quoteName.frame=CGRect(x:quoteX,y:4,width:max(0,l.quote.width-quoteX-7),height:17);quoteLabel.frame=CGRect(x:quoteX,y:22,width:max(0,l.quote.width-quoteX-7),height:17);imageBox.frame=l.photo
        let photo = !imageBox.isHidden
        let mw=l.meta.width-(m.mine ? NativeBubbleLayout.tickRoom(!metaPill.isHidden):0)
        timeLabel.frame=CGRect(x:l.meta.minX,y:l.meta.minY,width:mw,height:l.meta.height)
        tick.frame=CGRect(x:l.meta.maxX-16,y:l.meta.minY+2,width:16,height:12)
        metaPill.frame=l.meta.insetBy(dx:-6,dy:-2);face.frame=l.photo;saidMark.frame=CGRect(x:l.photo.minX+8,y:l.photo.minY+8,width:saidMark.wide,height:22)
        let drawTail=runEnd && m.system.isEmpty && m.pub.isEmpty
        let w=l.bubble.width,h=l.bubble.height
        guard w>0,h>0 else{return}
        let r=min(16,min(w,h)/2), small=min(8,r)
        let topR=runStart ? r:small, bottomR=runEnd ? r:small
        let p=UIBezierPath()
        p.move(to:CGPoint(x:r,y:0))
        p.addLine(to:CGPoint(x:w-topR,y:0))
        p.addArc(withCenter:CGPoint(x:w-topR,y:topR),radius:topR,startAngle:-.pi/2,endAngle:0,clockwise:true)
        if drawTail {
            p.addLine(to:CGPoint(x:w,y:h-10))
            p.addCurve(to:CGPoint(x:w+5.5,y:h-1),controlPoint1:CGPoint(x:w,y:h-4),controlPoint2:CGPoint(x:w+2,y:h-1.6))
            p.addQuadCurve(to:CGPoint(x:w+4.5,y:h),controlPoint:CGPoint(x:w+6,y:h))
            p.addQuadCurve(to:CGPoint(x:w-7,y:h-2),controlPoint:CGPoint(x:w-1,y:h+0.5))
            p.addQuadCurve(to:CGPoint(x:w-13,y:h),controlPoint:CGPoint(x:w-10,y:h))
        } else {
            p.addLine(to:CGPoint(x:w,y:h-bottomR))
            p.addArc(withCenter:CGPoint(x:w-bottomR,y:h-bottomR),radius:bottomR,startAngle:0,endAngle:.pi/2,clockwise:true)
        }
        p.addLine(to:CGPoint(x:r,y:h))
        p.addArc(withCenter:CGPoint(x:r,y:h-r),radius:r,startAngle:.pi/2,endAngle:.pi,clockwise:true)
        p.addLine(to:CGPoint(x:0,y:r))
        p.addArc(withCenter:CGPoint(x:r,y:r),radius:r,startAngle:.pi,endAngle:.pi*1.5,clockwise:true);p.close()
        if !m.mine {p.apply(CGAffineTransform(scaleX:-1,y:1).concatenating(CGAffineTransform(translationX:w,y:0)))}
        if !m.pub.isEmpty {p.removeAllPoints();p.append(nativeRounded(CGRect(x:0,y:0,width:w,height:h),(20,20,20,20)))}
        outline=p
        if photo {
            waitRing?.center=CGPoint(x:l.photo.width/2,y:l.photo.height/2)
            // The corners of the picture follow the corners of the bubble around it.
            let side=l.photo.minX<3,top:CGFloat=l.quote.height>0 ? 4:14,low:CGFloat=bodyLabel.isHidden ? 14:4
            let inTop:CGFloat=l.quote.height>0 || runStart || !side ? top:6,inLow:CGFloat = !bodyLabel.isHidden || runEnd || !side ? low:6
            let box=CGRect(origin:.zero,size:l.photo.size)
            photoShape.path = !m.pub.isEmpty ? p.cgPath:nativeRounded(box,m.mine ? (top,inTop,inLow,low):(inTop,top,low,inLow)).cgPath
        }
        CATransaction.begin();CATransaction.setDisableActions(true)
        tail.frame=bubble.bounds;tail.path=p.cgPath;tail.isHidden = !outgoingGradient.isHidden || !m.pub.isEmpty || m.big
        outgoingGradient.frame=bubble.bounds.insetBy(dx:-6,dy:0)
        var translate=CGAffineTransform(translationX:6,y:0)
        gradientMask.frame=outgoingGradient.bounds;gradientMask.path=p.cgPath.copy(using:&translate)
        paintWash()
        CATransaction.commit()
    }
}

// What lies over the picture of a forwarded post: its author, its words, the sign of a film.
private final class NativePostFace:UIView {
    private let top=CAGradientLayer(),low=CAGradientLayer(),who=UILabel(),letter=UILabel(),avatar=UIImageView(),words=UILabel(),sign=UIImageView(),play=UIImageView()
    private var time=CGFloat(48)
    override init(frame:CGRect){
        super.init(frame:frame);isUserInteractionEnabled=false;layer.cornerRadius=20;layer.cornerCurve = .continuous;clipsToBounds=true
        top.colors=[UIColor(white:0,alpha:0.62).cgColor,UIColor(white:0,alpha:0.3).cgColor,UIColor(white:0,alpha:0).cgColor];top.locations=[0,0.55,1]
        low.colors=[UIColor(white:0,alpha:0).cgColor,UIColor(white:0,alpha:0.47).cgColor,UIColor(white:0,alpha:0.6).cgColor];low.locations=[0,0.42,1]
        layer.addSublayer(top);layer.addSublayer(low)
        avatar.contentMode = .scaleAspectFill;avatar.clipsToBounds=true;avatar.layer.cornerRadius=14
        letter.font = .systemFont(ofSize:12,weight:.semibold);letter.textColor = .white;letter.textAlignment = .center;avatar.addSubview(letter)
        who.font = .systemFont(ofSize:14.5,weight:.semibold);who.textColor = .white;who.lineBreakMode = .byTruncatingTail
        words.font = .systemFont(ofSize:14.5);words.textColor = .white;words.numberOfLines=3;words.lineBreakMode = .byTruncatingTail
        sign.image=UIImage(systemName:"play.square.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:21,weight:.regular));sign.contentMode = .center
        play.image=UIImage(systemName:"play.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:36,weight:.regular));play.contentMode = .center
        for v in [sign,play] {v.tintColor = .white;v.layer.shadowOpacity=0.4;v.layer.shadowRadius=3;v.layer.shadowOffset=CGSize(width:0,height:1)}
        for v in [avatar,who,words,sign,play] as [UIView] {addSubview(v)}
    }
    required init?(coder:NSCoder){fatalError()}
    func set(_ m:NativeMessage,dark:Bool,ready:Bool){
        let named = !m.pubName.isEmpty,film=m.pub=="film",picture=NativePhotoCache.image(m.pubFace)
        for v in [avatar,who] as [UIView] {v.isHidden = !named};who.text=m.pubName;avatar.image=picture;letter.isHidden=picture != nil
        letter.text=m.pubName.first.map{String($0).uppercased()} ?? "";avatar.backgroundColor=UIColor(white:dark ? 0.32:0.62,alpha:1)
        words.text=m.pub=="photo" ? m.text:"";words.isHidden=words.text?.isEmpty != false;low.isHidden=words.isHidden;top.isHidden = !named
        sign.isHidden = !film;play.isHidden = !film || !ready
        time=ceil((m.time as NSString).size(withAttributes:[.font:UIFont.systemFont(ofSize:12)]).width)+(m.mine ? 42:20)
        setNeedsLayout()
    }
    // The words end beside the time; only long ones and those written from the right stand above it.
    private func wording(_ w:CGFloat)->(CGFloat,CGFloat){
        guard !words.isHidden,let t=words.text else{return (0,0)}
        let ink:[NSAttributedString.Key:Any]=[.font:words.font as Any],line=words.font.lineHeight,fit=CGSize(width:w,height:400),how:NSStringDrawingOptions=[.usesLineFragmentOrigin,.usesFontLeading]
        let high={(s:NSAttributedString) in ceil(s.boundingRect(with:fit,options:how,context:nil).height)}
        let bare=high(NSAttributedString(string:t,attributes:ink)),right=t.unicodeScalars.contains{(0x590...0x8ff).contains($0.value)}
        if bare<line*3.5 && !right {
            let gap=NSTextAttachment();gap.image=UIImage();gap.bounds=CGRect(x:0,y:0,width:time,height:1);let s=NSMutableAttributedString(string:t+"\u{200B}",attributes:ink);s.append(NSAttributedString(attachment:gap))
            let full=high(s);if full>bare+line*0.5 {return (bare,32)};return (bare,17)
        }
        return (min(line*3+1,bare),32)
    }
    override func layoutSubviews(){
        super.layoutSubviews();let w=bounds.width,h=bounds.height
        avatar.frame=CGRect(x:10,y:10,width:28,height:28);letter.frame=avatar.bounds;who.frame=CGRect(x:46,y:10,width:max(0,w-56),height:28)
        let (high,under)=wording(w-24);words.frame=CGRect(x:12,y:h-under-high,width:w-24,height:high)
        sign.frame=CGRect(x:9,y:h-34,width:25,height:25);play.frame=CGRect(x:w/2-26,y:h/2-26,width:52,height:52)
        CATransaction.begin();CATransaction.setDisableActions(true);top.frame=CGRect(x:0,y:0,width:w,height:64);low.frame=CGRect(x:0,y:h-high-under-34,width:w,height:high+under+34);CATransaction.commit()
    }
}
// Voice messages: an ordinary m4a file with the heights of its wave in a "free" box at the end, which every player skips.
private enum NativeVoices {
    private static var files:[String:URL]=[:]
    private static let folder:URL={
        let u=FileManager.default.temporaryDirectory.appendingPathComponent("chat-voices",isDirectory:true)
        try? FileManager.default.removeItem(at:u);try? FileManager.default.createDirectory(at:u,withIntermediateDirectories:true);return u
    }()
    // The page gives the sound once and later only names it, like a photo; "wait:" is one still on its way.
    static func keep(_ raw:String)->String {
        guard raw.hasPrefix("data:") else{return raw}
        let key=NativePhotoCache.name(raw);if files[key] != nil {return key}
        guard raw.hasPrefix("data:audio/"),let i=raw.firstIndex(of:","),let data=Data(base64Encoded:String(raw[raw.index(after:i)...])) else{return "wait:"}
        let url=folder.appendingPathComponent("\(files.count).\(raw.hasPrefix("data:audio/wav") ? "wav":"m4a")")
        guard (try? data.write(to:url,options:.completeFileProtectionUnlessOpen)) != nil else{return "wait:"}
        files[key]=url;return key
    }
    static func file(_ key:String)->URL? {files[key]}
    static func boxed(_ data:Data,_ wave:String)->Data {
        let body=Array(("freeInTouch:"+wave).utf8),n=UInt32(body.count+4);var out=data
        out.append(contentsOf:[UInt8(n>>24&255),UInt8(n>>16&255),UInt8(n>>8&255),UInt8(n&255)]);out.append(contentsOf:body);return out
    }
    static func clock(_ s:Double)->String {let n=max(0,Int(s.rounded(.down)));return "\(n/60):"+String(format:"%02d",n%60)}
}
private final class NativeVoicePlayer:NSObject,AVAudioPlayerDelegate {
    static let shared=NativeVoicePlayer(),moved=Notification.Name("intouch.voice")
    private var player:AVAudioPlayer?,link:CADisplayLink?,left:[String:Double]=[:]
    private(set) var key="",last=""
    var going:Bool {player?.isPlaying == true}
    func place(_ k:String)->Double {if k==key,let p=player,p.duration>0 {return p.currentTime/p.duration};return left[k] ?? 0}
    private var pace:Float=1
    var paceText:String {pace==1 ? "1x":pace==1.5 ? "1.5x":"2x"}
    func faster(){pace=pace==1 ? 1.5:pace==1.5 ? 2:1;player?.rate=pace;say()}
    private func say(){NotificationCenter.default.post(name:Self.moved,object:nil)}
    func toggle(_ k:String){
        guard !CallDesk.on else{return}
        if k==key,let p=player {if p.isPlaying {pause()} else {begin()};return}
        stop();guard let url=NativeVoices.file(k),let p=try? AVAudioPlayer(contentsOf:url) else{return}
        player=p;key=k;p.delegate=self;p.enableRate=true;p.prepareToPlay();p.rate=pace;if let at=left[k] {p.currentTime=at*p.duration};begin()
    }
    private func begin(){
        let s=AVAudioSession.sharedInstance();try? s.setCategory(.playback,mode:.spokenAudio);try? s.setActive(true)
        player?.rate=pace;guard player?.play()==true else{stop();return}
        if link==nil {link=CADisplayLink(target:self,selector:#selector(beat));link?.add(to:.main,forMode:.common)};say()
    }
    private func pause(){player?.pause();rest();say()}
    private func rest(){link?.invalidate();link=nil;try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)}
    func seek(_ k:String,_ p:Double){let p=max(0,min(0.995,p));if k==key,let v=player {v.currentTime=p*v.duration} else {left[k]=p};say()}
    func stop(){guard let p=player else{return};let at=p.duration>0 ? p.currentTime/p.duration:0;p.stop();left[key]=at>0.01 && at<0.99 ? at:nil;player=nil;last=key;key="";rest();say()}
    @objc private func beat(){if player?.isPlaying != true {rest()};say()}
    func audioPlayerDidFinishPlaying(_ p:AVAudioPlayer,successfully flag:Bool){guard p===player else{return};left[key]=nil;player=nil;last=key;key="";rest();say()}
}
// A triangle that parts into two bars and closes again, springing a little like something alive.
final class NativePlaySign:UIView {
    private let shape=CAShapeLayer();private(set) var on=false;private var from=0.0,since = -9.0,ink:UIColor?
    override init(frame:CGRect){super.init(frame:frame);isUserInteractionEnabled=false;shape.lineJoin = .round;layer.addSublayer(shape)}
    required init?(coder:NSCoder){nil}
    func tint(_ c:UIColor){
        guard c != ink else{return};ink=c;CATransaction.begin();CATransaction.setDisableActions(true)
        shape.fillColor=c.withAlphaComponent(1).cgColor;shape.strokeColor=shape.fillColor;shape.opacity=Float(c.cgColor.alpha);CATransaction.commit()
    }
    override func layoutSubviews(){super.layoutSubviews();CATransaction.begin();CATransaction.setDisableActions(true);shape.bounds=bounds;shape.position=CGPoint(x:bounds.midX,y:bounds.midY);shape.lineWidth=4.2*bounds.width/44;shape.path=path(on ? 1:0);CATransaction.commit()}
    // 0 the triangle, 1 the bars; a little over 1 while springing.
    private func path(_ t:Double)->CGPath {
        let k=Double(bounds.width)/44,p=UIBezierPath()
        // where each corner stands in the triangle and in the bars
        let left:[[Double]]=[[16.5,13.2,15.9,13.1],[24.1,17.6,17.7,13.1],[24.1,26.4,17.7,30.9],[16.5,30.8,15.9,30.9]]
        let right:[[Double]]=[[24.1,17.6,26.3,13.1],[31.7,22,28.1,13.1],[31.7,22,28.1,30.9],[24.1,26.4,26.3,30.9]]
        for q in [left,right] {
            for (i,c) in q.enumerated() {
                let x:Double=c[0]+(c[2]-c[0])*t,y:Double=c[1]+(c[3]-c[1])*t,at=CGPoint(x:x*k,y:y*k)
                if i==0 {p.move(to:at)} else {p.addLine(to:at)}
            }
            p.close()
        }
        return p.cgPath
    }
    private static let long=0.3
    private static func way(_ t:Double)->Double {
        if t<=0 {return 0};if t>=long {return 1}
        let swing:Double=cos(21.3*t)+0.75*sin(21.3*t);return 1-exp(-16*t)*swing
    }
    private func place(_ t:Double)->Double {let to=on ? 1.0:0;return max(0,from+(to-from)*Self.way(t))}
    func show(_ now:Bool,_ soft:Bool){
        guard now != on else{return}
        let clock=CACurrentMediaTime(),at=place(clock-since);on=now;from=at;since=clock;CATransaction.begin();CATransaction.setDisableActions(true);shape.path=path(now ? 1:0);CATransaction.commit();shape.removeAllAnimations()
        guard soft,window != nil,bounds.width>0,!UIAccessibility.isReduceMotionEnabled else{since = -9;return}
        let n=24,go=CAKeyframeAnimation(keyPath:"path");go.values=(0...n).map{(i:Int)->CGPath in path(place(Self.long*Double(i)/Double(n)))};go.duration=Self.long;shape.add(go,forKey:"go")
        let jump=CAKeyframeAnimation(keyPath:"transform.scale");jump.values=(0...n).map{(i:Int)->Double in
            if i==n {return 1};let t:Double=Self.long*Double(i)/Double(n),dip:Double=0.34*exp(-12.5*t);return 1-dip*sin(22.5*t)
        };jump.duration=Self.long;shape.add(jump,forKey:"jump")
    }
}
private final class NativeVoiceView:UIView {
    private let sign=NativePlaySign(),quiet=CAShapeLayer(),loud=CAShapeLayer(),cut=CALayer();let length=UILabel()
    private var key="",wave="",secs=0.0,drawn="",on=false,levels:[CGFloat]=[]
    private let lines=CGRect(x:52,y:15,width:0,height:19),right:CGFloat=13
    override init(frame:CGRect){
        super.init(frame:frame);isUserInteractionEnabled=false
        sign.frame=CGRect(x:1,y:11,width:44,height:44);addSubview(sign)
        length.font = .monospacedDigitSystemFont(ofSize:12,weight:.medium);addSubview(length);dot.layer.cornerRadius=3;dot.alpha=0;addSubview(dot)
        cut.backgroundColor=UIColor.black.cgColor;cut.anchorPoint = .zero;loud.mask=cut;layer.addSublayer(quiet);layer.addSublayer(loud);isAccessibilityElement=true;accessibilityTraits = .button
        NotificationCenter.default.addObserver(self,selector:#selector(moved),name:NativeVoicePlayer.moved,object:nil)
    }
    required init?(coder:NSCoder){nil}
    private let dot=UIView()
    func set(_ m:NativeMessage,ink:UIColor,accent:UIColor,mark:UIColor){
        if m.wave != wave {levels=m.wave.unicodeScalars.map{CGFloat(Int(String($0),radix:32) ?? 0)/31}}
        let known=key==m.voice && m.voice != "wait:";dot.backgroundColor=mark;if known && !m.fresh && dot.alpha==1 {UIView.animate(withDuration:0.3){self.dot.alpha=0}} else {dot.alpha=m.fresh ? 1:0}
        key=m.voice;wave=m.wave;secs=m.secs;sign.tint(accent);length.textColor=ink.withAlphaComponent(m.mine ? 0.92:0.78)
        CATransaction.begin();CATransaction.setDisableActions(true);loud.fillColor=accent.cgColor;self.quiet.fillColor=(m.mine ? accent.withAlphaComponent(0.56):ink.withAlphaComponent(0.42)).cgColor;CATransaction.commit()
        turn(NativeVoicePlayer.shared.key==key && NativeVoicePlayer.shared.going,known);draw();show()
    }
    private func turn(_ now:Bool,_ soft:Bool){on=now;sign.show(now,soft)}
    override func layoutSubviews(){super.layoutSubviews();length.frame=CGRect(x:lines.minX,y:39,width:90,height:16);draw();show()}
    // Thin strokes standing on one line, as high as the voice was loud.
    private func draw(){
        let w=bounds.width-lines.minX-right,mark="\(wave)|\(w)";guard w>20,mark != drawn else{return};drawn=mark
        let n=max(8,Int((w+2)/4)),v=levels,p=UIBezierPath()
        for i in 0..<n {
            var level:CGFloat=0
            if !v.isEmpty {let a=i*v.count/n,b=max(a+1,(i+1)*v.count/n);level=v[a..<min(b,v.count)].max() ?? 0;if n>v.count {level*=i%3==1 ? 0.82:i%3==2 ? 0.93:1}}
            let h=max(2,level*lines.height);p.append(UIBezierPath(roundedRect:CGRect(x:lines.minX+CGFloat(i)*4,y:lines.maxY-h,width:2,height:h),cornerRadius:1))
        }
        CATransaction.begin();CATransaction.setDisableActions(true);quiet.path=p.cgPath;loud.path=p.cgPath;CATransaction.commit()
    }
    private func show(){
        let player=NativeVoicePlayer.shared,p=player.place(key),w=bounds.width-lines.minX-right
        CATransaction.begin();CATransaction.setDisableActions(true);cut.bounds=CGRect(x:0,y:0,width:lines.minX+w*CGFloat(p),height:max(1,bounds.height));CATransaction.commit()
        let t=NativeVoices.clock(p>0 || player.key==key ? secs*(1-p):secs);if length.text != t {length.text=t;accessibilityValue=t;dot.frame=CGRect(x:lines.minX+ceil(length.intrinsicContentSize.width)+6,y:44.5,width:6,height:6)};alpha=key=="wait:" ? 0.6:1
    }
    @objc private func moved(){guard !isHidden,!key.isEmpty,NativeVoicePlayer.shared.key==key || on || NativeVoicePlayer.shared.last==key else{return};turn(NativeVoicePlayer.shared.key==key && NativeVoicePlayer.shared.going,true);show()}
    // A touch on the wave goes to that place, anywhere else it plays or stops.
    func tap(_ at:CGPoint){
        let w=bounds.width-lines.minX-right,player=NativeVoicePlayer.shared
        if player.key==key,at.x>lines.minX-4,at.y<40 {player.seek(key,Double((at.x-lines.minX)/max(1,w)))} else {player.toggle(key)}
    }
}
// ---- files
// A plain sign: the document, the arrow or the way it has gone; the name keeps its ending, the size stands below.
private final class NativeFileCard:UIView {
    private let sign=UIImageView(),track=CAShapeLayer(),ring=CAShapeLayer(),title=UILabel(),sub=UILabel()
    static let titleFont=UIFont.systemFont(ofSize:16,weight:.semibold),subFont=UIFont.monospacedDigitSystemFont(ofSize:13,weight:.regular)
    static func width(_ m:NativeMessage,_ time:CGFloat)->CGFloat {
        let a=ceil((m.file as NSString).size(withAttributes:[.font:titleFont]).width),b=ceil((m.fileSub as NSString).size(withAttributes:[.font:subFont]).width);return max(192,max(a,b+14+time)+left+14)
    }
    private static let left:CGFloat=53
    private static func glyph(_ st:String)->UIImage? {
        let name=st=="have" ? "doc.fill":st=="none" ? "arrow.down.to.line":"xmark";return UIImage(systemName:name,withConfiguration:UIImage.SymbolConfiguration(pointSize:st=="have" ? 27:st=="none" ? 23:14,weight:st=="have" ? .regular:.semibold))?.withRenderingMode(.alwaysTemplate)
    }
    override init(frame:CGRect){
        super.init(frame:frame);isUserInteractionEnabled=false;isAccessibilityElement=true;accessibilityTraits = .button
        sign.frame=CGRect(x:4,y:11,width:44,height:44);sign.contentMode = .center;addSubview(sign)
        for l in [track,ring] {l.frame=sign.frame;l.path=UIBezierPath(arcCenter:CGPoint(x:22,y:22),radius:15.5,startAngle:-.pi/2,endAngle:.pi*1.5,clockwise:true).cgPath;l.fillColor=nil;l.lineWidth=2.5;l.lineCap = .round;l.opacity=0;layer.addSublayer(l)};ring.strokeEnd=0
        title.font=Self.titleFont;title.lineBreakMode = .byTruncatingMiddle;sub.font=Self.subFont;addSubview(title);addSubview(sub)
    }
    required init?(coder:NSCoder){nil}
    private var key="",state=""
    func set(_ m:NativeMessage,ink:UIColor,accent:UIColor,live:Bool){
        let known=live && key==m.fileKey && window != nil;key=m.fileKey
        title.text=m.file;title.textColor=ink;sub.textColor=ink.withAlphaComponent(m.mine ? 0.88:0.7);sign.tintColor=accent
        CATransaction.begin();CATransaction.setDisableActions(true);for l in [track,ring] {l.strokeColor=accent.cgColor};CATransaction.commit()
        go(m.fileSt,m.fileP,m.fileSub,soft:known)
    }
    func go(_ st:String,_ p:Double,_ text:String,soft:Bool){
        if sub.text != text {sub.text=text};accessibilityLabel=[title.text ?? "",text].joined(separator:", ")
        if st != state {
            state=st;let next=Self.glyph(st)
            if soft && !UIAccessibility.isReduceMotionEnabled {UIView.transition(with:sign,duration:0.22,options:[.transitionCrossDissolve,.allowUserInteraction],animations:{self.sign.image=next})} else {sign.image=next}
        }
        // The ring goes round quietly and grows with what has already gone.
        let busy=st=="up" || st=="down"
        CATransaction.begin();CATransaction.setAnimationDuration(soft ? 0.25:0);ring.opacity=busy ? 1:0;track.opacity=busy ? 0.22:0;ring.strokeEnd=busy ? CGFloat(max(0.06,min(1,p))):0;CATransaction.commit()
        if busy,!UIAccessibility.isReduceMotionEnabled {if ring.animation(forKey:"turn")==nil {let a=CABasicAnimation(keyPath:"transform.rotation.z");a.fromValue=0;a.toValue=Double.pi*2;a.duration=1.8;a.repeatCount = .infinity;a.isRemovedOnCompletion=false;ring.add(a,forKey:"turn")}} else {ring.removeAnimation(forKey:"turn")}
    }
    override func layoutSubviews(){super.layoutSubviews();let w=max(0,bounds.width-Self.left-14);title.frame=CGRect(x:Self.left,y:12,width:w,height:21);sub.frame=CGRect(x:Self.left,y:34,width:w,height:18)}
}
// A file from the page comes in pieces; the system's own viewer shows it, and shares it.
private final class FileDesk:NSObject,QLPreviewControllerDataSource {
    static let folder:URL={
        let u=FileManager.default.temporaryDirectory.appendingPathComponent("chat-files",isDirectory:true)
        try? FileManager.default.removeItem(at:u);try? FileManager.default.createDirectory(at:u,withIntermediateDirectories:true);return u
    }()
    private var url:URL?,pen:FileHandle?
    func take(_ v:[String:Any],from host:UIViewController){
        guard let part=v["part"] as? String,let data=Data(base64Encoded:part) else{return}
        if (v["k"] as? NSNumber)?.intValue==0 {
            try? pen?.close();pen=nil;if let old=url {try? FileManager.default.removeItem(at:old.deletingLastPathComponent())}
            var name=(v["name"] as? String ?? "").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"\0",with:"");while name.hasPrefix(".") {name.removeFirst()};if name.isEmpty {name="file"}
            let place=Self.folder.appendingPathComponent(UUID().uuidString,isDirectory:true);try? FileManager.default.createDirectory(at:place,withIntermediateDirectories:true)
            let u=place.appendingPathComponent(name);FileManager.default.createFile(atPath:u.path,contents:nil);url=u;pen=try? FileHandle(forWritingTo:u)
        }
        pen?.write(data);guard v["end"] as? Bool == true else{return};try? pen?.close();pen=nil
        guard url != nil,host.presentedViewController==nil else{return}
        let look=QLPreviewController();look.dataSource=self;host.present(look,animated:true)
    }
    func numberOfPreviewItems(in controller:QLPreviewController)->Int {url==nil ? 0:1}
    func previewController(_ controller:QLPreviewController,previewItemAt index:Int)->QLPreviewItem {(url ?? Self.folder) as NSURL}
}
// ---- calls
// The record of a call in the chat: who called, a small arrow with the time and the length, the handset on the right. Red if it was missed.
private final class NativeCallCard:UIView {
    private let sign=UIImageView(),way=UIImageView(),title=UILabel(),sub=UILabel()
    static let titleFont=UIFont.systemFont(ofSize:16,weight:.semibold),subFont=UIFont.monospacedDigitSystemFont(ofSize:13.5,weight:.regular),arrow:CGFloat=17
    static func width(_ m:NativeMessage)->CGFloat {
        let a=ceil((m.call as NSString).size(withAttributes:[.font:titleFont]).width),b=ceil((m.callSub as NSString).size(withAttributes:[.font:subFont]).width);return max(a,arrow+b)+82
    }
    static let phone=UIImage(systemName:"phone.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:27,weight:.regular))?.withRenderingMode(.alwaysTemplate)
    // missed: the same handset with a small cross
    static let missed:UIImage={
        let cross=UIImage(systemName:"xmark",withConfiguration:UIImage.SymbolConfiguration(pointSize:11,weight:.heavy))
        return UIGraphicsImageRenderer(size:CGSize(width:38,height:34)).image{_ in
            if let p=phone {p.withTintColor(.black,renderingMode:.alwaysOriginal).draw(at:CGPoint(x:2,y:34-p.size.height))}
            cross?.withTintColor(.black,renderingMode:.alwaysOriginal).draw(at:CGPoint(x:24,y:2))
        }.withRenderingMode(.alwaysTemplate)
    }()
    override init(frame:CGRect){
        super.init(frame:frame);isUserInteractionEnabled=false;isAccessibilityElement=true;accessibilityTraits = .button
        sign.contentMode = .center;way.contentMode = .left
        title.font=Self.titleFont;sub.font=Self.subFont;for v in [sign,way,title,sub] as [UIView] {addSubview(v)}
    }
    required init?(coder:NSCoder){nil}
    func set(_ m:NativeMessage,ink:UIColor,faint:UIColor){
        sign.image=m.callMiss ? Self.missed:Self.phone;sign.tintColor=m.callMiss ? .systemRed:ink
        way.image=UIImage(systemName:m.mine ? "arrow.up.right":"arrow.down.left",withConfiguration:UIImage.SymbolConfiguration(pointSize:11.5,weight:.bold));way.tintColor=m.callMiss ? .systemRed:m.mine ? faint:.systemGreen
        title.text=m.call;title.textColor=ink;sub.text=m.callSub;sub.textColor=faint;accessibilityLabel=[m.call,m.callSub].filter{!$0.isEmpty}.joined(separator:", ")
    }
    override func layoutSubviews(){
        super.layoutSubviews();let w=bounds.width;sign.frame=CGRect(x:w-50,y:(bounds.height-40)/2,width:40,height:40)
        title.frame=CGRect(x:14,y:9,width:max(0,w-70),height:21);way.frame=CGRect(x:14,y:31,width:Self.arrow,height:18);sub.frame=CGRect(x:14+Self.arrow,y:31,width:max(0,w-70-Self.arrow),height:18)
    }
}
// Slowly moving colours of the person's photo.
private final class CallGround:UIView {
    private let blobs=(0..<3).map{_ in CAGradientLayer()};private var tones:[UIColor]=[]
    override init(frame:CGRect){
        super.init(frame:frame);isUserInteractionEnabled=false
        for b in blobs {b.type = .radial;b.startPoint=CGPoint(x:0.5,y:0.5);b.endPoint=CGPoint(x:1,y:1);layer.addSublayer(b)}
        NotificationCenter.default.addObserver(self,selector:#selector(move),name:UIApplication.didBecomeActiveNotification,object:nil)
    }
    required init?(coder:NSCoder){nil}
    func paint(_ list:[UIColor]){
        guard list.count>1,list != tones else{return};let soft = !tones.isEmpty;tones=list
        CATransaction.begin();CATransaction.setAnimationDuration(soft ? 0.5:0)
        backgroundColor=list[0]
        for (i,b) in blobs.enumerated() {let c=list[min(list.count-1,i+1)];b.colors=[c.cgColor,c.withAlphaComponent(0.55).cgColor,c.withAlphaComponent(0).cgColor];b.locations=[0,0.45,1]}
        CATransaction.commit()
    }
    override func layoutSubviews(){
        super.layoutSubviews();let side=max(bounds.width,bounds.height)*1.35
        CATransaction.begin();CATransaction.setDisableActions(true);for b in blobs {b.bounds=CGRect(x:0,y:0,width:side,height:side)};CATransaction.commit();move()
    }
    override func didMoveToWindow(){super.didMoveToWindow();if window != nil {move()}}
    @objc private func move(){
        let w=bounds.width,h=bounds.height;guard w>0 else{return}
        let ways:[(CGPoint,CGPoint,Double)]=[(CGPoint(x:w*0.1,y:h*0.05),CGPoint(x:w*0.8,y:h*0.2),17),(CGPoint(x:w*0.95,y:h*0.82),CGPoint(x:w*0.25,y:h*0.98),23),(CGPoint(x:w*0.15,y:h),CGPoint(x:w*0.95,y:h*0.52),19)]
        for (b,way) in zip(blobs,ways) {
            CATransaction.begin();CATransaction.setDisableActions(true);b.position=way.0;CATransaction.commit();b.removeAnimation(forKey:"drift")
            guard !UIAccessibility.isReduceMotionEnabled else{continue}
            let a=CABasicAnimation(keyPath:"position");a.fromValue=NSValue(cgPoint:way.0);a.toValue=NSValue(cgPoint:way.1);a.duration=way.2;a.autoreverses=true;a.repeatCount = .infinity;a.timingFunction=CAMediaTimingFunction(name:.easeInEaseOut);b.add(a,forKey:"drift")
        }
    }
}
private final class CallKey:UIControl {
    let what:String,side:CGFloat;private let disc=UIView(),lamp=UIView(),sign=UIImageView(),words=UILabel()
    // said: the word stands under the key; bare: only the sign, without a disc.
    init(_ what:String,_ icon:String,_ text:String,_ colour:UIColor?,side:CGFloat,said:Bool=true,bare:Bool=false){
        self.what=what;self.side=side;super.init(frame:.zero)
        disc.isUserInteractionEnabled=false;disc.layer.cornerRadius=side/2;addSubview(disc)
        disc.backgroundColor=colour ?? (bare ? .clear:UIColor.white.withAlphaComponent(0.14));words.isHidden = !said
        lamp.backgroundColor = .white;lamp.layer.cornerRadius=side/2;lamp.alpha=0;lamp.frame=CGRect(x:0,y:0,width:side,height:side);disc.addSubview(lamp)
        sign.image=UIImage(systemName:icon,withConfiguration:UIImage.SymbolConfiguration(pointSize:bare ? 24:(side*0.4).rounded(),weight:.medium));sign.tintColor = .white;sign.contentMode = .center;sign.frame=lamp.frame;disc.addSubview(sign)
        words.text=text;words.font = .systemFont(ofSize:15);words.textColor = .white;words.textAlignment = .center;words.adjustsFontSizeToFitWidth=true;words.minimumScaleFactor=0.75;addSubview(words)
        isAccessibilityElement=true;accessibilityLabel=text;accessibilityTraits = .button
    }
    required init?(coder:NSCoder){nil}
    override func layoutSubviews(){super.layoutSubviews();disc.bounds=CGRect(x:0,y:0,width:side,height:side);disc.center=CGPoint(x:bounds.midX,y:side/2);words.frame=CGRect(x:0,y:side+7,width:bounds.width,height:20)}
    var lit=false {didSet{guard lit != oldValue else{return};accessibilityTraits=lit ? [.button,.selected]:.button;UIView.animate(withDuration:0.22,delay:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{self.lamp.alpha=self.lit ? 1:0});UIView.transition(with:sign,duration:0.22,options:.transitionCrossDissolve,animations:{self.sign.tintColor=self.lit ? UIColor(white:0.1,alpha:1):.white})}}
    override var isHighlighted:Bool {didSet{UIView.animate(withDuration:isHighlighted ? 0.12:0.4,delay:0,usingSpringWithDamping:0.6,initialSpringVelocity:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{self.disc.transform=self.isHighlighted ? CGAffineTransform(scaleX:0.91,y:0.91):.identity})}}
    func ringing(){
        guard !UIAccessibility.isReduceMotionEnabled else{return}
        let a=CAKeyframeAnimation(keyPath:"transform.rotation.z");a.values=[0,0,-0.2,0.18,-0.13,0.09,0];a.keyTimes=[0,0.6,0.68,0.76,0.84,0.92,1];a.duration=1.5;a.repeatCount = .infinity;a.isRemovedOnCompletion=false;sign.layer.add(a,forKey:"ring")
    }
}
// The screen of a call. Calling: a dark ground with our drawing and one panel of round keys. Being called: the blurred photo over the whole screen, a large name,
// two large keys, the way a telephone rings. Made small it is a miniature of itself in the corner, which can be moved about.
private final class CallScreen:UIView,UIGestureRecognizerDelegate {
    var tap:((String)->Void)?
    private let ground=CallGround(),small=UIButton(type:.system),smallGlass=UIVisualEffectView(effect:nil),name=UILabel(),line=UIStackView(),handset=UIImageView(image:UIImage(systemName:"phone.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:14,weight:.medium))),status=UILabel()
    private let face=UIView(),photo=UIImageView(),letters=UILabel(),miniName=UILabel(),miniTime=UILabel()
    private let poster=UIView(),posterPhoto=UIImageView(),veil=UIView(),drawing=UIView(),panel=UIVisualEffectView(effect:nil)
    private var keys:[CallKey]=[],kind="",state="",mini=false,from:CFTimeInterval=0,timer:Timer?,key="",place=CGPoint(x:1,y:0)
    private let faceSide:CGFloat=200
    // The lines of our own drawing, white, as wide as the screen.
    private static let lines:UIImage? = {
        guard let raw=nativeWallLayer("art-0"),let plate=CGContext(data:nil,width:raw.width,height:raw.height,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue) else{return nil}
        plate.draw(raw,in:CGRect(x:0,y:0,width:raw.width,height:raw.height));guard let mask=plate.makeImage() else{return nil}
        let wide=min(UIScreen.main.bounds.width,UIScreen.main.bounds.height),box=CGRect(x:0,y:0,width:wide,height:(wide*CGFloat(raw.height)/CGFloat(raw.width)).rounded())
        return UIGraphicsImageRenderer(bounds:box).image{canvas in let g=canvas.cgContext;g.translateBy(x:0,y:box.height);g.scaleBy(x:1,y:-1);g.clip(to:box,mask:mask);g.setFillColor(UIColor.white.cgColor);g.fill(box)}
    }()
    override init(frame:CGRect){
        super.init(frame:frame);overrideUserInterfaceStyle = .dark;clipsToBounds=true;layer.cornerCurve = .continuous
        addSubview(ground)
        posterPhoto.contentMode = .scaleAspectFill;posterPhoto.clipsToBounds=true;let mist=UIVisualEffectView(effect:UIBlurEffect(style:.dark));for v in [posterPhoto,mist] as [UIView] {v.autoresizingMask=[.flexibleWidth,.flexibleHeight];poster.addSubview(v)}
        veil.backgroundColor=UIColor(red:8/255,green:15/255,blue:24/255,alpha:0.8);drawing.autoresizingMask=[.flexibleWidth,.flexibleHeight];drawing.alpha=0.1;if let l=Self.lines {drawing.backgroundColor=UIColor(patternImage:l)};veil.addSubview(drawing)
        for v in [poster,veil,panel] as [UIView] {v.isUserInteractionEnabled=false;v.alpha=0;addSubview(v)}
        if !nativeLiquid(panel,radius:45,tint:UIColor(red:56/255,green:68/255,blue:82/255,alpha:0.55)) {panel.effect=UIBlurEffect(style:.systemThinMaterialDark);panel.layer.cornerRadius=45;panel.layer.cornerCurve = .continuous;panel.clipsToBounds=true}
        face.bounds=CGRect(x:0,y:0,width:faceSide,height:faceSide);face.isUserInteractionEnabled=false;face.layer.shadowColor=UIColor.black.cgColor;face.layer.shadowOpacity=0.22;face.layer.shadowRadius=22;face.layer.shadowOffset=CGSize(width:0,height:10);face.layer.shadowPath=UIBezierPath(ovalIn:face.bounds).cgPath
        photo.frame=face.bounds;photo.layer.cornerRadius=faceSide/2;photo.clipsToBounds=true;photo.contentMode = .scaleAspectFill
        letters.frame=face.bounds;letters.textAlignment = .center;letters.textColor = .white;letters.font = .systemFont(ofSize:76,weight:.semibold);face.addSubview(photo);face.addSubview(letters);addSubview(face)
        name.font = .systemFont(ofSize:21,weight:.semibold);name.textColor = .white;name.textAlignment = .center;name.adjustsFontSizeToFitWidth=true;name.minimumScaleFactor=0.6
        status.font = .monospacedDigitSystemFont(ofSize:16,weight:.regular);status.textColor=UIColor.white.withAlphaComponent(0.78);handset.tintColor=status.textColor
        line.spacing=7;line.alignment = .center;line.addArrangedSubview(handset);line.addArrangedSubview(status);addSubview(name);addSubview(line)
        smallGlass.isUserInteractionEnabled=false;smallGlass.frame=CGRect(x:0,y:0,width:46,height:46);small.addSubview(smallGlass)
        if !nativeLiquid(smallGlass,radius:23,tint:UIColor.white.withAlphaComponent(0.1)) {small.backgroundColor=UIColor.white.withAlphaComponent(0.18);small.layer.cornerRadius=23}
        let arrows=UIImageView(image:UIImage(systemName:"arrow.down.right.and.arrow.up.left",withConfiguration:UIImage.SymbolConfiguration(pointSize:16,weight:.semibold)));arrows.tintColor = .white;arrows.contentMode = .center;arrows.frame=smallGlass.frame;arrows.isUserInteractionEnabled=false;small.addSubview(arrows)
        small.accessibilityLabel="−";small.addTarget(self,action:#selector(shrink),for:.touchUpInside);addSubview(small)
        for (l,s,w) in [(miniName,CGFloat(13),UIFont.Weight.semibold),(miniTime,12.5,.regular)] {l.font = .monospacedDigitSystemFont(ofSize:s,weight:w);l.textColor = .white;l.textAlignment = .center;l.alpha=0;addSubview(l)}
        let pan=UIPanGestureRecognizer(target:self,action:#selector(drag(_:)));pan.delegate=self;addGestureRecognizer(pan)
        let touch=UITapGestureRecognizer(target:self,action:#selector(open));touch.delegate=self;addGestureRecognizer(touch)
    }
    required init?(coder:NSCoder){nil}
    private var room:CGRect {superview?.bounds ?? UIScreen.main.bounds}
    private var miniFrame:CGRect {
        let r=room,s=superview?.safeAreaInsets ?? .zero,w:CGFloat=112,h:CGFloat=150,top=s.top+58,low=r.height-s.bottom-78-h
        return CGRect(x:place.x>0.5 ? r.width-w-12:12,y:top+(low-top)*min(1,max(0,place.y)),width:w,height:h)
    }
    override func layoutSubviews(){
        super.layoutSubviews()
        let b=bounds,full=room,s=superview?.safeAreaInsets ?? .zero
        ground.bounds=CGRect(origin:.zero,size:full.size);ground.center=CGPoint(x:b.midX,y:b.midY)
        for v in [poster,veil] {v.bounds=ground.bounds;v.center=ground.center};for v in poster.subviews+[drawing] {v.frame=ground.bounds}
        let side:CGFloat=mini ? 60:min(204,full.width*0.46),at=mini ? CGPoint(x:b.midX,y:50):CGPoint(x:b.midX,y:b.height*0.44),rings=kind=="in"
        face.transform=CGAffineTransform(scaleX:side/faceSide,y:side/faceSide);face.center=at
        small.frame=CGRect(x:16,y:s.top+4,width:46,height:46)
        let top=rings ? s.top+26:s.top+2;name.frame=rings ? CGRect(x:26,y:top+26,width:max(0,b.width-52),height:46):CGRect(x:70,y:top,width:max(0,b.width-140),height:26)
        let size=line.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize);line.frame=CGRect(x:(b.width-size.width)/2,y:rings ? top:top+26,width:size.width,height:24)
        miniName.frame=CGRect(x:8,y:90,width:max(0,b.width-16),height:19);miniTime.frame=CGRect(x:8,y:110,width:max(0,b.width-16),height:18)
        let low=b.height-s.bottom
        if rings {
            for k in keys {let mail=k.what=="write510",x=mail ? b.midX:b.width*(k.what=="no" ? 0.26:0.74);k.frame=CGRect(x:x-65,y:mail ? low-26-105-96:low-26-105,width:130,height:k.side+29)}
        } else {
            let long=min(392,max(0,b.width-28)),step=max(0,long-24)/CGFloat(max(1,keys.count));panel.frame=CGRect(x:b.midX-long/2,y:low-14-90,width:long,height:90)
            for (i,k) in keys.enumerated() {k.frame=CGRect(x:panel.frame.minX+12+step*(CGFloat(i)+0.5)-k.side/2,y:panel.frame.midY-k.side/2,width:k.side,height:k.side)}
        }
    }
    private var plain:[UIView] {[panel,name,line,small]+keys}
    func set(_ v:[String:Any]){
        let new=state.isEmpty,next=v["state"] as? String ?? "",tones=(v["tones"] as? [String] ?? []).map{nativeColor($0,.systemBlue)},words=v["words"] as? [String:String] ?? [:]
        ground.paint(tones.count>1 ? tones:[.systemBlue,.systemIndigo]);name.text=v["name"] as? String;miniName.text=name.text
        let raw=v["photo"] as? String ?? "",mark=String(raw.count)+raw.suffix(40)
        if mark != key {key=mark;photo.image=raw.firstIndex(of:",").flatMap{Data(base64Encoded:String(raw[raw.index(after:$0)...]))}.flatMap{UIImage(data:$0)};posterPhoto.image=photo.image}
        letters.text=v["letters"] as? String;letters.isHidden=photo.image != nil;photo.backgroundColor=UIColor.white.withAlphaComponent(0.2)
        let secs=(v["secs"] as? NSNumber)?.doubleValue ?? -1,said=v["status"] as? String ?? ""
        timer?.invalidate();timer=nil
        if secs>=0 {from=CACurrentMediaTime()-secs;let t=Timer(timeInterval:0.25,repeats:true){[weak self] _ in self?.tick()};RunLoop.main.add(t,forMode:.common);timer=t;tick()} else {say(said)}
        if next != state {state=next}
        let sort=next=="in" ? "in":"on"
        if sort != kind {
            let old=keys,first=kind.isEmpty;kind=sort
            keys=sort=="in" ? [CallKey("write510","message.fill",words["mail"] ?? "",nil,side:36,bare:true),CallKey("no","phone.down.fill",words["no"] ?? "",.systemRed,side:76),CallKey("answer","phone.fill",words["answer"] ?? "",.systemGreen,side:76)]:[CallKey("chat510","message.fill",words["mail"] ?? "",nil,side:62,said:false),CallKey("speaker","speaker.wave.2.fill",words["speaker"] ?? "",nil,side:62,said:false),CallKey("mute","mic.slash.fill",words["mute"] ?? "",nil,side:62,said:false),CallKey("end","phone.down.fill",words["end"] ?? "",.systemRed,side:62,said:false)]
            let rings=sort=="in";name.font = .systemFont(ofSize:rings ? 36:21,weight:.semibold);let shift={self.poster.alpha=rings && self.photo.image != nil ? 1:0;self.veil.alpha=rings ? 0:1;self.panel.alpha=rings || self.mini ? 0:1}
            if first || UIAccessibility.isReduceMotionEnabled {shift()} else {name.alpha=0;line.alpha=0;UIView.animate(withDuration:0.36,delay:0,options:[.curveEaseOut,.allowUserInteraction],animations:{shift();if !self.mini {self.name.alpha=1;self.line.alpha=1}})}
            for k in keys {addSubview(k);k.addTarget(self,action:#selector(press(_:)),for:.touchUpInside);k.alpha=mini ? 0:1;if k.what=="answer" {k.ringing()}}
            setNeedsLayout();UIView.performWithoutAnimation{self.layoutIfNeeded()}
            if !first && !UIAccessibility.isReduceMotionEnabled {
                for k in old {k.isUserInteractionEnabled=false};UIView.animate(withDuration:0.2,animations:{for k in old {k.alpha=0;k.transform=CGAffineTransform(scaleX:0.8,y:0.8)}}){_ in for k in old {k.removeFromSuperview()}}
                for (i,k) in keys.enumerated() {let a=k.alpha;k.alpha=0;k.transform=CGAffineTransform(scaleX:0.6,y:0.6);UIView.animate(withDuration:0.42,delay:0.06+Double(i)*0.035,usingSpringWithDamping:0.78,initialSpringVelocity:0,options:[.allowUserInteraction],animations:{k.alpha=a;k.transform = .identity})}
            } else {for k in old {k.removeFromSuperview()}}
        }
        for k in keys {if k.what=="speaker" {k.lit=v["speaker"] as? Bool == true};if k.what=="mute" {k.lit=v["muted"] as? Bool == true}}
        isUserInteractionEnabled=next != "over"
        // A call that only rings here cannot be made small: it is answered or declined.
        let can=next != "in";if small.isUserInteractionEnabled != can || next=="in" {small.isUserInteractionEnabled=can;UIView.animate(withDuration:new ? 0:0.25){self.small.alpha=can && !self.mini ? 1:0}}
        let want=v["mini"] as? Bool == true && next != "in";if want != mini {turn(want)}
    }
    private func tick(){let s=max(0,Int(CACurrentMediaTime()-from));say(s<3600 ? String(format:"%d:%02d",s/60,s%60):String(format:"%d:%02d:%02d",s/3600,s/60%60,s%60))}
    private func say(_ t:String){
        guard status.text != t else{return};status.text=t;miniTime.text=t
        UIView.performWithoutAnimation{let size=self.line.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize);self.line.bounds=CGRect(origin:.zero,size:CGSize(width:size.width,height:24));self.line.center=CGPoint(x:self.bounds.midX,y:self.line.center.y);self.line.layoutIfNeeded()}
    }
    @objc private func press(_ k:CallKey){UIImpactFeedbackGenerator(style:.light).impactOccurred();tap?(k.what)}
    @objc private func shrink(){tap?("mini")}
    @objc private func open(){if mini {tap?("open")}}
    func gestureRecognizer(_ g:UIGestureRecognizer,shouldReceive touch:UITouch)->Bool {mini}
    private func turn(_ yes:Bool){
        mini=yes;small.isUserInteractionEnabled = !yes
        let go={
            self.frame=yes ? self.miniFrame:self.room;self.layer.cornerRadius=yes ? 26:0;self.layoutIfNeeded()
        }
        // the words of one size are gone before those of the other come
        let out=yes ? plain:[miniName,miniTime],come=yes ? [miniName,miniTime]:plain
        UIView.animate(withDuration:0.12,delay:0,options:[.beginFromCurrentState],animations:{for v in out {v.alpha=0}})
        UIView.animate(withDuration:0.24,delay:yes ? 0.2:0.14,options:[.beginFromCurrentState,.allowUserInteraction],animations:{for v in come {v.alpha=1}})
        setNeedsLayout()
        if UIAccessibility.isReduceMotionEnabled || window==nil {go()} else {UIView.animate(withDuration:0.5,delay:0,usingSpringWithDamping:0.86,initialSpringVelocity:0,options:[.allowUserInteraction,.beginFromCurrentState],animations:go)}
        (window?.rootViewController)?.setNeedsStatusBarAppearanceUpdate()
    }
    var covers:Bool {!mini}
    @objc private func drag(_ g:UIPanGestureRecognizer){
        guard mini,let box=superview else{return};let t=g.translation(in:box)
        if g.state == .changed {center=CGPoint(x:center.x+t.x,y:center.y+t.y);g.setTranslation(.zero,in:box);return}
        guard g.state == .ended || g.state == .cancelled else{return}
        let v=g.velocity(in:box),end=CGPoint(x:center.x+v.x*0.16,y:center.y+v.y*0.16);place=CGPoint(x:end.x>box.bounds.midX ? 1:0,y:0);let top=miniFrame.midY;place.y=1;let low=miniFrame.midY;place.y=min(1,max(0,(end.y-top)/max(1,low-top)))
        UIView.animate(withDuration:0.46,delay:0,usingSpringWithDamping:0.8,initialSpringVelocity:0,options:[.allowUserInteraction],animations:{self.frame=self.miniFrame})
    }
    // The whole screen appears in its place, softly, and goes the same way.
    func rise(){
        layoutIfNeeded();alpha=0
        UIView.animate(withDuration:0.34,delay:0,options:[.curveEaseInOut,.allowUserInteraction],animations:{self.alpha=1})
    }
    func leave(){
        timer?.invalidate();timer=nil;isUserInteractionEnabled=false
        guard window != nil else{removeFromSuperview();return}
        UIView.animate(withDuration:0.3,delay:0,options:[.curveEaseInOut,.beginFromCurrentState],animations:{self.alpha=0}){_ in self.removeFromSuperview()}
    }
}
// The sounds and the state of the phone during a call.
private final class CallDesk:NSObject {
    static let began=Notification.Name("intouch.call.on"),ended=Notification.Name("intouch.call.off");static var on=false
    var tap:((String)->Void)?
    private(set) var screen:CallScreen?;private var tone:AVAudioPlayer?,toneKind="",buzz:Timer?,loud=false,talking=false
    override init(){super.init();NotificationCenter.default.addObserver(self,selector:#selector(rerouted),name:AVAudioSession.routeChangeNotification,object:nil)}
    func show(_ v:[String:Any],in window:UIWindow?){
        guard v["on"] as? Bool == true else {
            if screen != nil {CallDesk.on=false;NotificationCenter.default.post(name:CallDesk.ended,object:nil)};screen?.leave();screen=nil;sound("");talking=false;loud=false;UIApplication.shared.isIdleTimerDisabled=false;UIDevice.current.isProximityMonitoringEnabled=false
            window?.rootViewController?.setNeedsStatusBarAppearanceUpdate()
            // the music that played before the call goes on
            DispatchQueue.main.asyncAfter(deadline:.now()+0.8){[weak self] in let s=AVAudioSession.sharedInstance();guard self?.screen==nil,s.mode == .voiceChat || s.category == .soloAmbient else{return};try? s.setActive(false,options:.notifyOthersOnDeactivation)}
            return
        }
        guard let window=window else{return};let state=v["state"] as? String ?? "";loud=v["speaker"] as? Bool == true
        if screen==nil {
            window.endEditing(true);let s=CallScreen(frame:window.bounds);s.tap={[weak self] k in self?.tap?(k)};
            window.addSubview(s);screen=s;s.set(v);s.rise();NativeVoicePlayer.shared.stop();CallDesk.on=true;NotificationCenter.default.post(name:CallDesk.began,object:nil);window.rootViewController?.setNeedsStatusBarAppearanceUpdate()
        } else {if let s=screen,s.superview !== window || window.subviews.last !== s {window.addSubview(s)};screen?.set(v)}
        talking=["out","ring","link","live"].contains(state)
        UIApplication.shared.isIdleTimerDisabled=true;UIDevice.current.isProximityMonitoringEnabled=talking && !loud
        sound(state=="over" ? v["bye"] as? String ?? "":state)
        CallLine.shared.speaker(loud,talking);CallLine.shared.mute(v["muted"] as? Bool == true)
    }
    @objc private func rerouted(){DispatchQueue.main.async{guard self.talking,self.loud,AVAudioSession.sharedInstance().currentRoute.outputs.contains(where:{$0.portType == .builtInReceiver}) else{return};CallLine.shared.speaker(true,true)}}
    private func sound(_ kind:String){
        guard kind != toneKind else{return};toneKind=kind;tone?.stop();tone=nil;buzz?.invalidate();buzz=nil;guard !kind.isEmpty else{return}
        let s=AVAudioSession.sharedInstance()
        if kind=="in" {
            try? s.setCategory(.soloAmbient,mode:.default);try? s.setActive(true)
            let t=Timer(timeInterval:1.8,repeats:true){_ in AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)};RunLoop.main.add(t,forMode:.common);buzz=t;AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        } else if Self.score[kind] != nil,!["live","end","busy"].contains(kind) {CallLine.shared.prepare();try? s.setActive(true);CallLine.shared.speaker(loud,true)}
        guard let data=Self.made(kind) else{return};let again=["out","ring","link","in"].contains(kind)
        tone=try? AVAudioPlayer(data:data);tone?.numberOfLoops=again ? -1:0;tone?.volume=1;tone?.play()
    }
    // Our own sounds, worked out here note by note: height, when, how long, how loud, a struck bar or a round tone. The page has the same ones.
    private static let score:[String:(Double,[(Double,Double,Double,Double,Bool)])]=[
        "out":(2.6,[(392,0,0.16,0.2,true),(392,0.24,0.16,0.14,true)]),
        "ring":(3.2,[(440,0,1.15,0.2,false),(554.37,0,1.15,0.11,false)]),
        "link":(1.5,[(523.25,0,0.2,0.16,true),(587.33,0.2,0.2,0.16,true)]),
        "live":(0.8,[(587.33,0,0.3,0.24,true),(880,0.13,0.5,0.28,true)]),
        "end":(1.0,[(659.26,0,0.28,0.24,true),(493.88,0.15,0.3,0.24,true),(329.63,0.3,0.55,0.24,true)]),
        "busy":(2.0,(0..<4).flatMap{i in [(480,Double(i)*0.5,0.26,0.2,false),(620,Double(i)*0.5,0.26,0.12,false)]}),
        "in":(3.6,[(587.33,0),(880,0.16),(739.99,0.32),(1108.73,0.48),(987.77,0.8),(739.99,0.96),(587.33,1.44),(880,1.6),(739.99,1.76),(1174.66,1.92),(987.77,2.24)].map{($0.0,$0.1,0.9,0.42,true)})
    ]
    private static var ready:[String:Data]=[:]
    static func made(_ kind:String)->Data? {
        if let d=ready[kind] {return d};guard let (secs,notes)=score[kind] else{return nil}
        let rate=22050.0,n=Int(secs*rate);var v=[Float](repeating:0,count:n)
        for (pitch,at,long,loud,bar) in notes {for i in 0..<Int(long*rate) {
            let k=Int(at*rate)+i;guard k<n else{break};let t=Double(i)/rate,x=2 * .pi*pitch*t,body=sin(x)+0.24*sin(2*x)+0.07*sin(3*x)+0.02*sin(4*x)
            let shape=bar ? min(1,t/0.008)*exp(-t/long*6.2)*min(1,(long-t)/0.01):min(1,t/0.05,max(0,(long-t)/0.16));v[k]+=Float(body*loud*shape)
        }}
        var d=Data();func put<T:FixedWidthInteger>(_ x:T){withUnsafeBytes(of:x.littleEndian){d.append(contentsOf:$0)}}
        d.append(contentsOf:Array("RIFF".utf8));put(UInt32(36+n*2));d.append(contentsOf:Array("WAVEfmt ".utf8));put(UInt32(16));put(UInt16(1));put(UInt16(1));put(UInt32(rate));put(UInt32(rate*2));put(UInt16(2));put(UInt16(16));d.append(contentsOf:Array("data".utf8));put(UInt32(n*2))
        for x in v {put(Int16(max(-1,min(1,x))*32000))};ready[kind]=d;return d
    }
}
// The line itself: sound straight from phone to phone. The page finds the other phone and says when; this does the work.
private final class CallLine:NSObject {
    static let shared=CallLine()
    var event:(([String:Any])->Void)?
    #if canImport(WebRTC)
    static let there=NSClassFromString("RTCPeerConnectionFactory") != nil
    private static let factory:RTCPeerConnectionFactory={RTCInitializeSSL();return RTCPeerConnectionFactory()}()
    private var line:RTCPeerConnection?,voice:RTCAudioTrack?,muted=false,ready=false
    private static let none=RTCMediaConstraints(mandatoryConstraints:nil,optionalConstraints:nil)
    func prepare(){
        guard Self.there else{return}
        if !ready {ready=true;let c=RTCAudioSessionConfiguration.webRTC();c.category=AVAudioSession.Category.playAndRecord.rawValue;c.mode=AVAudioSession.Mode.voiceChat.rawValue;c.categoryOptions=[.allowBluetooth];RTCAudioSessionConfiguration.setWebRTC(c)}
        let s=RTCAudioSession.sharedInstance();s.lockForConfiguration();try? s.setConfiguration(RTCAudioSessionConfiguration.webRTC());s.unlockForConfiguration()
    }
    func speaker(_ loud:Bool,_ talking:Bool){
        guard Self.there,talking else{return}
        let s=RTCAudioSession.sharedInstance();guard s.session.category == .playAndRecord else{return}
        s.lockForConfiguration();try? s.overrideOutputAudioPort(loud ? .speaker:.none);s.unlockForConfiguration()
    }
    func mute(_ yes:Bool){muted=yes;voice?.isEnabled = !yes}
    func ask(_ v:[String:Any],_ done:@escaping(Any?,String?)->Void){
        func back(_ x:Any?,_ e:Error?){DispatchQueue.main.async{done(x,e.map{$0.localizedDescription})}}
        guard Self.there else{done(nil,"none");return}
        let op=v["op"] as? String ?? ""
        if op=="mic" {AVAudioSession.sharedInstance().requestRecordPermission{ok in DispatchQueue.main.async{if ok {self.prepare()};done(ok,ok ? nil:"denied")}};return}
        if op=="new" {
            close();prepare();let c=RTCConfiguration();c.sdpSemantics = .unifiedPlan;c.bundlePolicy = .maxBundle;c.continualGatheringPolicy = .gatherContinually
            c.iceServers=(v["servers"] as? [[String:Any]] ?? []).compactMap{s in let u=s["urls"] as? [String] ?? (s["urls"] as? String).map{[$0]} ?? [];return u.isEmpty ? nil:RTCIceServer(urlStrings:u,username:s["username"] as? String,credential:s["credential"] as? String)}
            guard let p=Self.factory.peerConnection(with:c,constraints:Self.none,delegate:self) else{done(nil,"none");return}
            let source=Self.factory.audioSource(with:RTCMediaConstraints(mandatoryConstraints:nil,optionalConstraints:["googEchoCancellation":"true","googNoiseSuppression":"true","googAutoGainControl":"true"])),t=Self.factory.audioTrack(with:source,trackId:"voice");t.isEnabled = !muted
            p.add(t,streamIds:["call"]);voice=t;line=p;done(true,nil);return
        }
        if op=="close" {close();done(true,nil);return}
        guard let p=line else{done(nil,"closed");return}
        let sdp=v["sdp"] as? String ?? "",kind:RTCSdpType=v["kind"] as? String == "answer" ? .answer:.offer
        switch op {
        case "offer": if v["restart"] as? Bool == true {p.restartIce()};p.offer(for:Self.none){d,e in back(d?.sdp,e)}
        case "answer": p.answer(for:Self.none){d,e in back(d?.sdp,e)}
        case "local": p.setLocalDescription(RTCSessionDescription(type:kind,sdp:sdp)){e in back(true,e)}
        case "remote": p.setRemoteDescription(RTCSessionDescription(type:kind,sdp:sdp)){e in back(true,e)}
        case "ice":
            let c=v["c"] as? [String:Any] ?? [:];p.add(RTCIceCandidate(sdp:c["candidate"] as? String ?? "",sdpMLineIndex:(c["sdpMLineIndex"] as? NSNumber)?.int32Value ?? 0,sdpMid:c["sdpMid"] as? String)){e in back(true,e)}
        default: done(nil,"unknown")
        }
    }
    fileprivate var lookPeer:RTCPeerConnection? {line}
    private func close(){line?.delegate=nil;line?.close();line=nil;voice=nil}
    #else
    static let there=false
    func prepare(){}
    func speaker(_ loud:Bool,_ talking:Bool){}
    func mute(_ yes:Bool){}
    func ask(_ v:[String:Any],_ done:@escaping(Any?,String?)->Void){done(nil,"none")}
    #endif
}
#if canImport(WebRTC)
extension CallLine:RTCPeerConnectionDelegate {
    func peerConnection(_ p:RTCPeerConnection,didChange stateChanged:RTCSignalingState){}
    func peerConnection(_ p:RTCPeerConnection,didAdd stream:RTCMediaStream){}
    func peerConnection(_ p:RTCPeerConnection,didRemove stream:RTCMediaStream){}
    func peerConnectionShouldNegotiate(_ p:RTCPeerConnection){}
    func peerConnection(_ p:RTCPeerConnection,didChange newState:RTCIceConnectionState){}
    func peerConnection(_ p:RTCPeerConnection,didChange newState:RTCIceGatheringState){}
    func peerConnection(_ p:RTCPeerConnection,didRemove candidates:[RTCIceCandidate]){}
    func peerConnection(_ p:RTCPeerConnection,didOpen dataChannel:RTCDataChannel){}
    func peerConnection(_ p:RTCPeerConnection,didGenerate c:RTCIceCandidate){DispatchQueue.main.async{self.event?(["ice":["candidate":c.sdp,"sdpMLineIndex":Int(c.sdpMLineIndex),"sdpMid":c.sdpMid ?? "0"] as [String:Any]])}}
    func peerConnection(_ p:RTCPeerConnection,didChange newState:RTCPeerConnectionState){
        let name:String;switch newState {case .new:name="new";case .connecting:name="connecting";case .connected:name="connected";case .disconnected:name="disconnected";case .failed:name="failed";case .closed:name="closed";@unknown default:name="new"}
        DispatchQueue.main.async{self.event?(["state":name])}
    }
}
#endif
// The voice one is listening to, under the header: stop and go on, whose it is, how fast, and enough.
// ---- the parts of "Saved" beside the chat: a gallery, documents as on a desk, links and voices one under another
private class NativeShelfCell:UICollectionViewCell {
    static var ink=UIColor.label,accent=UIColor.systemBlue
    let picture=UIImageView();fileprivate var shown=""
    override init(frame:CGRect){
        super.init(frame:frame);picture.contentMode = .scaleAspectFill;picture.clipsToBounds=true;isAccessibilityElement=true;accessibilityTraits = .button
    }
    required init?(coder:NSCoder){nil}
    func set(_ m:NativeMessage,_ n:Int){}
    var shape:UIBezierPath {UIBezierPath(rect:bounds)}
    func wear(_ photo:String){
        guard photo != shown || picture.image==nil else{return}
        shown=photo
        picture.image=NativePhotoCache.small(photo,520){[weak self] v in
            guard let s=self,s.shown==photo else{return};s.picture.image=v
            guard !UIAccessibility.isReduceMotionEnabled else{return};s.picture.alpha=0;UIView.animate(withDuration:0.18,delay:0,options:.allowUserInteraction){s.picture.alpha=1}
        }
        picture.alpha=1
    }
    static func label(_ size:CGFloat,_ weight:UIFont.Weight,_ lines:Int=1)->UILabel {let l=UILabel();l.font = .systemFont(ofSize:size,weight:weight);l.numberOfLines=lines;return l}
}
private final class NativePhotoCell:NativeShelfCell {
    private let clip=UILabel(),sign=UIImageView(image:UIImage(systemName:"play.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:11,weight:.semibold)))
    override init(frame:CGRect){
        super.init(frame:frame);contentView.clipsToBounds=true;contentView.addSubview(picture)
        clip.font = .monospacedDigitSystemFont(ofSize:12.5,weight:.semibold);clip.textColor = .white;sign.tintColor = .white
        for v in [clip,sign] as [UIView] {v.layer.shadowOpacity=0.55;v.layer.shadowRadius=3;v.layer.shadowOffset = .zero;contentView.addSubview(v)}
    }
    required init?(coder:NSCoder){nil}
    override func set(_ m:NativeMessage,_ n:Int){
        wear(m.photo);contentView.backgroundColor=NativePhotoCache.waiting(m.photo)?.1 ?? UIColor.gray.withAlphaComponent(0.3)
        clip.isHidden=m.clip.isEmpty;sign.isHidden=m.clip.isEmpty;clip.text=m.clip=="-" ? "":m.clip;setNeedsLayout()
        accessibilityLabel=[m.file,m.text,m.when].filter{!$0.isEmpty}.joined(separator:", ")
    }
    override func layoutSubviews(){
        super.layoutSubviews();picture.frame=contentView.bounds;let w=ceil(clip.intrinsicContentSize.width),b=bounds
        clip.frame=CGRect(x:b.width-w-6,y:b.height-21,width:w,height:16);sign.sizeToFit();sign.center=CGPoint(x:clip.frame.minX-(w>0 ? 5:2)-sign.bounds.width/2,y:b.height-13)
    }
}
// A sheet of paper with the kind of the file on it, or a small picture of what is in it; the name, the size and the day below.
private final class NativePaperCell:NativeShelfCell {
    private let paper=UIView(),lines=CAShapeLayer(),band=UILabel(),name=NativeShelfCell.label(13,.medium,2),size=NativeShelfCell.label(11.5,.regular),day=NativeShelfCell.label(11.5,.regular)
    override init(frame:CGRect){
        super.init(frame:frame);paper.backgroundColor = .white;paper.layer.cornerRadius=7;paper.layer.cornerCurve = .continuous;paper.layer.borderWidth=0.5;paper.layer.borderColor=UIColor.black.withAlphaComponent(0.14).cgColor;paper.clipsToBounds=true;contentView.addSubview(paper)
        lines.strokeColor=UIColor(red:0.79,green:0.81,blue:0.84,alpha:1).cgColor;lines.lineWidth=3;lines.lineCap = .round;paper.layer.addSublayer(lines)
        band.font = .systemFont(ofSize:11.5,weight:.bold);band.textColor = .white;band.textAlignment = .center;paper.addSubview(band);paper.addSubview(picture)
        name.lineBreakMode = .byTruncatingMiddle;for l in [name,size,day] {l.textAlignment = .center;contentView.addSubview(l)}
    }
    required init?(coder:NSCoder){nil}
    override func set(_ m:NativeMessage,_ n:Int){
        wear(m.photo);picture.isHidden=m.photo.isEmpty;band.isHidden = !picture.isHidden;lines.isHidden=band.isHidden
        band.text=m.ext.isEmpty ? "•":m.ext;band.backgroundColor=nativeColor(m.tone,.systemGray);name.text=m.file;size.text=m.fileSub;day.text=m.when
        name.textColor=Self.ink;size.textColor=Self.ink.withAlphaComponent(0.55);day.textColor=size.textColor;accessibilityLabel=[m.file,m.fileSub,m.when].joined(separator:", ");setNeedsLayout()
    }
    override var isHighlighted:Bool {didSet{UIView.animate(withDuration:0.16,delay:0,options:[.beginFromCurrentState,.allowUserInteraction]){self.paper.alpha=self.isHighlighted ? 0.6:1}}}
    override var shape:UIBezierPath {UIBezierPath(roundedRect:bounds.insetBy(dx:-2,dy:-6),cornerRadius:14)}
    override func layoutSubviews(){
        super.layoutSubviews();let w=contentView.bounds.width,pw:CGFloat=picture.isHidden ? 66:88
        CATransaction.begin();CATransaction.setDisableActions(true)
        paper.frame=CGRect(x:(w-pw)/2,y:0,width:pw,height:84);picture.frame=paper.bounds;band.frame=CGRect(x:0,y:61,width:pw,height:23)
        let p=UIBezierPath();for (i,to) in [CGFloat(53),53,53,37].enumerated() {let y=CGFloat(16+i*11);p.move(to:CGPoint(x:13,y:y));p.addLine(to:CGPoint(x:to,y:y))};lines.path=p.cgPath
        CATransaction.commit()
        let h=min(34,ceil(name.sizeThatFits(CGSize(width:w,height:60)).height));name.frame=CGRect(x:0,y:91,width:w,height:h);size.frame=CGRect(x:0,y:91+h+1,width:w,height:15);day.frame=CGRect(x:0,y:91+h+16,width:w,height:15)
    }
}
private class NativeRowCell:NativeShelfCell {
    let line=UIView(),when=NativeShelfCell.label(12.5,.regular)
    override init(frame:CGRect){super.init(frame:frame);line.backgroundColor=UIColor.gray.withAlphaComponent(0.28);contentView.addSubview(line);contentView.addSubview(when)}
    required init?(coder:NSCoder){nil}
    override var isHighlighted:Bool {didSet{UIView.animate(withDuration:isHighlighted ? 0.08:0.3,delay:0,options:[.beginFromCurrentState,.allowUserInteraction]){self.contentView.backgroundColor=self.isHighlighted ? UIColor.gray.withAlphaComponent(0.18):.clear}}}
    var back:Bool {effectiveUserInterfaceLayoutDirection == .rightToLeft}
    // The same row, told from the side where one begins to read.
    func at(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat)->CGRect {CGRect(x:back ? bounds.width-x-w:x,y:y,width:max(0,w),height:h)}
    func edge(_ x:CGFloat){line.frame=at(x,bounds.height-0.5,bounds.width-x,0.5)}
}
private final class NativeLinkCell:NativeRowCell {
    private let tile=UILabel(),site=NativeShelfCell.label(16,.semibold),address=NativeShelfCell.label(13.5,.regular),rest=NativeShelfCell.label(13.5,.regular)
    override init(frame:CGRect){
        super.init(frame:frame);tile.font = .systemFont(ofSize:21,weight:.semibold);tile.textColor = .white;tile.textAlignment = .center;tile.layer.cornerRadius=11;tile.layer.cornerCurve = .continuous;tile.clipsToBounds=true
        for v in [tile,site,address,rest] {contentView.addSubview(v)};accessibilityTraits = .link
    }
    required init?(coder:NSCoder){nil}
    override func set(_ m:NativeMessage,_ n:Int){
        guard m.links.indices.contains(n),m.links[n].count==6 else{return};let l=m.links[n]
        site.text=l[0];address.text=l[1];rest.text=l[2];tile.text=l[4];tile.backgroundColor=nativeColor(l[5],.systemBlue);when.text=m.when
        site.textColor=Self.ink;address.textColor=Self.accent;rest.textColor=Self.ink.withAlphaComponent(0.62);when.textColor=Self.ink.withAlphaComponent(0.5)
        for v in [site,address,rest] {v.textAlignment=back ? .right:.left};accessibilityLabel=[l[0],l[1],l[2],m.when].filter{!$0.isEmpty}.joined(separator:", ");setNeedsLayout()
    }
    override func layoutSubviews(){
        super.layoutSubviews();let b=bounds,t=ceil(when.intrinsicContentSize.width),more=(rest.text ?? "").isEmpty ? CGFloat(0):18,y=((b.height-39-more)/2).rounded(),w=b.width-74-16
        tile.frame=at(16,(b.height-46)/2,46,46);site.frame=at(74,y,w-t-8,20);when.frame=at(b.width-16-t,y+2,t,16);address.frame=at(74,y+21,w,18);rest.frame=at(74,y+39,w,18);edge(74)
    }
}
private final class NativeSoundCell:NativeRowCell {
    let voice=NativeVoiceView(),pace=UIButton(type:.custom);private var long:CGFloat=0
    override init(frame:CGRect){
        super.init(frame:frame);contentView.addSubview(voice);pace.titleLabel?.font = .monospacedDigitSystemFont(ofSize:13,weight:.semibold);pace.layer.cornerRadius=13;pace.backgroundColor=UIColor.gray.withAlphaComponent(0.22);contentView.addSubview(pace)
        pace.addAction(UIAction{_ in NativeVoicePlayer.shared.faster()},for:.touchUpInside);NotificationCenter.default.addObserver(self,selector:#selector(told),name:NativeVoicePlayer.moved,object:nil)
    }
    required init?(coder:NSCoder){nil}
    @objc private func told(){let t=NativeVoicePlayer.shared.paceText;if pace.title(for:.normal) != t {UIView.performWithoutAnimation{pace.setTitle(t,for:.normal);pace.layoutIfNeeded()}}}
    // a finger is wider than the button
    override func hitTest(_ point:CGPoint,with event:UIEvent?)->UIView? {isUserInteractionEnabled && !isHidden && pace.frame.insetBy(dx:-12,dy:-18).contains(point) ? pace:super.hitTest(point,with:event)}
    override func set(_ m:NativeMessage,_ n:Int){
        told();pace.setTitleColor(Self.ink,for:.normal);when.font=voice.length.font;when.text="· "+m.when;long=ceil((NativeVoices.clock(m.secs) as NSString).size(withAttributes:[.font:voice.length.font!]).width);when.textColor=Self.ink.withAlphaComponent(0.5);voice.set(m,ink:Self.ink,accent:Self.accent,mark:.clear);accessibilityLabel=NativeVoices.clock(m.secs)+", "+m.when;setNeedsLayout()
    }
    // The day goes right after the length, the speed stands in the middle at the side.
    override func layoutSubviews(){super.layoutSubviews();let b=bounds,t=ceil(when.intrinsicContentSize.width);voice.frame=CGRect(x:6,y:0,width:b.width-6-63,height:b.height);pace.frame=CGRect(x:b.width-16-46,y:((b.height-26)/2).rounded(),width:46,height:26);when.frame=CGRect(x:58+long+5,y:39,width:t,height:16);line.frame=CGRect(x:58,y:b.height-0.5,width:b.width-58,height:0.5)}
}
private final class NativeShelf:UICollectionView,UICollectionViewDataSource,UICollectionViewDelegateFlowLayout {
    struct Item {let m:NativeMessage,n:Int;var key:String {n==0 ? m.key:m.key+"#\(n)"}}
    private(set) var list:[Item]=[],kind = -1
    var tapped:((Item,NativeShelfCell,CGPoint)->Void)?,want:((Int)->Void)?,choices:((Item)->UIMenu?)?,paper=UIColor.black
    private let flow=UICollectionViewFlowLayout(),kinds:[Int:NativeShelfCell.Type]=[0:NativePhotoCell.self,1:NativePaperCell.self,3:NativeLinkCell.self,4:NativeSoundCell.self]
    init(){
        super.init(frame:.zero,collectionViewLayout:flow);backgroundColor = .clear;alwaysBounceVertical=true;contentInsetAdjustmentBehavior = .never;showsVerticalScrollIndicator=false
        for (k,c) in kinds {register(c,forCellWithReuseIdentifier:"\(k)")};dataSource=self;delegate=self
    }
    required init?(coder:NSCoder){nil}
    func set(_ next:[NativeMessage],_ kind:Int){
        let items=kind==3 ? next.flatMap{m in m.links.indices.map{Item(m:m,n:$0)}}:next.map{Item(m:$0,n:0)}
        let turned=kind != self.kind,was=list;self.kind=kind;list=items
        if turned {
            let wide:CGFloat=kind==1 ? 8:0;flow.minimumLineSpacing=kind==0 ? 2:kind==1 ? 18:0;flow.minimumInteritemSpacing=kind==0 ? 2:kind==1 ? 6:0;flow.sectionInset=UIEdgeInsets(top:kind==1 ? 8:0,left:wide,bottom:0,right:wide)
            reloadData();return
        }
        let same=items.count==was.count && zip(items,was).allSatisfy{$0.0.key==$0.1.key},gone=items.count==was.count-1 ? was.indices.first{i in !items.contains{$0.key==was[i].key}}:nil
        if same {for p in indexPathsForVisibleItems {(cellForItem(at:p) as? NativeShelfCell)?.set(list[p.item].m,list[p.item].n)}}
        else if let g=gone,window != nil,!was.isEmpty {performBatchUpdates{deleteItems(at:[IndexPath(item:g,section:0)])}} else {reloadData()}
    }
    func collectionView(_ c:UICollectionView,numberOfItemsInSection section:Int)->Int {list.count}
    func collectionView(_ c:UICollectionView,layout l:UICollectionViewLayout,sizeForItemAt i:IndexPath)->CGSize {
        let w=bounds.width;if kind==3 {let m=list[i.item];return CGSize(width:w,height:m.m.links[m.n][2].isEmpty ? 66:78)};if kind==4 {return CGSize(width:w,height:66)}
        let n=max(3,(w/135).rounded(.down));if kind==1 {return CGSize(width:((w-16-6*(n-1))/n).rounded(.down),height:156)}
        let s=((w-2*(n-1))/n*3).rounded(.down)/3-0.001;return CGSize(width:s,height:s)
    }
    func collectionView(_ c:UICollectionView,cellForItemAt i:IndexPath)->UICollectionViewCell {
        let cell=c.dequeueReusableCell(withReuseIdentifier:"\(kind)",for:i) as! NativeShelfCell,m=list[i.item]
        if m.m.photo.hasPrefix("wait:") || m.m.voice.hasPrefix("wait:") {want?(m.m.index)};cell.set(m.m,m.n);return cell
    }
    // Where the finger was: a touch on the wave of a voice goes to that place.
    private var finger=CGPoint.zero
    override func hitTest(_ point:CGPoint,with event:UIEvent?)->UIView? {finger=point;return super.hitTest(point,with:event)}
    func collectionView(_ c:UICollectionView,didSelectItemAt i:IndexPath){c.deselectItem(at:i,animated:false);if let cell=c.cellForItem(at:i) as? NativeShelfCell {tapped?(list[i.item],cell,finger)}}
    func collectionView(_ c:UICollectionView,contextMenuConfigurationForItemAt i:IndexPath,point:CGPoint)->UIContextMenuConfiguration? {let m=list[i.item];return UIContextMenuConfiguration(identifier:i as NSIndexPath,previewProvider:nil){[weak self] _ in self?.choices?(m)}}
    private func lifted(_ g:UIContextMenuConfiguration)->UITargetedPreview? {
        guard let i=g.identifier as? NSIndexPath,let cell=cellForItem(at:i as IndexPath) as? NativeShelfCell else{return nil}
        let p=UIPreviewParameters();p.backgroundColor=kind==0 ? .clear:paper;p.visiblePath=cell.shape;return UITargetedPreview(view:cell,parameters:p)
    }
    func collectionView(_ c:UICollectionView,previewForHighlightingContextMenuWithConfiguration g:UIContextMenuConfiguration)->UITargetedPreview? {lifted(g)}
    func collectionView(_ c:UICollectionView,previewForDismissingContextMenuWithConfiguration g:UIContextMenuConfiguration)->UITargetedPreview? {lifted(g)}
}
private final class NativeVoiceStrip:UIView {
    let glass=UIVisualEffectView(effect:UIBlurEffect(style:.systemThinMaterial)),go=UIButton(type:.custom),pace=UIButton(type:.custom),off=UIButton(type:.custom)
    private let name=UILabel(),under=UILabel(),line=CALayer(),sign=NativePlaySign(frame:CGRect(x:0,y:0,width:35,height:35))
    override init(frame:CGRect){
        super.init(frame:frame);glass.frame=bounds;glass.layer.cornerRadius=20;glass.clipsToBounds=true;glass.contentView.clipsToBounds=true;addSubview(glass)
        name.font = .systemFont(ofSize:13.5,weight:.semibold);under.font = .systemFont(ofSize:11.5);for l in [name,under] {l.textAlignment = .center;glass.contentView.addSubview(l)}
        pace.titleLabel?.font = .monospacedDigitSystemFont(ofSize:14,weight:.semibold)
        off.setImage(UIImage(systemName:"xmark",withConfiguration:UIImage.SymbolConfiguration(pointSize:15,weight:.medium)),for:.normal)
        for b in [go,pace,off] {glass.contentView.addSubview(b)};go.addSubview(sign);line.cornerRadius=1;glass.contentView.layer.addSublayer(line)
        go.addAction(UIAction{_ in let p=NativeVoicePlayer.shared;if !p.key.isEmpty {p.toggle(p.key)}},for:.touchUpInside)
        pace.addAction(UIAction{_ in NativeVoicePlayer.shared.faster()},for:.touchUpInside);off.addAction(UIAction{_ in NativeVoicePlayer.shared.stop()},for:.touchUpInside)
    }
    required init?(coder:NSCoder){nil}
    func paint(_ who:String,_ what:String,ink:UIColor,tint:UIColor){
        name.text=who;under.text=what;name.textColor=ink;under.textColor=ink.withAlphaComponent(0.72);pace.setTitleColor(ink,for:.normal);sign.tint(ink);off.tintColor=ink
        CATransaction.begin();CATransaction.setDisableActions(true);line.backgroundColor=ink.withAlphaComponent(0.85).cgColor;CATransaction.commit()
        if !nativeLiquid(glass,radius:20) {glass.contentView.backgroundColor=tint}
    }
    // Its lower edge goes up to the upper one, the strip itself does not move.
    private var room:CGFloat=1,still=false
    private func roll(){glass.frame=CGRect(x:0,y:0,width:bounds.width,height:max(0.5,bounds.height*room))}
    func fold(_ done:@escaping()->Void){
        isUserInteractionEnabled=false;still=true;if UIAccessibility.isReduceMotionEnabled {done();return}
        room=0;UIView.animate(withDuration:0.32,delay:0,options:[.curveEaseInOut,.beginFromCurrentState],animations:{self.roll()}){_ in done()}
        UIView.animate(withDuration:0.12,delay:0.2,options:[.curveEaseIn],animations:{self.glass.alpha=0})
    }
    func unfold(){
        guard !UIAccessibility.isReduceMotionEnabled else{return}
        UIView.performWithoutAnimation{room=0;roll();glass.alpha=0};room=1
        UIView.animate(withDuration:0.36,delay:0,options:[.curveEaseOut,.allowUserInteraction],animations:{self.roll()});UIView.animate(withDuration:0.1){self.glass.alpha=1}
    }
    private var going:Bool?
    func beat(){
        let p=NativeVoicePlayer.shared;if going != p.going {sign.show(p.going,going != nil);going=p.going}
        if pace.title(for:.normal) != p.paceText {pace.setTitle(p.paceText,for:.normal);setNeedsLayout()}
        CATransaction.begin();CATransaction.setDisableActions(true);line.frame=CGRect(x:18,y:bounds.height-2.5,width:max(0,bounds.width-36)*CGFloat(p.place(p.key)),height:2);CATransaction.commit()
    }
    override func layoutSubviews(){
        super.layoutSubviews();if !still && room==1 && glass.layer.animationKeys()?.isEmpty != false {roll()};let w=bounds.width,h=bounds.height;go.frame=CGRect(x:2,y:0,width:46,height:h);sign.center=CGPoint(x:22,y:h/2);off.frame=CGRect(x:w-46,y:0,width:44,height:h)
        pace.frame=CGRect(x:w-88,y:0,width:42,height:h)
        name.frame=CGRect(x:96,y:4,width:max(0,w-192),height:17);under.frame=CGRect(x:96,y:20,width:max(0,w-192),height:15);beat()
    }
}
private final class NativeVoiceRecorder:NSObject {
    static var pretend=false
    private var tape:AVAudioRecorder?,url:URL?,levels:[Double]=[],hush:Double?,since=0.0,before=0.0;private(set) var held=false
    var secs:Double {before+(held ? 0:CACurrentMediaTime()-since)}
    func start()->Bool {
        since=CACurrentMediaTime();if Self.pretend {return true}
        let s=AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playAndRecord,mode:.default,options:[.defaultToSpeaker,.allowBluetooth]);try s.setActive(true)
            let u=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".m4a")
            let r=try AVAudioRecorder(url:u,settings:[AVFormatIDKey:Int(kAudioFormatMPEG4AAC),AVSampleRateKey:44100,AVNumberOfChannelsKey:1,AVEncoderBitRateKey:48000])
            r.isMeteringEnabled=true;guard r.record() else{off();return false};tape=r;url=u;since=CACurrentMediaTime();return true
        } catch {off();return false}
    }
    private func off(){try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)}
    // 0…1, asked for twenty times a second.
    func level()->CGFloat {
        if held {return 0}
        var d = -160.0
        if Self.pretend {d = -52+44*max(0,sin(CACurrentMediaTime()*9)*sin(CACurrentMediaTime()*2.3))} else if let t=tape {t.updateMeters();d=Double(t.averagePower(forChannel:0))}
        levels.append(d);guard d > -85 else{return 0}
        var h:Double=min(d,-38)
        if let was=hush {let step:Double=d-was;h=step<0 ? was+step*0.5:was+min(0.12,step*0.01)}
        hush=h;let gate:Double=min(-33,max(-47,h+7)),loud:Double=min(1,max(0,(d-gate)/24));return CGFloat(pow(loud,0.8))
    }
    // Decibels to 56 heights: below the hush of the room the line is flat, above it every sound is seen.
    static func waves(_ l:[Double],_ n:Int=56)->String {
        let v:[Double]=l.filter{$0 > -85}.sorted();guard !v.isEmpty else{return String(repeating:"0",count:n)}
        func at(_ p:Double)->Double {let i=Int(p*Double(v.count));return v[min(v.count-1,i)]}
        let gate:Double=min(-33,max(-47,at(0.12)+7)),top:Double=max(gate+15,at(0.97));var out=""
        for i in 0..<n {
            let a=min(l.count-1,i*l.count/n),b=min(l.count,max(a+1,(i+1)*l.count/n));var most=0.0,sum=0.0
            for k in a..<b {let x:Double=min(1,max(0,(l[k]-gate)/(top-gate)));most=max(most,x);sum+=x}
            let h:Double=0.6*most+0.4*sum/Double(b-a),tall:Double=h<0.06 ? 0:pow(h,1.15);out+=String(Int((tall*31).rounded()),radix:32)
        }
        return out
    }
    func hold(_ on:Bool){guard on != held else{return};if on {before=secs;held=true;tape?.pause()} else {since=CACurrentMediaTime();held=false;tape?.record()}}
    func finish(_ keep:Bool)->(Data,Double,String)? {
        let time=secs,file=url;tape?.stop();tape=nil;url=nil;if !Self.pretend {off()};defer {if let f=file {try? FileManager.default.removeItem(at:f)}}
        guard keep,time>=0.7 else{return nil}
        let wave=Self.waves(levels)
        if Self.pretend {return (Data(),time,wave)}
        guard let f=file,let data=try? Data(contentsOf:f),data.count>200 else{return nil}
        return (NativeVoices.boxed(data,wave),time,wave)
    }
}
// What stands in place of the message field while a voice message is being recorded.
// A small bin with a lid, of our own.
private final class NativeBin:UIView {
    private let lid=CAShapeLayer(),can=CAShapeLayer()
    init(_ ink:UIColor){
        super.init(frame:CGRect(x:0,y:0,width:24,height:24));let c=UIBezierPath(),l=UIBezierPath()
        c.move(to:CGPoint(x:6,y:8));c.addLine(to:CGPoint(x:6.8,y:18.8));c.addQuadCurve(to:CGPoint(x:8.6,y:20.4),controlPoint:CGPoint(x:7,y:20.4));c.addLine(to:CGPoint(x:15.4,y:20.4));c.addQuadCurve(to:CGPoint(x:17.2,y:18.8),controlPoint:CGPoint(x:17,y:20.4));c.addLine(to:CGPoint(x:18,y:8))
        for x in [10.2,13.8] {c.move(to:CGPoint(x:x,y:11));c.addLine(to:CGPoint(x:x,y:16.8))}
        l.move(to:CGPoint(x:4,y:5.8));l.addLine(to:CGPoint(x:20,y:5.8));l.move(to:CGPoint(x:9.2,y:5.6));l.addLine(to:CGPoint(x:9.8,y:3.4));l.addLine(to:CGPoint(x:14.2,y:3.4));l.addLine(to:CGPoint(x:14.8,y:5.6))
        for (s,p) in [(can,c),(lid,l)] {s.path=p.cgPath;s.fillColor=nil;s.strokeColor=ink.cgColor;s.lineWidth=1.8;s.lineCap = .round;s.lineJoin = .round;layer.addSublayer(s)}
        lid.bounds=CGRect(x:0,y:0,width:24,height:24);lid.anchorPoint=CGPoint(x:20/24,y:5.8/24);lid.position=CGPoint(x:20,y:5.8)
    }
    required init?(coder:NSCoder){nil}
    func open(_ on:Bool){CATransaction.begin();CATransaction.setAnimationDuration(on ? 0.16:0.13);lid.transform=on ? CATransform3DMakeRotation(0.75,0,0,1):CATransform3DIdentity;CATransaction.commit()}
}
private final class NativeVoiceBar:UIView {
    // Thrown away: the words go, the dot jumps into the bin, the lid falls shut.
    func throwAway(_ ink:UIColor,_ shut:@escaping()->Void){
        isUserInteractionEnabled=false;let home=dot.center,bin=NativeBin(ink);bin.center=CGPoint(x:home.x+2,y:home.y+16);bin.alpha=0;insertSubview(bin,belowSubview:dot);dot.layer.removeAllAnimations();dot.alpha=1
        UIView.animate(withDuration:0.2,delay:0,options:[.curveEaseIn,.beginFromCurrentState],animations:{for v in [self.clock,self.hint,self.stop] as [UIView] {v.alpha=0;v.transform=v.transform.translatedBy(x:-26,y:0)}})
        let ease=CAMediaTimingFunction(name:.easeOut),fall=CAMediaTimingFunction(name:.easeIn),hop=CAKeyframeAnimation(keyPath:"position"),q=UIBezierPath()
        q.move(to:home);q.addLine(to:CGPoint(x:home.x+1,y:home.y-34));q.addLine(to:CGPoint(x:home.x+2,y:home.y+1));hop.path=q.cgPath;hop.keyTimes=[0,0.5,1];hop.timingFunctions=[ease,fall];hop.duration=0.46
        CATransaction.begin();CATransaction.setCompletionBlock{[weak self] in self?.dot.alpha=0;bin.open(false);shut();let w=CAKeyframeAnimation(keyPath:"transform.rotation.z");w.values=[0,-0.12,0.1,-0.05,0];w.duration=0.24;bin.layer.add(w,forKey:"shake")}
        dot.layer.add(hop,forKey:"hop");CATransaction.commit()
        UIView.animate(withDuration:0.2,delay:0.05,options:[.curveEaseOut],animations:{bin.alpha=1;bin.center.y=home.y});DispatchQueue.main.asyncAfter(deadline:.now()+0.08){bin.open(true)}
    }
    let glass=UIVisualEffectView(effect:UIBlurEffect(style:.systemThinMaterial)),dot=UIView(),clock=UILabel(),hint=UILabel(),stop=UIButton(type:.system)
    init(accent:UIColor,ink:UIColor,tint:UIColor,hint text:String,cancel:String){
        super.init(frame:.zero);glass.autoresizingMask=[.flexibleWidth,.flexibleHeight];glass.layer.cornerRadius=20;glass.clipsToBounds=true;addSubview(glass)
        if !nativeLiquid(glass,radius:20) {glass.contentView.backgroundColor=tint}
        dot.backgroundColor = .systemRed;dot.layer.cornerRadius=5;addSubview(dot);beat()
        clock.font = .monospacedDigitSystemFont(ofSize:16,weight:.regular);clock.textColor=ink;clock.text="0:00,00";addSubview(clock)
        hint.text="‹  "+text;hint.font = .systemFont(ofSize:15);hint.textColor=ink.withAlphaComponent(0.6);hint.textAlignment = .center;hint.adjustsFontSizeToFitWidth=true;hint.minimumScaleFactor=0.7;addSubview(hint)
        stop.setTitle(cancel,for:.normal);stop.titleLabel?.font = .systemFont(ofSize:16,weight:.medium);stop.tintColor=accent;stop.alpha=0;stop.isUserInteractionEnabled=false;addSubview(stop)
    }
    required init?(coder:NSCoder){nil}
    private func beat(){let a=CABasicAnimation(keyPath:"opacity");a.fromValue=1;a.toValue=0.2;a.duration=0.6;a.autoreverses=true;a.repeatCount = .infinity;a.timingFunction=CAMediaTimingFunction(name:.easeInEaseOut);a.isRemovedOnCompletion=false;dot.layer.add(a,forKey:"beat")}
    func time(_ s:Double){let c=Int(max(0,s)*100);clock.text=String(format:"%d:%02d,%02d",c/6000,c/100%60,c%100)}
    func paused(_ on:Bool){if on {dot.layer.removeAnimation(forKey:"beat");dot.alpha=0.4} else {dot.alpha=1;beat()}}
    override func layoutSubviews(){super.layoutSubviews();let h=bounds.height;glass.frame=bounds;dot.frame=CGRect(x:15,y:h/2-5,width:10,height:10);clock.frame=CGRect(x:33,y:0,width:74,height:h);let r=CGRect(x:108,y:0,width:max(0,bounds.width-134),height:h);hint.bounds=CGRect(origin:.zero,size:r.size);hint.center=CGPoint(x:r.midX,y:r.midY);stop.frame=r}
    func slide(_ x:CGFloat){hint.transform=CGAffineTransform(translationX:x*0.55,y:0);hint.alpha=max(0,1+x/90)}
    func lock(){stop.isUserInteractionEnabled=true;UIView.animate(withDuration:0.25){self.hint.alpha=0;self.hint.transform = .identity;self.stop.alpha=1}}
}

private final class ITTypingDots:UIView {
    private let dots=[CALayer(),CALayer(),CALayer()]
    override var intrinsicContentSize:CGSize { CGSize(width:17,height:10) }
    override init(frame:CGRect){
        super.init(frame:frame)
        isUserInteractionEnabled=false
        setContentCompressionResistancePriority(.required,for:.horizontal)
        for (i,d) in dots.enumerated(){
            d.frame=CGRect(x:CGFloat(i)*6,y:2.5,width:5,height:5);d.cornerRadius=2.5
            layer.addSublayer(d)
        }
    }
    required init?(coder:NSCoder){fatalError()}
    func setActive(_ active:Bool,color:UIColor){
        if isHidden == active {isHidden = !active}
        let now=CACurrentMediaTime()
        CATransaction.begin();CATransaction.setDisableActions(true)
        for (i,d) in dots.enumerated(){
            d.backgroundColor=color.cgColor
            if !active || UIAccessibility.isReduceMotionEnabled {d.removeAnimation(forKey:"wave");continue}
            if d.animation(forKey:"wave") != nil {continue}
            let pulse=CAKeyframeAnimation(keyPath:"transform.scale")
            pulse.values=[0.6,1.0,0.6,0.6];pulse.keyTimes=[0,0.25,0.5,1]
            pulse.timingFunctions=Array(repeating:CAMediaTimingFunction(name:.easeInEaseOut),count:3)
            pulse.duration=1.08;pulse.repeatCount = .infinity
            pulse.beginTime=d.convertTime(now,from:nil)+Double(i)*0.16;pulse.fillMode = .backwards
            d.add(pulse,forKey:"wave")
        }
        CATransaction.commit()
    }
}
// Wallpapers in the package: HEIC (or JPEG), each picture once; same.json names the walls that share one.
private let nativeSameWallpapers:[String:String]={
    guard let url=Bundle.main.url(forResource:"same",withExtension:"json",subdirectory:"Web/NativeWalls"),let data=try? Data(contentsOf:url) else {return [:]}
    return (try? JSONSerialization.jsonObject(with:data)) as? [String:String] ?? [:]
}()
// The test look: the bars of the system itself over the page. The page keeps its own ones, unseen, and says what they show.
private let nativeSystemBars=Bundle.main.object(forInfoDictionaryKey:"ITSystem") as? Bool == true
private class LetThrough:UIView {
    override func hitTest(_ point:CGPoint,with event:UIEvent?)->UIView? {let hit=super.hitTest(point,with:event);return hit===self ? nil:hit}
}
// The signs of the camera are the phone's own, and so is the way they move: a wheel that clicks under the finger, buttons that spring back. The page says what stands where; a touch goes back to it.
private final class CameraKeys:LetThrough {
    var say:((String,String)->Void)?
    static let red=UIColor(red:0.96,green:0.23,blue:0.24,alpha:1)
    private static let signs=["flash":("bolt","bolt.fill"),"grid":("grid","grid"),"access":("timer","timer"),"voiceonce":("flame","flame.fill"),"font":("textformat","textformat"),"size":("textformat.size","textformat.size"),"color":("circle.inset.filled","circle.inset.filled"),"brush":("lineweight","lineweight"),"undo":("arrow.uturn.backward","arrow.uturn.backward"),"clear":("trash","trash"),"file":("photo.on.rectangle","photo.on.rectangle"),"retrycamera":("arrow.triangle.2.circlepath","arrow.triangle.2.circlepath"),"retake":("xmark","xmark"),"keep491":("arrow.down.to.line","arrow.down.to.line"),"choose":("arrow.right","arrow.right")]
    private static func image(_ name:String,_ size:CGFloat,_ w:UIImage.SymbolWeight = .medium)->UIImage? {UIImage(systemName:name,withConfiguration:UIImage.SymbolConfiguration(pointSize:size,weight:w))}
    // The old sign turns into the new one the way the system does it.
    private static func turn(_ v:UIImageView,_ image:UIImage?){
        guard let image=image,v.image != image else{return}
        if v.image != nil,v.window != nil,!UIAccessibility.isReduceMotionEnabled {
            if #available(iOS 17.0,*) {v.setSymbolImage(image,contentTransition:.replace);return}
            UIView.transition(with:v,duration:0.2,options:[.transitionCrossDissolve,.allowUserInteraction],animations:{v.image=image});return
        }
        v.image=image
    }
    private static func rect(_ v:Any?)->CGRect? {guard let a=(v as? [NSNumber])?.map({CGFloat($0.doubleValue)}),a.count==4 else{return nil};return CGRect(x:a[0],y:a[1],width:a[2],height:a[3])}
    private static func colour(_ s:String)->UIColor? {
        var t=s.trimmingCharacters(in:.whitespaces);guard t.hasPrefix("#") else{return nil};t.removeFirst();if t.count==3 {t=t.map{"\($0)\($0)"}.joined()}
        guard t.count==6,let n=UInt32(t,radix:16) else{return nil};return UIColor(red:CGFloat(n>>16&255)/255,green:CGFloat(n>>8&255)/255,blue:CGFloat(n&255)/255,alpha:1)
    }
    // ---- one button
    private final class Key:UIControl {
        let sign=UIImageView(),count=UILabel();var id="",main=false
        init(_ id:String,_ go:@escaping(Key)->Void){
            super.init(frame:.zero);self.id=id;sign.contentMode = .center;sign.layer.shadowColor=UIColor.black.cgColor;sign.layer.shadowRadius=3;sign.layer.shadowOffset=CGSize(width:0,height:1);addSubview(sign);count.font = .systemFont(ofSize:11,weight:.bold);count.textAlignment = .center;count.textColor = .white;count.layer.masksToBounds=true;count.isHidden=true;addSubview(count)
            isAccessibilityElement=true;accessibilityTraits = .button;addAction(UIAction{[weak self] _ in if let s=self {go(s)}},for:.touchUpInside)
        }
        required init?(coder:NSCoder){nil}
        override var isHighlighted:Bool {didSet{guard isHighlighted != oldValue else{return};UIView.animate(withDuration:isHighlighted ? 0.08:0.3,delay:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{self.sign.alpha=self.isHighlighted && !self.plated ? 0.55:1});
            UIView.animate(withDuration:isHighlighted ? 0.14:0.42,delay:0,usingSpringWithDamping:isHighlighted ? 1:0.5,initialSpringVelocity:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{if !self.plated {self.sign.transform=self.isHighlighted ? CGAffineTransform(scaleX:0.82,y:0.82):.identity}});(superview as? Plate)?.press(isHighlighted)}}
        private var plated:Bool {main || id=="retake" || id=="keep491"}
        override func layoutSubviews(){super.layoutSubviews();sign.bounds=CGRect(x:0,y:0,width:bounds.width,height:bounds.height);sign.center=CGPoint(x:bounds.midX,y:bounds.midY);let w=max(17,count.intrinsicContentSize.width+8);count.frame=CGRect(x:bounds.maxX-w-3,y:bounds.maxY-20,width:w,height:17);count.layer.cornerRadius=8.5}
        override func point(inside p:CGPoint,with e:UIEvent?)->Bool {bounds.insetBy(dx:-3,dy:0).contains(p)}
        func wear(_ v:[String:Any],_ blue:UIColor,_ pale:Bool){
            let on=v["on"] as? Bool == true,pair=CameraKeys.signs[id] ?? ("circle","circle"),n=v["badge"] as? String ?? "";main=v["main"] as? Bool == true
            CameraKeys.turn(sign,CameraKeys.image(on ? pair.1:pair.0,main ? 21:id=="file" || id=="retrycamera" ? 24:plated ? 18:22,main ? .bold:plated ? .semibold:.medium))
            let ink:UIColor=plated ? .white:CameraKeys.colour(v["ink"] as? String ?? "") ?? (on && id != "access" ? (id=="flash" ? .systemYellow:id=="voiceonce" ? .systemOrange:blue):.label);if sign.tintColor != ink {UIView.animate(withDuration:0.2){self.sign.tintColor=ink}}
            sign.layer.shadowOpacity=plated || pale ? 0:0.4;count.text=n;count.isHidden=n.isEmpty;count.backgroundColor=blue;accessibilityLabel=v["say"] as? String;accessibilityTraits=on ? [.button,.selected]:.button;setNeedsLayout()
        }
    }
    // ---- where the signs stand. Beside the camera they stand on the picture itself; over a finished picture each has its round ground, as before.
    private final class Plate:UIView {
        var keys:[Key]=[];private var look="",ground:UIView?
        func dress(_ id:String,_ blue:UIColor){
            let round=id=="retake" || id=="keep491",main=id=="choose",k="\(round) \(main) \(blue)";guard k != look else{return};look=k;ground?.removeFromSuperview();ground=nil;guard round || main else{return}
            let g:UIView=main ? UIView():UIVisualEffectView(effect:UIBlurEffect(style:.systemThinMaterialDark));if main {g.backgroundColor=blue};g.isUserInteractionEnabled=false;g.clipsToBounds=true;insertSubview(g,at:0);ground=g;setNeedsLayout()
        }
        override func layoutSubviews(){super.layoutSubviews();if let g=ground {g.bounds=CGRect(origin:.zero,size:bounds.size);g.center=CGPoint(x:bounds.midX,y:bounds.midY);g.layer.cornerRadius=bounds.height/2}}
        // A press: the button gives way under the finger and springs back.
        func press(_ down:Bool){
            guard ground != nil else{return}
            UIView.animate(withDuration:down ? 0.16:0.42,delay:0,usingSpringWithDamping:down ? 1:0.55,initialSpringVelocity:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{self.transform=down ? CGAffineTransform(scaleX:0.86,y:0.86):.identity})
        }
    }
    // ---- the wheel seen from the front: the chosen sign faces you, its neighbours turn away
    private final class Wheel:UIView,UIGestureRecognizerDelegate {
        private final class Sign:UIImageView {var press:(()->Void)?;override func accessibilityActivate()->Bool {press?();return true}}
        private static let faces=["voice":("mic","mic.fill"),"photo":("camera","camera.fill"),"graffiti":("paintbrush.pointed","paintbrush.pointed.fill"),"text":("textformat","textformat")]
        var pick:((String)->Void)?,locked=false
        private(set) var list:[String]=[];private var signs:[Sign]=[],pos:CGFloat=0,goal:CGFloat=0,speed:CGFloat=0,from:CGFloat=0,near = -1,link:CADisplayLink?,held=false,chosen=0.0
        private let click=UISelectionFeedbackGenerator()
        override init(frame:CGRect){
            super.init(frame:frame);var t=CATransform3DIdentity;t.m34 = -1/720;layer.sublayerTransform=t
            let pan=UIPanGestureRecognizer(target:self,action:#selector(pull(_:)));pan.maximumNumberOfTouches=1;addGestureRecognizer(pan);addGestureRecognizer(UITapGestureRecognizer(target:self,action:#selector(tap(_:))))
        }
        required init?(coder:NSCoder){nil}
        override func gestureRecognizerShouldBegin(_ g:UIGestureRecognizer)->Bool {!locked}
        override func point(inside p:CGPoint,with e:UIEvent?)->Bool {bounds.insetBy(dx:0,dy:-4).contains(p)}
        func set(_ given:[[String:Any]],_ now:Int,_ pale:Bool){
            let names=given.compactMap{$0["k"] as? String}
            if names != list {
                signs.forEach{$0.removeFromSuperview()};list=names;near = -1
                signs=names.enumerated().map{i,_ in let s=Sign();s.contentMode = .center;s.bounds=CGRect(x:0,y:0,width:54,height:54);s.isAccessibilityElement=true;s.layer.shadowColor=UIColor.black.cgColor;s.layer.shadowRadius=3;s.layer.shadowOffset=CGSize(width:0,height:1);s.press={[weak self] in self?.choose(i)};addSubview(s);return s}
                pos=CGFloat(now);goal=pos;paint()
            }
            for (s,v) in zip(signs,given) {s.accessibilityLabel=v["say"] as? String;s.tintColor=pale ? UIColor(white:0.12,alpha:1):.white;s.layer.shadowOpacity=pale ? 0:0.45}
            if !held,CGFloat(now) != goal,CACurrentMediaTime()-chosen>0.55 {run(CGFloat(now))}
        }
        override func layoutSubviews(){super.layoutSubviews();paint()}
        // For the pictures of the simulator as well: any place between two signs.
        func paint(_ at:CGFloat? = nil){
            let p=at ?? pos;let n=min(signs.count-1,max(0,Int(p.rounded())))
            for (i,s) in signs.enumerated() {
                let d=CGFloat(i)-p,a=abs(d),t=d*0.88,front=max(0,cos(t)),seen=a<1.78
                s.center=CGPoint(x:bounds.midX,y:bounds.midY);s.alpha=seen ? (0.45+0.55*front)*max(0,min(1,(1.78-a)/0.45)):0
                var m=CATransform3DMakeTranslation(sin(t)*91,0,0);m=CATransform3DRotate(m,-sin(t)*36 * .pi/180,0,1,0);let k=0.72+0.4*front;m=CATransform3DScale(m,k,k,1);s.layer.transform=m;s.layer.zPosition=front*10;s.isUserInteractionEnabled=false
            }
            guard n != near,!signs.isEmpty else{return};if near>=0,held {click.selectionChanged();click.prepare()}
            near=n;for (i,s) in signs.enumerated() {let f=Self.faces[list[i]] ?? ("circle","circle");CameraKeys.turn(s,CameraKeys.image(i==n ? f.1:f.0,24));s.accessibilityTraits=i==n ? [.button,.selected]:.button}
        }
        private func run(_ to:CGFloat,_ v:CGFloat=0){
            goal=to;speed=v;if UIAccessibility.isReduceMotionEnabled {pos=to;speed=0;paint();return}
            if link==nil {let l=CADisplayLink(target:Weak(self),selector:#selector(Weak.step(_:)));if #available(iOS 15.0,*) {l.preferredFrameRateRange=CAFrameRateRange(minimum:60,maximum:120,preferred:120)};l.add(to:.main,forMode:.common);link=l}
        }
        private final class Weak:NSObject {weak var w:Wheel?;init(_ w:Wheel){self.w=w};@objc func step(_ l:CADisplayLink){if let w=w {w.step(l)} else {l.invalidate()}}}
        private func rest(){link?.invalidate();link=nil}
        private func step(_ l:CADisplayLink){
            var dt=CGFloat(min(0.034,max(0.001,l.targetTimestamp-l.timestamp)));let stiff:CGFloat=300,damp:CGFloat=30
            while dt>0 {let h=min(dt,0.004);speed += (-stiff*(pos-goal)-damp*speed)*h;pos += speed*h;dt -= h}
            if abs(pos-goal)<0.002,abs(speed)<0.02 {pos=goal;speed=0;rest()};paint()
        }
        private func choose(_ i:Int){guard !locked,list.indices.contains(i) else{return};chosen=CACurrentMediaTime();run(CGFloat(i),speed);pick?(list[i])}
        @objc private func tap(_ g:UITapGestureRecognizer){
            let x=g.location(in:self).x-bounds.midX,i=Int(goal)+(x>34 ? 1:x < -34 ? -1:0);if list.indices.contains(i),i != Int(goal) {click.selectionChanged();choose(i)}
        }
        @objc private func pull(_ g:UIPanGestureRecognizer){
            let last=CGFloat(max(0,list.count-1))
            switch g.state {
            case .began:rest();held=true;from=pos+g.translation(in:self).x/68;click.prepare()
            case .changed:let p=from-g.translation(in:self).x/68;pos=p<0 ? p*0.14:p>last ? last+(p-last)*0.14:p;paint()
            case .ended,.cancelled,.failed:
                held=false;let v = -g.velocity(in:self).x/68,to=min(last,max(0,g.state == .ended ? (pos+max(-0.6,min(0.6,v*0.09))).rounded():goal));speed=max(-14,min(14,v))
                if to != pos.rounded() {click.selectionChanged()};choose(Int(to))
            default:break
            }
        }
    }
    // ---- the button that takes the picture. While it records: a red circle and a stripe of the same red that runs along its edge.
    private final class Shutter:UIView {
        var touch:((String)->Void)?
        private let ring=CAShapeLayer(),lap=CAShapeLayer(),disc=UIView(),sign=UIImageView();private(set) var face="",on=false,pale=false;private var down=false
        private let knock=UIImpactFeedbackGenerator(style:.light)
        override init(frame:CGRect){
            super.init(frame:frame);let c=CGPoint(x:39,y:39),p=UIBezierPath(arcCenter:c,radius:36.5,startAngle:-.pi/2,endAngle:1.5 * .pi,clockwise:true).cgPath
            for l in [ring,lap] {l.path=p;l.frame=CGRect(x:0,y:0,width:78,height:78);l.fillColor=nil;l.lineWidth=5;layer.addSublayer(l)}
            lap.strokeColor=CameraKeys.red.cgColor;lap.lineCap = .round;lap.strokeEnd=0;lap.opacity=0
            disc.bounds=CGRect(x:0,y:0,width:58,height:58);disc.center=c;disc.layer.cornerRadius=29;disc.isUserInteractionEnabled=false;addSubview(disc);sign.contentMode = .center;sign.bounds=disc.bounds;sign.center=c;sign.tintColor=UIColor(white:0.08,alpha:1);addSubview(sign)
            isAccessibilityElement=true;accessibilityTraits = .button
        }
        required init?(coder:NSCoder){nil}
        override func accessibilityActivate()->Bool {touch?("down");DispatchQueue.main.asyncAfter(deadline:.now()+0.06){self.touch?("up")};return true}
        override func point(inside p:CGPoint,with e:UIEvent?)->Bool {bounds.insetBy(dx:-8,dy:-8).contains(p)}
        private func pose(){
            disc.backgroundColor=on ? CameraKeys.red:face=="photo" ? CameraKeys.red:pale ? UIColor(white:0.17,alpha:0.08):.white
            let small=face=="photo" && !on;disc.alpha=small ? 0:1;disc.transform=small ? CGAffineTransform(scaleX:0.5,y:0.5):.identity;sign.alpha=on || face=="photo" ? 0:1
            transform=on ? CGAffineTransform(scaleX:1.1,y:1.1):down ? CGAffineTransform(scaleX:0.92,y:0.92):.identity
        }
        private func soft(_ s:Double,_ bounce:CGFloat){UIView.animate(withDuration:s,delay:0,usingSpringWithDamping:bounce,initialSpringVelocity:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:pose)}
        func set(_ f:String,_ rec:Bool,_ light:Bool,_ calm:Bool){
            if f != face {if f != "photo" {CameraKeys.turn(sign,CameraKeys.image(f=="voice" ? "mic.fill":"checkmark",f=="voice" ? 21:20,.semibold))}}
            guard f != face || rec != on || light != pale else{return};let began=rec && !on,ended = !rec && on;face=f;on=rec;pale=light
            CATransaction.begin();CATransaction.setAnimationDuration(calm ? 0:0.3)
            ring.strokeColor=(on ? CameraKeys.red.withAlphaComponent(0.3):pale ? UIColor(red:0.17,green:0.21,blue:0.27,alpha:1):.white).cgColor
            if began {
                lap.opacity=1;let e=CAKeyframeAnimation(keyPath:"strokeEnd"),s=CAKeyframeAnimation(keyPath:"strokeStart");e.values=[0,1,1];s.values=[0,0,1]
                for a in [e,s] {a.keyTimes=[0,0.5,1];a.calculationMode = .linear};let both=CAAnimationGroup();both.animations=[e,s];both.duration=30;both.repeatCount = .infinity;both.isRemovedOnCompletion=false;lap.add(both,forKey:"run")
            }
            if ended {lap.opacity=0;CATransaction.setCompletionBlock{[weak self] in if let s=self,!s.on {s.lap.removeAnimation(forKey:"run")}}}
            CATransaction.commit();if calm {pose()} else {soft(on ? 0.42:0.36,on ? 0.66:0.8)}
        }
        override func touchesBegan(_ t:Set<UITouch>,with e:UIEvent?){guard !down else{return};down=true;knock.impactOccurred();soft(0.18,1);touch?("down")}
        override func touchesEnded(_ t:Set<UITouch>,with e:UIEvent?){guard down else{return};down=false;soft(0.34,0.6);let at=t.first?.location(in:self) ?? .zero;touch?(on || face=="photo" || face=="voice" || point(inside:at,with:nil) ? "up":"cancel")}
        override func touchesCancelled(_ t:Set<UITouch>,with e:UIEvent?){guard down else{return};down=false;soft(0.3,1);touch?("cancel")}
    }
    // ---- all of it together
    private var plates:[String:Plate]=[:],screen="",on=false,pulled:(Bool,Bool)?
    private let wheel=Wheel(),shutter=Shutter()
    override init(frame:CGRect){
        super.init(frame:frame);alpha=0;isUserInteractionEnabled=false;overrideUserInterfaceStyle = .dark;backgroundColor = .clear
        wheel.alpha=0;shutter.alpha=0;addSubview(wheel);addSubview(shutter);wheel.pick={[weak self] k in self?.say?("mode",k)};shutter.touch={[weak self] k in self?.say?(k,"")}
    }
    required init?(coder:NSCoder){nil}
    private func seen(_ to:Bool,_ s:Double){
        on=to;isUserInteractionEnabled=to;guard pulled==nil else{return}
        UIView.animate(withDuration:s,delay:0,options:[.beginFromCurrentState,.allowUserInteraction,.curveEaseOut],animations:{self.alpha=to ? 1:0})
    }
    func show(_ v:[String:Any]){
        guard v["on"] as? Bool == true else{if on {seen(false,0.16)};return}
        let name=v["screen"] as? String ?? "",calm = !on || alpha<0.05 || UIAccessibility.isReduceMotionEnabled,pale=v["pale"] as? Bool == true,rec=v["rec"] as? Bool == true,blue=Self.colour(v["blue"] as? String ?? "") ?? .systemBlue
        let style:UIUserInterfaceStyle=pale ? .light:.dark;if overrideUserInterfaceStyle != style {if calm {overrideUserInterfaceStyle=style} else {UIView.transition(with:self,duration:0.2,options:[.transitionCrossDissolve,.allowUserInteraction],animations:{self.overrideUserInterfaceStyle=style})}}
        screen=name;let given=v["keys"] as? [[String:Any]] ?? [],tools=given.filter{$0["tool"] as? Bool == true},alone=given.filter{$0["tool"] as? Bool != true}
        var left=Set(plates.keys)
        if !tools.isEmpty,let a=Self.rect(tools.first?["at"]),let z=Self.rect(tools.last?["at"]) {left.remove("tools");lay("tools",tools,a.union(z),blue,calm)}
        for k in alone {
            guard let id=k["id"] as? String,var r=Self.rect(k["at"]) else{continue};left.remove(id)
            let side:CGFloat=id=="retake" || id=="keep491" ? 44:id=="choose" ? r.width:50;r=CGRect(x:r.midX-side/2,y:r.midY-side/2,width:side,height:side)
            lay(id,[k],r,blue,calm);if let p=plates[id] {let hide=rec && (id=="file" || id=="retrycamera");p.isUserInteractionEnabled = !hide;fade(p,hide ? 0:1,calm)}
        }
        for id in left {if let p=plates.removeValue(forKey:id) {p.isUserInteractionEnabled=false;UIView.animate(withDuration:calm ? 0:0.18,delay:0,options:[.beginFromCurrentState],animations:{p.alpha=0;p.transform=CGAffineTransform(scaleX:0.8,y:0.8)}){_ in p.removeFromSuperview()}}}
        if let w=v["wheel"] as? [String:Any],let r=Self.rect(w["at"]) {
            wheel.bounds.size=CGSize(width:min(r.width,260),height:r.height);wheel.center=CGPoint(x:r.midX,y:r.midY);wheel.locked=rec;wheel.set(w["list"] as? [[String:Any]] ?? [],(w["now"] as? NSNumber)?.intValue ?? 0,pale);wheel.isUserInteractionEnabled = !rec;fade(wheel,rec ? 0:1,calm)
        } else {wheel.isUserInteractionEnabled=false;fade(wheel,0,calm)}
        if let s=v["shutter"] as? [String:Any],let r=Self.rect(s["at"]) {
            let go={self.shutter.bounds.size=CGSize(width:78,height:78);self.shutter.center=CGPoint(x:r.midX,y:r.midY)};if calm {go()} else {UIView.animate(withDuration:0.22,delay:0,options:[.beginFromCurrentState,.allowUserInteraction,.curveEaseOut],animations:go)}
            shutter.set(s["face"] as? String ?? "photo",rec,pale,calm);shutter.accessibilityLabel=s["say"] as? String;shutter.isUserInteractionEnabled=true;fade(shutter,1,calm)
        } else {shutter.isUserInteractionEnabled=false;fade(shutter,0,calm)}
        if !on || alpha<1 {seen(true,0.24)}
    }
    private func fade(_ v:UIView,_ to:CGFloat,_ calm:Bool){guard v.alpha != to else{return};if calm {v.alpha=to} else {UIView.animate(withDuration:0.22,delay:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{v.alpha=to})}}
    private func lay(_ id:String,_ keys:[[String:Any]],_ r:CGRect,_ blue:UIColor,_ calm:Bool){
        let fresh=plates[id]==nil,p=plates[id] ?? {let p=Plate();p.alpha=0;insertSubview(p,at:0);plates[id]=p;return p}();p.dress(id,blue)
        let names=keys.compactMap{$0["id"] as? String};var kept:[Key]=[]
        for n in names {
            if let k=p.keys.first(where:{$0.id==n}) {kept.append(k);continue}
            let k=Key(n){[weak self] k in
                if k.id=="retrycamera",!UIAccessibility.isReduceMotionEnabled {let a=CASpringAnimation(keyPath:"transform.rotation.z");a.fromValue=0;a.toValue = -Double.pi;a.damping=15;a.stiffness=150;a.duration=min(0.9,a.settlingDuration);k.sign.layer.add(a,forKey:"turn")}
                self?.say?("tap",k.id)
            }
            k.alpha=fresh ? 1:0;p.addSubview(k);kept.append(k)
        }
        let gone=p.keys.filter{k in !kept.contains{$0===k}};p.keys=kept
        for (k,v) in zip(kept,keys) {
            k.wear(v,blue,overrideUserInterfaceStyle == .light);let a=Self.rect(v["at"]) ?? r,box=keys.count>1 || id=="tools" ? CGRect(x:0,y:a.minY-r.minY,width:r.width,height:a.height):CGRect(origin:.zero,size:r.size)
            if k.alpha==0 {k.frame=box;UIView.animate(withDuration:calm ? 0:0.24,delay:calm ? 0:0.06,options:[.allowUserInteraction],animations:{k.alpha=1})} else {k.frame=box}
        }
        for k in gone {UIView.animate(withDuration:calm ? 0:0.14,animations:{k.alpha=0}){_ in k.removeFromSuperview()}}
        let put={p.bounds=CGRect(origin:.zero,size:r.size);p.center=CGPoint(x:r.midX,y:r.midY)}
        if fresh {put();if calm {p.alpha=1} else {p.transform=CGAffineTransform(scaleX:id=="tools" ? 0.94:0.4,y:id=="tools" ? 0.94:0.4);UIView.animate(withDuration:0.46,delay:id=="choose" ? 0.04:0,usingSpringWithDamping:0.68,initialSpringVelocity:0,options:[.allowUserInteraction],animations:{p.transform = .identity});UIView.animate(withDuration:0.18,delay:0,options:[.allowUserInteraction],animations:{p.alpha=1})}}
        else if p.center != CGPoint(x:r.midX,y:r.midY) || p.bounds.size != r.size {if calm {put()} else {UIView.animate(withDuration:0.34,delay:0,usingSpringWithDamping:0.86,initialSpringVelocity:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:put)}}
    }
    // The page is turned by a finger: the buttons come and go with it.
    func drag(_ v:[String:Any]){
        let phase=v["phase"] as? String ?? "",p=CGFloat((v["p"] as? NSNumber)?.doubleValue ?? 0)
        if phase=="start" {
            let a=(v["from"] as? [String:Any])?["screen"] as? String ?? "",b=(v["to"] as? [String:Any])?["screen"] as? String ?? "",first=on && a==screen && alpha>0.5,second = !first && b=="hmcamera" && screen==b && !plates.isEmpty
            guard first || second else{pulled=nil;return};pulled=(first,second);if second {shutter.set(shutter.face,false,shutter.pale,true)};isUserInteractionEnabled=false
        }
        guard let d=pulled else{return}
        if phase=="end" {
            let done=v["done"] as? Bool == true,ms=((v["ms"] as? NSNumber)?.doubleValue ?? 250)/1000;pulled=nil;let stay=d.0 ? !done:done
            UIView.animate(withDuration:max(0.12,ms*0.7),delay:0,options:[.beginFromCurrentState,.allowUserInteraction,.curveEaseOut],animations:{self.alpha=stay ? 1:0});isUserInteractionEnabled=stay;on=stay;return
        }
        layer.removeAnimation(forKey:"opacity");alpha=d.0 ? max(0,1-p*2):max(0,p*2-1)
    }
    // Only for the look in the simulator.
    func still(_ at:CGFloat)->(UIView,UIView){wheel.paint(at);return (wheel,shutter)}
}
// A breath of the page's own ground over the blur. It knows the theme by itself, whenever that changes.
private final class Ground:UIView {
    override class var layerClass:AnyClass {CAGradientLayer.self}
    override init(frame:CGRect){super.init(frame:frame);isUserInteractionEnabled=false;(layer as! CAGradientLayer).locations=[0,0.35,0.62,0.8,0.92,1];paint()}
    required init?(coder:NSCoder){nil}
    override func traitCollectionDidChange(_ old:UITraitCollection?){super.traitCollectionDidChange(old);if old?.userInterfaceStyle != traitCollection.userInterfaceStyle {paint()}}
    override func didMoveToWindow(){super.didMoveToWindow();paint()}
    private func paint(){
        let ground:UIColor=traitCollection.userInterfaceStyle == .dark ? .black:.white
        CATransaction.begin();CATransaction.setDisableActions(true);(layer as! CAGradientLayer).colors=[0.82,0.78,0.66,0.38,0.12,0].map{ground.withAlphaComponent($0).cgColor};CATransaction.commit()
    }
}
private let nativeTopBar=nativeHasGlass && nativeSystemBars
// The system's header alone: only its buttons take a touch, everything else goes to what is under it.
private final class TopBar:UINavigationBar {
    override func hitTest(_ point:CGPoint,with event:UIEvent?)->UIView? {
        guard let hit=super.hitTest(point,with:event),hit !== self,hit.bounds.width<bounds.width*0.6 else{return nil};return hit
    }
}
private final class SystemBars:NSObject,UITabBarDelegate {
    // The buttons. One item for the whole app: when what is on it changes, the system melts the old icon into the new one, joins and parts the plates.
    let top:UINavigationBar?=nativeTopBar ? TopBar():nil
    private let item=UINavigationItem()
    private var wanted:[String:Any]?,marksL="",marksR="",dressing=false,plain=false
    private weak var guest:NativeChatController?
    private func topMade(_ host:UIView){
        guard let bar=top else{return};let look=UINavigationBarAppearance();look.configureWithTransparentBackground()
        bar.standardAppearance=look;bar.scrollEdgeAppearance=look;bar.compactAppearance=look;bar.compactScrollEdgeAppearance=look
        bar.tintColor = .label;bar.setItems([item],animated:false);bar.alpha=0;bar.isUserInteractionEnabled=false
        bar.translatesAutoresizingMaskIntoConstraints=false;host.addSubview(bar)
        NSLayoutConstraint.activate([bar.leadingAnchor.constraint(equalTo:host.leadingAnchor),bar.trailingAnchor.constraint(equalTo:host.trailingAnchor),bar.topAnchor.constraint(equalTo:host.safeAreaLayoutGuide.topAnchor),bar.heightAnchor.constraint(equalToConstant:44)])
    }
    func wear(_ chat:NativeChatController?){guard top != nil else{return};if guest !== chat {guest=chat};dress(soft:true)}
    func turned(){dress(soft:true)}
    // Several things are told in one go; only the last of them counts.
    private func dress(soft:Bool){
        guard top != nil else{return};if !soft {plain=true};guard !dressing else{return};dressing=true
        DispatchQueue.main.async{[weak self] in guard let self=self else{return};self.dressing=false;let calm=self.plain;self.plain=false;self.put(!calm)}
    }
    private func hit(_ what:String){
        if let c=guest {guard c.view.isUserInteractionEnabled else{return};if what=="left" {c.barBack()} else {c.endHunt()};return}
        guard pull==nil else{return};tap?(what,0)
    }
    private func put(_ soft:Bool){
        guard let bar=top else{return}
        let chat=guest,on=chat != nil || head.isUserInteractionEnabled,move=soft && bar.alpha>0.5 && on && !UIAccessibility.isReduceMotionEnabled
        // In a language that is read from the right the two sides change places.
        let turned=rtl && chat==nil,sideL=turned ? "right":"left",sideR=turned ? "left":"right"
        if on {
            let l=chat==nil ? Key(wanted?[sideL]):nil,r=chat==nil ? Key(wanted?[sideR]):nil,more=chat==nil ? Key(wanted?["more"]):nil,extra=more.map{"+"+$0.mark(tint)} ?? ""
            func second()->[UIBarButtonItem] {
                guard let k=more else{return []};let b=made(k,"more");b.accessibilityLabel=k.say
                #if compiler(>=6.2)
                if #available(iOS 26.0,*) {b.sharesBackground=false}
                #endif
                return [b]
            }
            let nameL=chat.map{$0.barHunts ? "":"back"} ?? l.map{$0.mark(tint)+(turned ? extra:"")} ?? "",nameR=chat.map{$0.barHunts ? "close":"pair\(ObjectIdentifier($0).hashValue)"} ?? r.map{$0.mark(tint)+(turned ? "":extra)} ?? ""
            if nameL != marksL {marksL=nameL;item.setLeftBarButtonItems(nameL.isEmpty ? []:[l.map{made($0,sideL)} ?? sign("chevron.backward","left")]+(turned ? second():[]),animated:move)}
            if nameR != marksR {marksR=nameR;item.setRightBarButtonItems(nameR.isEmpty ? []:[r.map{made($0,sideR)} ?? (chat?.barHunts == true ? sign("xmark","right"):chat?.barPair ?? sign("ellipsis","right"))]+(turned ? []:second()),animated:move)}
            if let c=chat {item.leftBarButtonItem?.accessibilityLabel=c.barWords.0;item.leftBarButtonItem?.isEnabled=true;if c.barHunts {item.rightBarButtonItem?.accessibilityLabel=c.barWords.1}}
            for (k,b) in [(l,item.leftBarButtonItem),(r,item.rightBarButtonItem)] {if let k=k,let b=b {b.accessibilityLabel=k.say;if b.isEnabled==k.off {b.isEnabled = !k.off};if let w=b.customView?.subviews.first as? WordButton {w.accessibilityLabel=k.say;if w.isEnabled==k.off {w.isEnabled = !k.off}};badge(b,k.badge)}}
        }
        if bar.isUserInteractionEnabled != on {bar.isUserInteractionEnabled=on;UIView.animate(withDuration:soft ? 0.25:0,delay:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{bar.alpha=on ? 1:0})}
    }
    private func sign(_ name:String,_ side:String)->UIBarButtonItem {UIBarButtonItem(primaryAction:UIAction(image:Self.picture(name)){[weak self] _ in self?.hit(side)})}
    // The finger may miss a small button a little.
    private final class WordButton:UIButton {override func point(inside p:CGPoint,with e:UIEvent?)->Bool {bounds.insetBy(dx:-8,dy:-5).contains(p)}}
    private func made(_ k:Key,_ side:String)->UIBarButtonItem {
        #if compiler(>=6.2)
        // The sign of a story almost fills its button: the system would make a wide plate of it, here it is even and round as the others.
        if k.story,#available(iOS 26.0,*) {
            var c:UIButton.Configuration = .glass();c.cornerStyle = .capsule;c.contentInsets = .zero;c.image=Self.picture("intouch.story")?.withTintColor(tint,renderingMode:.alwaysOriginal)
            let w=WordButton(configuration:c,primaryAction:UIAction{[weak self] _ in self?.hit(side)}),room=UIView();w.accessibilityLabel=k.say;w.translatesAutoresizingMaskIntoConstraints=false;room.addSubview(w)
            NSLayoutConstraint.activate([w.heightAnchor.constraint(equalToConstant:44),w.widthAnchor.constraint(equalToConstant:44),w.centerYAnchor.constraint(equalTo:room.centerYAnchor),w.leadingAnchor.constraint(equalTo:room.leadingAnchor),w.trailingAnchor.constraint(equalTo:room.trailingAnchor),room.heightAnchor.constraint(equalToConstant:44)])
            let b=UIBarButtonItem(customView:room);b.hidesSharedBackground=true;return b
        }
        #endif
        if let s=k.sign {
            let b=sign(s=="chevron.backward" && rtl ? "chevron.right":s,side)
            #if compiler(>=6.2)
            if k.done,#available(iOS 26.0,*) {b.tintColor=tint;b.style = .prominent}
            if k.red {b.tintColor = .systemRed} else if k.story {b.tintColor=tint}
            #endif
            return b
        }
        #if compiler(>=6.2)
        if #available(iOS 26.0,*) {
            var c:UIButton.Configuration=k.done ? .prominentGlass():.glass();c.cornerStyle = .capsule;c.contentInsets=NSDirectionalEdgeInsets(top:0,leading:3,bottom:0,trailing:3);c.titleLineBreakMode = .byTruncatingTail
            c.attributedTitle=AttributedString(k.text,attributes:AttributeContainer([.font:Self.wordFont(k.text,k.done)]))
            if k.done {c.baseBackgroundColor=tint;c.baseForegroundColor = .white;c.attributedTitle?.foregroundColor = .white} else {c.baseForegroundColor=k.red ? .systemRed:.label}
            let w=WordButton(configuration:c,primaryAction:UIAction{[weak self] _ in self?.hit(side)}),room=UIView();w.translatesAutoresizingMaskIntoConstraints=false;room.addSubview(w)
            NSLayoutConstraint.activate([w.heightAnchor.constraint(equalToConstant:Self.wordSize.height),w.widthAnchor.constraint(equalToConstant:Self.wordSize.width),w.centerYAnchor.constraint(equalTo:room.centerYAnchor),w.leadingAnchor.constraint(equalTo:room.leadingAnchor),w.trailingAnchor.constraint(equalTo:room.trailingAnchor),room.heightAnchor.constraint(equalToConstant:44)])
            let b=UIBarButtonItem(customView:room);b.hidesSharedBackground=true;return b
        }
        #endif
        let b=UIBarButtonItem(primaryAction:UIAction(title:k.text){[weak self] _ in self?.hit(side)})
        for s in [UIControl.State.normal,.highlighted] {b.setTitleTextAttributes([.font:UIFont.systemFont(ofSize:18,weight:.regular)],for:s)}
        if k.red {b.tintColor = .systemRed}
        if k.done {
            b.tintColor=tint;for s in [UIControl.State.normal,.highlighted] {b.setTitleTextAttributes([.foregroundColor:UIColor.white,.font:UIFont.systemFont(ofSize:18,weight:.semibold)],for:s)}
            #if compiler(>=6.2)
            if #available(iOS 26.0,*) {b.style = .prominent}
            #endif
        }
        return b
    }
    private func badge(_ b:UIBarButtonItem,_ n:String){
        #if compiler(>=6.2)
        if #available(iOS 26.0,*) {if n.isEmpty {if b.badge != nil {b.badge=nil}} else {var m=UIBarButtonItem.Badge.string(n);m.backgroundColor=tint;m.foregroundColor = .white;b.badge=m}}
        #endif
    }
    var tap:((String,Int)->Void)?
    private weak var web:WKWebView?
    let box=LetThrough(),tabs=UITabBar()
    private let tools=UIToolbar();private var toolKey="",toolKeys:[UIBarButtonItem]=[]
    private let head=LetThrough(),veil=UIVisualEffectView(effect:UIBlurEffect(style:.systemUltraThinMaterial)),fade=CAGradientLayer(),shade=Ground(),still=LetThrough(),plates=Row()
    private var screen="",depth = -1,navKey="",tabKey="",now=Sheet(),tint=UIColor.systemBlue,rtl=false
    private var shape:NSKeyValueObservation?
    private final class Row:LetThrough {var laid:(()->Void)?;override func layoutSubviews(){super.layoutSubviews();laid?()}}
    init(web:WKWebView,host:UIView){
        self.web=web;super.init()
        tabs.translatesAutoresizingMaskIntoConstraints=false;host.addSubview(tabs);tools.translatesAutoresizingMaskIntoConstraints=false;tools.alpha=0;tools.isUserInteractionEnabled=false;host.addSubview(tools);box.frame=host.bounds;box.autoresizingMask=[.flexibleWidth,.flexibleHeight];host.addSubview(box);head.translatesAutoresizingMaskIntoConstraints=false;box.addSubview(head)
        for v in [head,tabs] as [UIView] {v.alpha=0;v.isUserInteractionEnabled=false}
        for v in [still,veil,shade,plates] as [UIView] {v.translatesAutoresizingMaskIntoConstraints=false;head.addSubview(v)}
        plates.addSubview(now);now.left.go={[weak self] in self?.tap?("left",0)};now.right.go={[weak self] in self?.tap?("right",0)};now.more.go={[weak self] in self?.tap?("more",0)};now.pick.go={[weak self] i in self?.tap?("seg",i)};now.words.opened={[weak web] in web?.evaluateJavaScript("window.tale495&&tale495.unroll();0",completionHandler:nil)}
        // The system draws its blur around what stands in the bar. The real words and buttons come and go, so it is given words that are always there and are never seen.
        still.isUserInteractionEnabled=false;still.accessibilityElementsHidden=true
        for i in 0..<3 {let l=UILabel();l.text="InTouch InTouch";l.font = .systemFont(ofSize:17,weight:.semibold);l.textColor = .clear;l.textAlignment = .center;l.translatesAutoresizingMaskIntoConstraints=false;still.addSubview(l);words.append(l)
            NSLayoutConstraint.activate([l.widthAnchor.constraint(equalTo:still.widthAnchor,multiplier:1/3),l.heightAnchor.constraint(equalToConstant:44),l.bottomAnchor.constraint(equalTo:still.bottomAnchor),i==0 ? l.leadingAnchor.constraint(equalTo:still.leadingAnchor):l.leadingAnchor.constraint(equalTo:words[i-1].trailingAnchor)])}
        plates.laid={[weak self] in guard let self=self else{return};self.now.bounds=CGRect(x:0,y:0,width:self.plates.bounds.width,height:44);self.now.center=CGPoint(x:self.plates.bounds.midX,y:22)}
        // The blur ends in nothing: no line where it stops.
        let mask=UIView();fade.colors=[1,1,0.72,0.3,0.07,0].map{UIColor(white:0,alpha:$0).cgColor};fade.locations=[0,0.64,0.76,0.87,0.95,1];mask.layer.addSublayer(fade);veil.mask=mask;veil.isUserInteractionEnabled=false
        shape=veil.observe(\.bounds,options:[.new]){[weak self,weak mask] v,_ in CATransaction.begin();CATransaction.setDisableActions(true);mask?.frame=v.bounds;self?.fade.frame=v.bounds;CATransaction.commit();self?.bare()}
        tabs.delegate=self;topMade(host)
        NSLayoutConstraint.activate([
            head.leadingAnchor.constraint(equalTo:host.leadingAnchor),head.trailingAnchor.constraint(equalTo:host.trailingAnchor),head.topAnchor.constraint(equalTo:host.topAnchor),head.bottomAnchor.constraint(equalTo:plates.bottomAnchor),
            still.leadingAnchor.constraint(equalTo:head.leadingAnchor),still.trailingAnchor.constraint(equalTo:head.trailingAnchor),still.topAnchor.constraint(equalTo:head.topAnchor),still.bottomAnchor.constraint(equalTo:head.bottomAnchor),
            plates.leadingAnchor.constraint(equalTo:head.leadingAnchor),plates.trailingAnchor.constraint(equalTo:head.trailingAnchor),plates.topAnchor.constraint(equalTo:host.safeAreaLayoutGuide.topAnchor),plates.heightAnchor.constraint(equalToConstant:44),
            veil.leadingAnchor.constraint(equalTo:head.leadingAnchor),veil.trailingAnchor.constraint(equalTo:head.trailingAnchor),veil.topAnchor.constraint(equalTo:head.topAnchor),veil.bottomAnchor.constraint(equalTo:head.bottomAnchor,constant:26),
            shade.leadingAnchor.constraint(equalTo:veil.leadingAnchor),shade.trailingAnchor.constraint(equalTo:veil.trailingAnchor),shade.topAnchor.constraint(equalTo:veil.topAnchor),shade.bottomAnchor.constraint(equalTo:veil.bottomAnchor),
            tabs.leadingAnchor.constraint(equalTo:host.leadingAnchor),tabs.trailingAnchor.constraint(equalTo:host.trailingAnchor),tabs.topAnchor.constraint(equalTo:host.safeAreaLayoutGuide.bottomAnchor,constant:-49),tabs.bottomAnchor.constraint(equalTo:host.bottomAnchor),
            tools.leadingAnchor.constraint(equalTo:host.leadingAnchor),tools.trailingAnchor.constraint(equalTo:host.trailingAnchor),tools.bottomAnchor.constraint(equalTo:host.safeAreaLayoutGuide.bottomAnchor,constant:nativeHasGlass ? 4:0),tools.heightAnchor.constraint(equalToConstant:nativeHasGlass ? 48:44)
        ]);soften()
    }
    private func said(_ v:Any?)->String {guard let v=v as? [String:Any],let data=try? JSONSerialization.data(withJSONObject:v,options:.sortedKeys) else{return ""};return String(data:data,encoding:.utf8) ?? ""}
    // The title stands exactly in the middle, whatever the buttons are. The old words leave and the new ones come, by themselves or under the finger.
    private final class SoftTitle:UIView {
        private final class Word:UILabel {var room=(left:CGFloat(0),right:CGFloat(0)),big=false}
        private var word:Word?,coming:Word?,over:(from:(left:CGFloat,right:CGFloat),to:(left:CGFloat,right:CGFloat))?
        private func make(_ text:String,_ room:(left:CGFloat,right:CGFloat),_ big:Bool)->Word {
            let w=Word();w.text=text;w.room=room;w.big=big;w.font = .systemFont(ofSize:big ? 36:17,weight:big ? .bold:.semibold);if big {w.adjustsFontSizeToFitWidth=true;w.minimumScaleFactor=0.55};w.textColor = .label;w.textAlignment = .center;w.lineBreakMode = .byTruncatingTail;w.accessibilityTraits = .header;addSubview(w);put(w);return w
        }
        // The name of the chats is large and stands at the edge while the list is at its top.
        private func put(_ w:Word){
            w.transform = .identity
            if w.big {let s=w.intrinsicContentSize,wide=min(ceil(s.width),max(60,bounds.width-28-max(w.room.left,w.room.right)));w.bounds=CGRect(x:0,y:0,width:wide,height:ceil(s.height));w.center=CGPoint(x:mirror ? bounds.width-18-wide/2:18+wide/2,y:bounds.midY-1);return}
            let s=w.intrinsicContentSize,free=max(60,bounds.width-w.room.left-w.room.right),wide=min(ceil(s.width),free),x=min(max(bounds.midX,w.room.left+wide/2),bounds.width-w.room.right-wide/2);w.bounds=CGRect(x:0,y:0,width:wide,height:ceil(s.height));w.center=CGPoint(x:x,y:bounds.midY)}
        var mirror=false
        override func layoutSubviews(){super.layoutSubviews();for w in [word,coming] {if let w=w {put(w)}};if coming != nil {pose(at)} else {lean()}}
        // The heap of faces of those who have told something, to the left of the title; after it when the title is large.
        private let heap=UIImageView();private var heapKey="",heapNext="",heapWide:CGFloat=0,heapNextWide:CGFloat=0;var opened:(()->Void)?
        private func side(_ w:Word?)->CGFloat {
            guard let w=w else{return bounds.midX-7-heapWide/2};let x=w.center.x,h=w.bounds.width/2
            return w.big ? (mirror ? x-h-11-heapWide/2:x+h+11+heapWide/2):x-h-7-heapWide/2
        }
        private func lean(_ p:CGFloat=0){var x=side(word);if let c=coming,c.text==word?.text {x+=(side(c)-x)*p};heap.bounds=CGRect(x:0,y:0,width:heapWide,height:28);heap.center=CGPoint(x:x,y:bounds.midY)}
        override func point(inside p:CGPoint,with e:UIEvent?)->Bool {!heapKey.isEmpty && heap.alpha>0.5 && heap.frame.insetBy(dx:-8,dy:-8).contains(p)}
        @objc private func pressed(){opened?()}
        private func take(){
            guard heapNext != heapKey else{return};let fresh=heapKey.isEmpty;heapKey=heapNext;heapWide=heapNextWide
            if heap.superview==nil {heap.contentMode = .scaleAspectFit;insertSubview(heap,at:0);addGestureRecognizer(UITapGestureRecognizer(target:self,action:#selector(pressed)))}
            var v:UIImage?;if let i=heapKey.firstIndex(of:","),let d=Data(base64Encoded:String(heapKey[heapKey.index(after:i)...])) {v=UIImage(data:d,scale:3)}
            let now={self.heap.image=v;self.lean()};if heapKey.isEmpty || UIAccessibility.isReduceMotionEnabled {now();heap.alpha=1} else if fresh {now();heap.alpha=0;UIView.animate(withDuration:0.22,delay:0,options:[.allowUserInteraction]){self.heap.alpha=1}} else {UIView.transition(with:heap,duration:0.22,options:[.transitionCrossDissolve,.allowUserInteraction],animations:now)}
        }
        func pile(_ v:Any?,now:Bool){let h=v as? [String:Any];heapNext=h?["src"] as? String ?? "";heapNextWide=CGFloat((h?["w"] as? NSNumber)?.doubleValue ?? 0);if now {take();lean()}}
        private func pileAt(_ p:CGFloat){if heapNext != heapKey,!heapKey.isEmpty {heap.alpha=max(0,1-p/0.5)}}
        private func pileEnd(_ done:Bool){if done {take()} else {heapNext=heapKey;heapNextWide=heapWide;heap.alpha=1};lean()}
        private var at:CGFloat=0
        private func pose(_ p:CGFloat){
            at=p;word?.alpha=max(0,1-p/0.6);coming?.alpha=max(0,(p-0.4)/0.6)
            // The same words in another size: they go over from the one place to the other and grow or shrink on the way.
            guard let a=word,let b=coming,a.text==b.text else{return}
            let k=a.bounds.height/max(1,b.bounds.height),size=k+(1-k)*p,x=a.center.x+(b.center.x-a.center.x)*p,y=a.center.y+(b.center.y-a.center.y)*p
            for (w,c,s) in [(a,a.center,size/k),(b,b.center,size)] {w.transform=CGAffineTransform(translationX:x-c.x,y:y-c.y).scaledBy(x:s,y:s)}
            a.alpha=max(0,min(1,(0.62-p)/0.24));b.alpha=max(0,min(1,(p-0.38)/0.24));lean(p)
        }
        func say(_ text:String,_ room:(left:CGFloat,right:CGFloat),_ big:Bool){drop();if let w=word,w.text==text,w.big==big {w.room=room;put(w);return};word?.removeFromSuperview();word=make(text,room,big)}
        func begin(_ text:String,_ room:(left:CGFloat,right:CGFloat),_ big:Bool){drop();if word?.text != text || word?.big != big {coming=make(text,room,big)} else if let w=word {over=(w.room,room)};move(0)}
        func move(_ p:CGFloat){pileAt(p);if coming != nil {pose(p)} else if let o=over,let w=word {w.room=(o.from.left+(o.to.left-o.from.left)*p,o.from.right+(o.to.right-o.from.right)*p);put(w)}}
        func finish(_ done:Bool){if done,let o=over {word?.room=o.to;if let w=word {put(w)};over=nil};if done,let c=coming {word?.removeFromSuperview();word=c;coming=nil};drop();pileEnd(done)}
        private func drop(){if let o=over {over=nil;if let w=word {w.room=o.from;put(w)}};coming?.removeFromSuperview();coming=nil;at=0;word?.alpha=1;word?.transform = .identity}
    }
    // What a button of the header says. All buttons with words are of one size; the page sends a long word already shortened.
    private static let wordSize=CGSize(width:84,height:44)
    // One size for all; only a word that would not fit is a little smaller.
    static func wordFont(_ t:String,_ bold:Bool)->UIFont {
        var n:CGFloat=18;while n>13,(t as NSString).size(withAttributes:[.font:UIFont.systemFont(ofSize:n,weight:bold ? .semibold:.medium)]).width>wordSize.width-9 {n -= 0.5}
        return .systemFont(ofSize:n,weight:bold ? .semibold:.medium)
    }
    private struct Key:Equatable {
        var text="",sign:String?,badge="",done=false,off=false,red=false,say=""
        init?(_ v:Any?){guard let v=v as? [String:Any] else{return nil};text=v["text"] as? String ?? "";sign=SystemBars.sign(v);badge=v["badge"] as? String ?? "";done=v["done"] as? Bool == true;off=v["off"] as? Bool == true;red=(v["act"] as? String ?? "").hasPrefix("drop");say=v["say"] as? String ?? ""}
        func mark(_ tint:UIColor)->String {sign=="chevron.backward" ? "back":"\(sign ?? "")|\(text)|\(done || story ? "\(tint)":"")|\(red)"}
        // The button of a new story has the colour of the theme.
        var story:Bool {sign=="intouch.story"}
        var width:CGFloat {sign != nil ? 44:SystemBars.wordSize.width}
    }
    private static func sign(_ v:[String:Any])->String? {v["back"] as? Bool == true ? "chevron.backward":["compose":"square.and.pencil","add":"person.badge.plus","applywall":"checkmark","dropwall460":"trash","activity":"bell","story495":"intouch.story"][v["act"] as? String ?? ""]}
    // A line almost at the edge of the button, its right half in dashes, the last of them short, the outline of a person inside and a plus in its lower right part: a new story. The rest are the signs of the system.
    static func picture(_ name:String,_ how:UIImage.Configuration?=nil)->UIImage? {
        guard name=="intouch.story" else{return UIImage(systemName:name,withConfiguration:how)}
        return UIGraphicsImageRenderer(size:CGSize(width:40,height:40)).image{c in
            let g=c.cgContext,turn={(a:CGFloat)->CGFloat in (a-90) * .pi/180};UIColor.black.set();g.setLineWidth(1.8);g.setLineCap(.round)
            for (from,to) in [(182,360),(16,30),(44,58),(72,86),(100,113),(162,166.6)] as [(CGFloat,CGFloat)] {g.addArc(center:CGPoint(x:20,y:20),radius:17.6,startAngle:turn(from),endAngle:turn(to),clockwise:false);g.strokePath()}
            g.setLineJoin(.round);g.strokeEllipse(in:CGRect(x:15.1,y:11,width:7.8,height:7.8))
            g.move(to:CGPoint(x:19,y:21.9));g.addCurve(to:CGPoint(x:26.2,y:26.6),control1:CGPoint(x:23.3,y:21.9),control2:CGPoint(x:26.2,y:24));g.addCurve(to:CGPoint(x:24.9,y:27.8),control1:CGPoint(x:26.2,y:27.4),control2:CGPoint(x:25.7,y:27.8));g.addLine(to:CGPoint(x:13.1,y:27.8));g.addCurve(to:CGPoint(x:11.8,y:26.6),control1:CGPoint(x:12.3,y:27.8),control2:CGPoint(x:11.8,y:27.4));g.addCurve(to:CGPoint(x:19,y:21.9),control1:CGPoint(x:11.8,y:24),control2:CGPoint(x:14.7,y:21.9));g.closePath();g.strokePath()
            g.setLineWidth(2.1);g.move(to:CGPoint(x:32.45,y:28.75));g.addLine(to:CGPoint(x:32.45,y:36.15));g.move(to:CGPoint(x:28.75,y:32.45));g.addLine(to:CGPoint(x:36.15,y:32.45));g.strokePath()
        }.withRenderingMode(.alwaysTemplate)
    }
    // One place for a button: its glass always stays, only what is written on it changes. Nothing on it grows or shrinks.
    private final class Slot:UIControl {
        private let glass=UIVisualEffectView()
        private var a:Key?,b:Key?,at:CGFloat=0,lit:Bool?,faces:[UIView?]=[nil,nil],marks:[UIView?]=[nil,nil],tone=UIColor.systemBlue
        var right=false,inset:CGFloat=16,go:(()->Void)?
        init(){
            super.init(frame:.zero);glass.isUserInteractionEnabled=false;addSubview(glass);isAccessibilityElement=true;accessibilityTraits = .button
            addAction(UIAction{[weak self] _ in self?.go?()},for:.touchUpInside);plate(false)
        }
        required init?(coder:NSCoder){nil}
        override var isHighlighted:Bool {didSet{guard isHighlighted != oldValue else{return};UIView.animate(withDuration:isHighlighted ? 0.08:0.3,delay:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{self.glass.contentView.alpha=self.isHighlighted ? 0.4:1})}}
        private func plate(_ on:Bool){guard on != lit else{return};lit=on;if !nativeLiquid(glass,radius:22,tint:on ? tone:nil) {glass.effect=nil}}
        private func face(_ k:Key?)->UIView? {
            guard let k=k else{return nil};let v:UIView,ink:UIColor=k.red ? .systemRed:k.story ? tone:nativeHasGlass ? (k.done ? .white:.label):tone
            if let sign=k.sign {let i=UIImageView(image:SystemBars.picture(sign,UIImage.SymbolConfiguration(textStyle:.body,scale:.large).applying(UIImage.SymbolConfiguration(weight:.semibold))));i.contentMode = .center;i.tintColor=ink;v=i}
            else {let l=UILabel();l.text=k.text;l.font=SystemBars.wordFont(k.text,k.done);l.textColor=ink;l.textAlignment = .center;v=l}
            v.bounds=CGRect(x:0,y:0,width:k.width,height:44);glass.contentView.addSubview(v);return v
        }
        private func mark(_ k:Key?)->UIView? {
            guard let n=k?.badge,!n.isEmpty else{return nil}
            let l=UILabel();l.text=n;l.font = .systemFont(ofSize:12,weight:.semibold);l.textColor = .white;l.textAlignment = .center;l.backgroundColor=tone;l.layer.cornerRadius=9;l.clipsToBounds=true;l.bounds=CGRect(x:0,y:0,width:max(18,ceil(l.intrinsicContentSize.width)+9),height:18);addSubview(l);return l
        }
        private func drop(_ i:Int){faces[i]?.removeFromSuperview();marks[i]?.removeFromSuperview();faces[i]=nil;marks[i]=nil}
        func set(_ k:Key?,_ tint:UIColor){
            let other=tint != tone;tone=tint;drop(1);if other || k != a {drop(0);a=k;faces[0]=face(k);marks[0]=mark(k)};b=a;if other {lit=nil}
            accessibilityLabel=k?.say;isEnabled=k != nil && k?.off==false;isAccessibilityElement=k != nil;pose(0)
        }
        func aim(_ k:Key?){drop(1);b=k;if k != a {faces[1]=face(k);marks[1]=mark(k)};pose(0)}
        func land(_ done:Bool){
            if done,b != a {drop(0);faces[0]=faces[1];marks[0]=marks[1];faces[1]=nil;marks[1]=nil;a=b} else {drop(1);b=a}
            accessibilityLabel=a?.say;isEnabled=a != nil && a?.off==false;isAccessibilityElement=a != nil;pose(0)
        }
        func pose(_ p:CGFloat){
            at=p;let span=superview?.bounds.width ?? 0,same=a==b,k=same ? 0:p,wa=(a ?? b)?.width ?? 44,wb=(b ?? a)?.width ?? 44,w=wa+(wb-wa)*k
            frame=CGRect(x:right ? span-inset-w:inset,y:0,width:w,height:44);glass.frame=bounds
            plate(((k<0.5 ? a:b) ?? a ?? b)?.done==true);glass.alpha=a==nil ? (same ? 0:k):b==nil ? 1-k:1
            for i in 0...1 {let mine=i==0 ? 1-k:k,on=max(0,min(1,(mine-0.5)/0.5)),key=i==0 ? a:b
                if let f=faces[i] {let half=(key?.width ?? w)/2;f.center=CGPoint(x:right ? w-half:half,y:22);f.alpha=on*(key?.off==true ? 0.4:1)}
                if let m=marks[i] {m.center=CGPoint(x:w-6,y:6);m.alpha=on}}
        }
        func fit(){pose(at)}
    }
    // The head of the feed is a switch of the system: the feed or what is kept. It goes up and away while one reads on.
    private final class Pick:LetThrough {
        private let row=UISegmentedControl();private var a:[String:Any]?,b:[String:Any]?,moving=false;var go:((Int)->Void)?
        init(){super.init(frame:.zero);row.apportionsSegmentWidthsByContent=false;for s in [UIControl.State.normal,.selected] {row.setTitleTextAttributes([.font:UIFont.systemFont(ofSize:15,weight:s == .selected ? .semibold:.medium)],for:s)};row.addAction(UIAction{[weak self] _ in guard let self=self else{return};self.a?["at"]=NSNumber(value:self.row.selectedSegmentIndex);self.go?(self.row.selectedSegmentIndex)},for:.valueChanged);addSubview(row);show(0,0)}
        required init?(coder:NSCoder){nil}
        private func seen(_ v:[String:Any]?)->CGFloat {v==nil ? 0:v?["gone"] as? Bool == true ? 0:1}
        private func fill(_ v:[String:Any]?){
            guard let v=v,let names=v["items"] as? [String] else{return};let at=(v["at"] as? NSNumber)?.intValue ?? 0
            if row.numberOfSegments != names.count || names.indices.contains(where:{row.titleForSegment(at:$0) != names[$0]}) {row.removeAllSegments();for (i,n) in names.enumerated() {row.insertSegment(withTitle:n,at:i,animated:false)}}
            if row.selectedSegmentIndex != at {row.selectedSegmentIndex=at}
        }
        // Over another page it only melts; on its own page it goes up.
        private func show(_ on:CGFloat,_ up:CGFloat){row.transform=CGAffineTransform(translationX:0,y:-46*up);row.alpha=on;isUserInteractionEnabled=on>0.9}
        func set(_ v:[String:Any]?){moving=false;a=v;b=v;fill(v);show(seen(v),1-seen(v))}
        func aim(_ v:[String:Any]?){
            b=v;moving=true;fill(v)
            if a != nil,v != nil {let on=seen(v);moving=false;a=v;UIView.animate(withDuration:UIAccessibility.isReduceMotionEnabled ? 0:0.34,delay:0,usingSpringWithDamping:0.95,initialSpringVelocity:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{self.show(on,1-on)})} else {pose(0)}
        }
        func pose(_ p:CGFloat){guard moving else{return};let x=seen(a),y=seen(b);show(max(0,min(1,p<0.5 ? x*(1-p/0.45):y*(p-0.55)/0.45)),0)}
        func land(_ done:Bool){guard moving else{return};set(done ? b:a)}
        func fit(){let w=min(264,max(120,bounds.width-136));row.bounds=CGRect(x:0,y:0,width:w,height:nativeHasGlass ? 38:32);row.center=CGPoint(x:bounds.midX,y:bounds.midY)}
        override func layoutSubviews(){super.layoutSubviews();fit()}
    }
    // A whole header: its two buttons and its words. Between the sections it goes away together with the page and the next one comes with the next page.
    private final class Sheet:LetThrough {
        let left=Slot(),right=Slot(),more=Slot(),words=SoftTitle(),pick=Pick()
        init(){super.init(frame:CGRect(x:0,y:0,width:390,height:44));right.right=true;more.right=true;more.inset=68;for v in [words,pick,left,right,more] as [UIView] {addSubview(v)};if nativeTopBar {left.isHidden=true;right.isHidden=true;more.isHidden=true}}
        required init?(coder:NSCoder){nil}
        override func layoutSubviews(){super.layoutSubviews();words.frame=bounds;pick.frame=bounds;left.fit();right.fit();more.fit()}
        private func room(_ v:[String:Any])->(left:CGFloat,right:CGFloat) {func side(_ k:String)->CGFloat {16+(Key(v[k]).map{$0.width+10} ?? 0)};let l=side("left"),r=side("right")+(v["more"] is [String:Any] ? 52:0),faces=((v["heap"] as? [String:Any])?["w"] as? NSNumber).map{CGFloat($0.doubleValue)+7} ?? 0;more.inset=side("right")-2;return left.right ? (r+faces,l):(l+faces,r)}
        func turn(_ rtl:Bool){words.mirror=rtl;words.setNeedsLayout();left.right=rtl;right.right = !rtl;more.right = !rtl;left.fit();right.fit();more.fit()}
        func set(_ v:[String:Any],_ tint:UIColor){left.set(Key(v["left"]),tint);right.set(Key(v["right"]),tint);more.set(Key(v["more"]),tint);words.say(v["title"] as? String ?? "",room(v),v["big"] as? Bool == true);words.pile(v["heap"],now:true);pick.set(v["seg"] as? [String:Any])}
        func aim(_ v:[String:Any]){left.aim(Key(v["left"]));right.aim(Key(v["right"]));more.aim(Key(v["more"]));words.begin(v["title"] as? String ?? "",room(v),v["big"] as? Bool == true);words.pile(v["heap"],now:false);pick.aim(v["seg"] as? [String:Any])}
        func pose(_ p:CGFloat){left.pose(p);right.pose(p);more.pose(p);words.move(p);pick.pose(p)}
        func land(_ done:Bool){left.land(done);right.land(done);more.land(done);words.finish(done);pick.land(done)}
    }
    private struct Drag {var from:[String:Any],to:[String:Any],row:Bool,underA:CGFloat,underB:CGFloat,tabsA:CGFloat,tabsB:CGFloat,ending=false,past=false,headA:CGFloat=1,headB:CGFloat=1}
    private var pull:Drag?,later:[String:Any]?
    private var starting=false,beyond=false
    private func point(_ d:Drag,_ p:CGFloat){
        guard top != nil else{return};if d.row {if p>0.55 {beyond=true} else if p<0.45 {beyond=false}} else {beyond=false}
        guard let nav=(beyond ? d.to:d.from)["nav"] as? [String:Any],said(nav) != said(wanted) else{return};wanted=nav;dress(soft:true)
    }
    private func pose(_ p:CGFloat){
        guard let d=pull else{return};if !starting,!d.ending {point(d,p)};now.pose(p);haze(d.underA+(d.underB-d.underA)*p)
        if d.row,!d.ending,(p>0.4) != d.past {pull?.past=p>0.4;light(p>0.4 ? d.to:d.from)}
        if d.headA != d.headB {bared(d.headA+(d.headB-d.headA)*p,nil)}
        if d.tabsA != d.tabsB {let on=d.tabsA+(d.tabsB-d.tabsA)*p;tabs.alpha=on;tabs.transform=CGAffineTransform(translationX:0,y:70*(1-on))}
    }
    private func bared(_ a:CGFloat,_ live:Bool?){
        for v in [head,top] as [UIView?] {guard let v=v else{continue};v.layer.removeAnimation(forKey:"opacity");v.alpha=a;if let on=live {v.isUserInteractionEnabled=on}}
    }
    // The section is lit as soon as it is clear where the page goes, not when it has come there.
    private func light(_ v:[String:Any]){
        guard let at=(v["at"] as? NSNumber)?.intValue,let items=tabs.items,items.indices.contains(at),tabs.selectedItem !== items[at] else{return}
        UIView.animate(withDuration:0.28,delay:0,usingSpringWithDamping:0.9,initialSpringVelocity:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{self.tabs.selectedItem=items[at];self.tabs.layoutIfNeeded()})
    }
    // The page is being turned by a finger: the header is as far as the finger is, and stays the old one when the page goes back.
    func drag(_ v:[String:Any]){
        let phase=v["phase"] as? String ?? "",p=CGFloat((v["p"] as? NSNumber)?.doubleValue ?? 0)
        if phase=="start" {
            settle(false);endBlend();guard let from=v["from"] as? [String:Any],let to=v["to"] as? [String:Any] else{return}
            let a=from["nav"] as? [String:Any],b=to["nav"] as? [String:Any]
            guard let first=a ?? b,a == nil || head.alpha>0.5 else{return}
            if said(first) != navKey {now.set(first,tint);navKey=said(first)}
            if a == nil {wanted=first;head.transform = .identity;bared(0,true);dress(soft:false)}
            let row=from["tabs"] as? Bool == true && to["tabs"] as? Bool == true,i=(from["at"] as? NSNumber)?.intValue ?? -1,j=(to["at"] as? NSNumber)?.intValue ?? -1
            let here=veil.alpha,there=CGFloat((to["under"] as? NSNumber)?.doubleValue ?? Double(here));if a != nil,let b=b {now.aim(b)}
            pull=Drag(from:from,to:to,row:row && i>=0 && j>=0 && i != j,underA:here,underB:there,tabsA:from["tabs"] as? Bool == true ? 1:0,tabsB:to["tabs"] as? Bool == true ? 1:0,headA:a==nil ? 0:1,headB:b==nil ? 0:1)
            plates.isUserInteractionEnabled=false;starting=true;pose(p);starting=false;return
        }
        guard pull != nil else{return}
        if phase=="end" {
            let done=v["done"] as? Bool == true,ms=(v["ms"] as? NSNumber)?.doubleValue ?? 0;pull?.ending=true
            if let d=pull,d.row {light(done ? d.to:d.from)}
            // Let go: it is clear now where one is going.
            if top != nil,let d=pull,let nav=(done ? d.to:d.from)["nav"] as? [String:Any] {wanted=nav;dress(soft:true)}
            if ms<20 || UIAccessibility.isReduceMotionEnabled {settle(done);return}
            glide(v["curve"] as? [Double] ?? [],ms,done)
        } else if pull?.ending==false {pose(p)}
    }
    // The rest of the way is the page's own: the same places at the same times.
    private final class Beat:NSObject {let go:(CADisplayLink)->Void;init(_ go:@escaping(CADisplayLink)->Void){self.go=go};@objc func beat(_ l:CADisplayLink){go(l)}}
    private var gliding:CADisplayLink?
    private func glide(_ curve:[Double],_ ms:Double,_ done:Bool){
        gliding?.invalidate();let end=done ? 1.0:0.0,way=curve.count>1 ? curve:(0...12).map{i in let t=Double(i)/12;return end==1 ? 1-pow(1-t,3):pow(1-t,3)};var from=0.0
        let link=CADisplayLink(target:Beat{[weak self] l in
            guard let self=self,self.pull != nil else{l.invalidate();return}
            if from==0 {from=l.timestamp}
            let t=(l.targetTimestamp-from)/(ms/1000)*Double(way.count-1);if t>=Double(way.count-1) {self.pose(CGFloat(end));self.settle(done);return}
            let i=max(0,Int(t));self.pose(CGFloat(way[i]+(way[i+1]-way[i])*(t-Double(i))))
        },selector:#selector(Beat.beat(_:)))
        if #available(iOS 15,*) {link.preferredFrameRateRange=CAFrameRateRange(minimum:80,maximum:120,preferred:120)}
        gliding=link;link.add(to:.main,forMode:.common)
    }
    private func settle(_ done:Bool){
        gliding?.invalidate();gliding=nil
        guard let d=pull else{return};pull=nil;let end=done ? d.to:d.from
        now.land(done);haze(done ? d.underB:d.underA)
        plates.isUserInteractionEnabled=true
        if d.headA != d.headB {let on=done ? d.headB:d.headA;bared(on,on>0);if done {screen=end["screen"] as? String ?? "";depth=0}}
        if done,let bar=end["nav"] as? [String:Any] {navKey=said(bar);wanted=bar;dress(soft:true);screen=end["screen"] as? String ?? "";depth=(end["depth"] as? NSNumber)?.intValue ?? 0}
        let on=done ? d.tabsB:d.tabsA;tabs.alpha=on;tabs.transform=on>0 ? .identity:CGAffineTransform(translationX:0,y:70);tabs.isUserInteractionEnabled=on>0
        if done,let at=(end["at"] as? NSNumber)?.intValue,let items=tabs.items,items.indices.contains(at) {tabs.selectedItem=items[at]}
        if let next=later {later=nil;show(next,still:true)}
    }
    // Without a finger the same change goes by itself.
    private var blending:CADisplayLink?
    private func endBlend(){guard let l=blending else{return};l.invalidate();blending=nil;now.land(true)}
    private func blend(_ bar:[String:Any]){
        now.aim(bar);var from=0.0
        let link=CADisplayLink(target:Beat{[weak self] l in
            guard let self=self else{l.invalidate();return}
            if from==0 {from=l.timestamp};let t=min(1,(l.targetTimestamp-from)/0.3);if t>=1 {self.endBlend()} else {self.now.pose(CGFloat(t*t*(3-2*t)))}
        },selector:#selector(Beat.beat(_:)))
        link.preferredFrameRateRange=CAFrameRateRange(minimum:80,maximum:120,preferred:120);blending=link;link.add(to:.main,forMode:.common)
    }
    func show(_ v:[String:Any],still:Bool){
        if let d=pull {if d.ending {later=v;return};settle(false)}
        let shade=UIColor(web:v["tint"] as? String ?? ""),calm=still || box.alpha<0.01 || UIAccessibility.isReduceMotionEnabled;seenLast=v
        let bar=v["nav"] as? [String:Any],key=said(bar),next=v["screen"] as? String ?? "",deep=(v["depth"] as? NSNumber)?.intValue ?? 0
        var again=false
        if let shade=shade,shade != tint {tint=shade;tabs.tintColor=shade;again=true}
        let way=v["rtl"] as? Bool == true
        if way != rtl || depth<0 {rtl=way;tabs.semanticContentAttribute=way ? .forceRightToLeft:.forceLeftToRight;now.turn(way)}
        if let bar=bar,key != navKey || next != screen || again {
            if key != navKey || again {endBlend();if calm || again || head.alpha<0.5 || depth<0 {now.set(bar,tint)} else {blend(bar)}}
            navKey=key;screen=next;depth=deep
        }
        let first=wanted==nil;if let bar=bar {wanted=bar}
        turnTo(head,bar != nil,calm,0);dress(soft:!first)
        let row=v["tabs"] as? [String:Any],list=row?["items"] as? [[String:Any]] ?? []
        if !list.isEmpty {
            let names=list.map{$0["title"] as? String ?? ""}.joined(separator:"|")
            if names != tabKey {
                tabKey=names;let signs=["contacts":"person.2","messages":"message","hmcamera":"camera","hmfeed":"square.stack","settings":"gearshape"]
                tabs.setItems(list.enumerated().map{i,one in let sign=signs[one["go"] as? String ?? ""] ?? "circle",t=UITabBarItem(title:one["title"] as? String,image:UIImage(systemName:sign),tag:i);t.selectedImage=UIImage(systemName:sign+".fill");return t},animated:false)
            }
            for (t,one) in zip(tabs.items ?? [],list) {let n=one["badge"] as? String ?? "";t.badgeValue=n.isEmpty ? nil:n;t.badgeColor=tint}
            let at=(row?["at"] as? NSNumber)?.intValue ?? 0
            if let items=tabs.items,items.indices.contains(at),tabs.selectedItem !== items[at] {tabs.selectedItem=items[at]}
        }
        turnTo(tabs,!list.isEmpty,calm,70);act(v["tools"] as? [[String:Any]] ?? [],calm)
    }
    // Chats are being chosen: "read all" by itself, or the bin, "read" and the archive.
    private func act(_ keys:[[String:Any]],_ calm:Bool){
        if !keys.isEmpty {
            let name=keys.map{"\($0["act"] ?? "")|\($0["text"] ?? "")"}.joined(separator:"\n")+"\(tint)"
            if name != toolKey {
                let soft = !toolKey.isEmpty && tools.isUserInteractionEnabled && !calm;toolKey=name
                toolKeys=keys.enumerated().map{i,k in
                    let what=k["act"] as? String ?? "",sign=["del":"trash","arch":"archivebox","back":"tray.and.arrow.up"][what],go=UIAction{[weak self] _ in self?.tap?("tool",i)}
                    let b:UIBarButtonItem;if let s=sign {b=UIBarButtonItem(primaryAction:go);b.image=UIImage(systemName:s)} else {b=UIBarButtonItem(primaryAction:go);b.title=k["text"] as? String;for n in [UIControl.State.normal,.highlighted,.disabled] {b.setTitleTextAttributes([.font:UIFont.systemFont(ofSize:17,weight:.semibold)],for:n)}}
                    b.tintColor=what=="del" ? .systemRed:nativeHasGlass ? .label:tint;b.accessibilityLabel=k["say"] as? String;return b
                }
                func gap()->UIBarButtonItem {UIBarButtonItem(barButtonSystemItem:.flexibleSpace,target:nil,action:nil)}
                var row:[UIBarButtonItem]=toolKeys.count==1 ? [gap()]:[];for (i,b) in toolKeys.enumerated() {if i>0 {row.append(gap())};row.append(b)};if toolKeys.count==1 {row.append(gap())}
                tools.setItems(row,animated:soft)
            }
            for (b,k) in zip(toolKeys,keys) {b.isEnabled=k["off"] as? Bool != true}
        }
        turnTo(tools,!keys.isEmpty,calm,70)
    }
    private func turnTo(_ v:UIView,_ on:Bool,_ calm:Bool,_ down:CGFloat){
        guard v.isUserInteractionEnabled != on else{return};v.isUserInteractionEnabled=on
        let go={v.alpha=on ? 1:0;v.transform=on ? .identity:CGAffineTransform(translationX:0,y:down)}
        if calm {go()} else {UIView.animate(withDuration:0.42,delay:0,usingSpringWithDamping:0.9,initialSpringVelocity:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:go)}
    }
    // What the list showed when a chat was opened over it: it shows the same when the chat goes away, wherever one has been meanwhile.
    private var seenLast:[String:Any]?,kept:([String:Any],CGFloat)?
    func keep(){if pull != nil {settle(pull?.ending == true)};endBlend();kept=seenLast.map{($0,veil.alpha)}}
    func bring(){guard let (v,a)=kept else{return};settle(false);endBlend();show(v,still:true);haze(a)}
    func dropTabs(){turnTo(tabs,false,true,70);turnTo(tools,false,true,70)}
    private func haze(_ a:CGFloat){veil.layer.removeAnimation(forKey:"opacity");shade.layer.removeAnimation(forKey:"opacity");veil.alpha=a;shade.alpha=a}
    func tabBar(_ tabBar:UITabBar,didSelect item:UITabBarItem){tap?("tab",item.tag)}
    // The system itself softens what goes under the header: the whole page at once and in one place, whichever lists are being turned on it.
    // 0: the system's edge of the page; 1: a blur of our own, always the same.
    static var ownVeil=true,seen=false
    private var tie:UIInteraction?,words:[UILabel]=[]
    func soften(){
        #if compiler(>=6.2)
        if #available(iOS 26,*),let web=web {
            if let t=tie {still.removeInteraction(t);tie=nil}
            for l in words {l.textColor=Self.seen ? UIColor.label.withAlphaComponent(0.02):.clear}
            web.scrollView.topEdgeEffect.style = .soft;web.scrollView.topEdgeEffect.isHidden=Self.ownVeil
            if !Self.ownVeil {let i=UIScrollEdgeElementContainerInteraction();i.scrollView=web.scrollView;i.edge = .top;still.addInteraction(i);tie=i}
            veil.isHidden = !Self.ownVeil;shade.isHidden = !Self.ownVeil;if Self.ownVeil {veil.effect=UIBlurEffect(style:.regular);bare()}
        }
        #endif
    }
    // Nothing lies under the header until the list is rolled: then there is nothing to veil, and the search field stays clear.
    func under(_ v:Double,soft:Bool=false){let a=CGFloat(min(1,max(0,v)));guard pull==nil,veil.alpha != a else{return};if box.alpha<0.01 {haze(a);return};UIView.animate(withDuration:soft ? 0.32:0.14,delay:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{self.veil.alpha=a;self.shade.alpha=a})}
    // Only the blur of the plate, without its grey.
    private func bare(){
        guard Self.ownVeil else{return}
        for v in veil.subviews.dropFirst() where v !== veil.contentView {v.isHidden=true}
    }
}
private extension UIColor {
    convenience init?(web text:String){
        let t=text.trimmingCharacters(in:.whitespaces);guard t.hasPrefix("#"),t.count==7,let n=UInt32(t.dropFirst(),radix:16) else{return nil}
        self.init(red:CGFloat(n>>16&255)/255,green:CGFloat(n>>8&255)/255,blue:CGFloat(n&255)/255,alpha:1)
    }
}
// Photos of one's own for the chats: the page keeps them, the chat has a copy of the one in use.
private let nativeOwnWalls:URL?={
    guard let home=try? FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true) else{return nil}
    let place=home.appendingPathComponent("walls",isDirectory:true);try? FileManager.default.createDirectory(at:place,withIntermediateDirectories:true);return place
}()
private func nativeOwnWall(_ stamp:String)->URL? {
    guard !stamp.isEmpty,stamp.allSatisfy({$0.isNumber}),let file=nativeOwnWalls?.appendingPathComponent(stamp+".jpg"),FileManager.default.fileExists(atPath:file.path) else{return nil}
    return file
}
private func nativeKeepOwnWall(_ stamp:String,_ photo:Data,_ keep:[String]){
    guard !stamp.isEmpty,stamp.allSatisfy({$0.isNumber}),let place=nativeOwnWalls else{return}
    let file=place.appendingPathComponent(stamp+".jpg"),stay=Set(keep.map{$0+".jpg"}+[file.lastPathComponent]);if !FileManager.default.fileExists(atPath:file.path) {try? photo.write(to:file,options:.atomic)}
    for old in (try? FileManager.default.contentsOfDirectory(at:place,includingPropertiesForKeys:nil)) ?? [] where !stay.contains(old.lastPathComponent) {try? FileManager.default.removeItem(at:old)}
}
private func nativeWallpaper(_ key:String)->URL? {
    if key.hasPrefix("own-") {return nativeOwnWall(String(key.dropFirst(4)))}
    let name=nativeSameWallpapers[key] ?? key
    for type in ["heic","jpg"] {if let url=Bundle.main.url(forResource:name,withExtension:type,subdirectory:"Web/NativeWalls") {return url}}
    return nil
}

// A wallpaper made of layers: its colours (one colour or a small picture) and a drawing, which is a mask, so any drawing suits any colours.
// "line": lines of one colour; "deep": lines that deepen the colours under them; "cut": a black ground, the colours shine through the lines.
private let nativeDrawnWalls:NSCache<NSString,UIImage>={let c=NSCache<NSString,UIImage>();c.countLimit=5;return c}()
private func nativeWallLayer(_ name:String)->CGImage? {
    Bundle.main.url(forResource:name,withExtension:"png",subdirectory:"Web/NativeWalls").flatMap{UIImage(contentsOfFile:$0.path)?.cgImage}
}
private func nativeDrawnWallKey(_ draw:[String:Any],wall:Int,dark:Bool)->String {
    let n={(k:String) in (draw[k] as? NSNumber)?.stringValue ?? "-"},s={(k:String) in draw[k] as? String ?? ""}
    return "\(dark ? "dark":"light")-\(wall)-draw-"+[s("ground"),n("art"),s("ink"),n("alpha"),s("way"),s("lang")].joined(separator:"_")+((draw["fade"] as? [String]).map{"_"+$0.joined(separator:"_")} ?? "")
}
// The words of a drawing in the language of the app (w/words-….js, the page reads the same files): the old words are rubbed out, the lines of the wood go on,
// the new words are cut in. The drawing is repeated, so what goes over one edge comes in at the other. nil: the drawing stays as it is.
private func nativeWordedPlate(_ drawing:CGImage,art:Int,lang:String)->CGImage? {
    func row(_ name:String)->[String:Any]? {
        guard let url=Bundle.main.url(forResource:"words-"+name,withExtension:"js",subdirectory:"Web/w"),let text=try? String(contentsOf:url,encoding:.utf8),let a=text.firstIndex(of:"{"),let b=text.lastIndex(of:"}") else{return nil}
        return (try? JSONSerialization.jsonObject(with:Data(text[a...b].utf8))) as? [String:Any]
    }
    let n=art==5 ? 1:0,w=CGFloat(drawing.width),h=CGFloat(drawing.height)
    guard art==3 || art==5,!lang.isEmpty,lang.allSatisfy({$0.isLetter}),let all=row("all"),let mine=(row(lang)?["a"] as? [[String:Any]])?.dropFirst(n).first,
          let cut=(all["c"] as? [[[Int]]])?.dropFirst(n).first,let grain=all["g"] as? [[Int]],let shapes=mine["m"] as? [[[Int]]],let places=mine["q"] as? [[Int]],let extra=mine["e"] as? [[Int]],
          places.allSatisfy({$0.count==7 && shapes.indices.contains($0[0])}) else{return nil}
    // Its first point, then the steps from point to point, in halves; the drawing counts from the top.
    func sheet()->CGContext? {
        let c=CGContext(data:nil,width:drawing.width,height:drawing.height,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue)
        c?.setFillColor(gray:0,alpha:1);c?.fill(CGRect(x:0,y:0,width:w,height:h));c?.translateBy(x:0,y:h);c?.scaleBy(x:1,y:-1);c?.setLineJoin(.round);return c
    }
    func points(_ v:[Int])->[CGPoint] {
        var x=0,y=0,o=[CGPoint]();for i in stride(from:0,to:v.count-1,by:2) {x+=v[i];y+=v[i+1];o.append(CGPoint(x:CGFloat(x)/2,y:CGFloat(y)/2))};return o
    }
    func shape(_ rings:[[Int]])->CGPath {let p=CGMutablePath();for r in rings {p.addLines(between:points(r));p.closeSubpath()};return p}
    func lay(_ path:CGPath,_ wide:CGFloat=0,_ paint:(CGPath)->Void){
        let box=path.boundingBox.insetBy(dx:-wide,dy:-wide),paper=CGRect(x:0,y:0,width:w,height:h)
        for dx in [-w,0,w] {for dy in [-h,0,h] where box.offsetBy(dx:dx,dy:dy).intersects(paper) {var move=CGAffineTransform(translationX:dx,y:dy);if let p=path.copy(using:&move) {paint(p)}}}
    }
    guard let c=sheet() else{return nil}
    c.saveGState();c.translateBy(x:0,y:h);c.scaleBy(x:1,y:-1);c.draw(drawing,in:CGRect(x:0,y:0,width:w,height:h));c.restoreGState()
    c.setFillColor(gray:0,alpha:1);for r in cut {lay(shape([r])){c.addPath($0);c.fillPath()}}
    let letters=shapes.map(shape),words=places.compactMap{q->CGPath? in
        let a=CGFloat(q[3])/1e4,b=CGFloat(q[4])/1e4;var put=CGAffineTransform(a:a,b:b,c:-b,d:a,tx:CGFloat(q[1])/2,ty:CGFloat(q[2])/2);return letters[q[0]].copy(using:&put)
    }
    guard words.count==places.count else{return nil}
    if art==5 {
        guard let g=sheet() else{return nil}
        g.setStrokeColor(gray:146/255,alpha:1);g.setLineWidth(2)
        for v in grain {let p=points(v);guard p.count==4 else{continue};let line=CGMutablePath();line.move(to:p[0]);line.addCurve(to:p[3],control1:p[1],control2:p[2]);lay(line,2){g.addPath($0);g.strokePath()}}
        // The wood keeps clear of the letters, by the shape of the word.
        g.setStrokeColor(gray:0,alpha:1);g.setLineWidth(19);for p in words {lay(p,10){g.addPath($0);g.strokePath()}}
        guard let lines=g.makeImage() else{return nil}
        c.saveGState();c.translateBy(x:0,y:h);c.scaleBy(x:1,y:-1);c.setBlendMode(.lighten);c.draw(lines,in:CGRect(x:0,y:0,width:w,height:h));c.restoreGState()
    }
    c.setFillColor(gray:1,alpha:1);c.setStrokeColor(gray:1,alpha:1);for r in extra {lay(shape([r])){c.addPath($0);c.fillPath()}}
    for (q,p) in zip(places,words) {
        let line=CGFloat(q[6])/10
        lay(p,line){if q[5]==1 {c.addPath($0);c.fillPath(using:.evenOdd)};if line>0 {c.setLineWidth(line);c.addPath($0);c.strokePath()}}
    }
    return c.makeImage()
}
private func nativeDrawnWall(_ draw:[String:Any],wall:Int,dark:Bool)->UIImage? {
    let key=nativeDrawnWallKey(draw,wall:wall,dark:dark) as NSString
    if let done=nativeDrawnWalls.object(forKey:key) {return done}
    let art=(draw["art"] as? NSNumber)?.intValue ?? -1,way=draw["way"] as? String ?? "line",flat=draw["ground"] as? String ?? ""
    let fade=(draw["fade"] as? [String] ?? []).map{nativeColor($0,.black).cgColor}
    let colours=flat.isEmpty && fade.count<2 ? nativeWallLayer("ground-\(dark ? "dark":"light")-\(wall)"):nil
    guard !flat.isEmpty || colours != nil || fade.count>1 else{return nil}
    // The mask in plain grey: white is a line, black is nothing.
    var mask:CGImage?
    if art>=0 {
        guard let plain=nativeWallLayer("art-\(art)") else{return nil}
        let drawing=nativeWordedPlate(plain,art:art,lang:draw["lang"] as? String ?? "") ?? plain
        guard let plate=CGContext(data:nil,width:drawing.width,height:drawing.height,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue) else{return nil}
        plate.draw(drawing,in:CGRect(x:0,y:0,width:drawing.width,height:drawing.height));mask=plate.makeImage()
    }
    let screen=UIScreen.main,size=CGSize(width:min(screen.bounds.width,screen.bounds.height),height:max(screen.bounds.width,screen.bounds.height)),full=CGRect(origin:.zero,size:size)
    let format=UIGraphicsImageRendererFormat();format.scale=screen.scale;format.opaque=true;format.preferredRange = .standard
    let picture=UIGraphicsImageRenderer(size:size,format:format).image{canvas in
        let context=canvas.cgContext;context.interpolationQuality = .high
        func ground(){
            if fade.count>1,let g=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:fade as CFArray,locations:fade.count==3 ? [0,0.48,1]:nil) {context.drawLinearGradient(g,start:.zero,end:CGPoint(x:0,y:size.height),options:[])}
            else if let colours=colours {UIImage(cgImage:colours).draw(in:full)} else {nativeColor(flat,.black).setFill();context.fill(full)}
        }
        let black=way=="cut" || (art<0 && dark && flat.isEmpty && fade.count<2 && way != "dim")
        if black {UIColor.black.setFill();context.fill(full)} else {ground()}
        if way=="dim" {UIColor.black.withAlphaComponent(0.302).setFill();context.fill(full)}
        guard let mask=mask else{return}
        let wide=size.width,height=wide*CGFloat(mask.height)/CGFloat(mask.width),ink=nativeColor(draw["ink"] as? String,.black).withAlphaComponent(CGFloat((draw["alpha"] as? NSNumber)?.doubleValue ?? 0.2))
        var top:CGFloat=0
        while top<size.height {
            do {
                context.saveGState()
                // A mask is laid bottom up, so the canvas is turned over for it and back.
                context.translateBy(x:0,y:top+height);context.scaleBy(x:1,y:-1)
                context.clip(to:CGRect(x:0,y:0,width:wide,height:height),mask:mask)
                context.scaleBy(x:1,y:-1);context.translateBy(x:0,y:-(top+height))
                if way=="cut" {ground()} else {if way=="deep" {context.setBlendMode(.overlay)};ink.setFill();context.fill(full)}
                context.restoreGState()
            }
            top+=height
        }
    }
    nativeDrawnWalls.setObject(picture,forKey:key);return picture
}
// The wallpaper of the last chat is put together at the start of the app, so the first chat opens with it at once.
private let nativeWallDesk=DispatchQueue(label:"intouch.wall",qos:.utility)
private func nativeWarmWall(){
    guard let kept=UserDefaults.standard.dictionary(forKey:"intouch.wall"),let draw=kept["draw"] as? [String:Any],let wall=kept["wall"] as? Int,let dark=kept["dark"] as? Bool else{return}
    DispatchQueue.global(qos:.userInitiated).async{_=nativeDrawnWall(draw,wall:wall,dark:dark)}
}

// Photo wallpapers that are not shown as they lie in the package: blurred, or put together from two pictures of the day ("a-b-percent": 0 morning, 1 day, 2 evening, 3 night).
private let nativePhotoWalls:NSCache<NSString,UIImage>={let c=NSCache<NSString,UIImage>();c.countLimit=5;return c}()
private func nativePhotoWall(_ key:String,hour:String,soft:Bool,small:Bool=false)->UIImage? {
    let name="\(key)|\(hour)|\(soft)|\(small)" as NSString
    if let done=nativePhotoWalls.object(forKey:name) {return done}
    func read(_ url:URL?)->CGImage? {
        guard let url=url,let source=CGImageSourceCreateWithURL(url as CFURL,nil) else{return nil}
        // A blurred picture has no fine points, so a small one is read.
        if soft || small {return CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:660] as CFDictionary)}
        return CGImageSourceCreateImageAtIndex(source,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary)
    }
    var picture:CGImage?
    let parts=hour.split(separator:"-").compactMap{Int($0)}
    if parts.count==3 {
        func light(_ n:Int)->CGImage? {read(Bundle.main.url(forResource:"hour-\(n)",withExtension:"webp",subdirectory:"Web/NativeWalls"))}
        guard let first=light(parts[0]) else{return nil}
        picture=first
        if parts[2]>0,let second=light(parts[1]),let paper=CGContext(data:nil,width:first.width,height:first.height,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) {
            let full=CGRect(x:0,y:0,width:first.width,height:first.height)
            paper.draw(first,in:full);paper.setAlpha(CGFloat(parts[2])/100);paper.draw(second,in:full);picture=paper.makeImage()
        }
    } else {picture=read(nativeWallpaper(key) ?? nativeWallpaper(key.replacingOccurrences(of:"-0$",with:"-1",options:.regularExpression)))}
    guard var made=picture else{return nil}
    if soft {
        let wide=CGFloat(made.width),image=CIImage(cgImage:made),near=image.clampedToExtent().applyingGaussianBlur(sigma:Double(wide)*0.0298).cropped(to:image.extent)
        if let clean=CIContext(options:[.workingColorSpace:NSNull()]).createCGImage(near,from:image.extent) {made=clean}
    }
    let done=UIImage(cgImage:made);nativePhotoWalls.setObject(done,forKey:name);return done
}

// A living wallpaper: the picture itself is moved by a small drawing program (live-N.txt) and a small map of what may move (live-N.webp). It rests whenever nobody can see it.
// It stands over the strip above the header. The system finds it as the list that a tap on the clock takes to the top; a tap that reaches the app itself does the same.
private final class TopStrip:UIScrollView,UIScrollViewDelegate {
    var up:(()->Void)?
    private var last=0.0
    init(){
        super.init(frame:.zero);delegate=self;scrollsToTop=true;contentInsetAdjustmentBehavior = .never;showsVerticalScrollIndicator=false;backgroundColor = .clear;panGestureRecognizer.isEnabled=false;isAccessibilityElement=false
        addGestureRecognizer(UITapGestureRecognizer(target:self,action:#selector(go)))
    }
    required init?(coder:NSCoder){fatalError()}
    // Only a list that is not at its beginning is asked.
    override func layoutSubviews(){super.layoutSubviews();contentSize=CGSize(width:bounds.width,height:bounds.height+20);if contentOffset.y != 10 {contentOffset.y=10}}
    func scrollViewShouldScrollToTop(_ s:UIScrollView)->Bool {go();return false}
    @objc private func go(){let now=CACurrentMediaTime();guard now-last>0.3 else{return};last=now;up?()}
}
private final class LiveWallpaperView:UIView {
    override class var layerClass:AnyClass {CAMetalLayer.self}
    private struct Room {var res:SIMD2<Float>,img:SIMD2<Float>,t:Float,amt:Float}
    private struct Kit {let wall:Int,look:String,pipe:MTLRenderPipelineState,picture:MTLTexture,map:MTLTexture}
    private static let device=MTLCreateSystemDefaultDevice(),queue=device?.makeCommandQueue(),work=DispatchQueue(label:"intouch.live",qos:.userInitiated)
    private static var shelf:[Kit]=[],clock:Double=0
    private static func kept(_ wall:Int,_ look:String)->Kit? {shelf.last{$0.wall==wall && $0.look==look}}
    private static func keep(_ k:Kit){shelf.removeAll{$0.wall==k.wall && $0.look==k.look};shelf.append(k);if shelf.count>3 {shelf.removeFirst()}}
    // The drawing is ordered beside the main thread, never on it, and one picture at a time.
    private static let desk=DispatchQueue(label:"intouch.live.draw",qos:.userInitiated)
    private static var quality:CGFloat=1
    private var drawing=false,ease=0.0,slow=0
    // A blurred wallpaper: everything that moves on it is blurred too, so the finished frame is.
    private final class Veil {
        private static let pipe:MTLRenderPipelineState?={
            let text="""
            #include <metal_stdlib>
            using namespace metal;
            struct Spot {float4 at [[position]];};
            vertex Spot corner(uint i [[vertex_id]]) {return Spot{float4(i==1 ? 3.0:-1.0,i==2 ? 3.0:-1.0,0.0,1.0)};}
            fragment float4 veil(Spot s [[stage_in]],constant float4 &d [[buffer(0)]],texture2d<float> t [[texture(0)]]) {
                constexpr sampler k(filter::linear,address::clamp_to_edge);
                float2 u=s.at.xy*d.zw;float3 c=t.sample(k,u).rgb;float n=1.0;
                for(int i=1;i<15;i++) {float x=float(i)*0.2,w=exp(-0.5*x*x);c+=(t.sample(k,u+d.xy*x).rgb+t.sample(k,u-d.xy*x).rgb)*w;n+=2.0*w;}
                return float4(c/n,1.0);
            }
            """
            guard let device=LiveWallpaperView.device,let library=try? device.makeLibrary(source:text,options:nil) else{return nil}
            let about=MTLRenderPipelineDescriptor();about.vertexFunction=library.makeFunction(name:"corner");about.fragmentFunction=library.makeFunction(name:"veil");about.colorAttachments[0].pixelFormat = .bgra8Unorm
            return try? device.makeRenderPipelineState(descriptor:about)
        }()
        private var papers:[MTLTexture]=[]
        static func ready(){_=pipe}
        func ready(_ w:Int,_ h:Int)->[MTLTexture]? {
            guard Self.pipe != nil else{return nil}
            if papers.count==2,papers[0].width==w,papers[0].height==h {return papers}
            let about=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false);about.usage=[.renderTarget,.shaderRead];about.storageMode = .private
            papers=(0..<2).compactMap{_ in LiveWallpaperView.device?.makeTexture(descriptor:about)};return papers.count==2 ? papers:nil
        }
        func draw(_ from:MTLTexture,_ to:MTLTexture,_ way:SIMD2<Float>,_ order:MTLCommandBuffer){
            let pass=MTLRenderPassDescriptor();pass.colorAttachments[0].texture=to;pass.colorAttachments[0].loadAction = .dontCare;pass.colorAttachments[0].storeAction = .store
            guard let pipe=Self.pipe,let pen=order.makeRenderCommandEncoder(descriptor:pass) else{return}
            var d=SIMD4<Float>(way.x/Float(to.width),way.y/Float(to.height),1/Float(to.width),1/Float(to.height))
            pen.setRenderPipelineState(pipe);pen.setFragmentBytes(&d,length:MemoryLayout<SIMD4<Float>>.stride,index:0);pen.setFragmentTexture(from,index:0);pen.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3);pen.endEncoding()
        }
    }
    private let veil=Veil()
    private final class Link:NSObject {weak var view:LiveWallpaperView?;@objc func tick(_ l:CADisplayLink){if let view=view {view.tick(l)} else {l.invalidate()}}}
    let wall:Int
    private(set) var look:String
    private var soft:Bool {look.hasSuffix("~")}
    private var kit:Kit?,link:CADisplayLink?,last:CFTimeInterval=0,shown=false
    var paused=false {didSet {if paused != oldValue {refresh()}}}
    static func program(_ wall:Int)->URL? {Bundle.main.url(forResource:"live-\(wall)",withExtension:"txt",subdirectory:"Web/NativeWalls")}
    // The points of a picture as they are, in the colours of the web.
    private static func texture(_ image:CGImage)->MTLTexture? {
        let w=image.width,h=image.height,about=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:w,height:h,mipmapped:false)
        guard let space=CGColorSpace(name:CGColorSpace.sRGB),let paper=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:space,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue),let made=device?.makeTexture(descriptor:about) else{return nil}
        paper.draw(image,in:CGRect(x:0,y:0,width:w,height:h));guard let bytes=paper.data else{return nil}
        made.replace(region:MTLRegionMake2D(0,0,w,h),mipmapLevel:0,withBytes:bytes,bytesPerRow:w*4);return made
    }
    private static func prepare(_ wall:Int,_ look:String,_ picture:CGImage,_ old:Kit?)->Kit? {
        if let old=old,old.wall==wall {return texture(picture).map{Kit(wall:wall,look:look,pipe:old.pipe,picture:$0,map:old.map)}}
        guard let device=device,let url=program(wall),let text=try? String(contentsOf:url,encoding:.utf8),
              let chart=UIImage(contentsOfFile:url.deletingPathExtension().appendingPathExtension("webp").path)?.cgImage,
              let library=try? device.makeLibrary(source:text,options:nil),let map=texture(chart),let still=texture(picture) else{return nil}
        let about=MTLRenderPipelineDescriptor();about.vertexFunction=library.makeFunction(name:"corner");about.fragmentFunction=library.makeFunction(name:"paint");about.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let pipe=try? device.makeRenderPipelineState(descriptor:about) else{return nil}
        return Kit(wall:wall,look:look,pipe:pipe,picture:still,map:map)
    }
    init(wall:Int,look:String,picture:CGImage){
        self.wall=wall;self.look=look
        super.init(frame:.zero)
        isUserInteractionEnabled=false;alpha=0
        let metal=layer as! CAMetalLayer;metal.device=Self.device;metal.pixelFormat = .bgra8Unorm;metal.framebufferOnly=true;metal.isOpaque=true;metal.colorspace=CGColorSpace(name:CGColorSpace.sRGB)
        for name in [UIApplication.didBecomeActiveNotification,UIApplication.didEnterBackgroundNotification,Notification.Name.NSProcessInfoPowerStateDidChange,ProcessInfo.thermalStateDidChangeNotification,UIAccessibility.reduceMotionStatusDidChangeNotification] {
            NotificationCenter.default.addObserver(self,selector:#selector(changed),name:name,object:nil)
        }
        if let ready=Self.kept(wall,look) {Self.keep(ready);kit=ready;return}
        ready(picture)
    }
    private func ready(_ picture:CGImage){
        let wall=self.wall,look=self.look,old=Self.shelf.last{$0.wall==wall}
        if let done=Self.kept(wall,look) {Self.keep(done);kit=done;setNeedsLayout();refresh();return}
        Self.work.async{[weak self] in
            let made=Self.prepare(wall,look,picture,old)
            DispatchQueue.main.async{guard let made=made,self==nil || self?.look==look else{return};Self.keep(made);self?.kit=made;self?.setNeedsLayout();self?.refresh()}
        }
    }
    // The wallpaper of the chats is put together while the list is still on the screen.
    static func warm(_ wall:Int,_ look:String,_ picture:@escaping()->CGImage?){
        guard program(wall) != nil,kept(wall,look)==nil,!UIAccessibility.isReduceMotionEnabled else{return}
        let old=shelf.last{$0.wall==wall}
        work.async{
            guard let paper=picture(),let made=prepare(wall,look,paper,old) else{return}
            if look.hasSuffix("~") {Veil.ready()}
            DispatchQueue.main.async{keep(made)}
        }
    }
    // The same wallpaper in another light, or blurred: the movement goes on.
    func dress(_ next:String,_ picture:CGImage){guard next != look else{return};look=next;ready(picture)}
    required init?(coder:NSCoder){fatalError()}
    deinit {NotificationCenter.default.removeObserver(self);link?.invalidate()}
    @objc private func changed(){DispatchQueue.main.async{[weak self] in self?.refresh()}}
    override func didMoveToWindow(){super.didMoveToWindow();refresh()}
    override func layoutSubviews(){
        super.layoutSubviews()
        let metal=layer as! CAMetalLayer,scale=min(window?.screen.scale ?? 3,(soft ? 200:900)/max(bounds.width,1))*(soft ? 1:Self.quality),size=CGSize(width:(bounds.width*scale).rounded(),height:(bounds.height*scale).rounded())
        if size.width>0,size.height>0,metal.drawableSize != size {metal.contentsScale=scale;metal.drawableSize=size}
    }
    private func refresh(){
        let rest=kit==nil || paused || window==nil || UIApplication.shared.applicationState == .background || ProcessInfo.processInfo.thermalState == .critical || UIAccessibility.isReduceMotionEnabled
        if rest {link?.invalidate();link=nil;return}
        // It never stands still while it can be seen; a hot phone or one that saves its battery only draws it less often.
        let calm=ProcessInfo.processInfo.isLowPowerModeEnabled || ProcessInfo.processInfo.thermalState == .serious,pace=calm ? CAFrameRateRange(minimum:12,maximum:20,preferred:20):CAFrameRateRange(minimum:20,maximum:30,preferred:30)
        guard link==nil else{link?.preferredFrameRateRange=pace;return}
        let target=Link();target.view=self;last=0
        let next=CADisplayLink(target:target,selector:#selector(Link.tick(_:)));next.preferredFrameRateRange=pace;next.add(to:.main,forMode:.common);link=next
    }
    private func tick(_ l:CADisplayLink){
        let metal=layer as! CAMetalLayer
        guard let kit=kit,UIApplication.shared.applicationState != .background,metal.drawableSize.width>1 else{return}
        guard !drawing else{return}
        if last>0 {let step=min(l.timestamp-last,0.06);ease=min(1,ease+step/0.3);Self.clock += step*ease};last=l.timestamp
        drawing=true;let time=Float(Self.clock),veil=self.veil
        Self.desk.async{[weak self] in
            let free:(Double)->Void={spent in DispatchQueue.main.async{withExtendedLifetime(metal){self?.drawn(spent)}}}
            guard let paper=metal.nextDrawable(),let order=Self.queue?.makeCommandBuffer() else{free(0);return}
            let two=kit.look.hasSuffix("~") ? veil.ready(paper.texture.width,paper.texture.height):nil
            let pass=MTLRenderPassDescriptor();pass.colorAttachments[0].texture=two?[0] ?? paper.texture;pass.colorAttachments[0].loadAction = .dontCare;pass.colorAttachments[0].storeAction = .store
            guard let pen=order.makeRenderCommandEncoder(descriptor:pass) else{free(0);return}
            var room=Room(res:SIMD2(Float(paper.texture.width),Float(paper.texture.height)),img:SIMD2(Float(kit.picture.width)*(kit.look.hasSuffix("~") ? 2.6:1),Float(kit.picture.height)*(kit.look.hasSuffix("~") ? 2.6:1)),t:time,amt:1)
            pen.setRenderPipelineState(kit.pipe);pen.setFragmentBytes(&room,length:MemoryLayout<Room>.stride,index:0);pen.setFragmentTexture(kit.picture,index:0);pen.setFragmentTexture(kit.map,index:1)
            pen.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3);pen.endEncoding()
            // As strong as the blur of the still picture, which is a part of the picture's own width.
            if let two=two {let wide=0.0298*max(Float(paper.texture.width),Float(paper.texture.height)*Float(kit.picture.width)/Float(kit.picture.height));veil.draw(two[0],two[1],SIMD2(wide,0),order);veil.draw(two[1],paper.texture,SIMD2(0,wide),order)}
            order.addCompletedHandler{done in free(done.gpuEndTime-done.gpuStartTime)};order.present(paper);order.commit()
        }
    }
    // Should a picture ever cost the phone more than a third of a frame, the next ones are drawn smaller.
    private func drawn(_ spent:Double){
        drawing=false;if spent>0,!shown {shown=true;UIView.animate(withDuration:0.28,delay:0,options:[.allowUserInteraction,.curveEaseInOut]){self.alpha=1}}
        slow=spent>0.006 ? slow+1:max(0,slow-1)
        if slow>=12,Self.quality>0.5 {slow=0;Self.quality*=0.8;setNeedsLayout()}
    }
}
// A held message: everything behind it goes soft, it comes forward and its choices always stand under it.
private final class NativeHeld:UIView {
    struct Choice {let title:String,sign:String,red:Bool,quick:Bool,go:()->Void}
    private final class Line:UIView {
        let choice:Choice,ground=UIView(),words=UILabel(),sign=UIImageView(),rule=UIView()
        var pick:(()->Void)?
        init(_ c:Choice,_ ink:UIColor,_ modern:Bool){
            choice=c;super.init(frame:.zero)
            let tone:UIColor=c.red ? .systemRed:ink
            words.text=c.title;words.font = .systemFont(ofSize:17);words.textColor=tone
            sign.image=UIImage(systemName:c.sign,withConfiguration:UIImage.SymbolConfiguration(pointSize:17,weight:.regular));sign.tintColor=tone;sign.contentMode = .center
            ground.backgroundColor=ink.withAlphaComponent(0.1);ground.alpha=0;ground.layer.cornerRadius=modern ? 17:0;ground.layer.cornerCurve = .continuous
            rule.backgroundColor=ink.withAlphaComponent(0.13);rule.isHidden=true
            for v in [ground,words,sign,rule] {addSubview(v)}
            isAccessibilityElement=true;accessibilityLabel=c.title;accessibilityTraits = .button
        }
        required init?(coder:NSCoder){fatalError()}
        override func accessibilityActivate()->Bool {pick?();return true}
    }
    static let row:CGFloat=44
    private let soft=UIVisualEffectView(effect:nil),shade=UIView(),plate=UIVisualEffectView(effect:nil),body=UIView(),picture:UIView
    private let dark:Bool,mine:Bool,modern:Bool,pad:CGFloat
    private var lines:[Line]=[],over:Line?,from=CGRect.zero,leaving=false,start:CGPoint?,moved=false
    private let tick=UISelectionFeedbackGenerator()
    var home:(()->CGRect?)?,gone:(()->Void)?,twin:NativeBubbleCell?
    static let signs=["❤️","👍","👎","😂","🔥","😮","😢"]
    private static let step:CGFloat=42
    private final class Face:UILabel {var pick:(()->Void)?;override func accessibilityActivate()->Bool {pick?();return true}}
    private let bar=UIVisualEffectView(effect:nil),worn=UIView(),react:((String)->Void)?
    private var faces:[Face]=[],hot:Int?
    // `from` is the place of the picture, `edge` the side of the bubble the choices keep to, `room` what may be used of the screen.
    init(frame:CGRect,picture live:UIView,from f:CGRect,edge:(CGFloat,CGFloat),low:CGFloat,room:CGRect,dark d:Bool,mine m:Bool,ink:UIColor,choices:[Choice],worn w:String,react r:((String)->Void)?){
        dark=d;mine=m;picture=live;from=f;react=r
        if #available(iOS 26.0,*) {modern=true} else {modern=false}
        pad=modern ? 9:0
        super.init(frame:frame);autoresizingMask=[.flexibleWidth,.flexibleHeight];accessibilityViewIsModal=true
        overrideUserInterfaceStyle=d ? .dark:.light
        shade.backgroundColor=d ? .black:UIColor(red:0.05,green:0.09,blue:0.15,alpha:1);shade.alpha=0
        for v in [soft,shade] {v.frame=bounds;v.autoresizingMask=[.flexibleWidth,.flexibleHeight];v.isUserInteractionEnabled=false;addSubview(v)}
        picture.frame=f;addSubview(picture)
        for c in choices {let l=Line(c,ink,modern);l.pick={[weak self,weak l] in if let l=l {self?.choose(l)}};lines.append(l);body.addSubview(l)}
        var wide:CGFloat=0;for l in lines {wide=max(wide,l.words.intrinsicContentSize.width)}
        wide=min(frame.width-24,max(214,ceil(wide)+92))
        let tall=CGFloat(lines.count)*Self.row+pad*2
        // Both fit; of a very tall message its end is seen.
        let gap:CGFloat=8;var to=f
        let under=low+gap+tall-room.maxY
        if under>0 {to.origin.y -= under}
        let head:CGFloat=r==nil ? 0:58
        if to.minY<room.minY+head {to.origin.y=min(room.minY+head,room.maxY-gap-tall-(low-f.minY))}
        let top=low+(to.minY-f.minY)+gap
        let left=max(12,min(frame.width-12-wide,m ? edge.1-wide:edge.0))
        landing=to
        plate.bounds=CGRect(x:0,y:0,width:wide,height:tall);plate.layer.anchorPoint=CGPoint(x:m ? 0.88:0.12,y:0);plate.layer.position=CGPoint(x:left+wide*(m ? 0.88:0.12),y:top)
        plate.clipsToBounds = !modern;if !modern {plate.layer.cornerRadius=14;plate.layer.cornerCurve = .continuous}
        body.frame=plate.bounds;plate.contentView.addSubview(body);addSubview(plate)
        for (i,l) in lines.enumerated() {
            l.frame=CGRect(x:0,y:pad+CGFloat(i)*Self.row,width:wide,height:Self.row);l.ground.frame=modern ? l.bounds.insetBy(dx:8,dy:1):l.bounds
            let sign:CGFloat=modern ? 20:wide-42
            l.sign.frame=CGRect(x:sign,y:0,width:26,height:Self.row);l.words.frame=CGRect(x:modern ? 58:16,y:0,width:wide-74,height:Self.row)
            l.rule.frame=CGRect(x:0,y:Self.row-0.5,width:wide,height:0.5);l.rule.isHidden=modern || i==lines.count-1
        }
        if r != nil {
            let long=Self.step*CGFloat(Self.signs.count)+12,x=max(12,min(frame.width-12-long,m ? edge.1-long:edge.0)),y=max(room.minY,to.minY-58),lean:CGFloat=m ? 0.88:0.12
            bar.bounds=CGRect(x:0,y:0,width:long,height:50);bar.layer.anchorPoint=CGPoint(x:lean,y:1);bar.layer.position=CGPoint(x:x+long*lean,y:y+50)
            if !modern {bar.clipsToBounds=true;bar.layer.cornerRadius=25}
            worn.backgroundColor=ink.withAlphaComponent(0.14);worn.layer.cornerRadius=20;worn.isHidden=true;bar.contentView.addSubview(worn)
            for (i,e) in Self.signs.enumerated() {
                let l=Face();l.text=e;l.font = .systemFont(ofSize:29);l.textAlignment = .center;l.frame=CGRect(x:6+CGFloat(i)*Self.step,y:3,width:Self.step,height:44)
                l.isAccessibilityElement=true;l.accessibilityTraits=e==w ? [.button,.selected]:.button;l.pick={[weak self] in self?.pick(i)}
                if e==w {worn.isHidden=false;worn.frame=CGRect(x:l.frame.midX-20,y:5,width:40,height:40)}
                faces.append(l);bar.contentView.addSubview(l)
            }
            addSubview(bar)
        }
        let touch=UILongPressGestureRecognizer(target:self,action:#selector(touched(_:)));touch.minimumPressDuration=0;touch.allowableMovement=10000;addGestureRecognizer(touch)
    }
    required init?(coder:NSCoder){fatalError()}
    private var landing=CGRect.zero
    private var glass:UIVisualEffect {
        #if compiler(>=6.2)
        if #available(iOS 26.0,*) {return UIGlassEffect(style:.regular)}
        #endif
        return UIBlurEffect(style:dark ? .systemMaterialDark:.systemMaterialLight)
    }
    func open(){
        #if compiler(>=6.2)
        if #available(iOS 26.0,*) {plate.cornerConfiguration = .corners(radius:.fixed(26));bar.cornerConfiguration = .corners(radius:.fixed(25))}
        #endif
        let blur=UIBlurEffect(style:dark ? .systemUltraThinMaterialDark:.systemUltraThinMaterialLight)
        if UIAccessibility.isReduceMotionEnabled {soft.effect=blur;shade.alpha=dark ? 0.2:0.06;plate.effect=glass;bar.effect=glass;picture.frame=landing;return}
        body.alpha=0;plate.transform=CGAffineTransform(scaleX:0.3,y:0.3)
        bar.transform=CGAffineTransform(scaleX:0.3,y:0.3);worn.alpha=0
        for (i,f) in faces.enumerated() {
            f.alpha=0;f.transform=CGAffineTransform(scaleX:0.2,y:0.2);let late=0.05+0.026*Double(mine ? faces.count-1-i:i)
            UIView.animate(withDuration:0.12,delay:late,options:[.allowUserInteraction]){f.alpha=1}
            UIView.animate(withDuration:0.42,delay:late,usingSpringWithDamping:0.58,initialSpringVelocity:0.4,options:[.allowUserInteraction]){f.transform = .identity}
        }
        UIView.animate(withDuration:0.24,delay:0,options:[.curveEaseOut,.allowUserInteraction]){self.soft.effect=blur;self.shade.alpha=self.dark ? 0.2:0.06;self.body.alpha=1}
        UIView.animate(withDuration:0.42,delay:0,usingSpringWithDamping:0.78,initialSpringVelocity:0.4,options:[.allowUserInteraction,.beginFromCurrentState]){self.plate.effect=self.glass;self.plate.transform = .identity;self.bar.effect=self.glass;self.bar.transform = .identity;self.worn.alpha=1}
        let far=abs(landing.minY-from.minY)
        picture.transform=CGAffineTransform(scaleX:0.97,y:0.97)
        UIView.animate(withDuration:far>1 ? 0.44:0.36,delay:0,usingSpringWithDamping:far>1 ? 0.86:0.6,initialSpringVelocity:0,options:[.allowUserInteraction]){self.picture.transform = .identity;self.picture.center=CGPoint(x:self.landing.midX,y:self.landing.midY)}
    }
    // Everything goes back where it came from. A message that is no longer there simply fades.
    func close(_ then:(()->Void)?=nil){
        guard !leaving else{return};leaving=true;isUserInteractionEnabled=false
        let back=home?(),done={self.gone?();self.removeFromSuperview();then?()}
        if UIAccessibility.isReduceMotionEnabled {done();return}
        UIView.animate(withDuration:0.22,delay:0,options:[.curveEaseInOut],animations:{
            self.soft.effect=nil;self.shade.alpha=0;self.body.alpha=0;self.plate.effect=nil;self.plate.transform=CGAffineTransform(scaleX:0.35,y:0.35)
            self.bar.effect=nil;self.bar.transform=CGAffineTransform(scaleX:0.35,y:0.35);self.worn.alpha=0;for f in self.faces {f.alpha=0}
            self.picture.transform = .identity
            if let r=back {self.picture.center=CGPoint(x:r.midX,y:r.midY)} else {self.picture.alpha=0}
        },completion:{_ in done()})
    }
    override func accessibilityPerformEscape()->Bool {close();return true}
    private func line(_ p:CGPoint)->Line? {lines.first{$0.bounds.insetBy(dx:0,dy:0).contains($0.convert(p,from:self))}}
    private func light(_ l:Line?,_ knock:Bool){
        guard l !== over else{return};let old=over;over=l
        if knock && l != nil {tick.selectionChanged();tick.prepare()}
        UIView.animate(withDuration:0.12,delay:0,options:[.beginFromCurrentState,.allowUserInteraction]){old?.ground.alpha=0;l?.ground.alpha=1}
    }
    // Signs grow under the finger like the letters of a keyboard.
    private func sign(_ p:CGPoint)->Int? {
        guard !faces.isEmpty else{return nil};let q=bar.convert(p,from:self);guard bar.bounds.insetBy(dx:0,dy:-14).contains(q) else{return nil}
        return max(0,min(faces.count-1,Int((q.x-6)/Self.step)))
    }
    private func heat(_ i:Int?,_ knock:Bool){
        guard i != hot else{return};let old=hot;hot=i;if knock && i != nil {tick.selectionChanged();tick.prepare()}
        UIView.animate(withDuration:0.26,delay:0,usingSpringWithDamping:0.7,initialSpringVelocity:0.3,options:[.beginFromCurrentState,.allowUserInteraction]){
            if let o=old {self.faces[o].transform = .identity};if let n=i {self.faces[n].transform=CGAffineTransform(translationX:0,y:-9).scaledBy(x:1.34,y:1.34)}}
    }
    private func pick(_ i:Int){guard !leaving,let go=react else{return};let e=Self.signs[i];close{go(e)}}
    private func choose(_ l:Line){
        guard !leaving else{return};let go=l.choice.go
        if l.choice.quick {go();close()} else {close(go)}
    }
    // The finger that still holds the message may go straight to a choice.
    func slide(_ p:CGPoint){
        guard !leaving else{return}
        if start==nil {start=p;tick.prepare()}
        if let s=start,!moved,hypot(p.x-s.x,p.y-s.y)>12 {moved=true}
        if moved {light(line(p),true);heat(sign(p),true)}
    }
    func lift(_ p:CGPoint){start=nil;defer{moved=false};guard moved,!leaving else{return};if let l=line(p) {choose(l)} else if let i=sign(p) {pick(i)} else {light(nil,false);heat(nil,false)}}
    @objc private func touched(_ g:UILongPressGestureRecognizer){
        let p=g.location(in:self)
        switch g.state {
        case .began:light(line(p),false);heat(sign(p),false)
        case .changed:light(line(p),true);heat(sign(p),true)
        case .ended:if let l=line(p) {choose(l)} else if let i=sign(p) {pick(i);return} else if !plate.frame.contains(p) {close()};light(nil,false);heat(nil,false)
        default:light(nil,false);heat(nil,false)
        }
    }
}

// Forwarding: faces and names over the chat, several at once.
private protocol NativeEdged:UIViewController {
    // How high it stands over the bottom of a screen that is so high, small and grown.
    func tall(_ safe:CGFloat,_ high:CGFloat,_ grown:Bool)->CGFloat
    var roll:UIScrollView? {get}
}
private final class NativePals:UIViewController,NativeEdged,UICollectionViewDataSource,UICollectionViewDelegate,UITextFieldDelegate,UIViewControllerTransitioningDelegate {
    func tall(_ safe:CGFloat,_ high:CGFloat,_ grown:Bool)->CGFloat {grown ? high-max(54,view.window?.safeAreaInsets.top ?? 54)-6:min(high*0.56,560)}
    var roll:UIScrollView? {grid}
    private let grabber=UIView()
    func presentationController(forPresented presented:UIViewController,presenting:UIViewController?,source:UIViewController)->UIPresentationController? {NativeEdgeSheet(presentedViewController:presented,presenting:presenting)}
    func animationController(forPresented presented:UIViewController,presenting:UIViewController,source:UIViewController)->UIViewControllerAnimatedTransitioning? {NativeEdgeSlide(up:true)}
    func animationController(forDismissed dismissed:UIViewController)->UIViewControllerAnimatedTransitioning? {NativeEdgeSlide(up:false)}
    var over:(()->Void)?
    override func viewDidDisappear(_ animated:Bool){super.viewDidDisappear(animated);if isBeingDismissed || presentingViewController==nil {over?();over=nil}}
    private struct Pal {let id:Int,name:String,nick:String,first:String,tone:UIColor,pic:String}
    private final class Face:UICollectionViewCell {
        let round=UIImageView(),letters=UILabel(),name=UILabel(),mark=UIImageView(),ring=UIView()
        override init(frame:CGRect){
            super.init(frame:frame)
            for v in [ring,round,letters,mark,name] as [UIView] {contentView.addSubview(v)}
            round.contentMode = .scaleAspectFill;round.clipsToBounds=true;round.layer.cornerRadius=32
            letters.font = .systemFont(ofSize:23,weight:.semibold);letters.textColor = .white;letters.textAlignment = .center
            ring.layer.cornerRadius=34;ring.layer.borderWidth=2.5;ring.alpha=0
            mark.image=UIImage(systemName:"checkmark.circle.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:22,weight:.semibold));mark.contentMode = .center;mark.backgroundColor = .white;mark.layer.cornerRadius=11.5;mark.clipsToBounds=true;mark.alpha=0
            name.font = .systemFont(ofSize:12.5);name.textColor = .label;name.textAlignment = .center;name.numberOfLines=2;name.lineBreakMode = .byTruncatingTail
            isAccessibilityElement=true
        }
        required init?(coder:NSCoder){nil}
        override func layoutSubviews(){
            super.layoutSubviews();let x=bounds.midX
            for v in [round,letters] as [UIView] {v.bounds=CGRect(x:0,y:0,width:64,height:64);v.center=CGPoint(x:x,y:36)}
            ring.bounds=CGRect(x:0,y:0,width:68,height:68);ring.center=CGPoint(x:x,y:36)
            mark.bounds=CGRect(x:0,y:0,width:23,height:23);mark.center=CGPoint(x:x+23,y:59)
            let s=name.sizeThatFits(CGSize(width:bounds.width-4,height:40));name.frame=CGRect(x:2,y:76,width:bounds.width-4,height:min(34,ceil(s.height)))
        }
        func choose(_ on:Bool,_ soft:Bool){
            accessibilityTraits=on ? [.button,.selected]:.button
            let go={let t=on ? CGAffineTransform(scaleX:0.86,y:0.86):.identity;self.round.transform=t;self.letters.transform=t;self.ring.alpha=on ? 1:0;self.mark.alpha=on ? 1:0;self.mark.transform=on ? .identity:CGAffineTransform(scaleX:0.3,y:0.3)}
            if soft,!UIAccessibility.isReduceMotionEnabled {UIView.animate(withDuration:0.34,delay:0,usingSpringWithDamping:0.62,initialSpringVelocity:0.3,options:[.allowUserInteraction,.beginFromCurrentState],animations:go)} else {go()}
        }
    }
    private static let pictures:NSCache<NSString,UIImage>={let c=NSCache<NSString,UIImage>();c.countLimit=200;return c}()
    private var all:[Pal]=[],seen:[Pal]=[],on:[Int]=[]
    private let words:[String:String],tint:UIColor,find=UISearchTextField(),note=UITextField(),send=UIButton(type:.system),foot=UIView(),heading=UILabel(),none=UILabel()
    private var grid:UICollectionView!,footHeight:NSLayoutConstraint!;private let every=UIButton(type:.system)
    var sent:(([Int],String)->Void)?
    init(_ v:[String:Any]){
        words=v.compactMapValues{$0 as? String};tint=nativeColor(v["tint"] as? String,.systemBlue)
        super.init(nibName:nil,bundle:nil)
        overrideUserInterfaceStyle=v["dark"] as? Bool == true ? .dark:.light
        all=(v["list"] as? [[String:Any]] ?? []).map{Pal(id:($0["id"] as? NSNumber)?.intValue ?? 0,name:$0["name"] as? String ?? "",nick:$0["nick"] as? String ?? "",first:$0["ini"] as? String ?? "",tone:nativeColor($0["tone"] as? String,.systemGray),pic:$0["pic"] as? String ?? "")};seen=all
        modalPresentationStyle = .custom;transitioningDelegate=self
    }
    required init?(coder:NSCoder){nil}
    override func viewDidLoad(){
        super.viewDidLoad();view.tintColor=tint
        view.backgroundColor=overrideUserInterfaceStyle == .dark ? UIColor(red:0.11,green:0.11,blue:0.118,alpha:1):.white
        view.layer.cornerRadius=nativeHasGlass ? 34:14;view.layer.cornerCurve = .continuous;view.layer.maskedCorners=[.layerMinXMinYCorner,.layerMaxXMinYCorner];view.clipsToBounds=true
        grabber.backgroundColor = .tertiaryLabel;grabber.layer.cornerRadius=2.5;view.addSubview(grabber)
        heading.text=words["title"];heading.font = .systemFont(ofSize:17,weight:.semibold);heading.textAlignment = .center;heading.accessibilityTraits = .header
        find.placeholder=words["search"];find.autocorrectionType = .no;find.autocapitalizationType = .none;find.returnKeyType = .done;find.delegate=self;find.addTarget(self,action:#selector(typed),for:.editingChanged)
        find.layer.cornerRadius=19;find.clipsToBounds=true
        let flow=UICollectionViewFlowLayout();flow.minimumInteritemSpacing=0;flow.minimumLineSpacing=8;flow.sectionInset=UIEdgeInsets(top:6,left:10,bottom:20,right:10)
        grid=UICollectionView(frame:.zero,collectionViewLayout:flow);grid.backgroundColor = .clear;grid.alwaysBounceVertical=true;grid.keyboardDismissMode = .interactive;grid.dataSource=self;grid.delegate=self;grid.register(Face.self,forCellWithReuseIdentifier:"f")
        none.text=words["none"];none.font = .systemFont(ofSize:15);none.textColor = .secondaryLabel;none.textAlignment = .center;none.isHidden = !all.isEmpty
        note.placeholder=words["hint"];note.font = .systemFont(ofSize:16);note.returnKeyType = .done;note.delegate=self;note.backgroundColor = .tertiarySystemFill;note.layer.cornerRadius=21
        note.leftView=UIView(frame:CGRect(x:0,y:0,width:15,height:1));note.leftViewMode = .always;note.rightView=UIView(frame:CGRect(x:0,y:0,width:12,height:1));note.rightViewMode = .always
        send.setTitle(words["send"],for:.normal);send.titleLabel?.font = .systemFont(ofSize:16,weight:.semibold);send.setTitleColor(.white,for:.normal);send.backgroundColor=tint;send.layer.cornerRadius=21;send.contentEdgeInsets=UIEdgeInsets(top:0,left:20,bottom:0,right:20)
        send.setContentCompressionResistancePriority(.required,for:.horizontal);send.setContentHuggingPriority(.required,for:.horizontal)
        send.addAction(UIAction{[weak self] _ in self?.go()},for:.touchUpInside)
        foot.alpha=0;foot.clipsToBounds=true
        every.setTitle(words["every"],for:.normal);every.titleLabel?.font = .systemFont(ofSize:16);every.isHidden=(words["every"] ?? "").isEmpty;every.addAction(UIAction{[weak self] _ in self?.whole()},for:.touchUpInside)
        if !every.isHidden {heading.textAlignment = .natural;every.setContentHuggingPriority(.required,for:.horizontal);every.setContentCompressionResistancePriority(.required,for:.horizontal)}
        let silent=(words["hint"] ?? "").isEmpty;note.isHidden=silent
        for v in [heading,find,grid,none,foot,every] as [UIView] {v.translatesAutoresizingMaskIntoConstraints=false;view.addSubview(v)}
        for v in [note,send] as [UIView] {v.translatesAutoresizingMaskIntoConstraints=false;foot.addSubview(v)}
        footHeight=foot.heightAnchor.constraint(equalToConstant:0)
        NSLayoutConstraint.activate([
            heading.topAnchor.constraint(equalTo:view.topAnchor,constant:22),heading.leadingAnchor.constraint(equalTo:view.leadingAnchor,constant:16),every.isHidden ? heading.trailingAnchor.constraint(equalTo:view.trailingAnchor,constant:-16):heading.trailingAnchor.constraint(equalTo:every.leadingAnchor,constant:-12),
            find.topAnchor.constraint(equalTo:heading.bottomAnchor,constant:12),find.leadingAnchor.constraint(equalTo:view.leadingAnchor,constant:16),find.trailingAnchor.constraint(equalTo:view.trailingAnchor,constant:-16),find.heightAnchor.constraint(equalToConstant:38),
            grid.topAnchor.constraint(equalTo:find.bottomAnchor,constant:8),grid.leadingAnchor.constraint(equalTo:view.leadingAnchor),grid.trailingAnchor.constraint(equalTo:view.trailingAnchor),grid.bottomAnchor.constraint(equalTo:foot.topAnchor),
            none.topAnchor.constraint(equalTo:grid.topAnchor,constant:36),none.centerXAnchor.constraint(equalTo:view.centerXAnchor),
            foot.leadingAnchor.constraint(equalTo:view.leadingAnchor),foot.trailingAnchor.constraint(equalTo:view.trailingAnchor),foot.bottomAnchor.constraint(equalTo:view.keyboardLayoutGuide.topAnchor),footHeight,
            note.leadingAnchor.constraint(equalTo:foot.leadingAnchor,constant:16),note.topAnchor.constraint(equalTo:foot.topAnchor,constant:8),note.heightAnchor.constraint(equalToConstant:42),silent ? send.leadingAnchor.constraint(equalTo:foot.leadingAnchor,constant:16):note.trailingAnchor.constraint(equalTo:send.leadingAnchor,constant:-10),
            every.trailingAnchor.constraint(equalTo:view.trailingAnchor,constant:-16),every.centerYAnchor.constraint(equalTo:heading.centerYAnchor),
            send.trailingAnchor.constraint(equalTo:foot.trailingAnchor,constant:-16),send.topAnchor.constraint(equalTo:note.topAnchor),send.heightAnchor.constraint(equalToConstant:42)
        ])
    }
    override func viewDidLayoutSubviews(){
        super.viewDidLayoutSubviews();grabber.frame=CGRect(x:view.bounds.midX-18,y:6,width:36,height:5);guard let flow=grid.collectionViewLayout as? UICollectionViewFlowLayout else{return}
        let w=grid.bounds.width-20,n=max(3,floor(w/86)),size=CGSize(width:floor(w/n),height:114);if w>60,flow.itemSize != size {flow.itemSize=size}
    }
    @objc private func typed(){
        let q=(find.text ?? "").trimmingCharacters(in:.whitespaces),plain=q.hasPrefix("@") ? String(q.dropFirst()):q
        seen=plain.isEmpty ? all:all.filter{$0.name.range(of:plain,options:[.caseInsensitive,.diacriticInsensitive]) != nil || $0.nick.range(of:plain,options:[.caseInsensitive,.anchored]) != nil}
        none.isHidden = !seen.isEmpty;grid.reloadData()
    }
    func textFieldDidBeginEditing(_ t:UITextField){(presentationController as? NativeEdgeSheet)?.grow(true)}
    func textFieldShouldReturn(_ t:UITextField)->Bool {t.resignFirstResponder();return true}
    func collectionView(_ c:UICollectionView,numberOfItemsInSection section:Int)->Int {seen.count}
    func collectionView(_ c:UICollectionView,cellForItemAt p:IndexPath)->UICollectionViewCell {
        let f=c.dequeueReusableCell(withReuseIdentifier:"f",for:p) as! Face,one=seen[p.item]
        f.name.text=one.name;f.accessibilityLabel=one.name;f.ring.layer.borderColor=tint.cgColor;f.mark.tintColor=tint
        let key="\(one.id)|\(one.pic.count)|\(one.pic.suffix(40))" as NSString,ready=Self.pictures.object(forKey:key)
        f.round.image=ready;f.round.backgroundColor=one.tone;f.letters.text=ready==nil ? one.first:"";f.tag=one.id
        if ready==nil,!one.pic.isEmpty {DispatchQueue.global(qos:.userInitiated).async{[weak f] in guard let i=nativeImage(one.pic) else{return};DispatchQueue.main.async{Self.pictures.setObject(i,forKey:key);if let f=f,f.tag==one.id {f.round.image=i;f.letters.text=""}}}}
        f.choose(on.contains(one.id),false);f.setNeedsLayout();return f
    }
    func collectionView(_ c:UICollectionView,didSelectItemAt p:IndexPath){
        c.deselectItem(at:p,animated:false);guard seen.indices.contains(p.item) else{return};let id=seen[p.item].id,was=on.isEmpty
        if let i=on.firstIndex(of:id) {on.remove(at:i)} else {on.append(id)}
        (c.cellForItem(at:p) as? Face)?.choose(on.contains(id),true);UISelectionFeedbackGenerator().selectionChanged()
        if was != on.isEmpty {footed()}
    }
    private func whole(){
        let full=all.allSatisfy{on.contains($0.id)},was=on.isEmpty;on=full ? []:all.map{$0.id};UISelectionFeedbackGenerator().selectionChanged()
        for p in grid.indexPathsForVisibleItems where seen.indices.contains(p.item) {(grid.cellForItem(at:p) as? Face)?.choose(on.contains(seen[p.item].id),true)}
        if was != on.isEmpty {footed()}
    }
    private func footed(){
        footHeight.constant=on.isEmpty ? 0:58
        UIView.animate(withDuration:0.32,delay:0,usingSpringWithDamping:0.9,initialSpringVelocity:0,options:[.allowUserInteraction,.beginFromCurrentState]){self.foot.alpha=self.on.isEmpty ? 0:1;self.view.layoutIfNeeded()}
    }
    private func go(){
        guard !on.isEmpty,let sent=sent else{return};let list=on,text=note.text ?? "",done=words["sent"] ?? "",over=view.window,dark=overrideUserInterfaceStyle;self.sent=nil;view.endEditing(true)
        if done.isEmpty {sent(list,text);UINotificationFeedbackGenerator().notificationOccurred(.success);dismiss(animated:true);return}
        dismiss(animated:true){sent(list,text);UINotificationFeedbackGenerator().notificationOccurred(.success);if let w=over {Self.say(done,w,dark)}}
    }
    // A short word that it is done.
    private static func say(_ t:String,_ w:UIWindow,_ dark:UIUserInterfaceStyle){
        guard !t.isEmpty else{return};let v=UIVisualEffectView(effect:UIBlurEffect(style:.systemThickMaterial)),l=UILabel();v.overrideUserInterfaceStyle=dark;l.text=t;l.font = .systemFont(ofSize:15,weight:.semibold);l.textAlignment = .center;v.contentView.addSubview(l)
        let s=l.intrinsicContentSize;v.frame=CGRect(x:(w.bounds.width-s.width-40)/2,y:w.bounds.height-w.safeAreaInsets.bottom-118,width:s.width+40,height:40);l.frame=v.bounds;v.layer.cornerRadius=20;v.clipsToBounds=true;v.isUserInteractionEnabled=false;v.alpha=0;v.transform=CGAffineTransform(translationX:0,y:10);w.addSubview(v)
        UIView.animate(withDuration:0.24){v.alpha=1;v.transform = .identity};UIView.animate(withDuration:0.3,delay:1.3,options:[],animations:{v.alpha=0},completion:{_ in v.removeFromSuperview()});UIAccessibility.post(notification:.announcement,argument:t)
    }
}
private final class NativeChatController:UIViewController, UITableViewDataSource,UITableViewDelegate,UITextViewDelegate,UITextFieldDelegate,UIGestureRecognizerDelegate,UIImagePickerControllerDelegate,UINavigationControllerDelegate,UIDocumentPickerDelegate {
    let chatID:Int
    // The chat moves under its bar, the bar stands.
    func stay(_ x:CGFloat,_ on:CGFloat){header.transform=x==0 ? .identity:CGAffineTransform(translationX:-x,y:0);header.alpha=on}
    func settle(){UIView.performWithoutAnimation{header.setNeedsLayout();header.contentView.setNeedsLayout();view.setNeedsLayout();view.layoutIfNeeded()}}
    func fileGo(_ v:[String:Any]){
        guard let key=v["key"] as? String,!key.isEmpty else{return}
        if let t=held?.twin,heldRow?.fileKey==key {t.paper.go(v["st"] as? String ?? "",(v["p"] as? NSNumber)?.doubleValue ?? 0,v["sub"] as? String ?? "",soft:true)}
        for p in table.indexPathsForVisibleRows ?? [] {if rows.indices.contains(p.row),rows[p.row].fileKey==key,let cell=table.cellForRow(at:p) as? NativeBubbleCell {cell.paper.go(v["st"] as? String ?? "",(v["p"] as? NSNumber)?.doubleValue ?? 0,v["sub"] as? String ?? "",soft:true)}}
    }
    private func pickFile(){let p=UIDocumentPickerViewController(forOpeningContentTypes:[.item],asCopy:true);p.delegate=self;p.overrideUserInterfaceStyle=darkMode ? .dark:.light;present(p,animated:true)}
    func documentPicker(_ controller:UIDocumentPickerViewController,didPickDocumentsAt urls:[URL]){
        guard let url=urls.first else{return};let name=url.lastPathComponent,type=UTType(filenameExtension:url.pathExtension)?.preferredMIMEType ?? ""
        DispatchQueue.global(qos:.userInitiated).async{[weak self] in
            let size=(try? url.resourceValues(forKeys:[.fileSizeKey]))?.fileSize ?? 0,data=size>20*1024*1024-4096 ? nil:try? Data(contentsOf:url);try? FileManager.default.removeItem(at:url)
            guard let data=data,data.count<=20*1024*1024-4096 else{if size>20*1024*1024-4096 {DispatchQueue.main.async{self?.tooBig()}};return}
            self?.sendFile(name,type,data)
        }
    }
    private func tooBig(){let a=UIAlertController(title:word("fileBig","Files up to 20 MB"),message:nil,preferredStyle:.alert);a.overrideUserInterfaceStyle=darkMode ? .dark:.light;a.addAction(UIAlertAction(title:"OK",style:.default));present(a,animated:true)}
    fileprivate func sendFile(_ name:String,_ type:String,_ data:Data){
        let step=786432;var k=0,i=0
        repeat {let part=data.subdata(in:i..<min(data.count,i+step)).base64EncodedString(),n=k;DispatchQueue.main.async{self.action?("filePart",["k":n,"part":part])};k += 1;i += step} while i<data.count
        let kb=Double(data.count)/1024,sample=word(kb<1024 ? "fileKB":"fileMB","").components(separatedBy:"1")
        DispatchQueue.main.async{
            let n:String=kb<1024 ? String(Int(max(1,kb.rounded()))):{let v=(kb/102.4).rounded()/10;return v==v.rounded() ? String(Int(v)):String(v).replacingOccurrences(of:".",with:self.word("fileDot","."))}()
            self.launch("","",["file":name,"fileKey":"","fileSub":sample.count==2 ? sample[0]+n+sample[1]:"","fileSt":"up","fileP":0.0,"type":type],from:self.input.convert(self.input.bounds,to:self.view))
        }
    }
    var action:((String,Any)->Void)?
    var onPanProgress:((CGFloat)->Void)?
    // What the system's header shows while this chat is open: the way back, and the call with the three dots in one plate.
    var barTurned:(()->Void)?
    var barHunts:Bool {hunting}
    var barWords:(String,String) {(word("back","Back"),word("close","Close"))}
    private var pairWide:NSLayoutConstraint?,duoWide:NSLayoutConstraint?,dotsHalf:[NSLayoutConstraint]=[]
    private let pair=UIView();private(set) lazy var barPair=UIBarButtonItem(customView:pair)
    func barBack(){goBack()}
    // The keyboard and the safe area must not resize a chat that is being swiped away.
    private let floorGuide=UILayoutGuide()
    private var liveEdges:[NSLayoutConstraint]=[],heldEdges:[NSLayoutConstraint]=[]
    private func holdGeometry(_ hold:Bool){
        guard hold != !heldEdges.isEmpty else{return}
        if hold {
            view.layoutIfNeeded()
            heldEdges=[floorGuide.topAnchor.constraint(equalTo:view.topAnchor,constant:floorGuide.layoutFrame.minY),header.heightAnchor.constraint(equalToConstant:header.bounds.height)]
            NSLayoutConstraint.deactivate(liveEdges);NSLayoutConstraint.activate(heldEdges)
        } else {
            NSLayoutConstraint.deactivate(heldEdges);heldEdges=[];NSLayoutConstraint.activate(liveEdges)
        }
        UIView.performWithoutAnimation{self.view.layoutIfNeeded()}
    }
    private func releaseGeometry(){
        guard view.transform.isIdentity,view.window != nil else{return}
        holdGeometry(false)
    }
    private var sendSource: (text:String, frame:CGRect, quote:CGRect?)?
    private var sendSourceGeneration = 0
    private var sendAnimator: UIViewPropertyAnimator?
    private var incomingFollowLink:CADisplayLink?
    private var incomingFollowFrom:CGFloat=0
    private var incomingFollowStart:CFTimeInterval=0
    private var incomingSettleFrames=0
    private var incomingPending:Set<Int>=[]
    private var flyingRow:Int?
    private var preparingSendMotion=false
    private var movingCells: [NativeBubbleCell] = []
    private var rows:[NativeMessage]=[]
    private var stableRunEnds:[Bool]=[]
    private let table=UITableView(frame:.zero,style:.plain), header=UIVisualEffectView(effect:nil)
    private var liveWallpaper:LiveWallpaperView?
    private let wallFrame=UIView()
    private var wallLeans=false
    var wallpaperRests=false {didSet {liveWallpaper?.paused=wallpaperRests}}
    private let wallpaper=UIImageView(), topGlass=UIVisualEffectView(effect:nil), bottomGlass=UIVisualEffectView(effect:nil)
    private var lastDockHeight:CGFloat=0
    private var backPanStart:CGFloat=0
    // Set while the chat slides out by itself after a swipe.
    var leaving=false,left=false,whenLeft:(()->Void)?
    private var layoutCache:[Int:NativeBubbleLayout]=[:]
    private var layoutCacheWidth:CGFloat=0
    private weak var swipeCell:NativeBubbleCell?
    private var swipeMessage:NativeMessage?, swipeReady=false
    private let topMask=CAGradientLayer(), bottomMask=CAGradientLayer()
    private var appearanceKey=""
    // Chosen on the "Animations" page: the jelly while scrolling, the flight of messages, the gradient that moves with the screen.
    private var bounce=true,flyMotion=true,sway=true,stayShift:CGFloat=0
    private var latestPayload:[String:Any]=[:]
    private var pendingNativeCount=0
    private var pendingNativeDeadline:TimeInterval=0
    private var replyGhost:UIView?
    private var flightQuoteBox:UIView?
    private var flightQuoteTarget:CGRect?
    private var lastFlightDX:CGFloat=0
    private var lastFlightDY:CGFloat=0
    private var flyingCell:UIView?
    private var deferredPayload:[String:Any]?
    private weak var hiddenBubbleCell:NativeBubbleCell?
    private var avatarKey=""
    private var glassViews:[UIVisualEffectView]=[],glassRims:[UIImageView]=[],wallNumber=0
    fileprivate let dots=UIButton(type:.system),phone=UIButton(type:.system),duo=UIView();private let crest=NativeCrest(),dotsGlyph=UIImageView(),phoneGlyph=UIImageView()
    // Search in the chat: its own field above, a counter and two arrows below.
    fileprivate let huntInput=UITextField();private let huntBox=UIView(),huntLens=UIImageView(),huntClose=UIButton(type:.system),huntCloseGlyph=UIImageView()
    private let huntCount=UIView(),huntLabel=UILabel(),huntUp=UIButton(type:.system),huntUpGlyph=UIImageView(),huntDown=UIButton(type:.system),huntDownGlyph=UIImageView()
    private var hunting=false,huntText="",huntHits:[Int]=[],huntAt=0,huntTimer:Timer?,menuKey=""
    private var leapOld:UIView?,leapTurn=0
    private var surfaces:[UIView] {[back,crest,attach,field,sendButton,duo,huntBox,huntClose,huntCount,huntUp,huntDown]}
    private var glyphs:[(Int,UIButton,UIImageView)] {[(0,back,backGlyph),(2,attach,attachGlyph),(7,huntClose,huntCloseGlyph),(9,huntUp,huntUpGlyph),(10,huntDown,huntDownGlyph)]}
    private let backGlyph=UIImageView(), attachGlyph=UIImageView(), sendGlyph=UIImageView()
    private var darkMode=false
    private var wallKey="",hourWall=""
    private let dock=UIVisualEffectView(effect:nil), field=UIView(), input=UITextView(), placeholder=UILabel()
    private let typingDots=ITTypingDots()
    private var statusLimit:NSLayoutConstraint!,statusStart:NSLayoutConstraint!,statusBack:NSLayoutConstraint!
    // Arabic, Persian and Hebrew read from the right: there the picture stands at the right of the pill and the name before it.
    private var fromLeft:[NSLayoutConstraint]=[],fromRight:[NSLayoutConstraint]=[],headRight=false;private weak var headNames:UIStackView?
    private func turnHead(_ right:Bool){guard right != headRight else{return};headRight=right;NSLayoutConstraint.deactivate(right ? fromLeft:fromRight);NSLayoutConstraint.activate(right ? fromRight:fromLeft);headNames?.alignment=right ? .trailing:.leading;name.textAlignment=right ? .right:.natural;status.textAlignment=right ? .right:.natural}
    private let name=UILabel(), status=UILabel(), avatar=UIButton(type:.system), back=UIButton(type:.system), sendButton=UIButton(type:.system), attach=UIButton(type:.system)
    private let replyBar=UIView(), replyTitle=UILabel(), replyText=UILabel(), replyRail=UIView(), replyClose=UIButton(type:.system), replyThumbnail=UIImageView()
    private var inputHeight:NSLayoutConstraint!, replyHeight:NSLayoutConstraint!, replyTop:NSLayoutConstraint!, hasApplied=false
    private var outgoingMeta=UIColor.secondaryLabel
    private var inColor=UIColor.white,outColor=UIColor(red:0.83,green:0.91,blue:0.98,alpha:1),ink=UIColor.label,accent=UIColor.systemBlue
    private var lastRowsKey="", lastTableHeight:CGFloat=0, adjusting=false, draftTimer:Timer?
    private let sendHaptic=UIImpactFeedbackGenerator(style:.soft),swipeHaptic=UIImpactFeedbackGenerator(style:.medium)
    private let attachmentBar=UIView(),attachmentThumbnail=UIImageView(),attachmentClose=UIButton(type:.system)
    private var attachmentHeight:NSLayoutConstraint!
    private var pendingPhoto="",photoTint=""
    private var replying=false
    private var exactReplyQuote="",exactReplyImage=""
    // An answer to a moment out of the notifications: it stands over the field from the start.
    private var answerKey="",answerPost="",answerWords="",answerBare=false,answerTale=false
    // Persist the user's scroll intent across UIKit's intermediate keyboard layouts.
    private var bottomPinned = true
    // The list is taller than the screen so rows stay alive while it rides with the keyboard.
    private let overscan:CGFloat=400
    private var tableTop:CGFloat{-overscan}
    private var tableBottom:CGFloat{view.bounds.height+overscan}
    private let jump=NativeJumpButton(),datePill=NativeDatePill(),replyMark=NativeReplyMark()
    private var dayRows:[Int]=[],coveredRow:Int?
    private var dateActive=false,dateShown=false,dateGeneration=0
    private var jumping=false,unseen=0
    private var followDuration:CFTimeInterval=0.285,followSpring=false
    init(id:Int){chatID=id;super.init(nibName:nil,bundle:nil)}
    required init?(coder:NSCoder){fatalError()}
    override func viewDidLoad(){
        super.viewDidLoad()
        view.backgroundColor=UIColor(red:0.88,green:0.92,blue:0.96,alpha:1)
        // The wallpaper may be a little larger than the screen and lean with the hand; its frame cuts what stands out.
        wallFrame.translatesAutoresizingMaskIntoConstraints=false;wallFrame.clipsToBounds=true;wallFrame.isUserInteractionEnabled=false;view.addSubview(wallFrame)
        wallpaper.translatesAutoresizingMaskIntoConstraints=false;wallpaper.contentMode = .scaleAspectFill;wallpaper.clipsToBounds=true;wallFrame.addSubview(wallpaper)
        for (inner,outer) in [(wallFrame,view!),(wallpaper,wallFrame)] {NSLayoutConstraint.activate([inner.topAnchor.constraint(equalTo:outer.topAnchor),inner.bottomAnchor.constraint(equalTo:outer.bottomAnchor),inner.leadingAnchor.constraint(equalTo:outer.leadingAnchor),inner.trailingAnchor.constraint(equalTo:outer.trailingAnchor)])}
        table.translatesAutoresizingMaskIntoConstraints=false;table.backgroundColor = .clear;table.separatorStyle = .none
        table.register(NativeBubbleCell.self,forCellReuseIdentifier:"bubble");table.dataSource=self;table.delegate=self
        table.rowHeight=44;table.estimatedRowHeight=0;table.contentInsetAdjustmentBehavior = .never
        table.keyboardDismissMode = .interactive;table.scrollsToTop=false;input.scrollsToTop=false;table.showsVerticalScrollIndicator=false;table.alwaysBounceVertical=true
        view.addSubview(table)
        for glass in [topGlass,bottomGlass]{glass.translatesAutoresizingMaskIntoConstraints=false;glass.isUserInteractionEnabled=false;glass.clipsToBounds=true;view.addSubview(glass)}
        topMask.colors=[UIColor.black.cgColor,UIColor.black.cgColor,UIColor.clear.cgColor];topMask.locations=[0,0.30,1];let topMaskView=UIView();topMaskView.layer.addSublayer(topMask);topGlass.mask=topMaskView
        bottomMask.colors=[UIColor.clear.cgColor,UIColor.black.cgColor,UIColor.black.cgColor];bottomMask.locations=[0,0.55,1];let bottomMaskView=UIView();bottomMaskView.layer.addSublayer(bottomMask);bottomGlass.mask=bottomMaskView
        for v in [header,dock]{v.translatesAutoresizingMaskIntoConstraints=false;view.addSubview(v)}
        let statusLine=UIView()
        status.translatesAutoresizingMaskIntoConstraints=false
        typingDots.translatesAutoresizingMaskIntoConstraints=false
        statusLine.addSubview(status)
        statusLine.addSubview(typingDots)
        typingDots.isHidden=true
        let titles=UIStackView(arrangedSubviews:[name,statusLine]);titles.axis = .vertical;titles.alignment = .leading;titles.spacing=0;titles.isLayoutMarginsRelativeArrangement=true;titles.layoutMargins=UIEdgeInsets(top:4,left:0,bottom:4,right:0)
        titles.translatesAutoresizingMaskIntoConstraints=false;titles.isUserInteractionEnabled=false;crest.addSubview(titles)
        let snug=titles.widthAnchor.constraint(equalToConstant:0);snug.priority=UILayoutPriority(50);snug.isActive=true
        name.font = .systemFont(ofSize:16,weight:.semibold);name.lineBreakMode = .byTruncatingTail
        status.font = .systemFont(ofSize:13)
        status.textAlignment = .natural
        status.lineBreakMode = .byTruncatingTail
        status.adjustsFontSizeToFitWidth=true
        status.minimumScaleFactor=0.68
        status.baselineAdjustment = .alignCenters
        status.allowsDefaultTighteningForTruncation=true
        statusLimit=status.widthAnchor.constraint(lessThanOrEqualTo:statusLine.widthAnchor)
        statusStart=status.leftAnchor.constraint(equalTo:statusLine.leftAnchor)
        NSLayoutConstraint.activate([
            titles.heightAnchor.constraint(equalToConstant:44),
            name.heightAnchor.constraint(equalToConstant:20),
            name.widthAnchor.constraint(lessThanOrEqualTo:titles.widthAnchor),
            statusLine.widthAnchor.constraint(equalTo:titles.widthAnchor),
            statusLine.heightAnchor.constraint(equalToConstant:16),
            status.centerYAnchor.constraint(equalTo:statusLine.centerYAnchor,constant:-2),
            status.heightAnchor.constraint(equalToConstant:16),
            statusLimit,
            typingDots.widthAnchor.constraint(equalToConstant:17),
            typingDots.heightAnchor.constraint(equalToConstant:10),
            typingDots.centerYAnchor.constraint(equalTo:status.centerYAnchor)
        ])
        backGlyph.image=nativeSoftArrow(right:false,side:24,line:2.5);back.layer.cornerRadius=21;back.clipsToBounds=true;back.addTarget(self,action:#selector(goBack),for:.touchUpInside)
        avatar.layer.cornerRadius=18;avatar.clipsToBounds=true;avatar.isUserInteractionEnabled=false;avatar.titleLabel?.font = .systemFont(ofSize:14,weight:.semibold)
        crest.layer.cornerRadius=22;crest.addTarget(self,action:#selector(openProfile),for:.touchUpInside)
        duo.layer.cornerRadius=21;duo.clipsToBounds=true;dots.showsMenuAsPrimaryAction=true;phone.addTarget(self,action:#selector(ring),for:.touchUpInside)
        for b in [phone,dots] {b.translatesAutoresizingMaskIntoConstraints=false;(nativeTopBar ? pair:duo).addSubview(b)}
        let twins:UIView=nativeTopBar ? pair:duo,tall:CGFloat=nativeTopBar ? 44:42,far:CGFloat=nativeTopBar ? 16:10
        if nativeTopBar {back.isHidden=true;duo.isHidden=true;huntClose.isHidden=true;let w=pair.widthAnchor.constraint(equalToConstant:82);pairWide=w;NSLayoutConstraint.activate([w,pair.heightAnchor.constraint(equalToConstant:36)])}
        func sign(_ name:String,_ size:CGFloat,_ weight:UIImage.SymbolWeight = .semibold)->UIImage? {UIImage(systemName:name,withConfiguration:UIImage.SymbolConfiguration(pointSize:size,weight:weight))?.withRenderingMode(.alwaysTemplate)}
        dotsGlyph.image=sign("ellipsis",19);phoneGlyph.image=sign("phone",19,.medium)
        for b in [back,crest,duo] as [UIView] {b.translatesAutoresizingMaskIntoConstraints=false;header.contentView.addSubview(b)}
        avatar.translatesAutoresizingMaskIntoConstraints=false;crest.addSubview(avatar)
        // the search bars
        huntBox.layer.cornerRadius=21;huntClose.layer.cornerRadius=21;huntCloseGlyph.image=sign("xmark",16);huntClose.addTarget(self,action:#selector(endHunt),for:.touchUpInside)
        huntLens.image=sign("magnifyingglass",16,.medium);huntLens.contentMode = .center
        huntInput.font = .systemFont(ofSize:17);huntInput.returnKeyType = .search;huntInput.clearButtonMode = .whileEditing;huntInput.autocorrectionType = .no;huntInput.delegate=self;huntInput.addTarget(self,action:#selector(huntTyped),for:.editingChanged)
        huntLabel.font = .monospacedDigitSystemFont(ofSize:15,weight:.medium);huntLabel.textAlignment = .center;huntCount.layer.cornerRadius=20
        for (b,g,name,act) in [(huntUp,huntUpGlyph,"chevron.up",#selector(huntOlder)),(huntDown,huntDownGlyph,"chevron.down",#selector(huntNewer))] {b.layer.cornerRadius=20;b.clipsToBounds=true;g.image=sign(name,17);b.addTarget(self,action:act,for:.touchUpInside)}
        for v in [huntLens,huntInput] {v.translatesAutoresizingMaskIntoConstraints=false;huntBox.addSubview(v)}
        huntLabel.translatesAutoresizingMaskIntoConstraints=false;huntCount.addSubview(huntLabel)
        for v in [huntBox,huntClose] {v.translatesAutoresizingMaskIntoConstraints=false;header.contentView.addSubview(v)}
        for v in [huntCount,huntUp,huntDown] {v.translatesAutoresizingMaskIntoConstraints=false;dock.contentView.addSubview(v)}
        for v in [huntBox,huntClose,huntCount,huntUp,huntDown] {v.alpha=0;v.isHidden=true}
        field.translatesAutoresizingMaskIntoConstraints=false;field.layer.cornerRadius=20;dock.contentView.addSubview(field)
        input.translatesAutoresizingMaskIntoConstraints=false;input.backgroundColor = .clear;input.font = .systemFont(ofSize:17)
        input.textContainerInset=UIEdgeInsets(top:9,left:12,bottom:9,right:12);input.textContainer.lineFragmentPadding=0
        input.isScrollEnabled=false;input.delegate=self;input.inputAssistantItem.leadingBarButtonGroups=[];input.inputAssistantItem.trailingBarButtonGroups=[]
        // The person's own keyboard settings decide: word suggestions, corrections, capitals.
        input.autocorrectionType = .default;input.spellCheckingType = .default;input.autocapitalizationType = .sentences
        field.addSubview(input)
        placeholder.translatesAutoresizingMaskIntoConstraints=false;placeholder.font = .systemFont(ofSize:17);placeholder.textColor = .placeholderText;placeholder.isUserInteractionEnabled=false;field.addSubview(placeholder)
        attach.translatesAutoresizingMaskIntoConstraints=false;attachGlyph.image=UIImage(systemName:"plus",withConfiguration:UIImage.SymbolConfiguration(pointSize:19,weight:.medium))?.withRenderingMode(.alwaysTemplate);attach.layer.cornerRadius=20;attach.addTarget(self,action:#selector(chooseAttachment),for:.touchUpInside);dock.contentView.addSubview(attach)
        sendButton.translatesAutoresizingMaskIntoConstraints=false;sendButton.layer.cornerRadius=20;sendGlyph.image=nativePlane(25);sendButton.addTarget(self,action:#selector(sendText),for:.touchUpInside);dock.contentView.addSubview(sendButton)
        replyBar.translatesAutoresizingMaskIntoConstraints=false;replyBar.layer.cornerRadius=8;replyBar.clipsToBounds=true;replyBar.alpha=0;field.addSubview(replyBar)
        replyTitle.font = .systemFont(ofSize:15,weight:.medium);replyText.font = .systemFont(ofSize:15);replyText.lineBreakMode = .byTruncatingTail
        replyClose.addTarget(self,action:#selector(cancelReply),for:.touchUpInside)
        replyThumbnail.contentMode = .scaleAspectFill;replyThumbnail.clipsToBounds=true;replyThumbnail.layer.cornerRadius=5;replyThumbnail.isHidden=true
        for v in [replyRail,replyThumbnail,replyTitle,replyText,replyClose] {replyBar.addSubview(v)}
        replyRail.layer.cornerRadius=1;replyRail.translatesAutoresizingMaskIntoConstraints=false
        NSLayoutConstraint.activate([replyRail.leadingAnchor.constraint(equalTo:replyBar.leadingAnchor,constant:5),replyRail.topAnchor.constraint(equalTo:replyBar.topAnchor,constant:4),replyRail.heightAnchor.constraint(equalToConstant:36),replyRail.widthAnchor.constraint(equalToConstant:2)])
        replyRail.isUserInteractionEnabled=false
        replyMark.isHidden=true;view.addSubview(replyMark)
        datePill.alpha=0;view.insertSubview(datePill,belowSubview:header)
        jump.set(false,animated:false);jump.addTarget(self,action:#selector(jumpToLatest),for:.touchUpInside);view.insertSubview(jump,belowSubview:dock)
        replyHeight=replyBar.heightAnchor.constraint(equalToConstant:0);replyHeight.isActive=true
        replyTop=replyBar.topAnchor.constraint(equalTo:field.topAnchor,constant:0);replyTop.isActive=true
        attachmentBar.translatesAutoresizingMaskIntoConstraints=false;attachmentBar.isHidden=true;field.addSubview(attachmentBar)
        attachmentThumbnail.contentMode = .scaleAspectFill;attachmentThumbnail.clipsToBounds=true;attachmentThumbnail.layer.cornerRadius=10;attachmentThumbnail.isUserInteractionEnabled=true;attachmentThumbnail.isAccessibilityElement=true;attachmentThumbnail.accessibilityTraits=[.image,.button];attachmentThumbnail.accessibilityLabel="Preview photo";attachmentBar.addSubview(attachmentThumbnail)
        attachmentThumbnail.addGestureRecognizer(UITapGestureRecognizer(target:self,action:#selector(openPendingPhoto)))
        attachmentClose.accessibilityLabel="Remove photo";attachmentClose.addTarget(self,action:#selector(removePendingPhoto),for:.touchUpInside);attachmentBar.addSubview(attachmentClose)
        attachmentHeight=attachmentBar.heightAnchor.constraint(equalToConstant:0);attachmentHeight.isActive=true
        sendHaptic.prepare()
        inputHeight=input.heightAnchor.constraint(equalToConstant:40);inputHeight.isActive=true
        view.keyboardLayoutGuide.followsUndockedKeyboard=false
        let guide=floorGuide;view.addLayoutGuide(guide)
        liveEdges=[guide.topAnchor.constraint(equalTo:view.keyboardLayoutGuide.topAnchor),header.bottomAnchor.constraint(equalTo:view.safeAreaLayoutGuide.topAnchor,constant:48)]
        // The pill is as wide as the name and the status need, in the middle of the screen.
        let roomy=crest.widthAnchor.constraint(greaterThanOrEqualToConstant:190);roomy.priority=UILayoutPriority(690)
        let middle=crest.centerXAnchor.constraint(equalTo:header.contentView.centerXAnchor);middle.priority=UILayoutPriority(700)
        let wide=duo.widthAnchor.constraint(equalToConstant:90);duoWide=wide;dotsHalf=[dots.leadingAnchor.constraint(equalTo:twins.centerXAnchor)];NSLayoutConstraint.activate([wide]+dotsHalf)
        NSLayoutConstraint.activate(liveEdges+[guide.leadingAnchor.constraint(equalTo:view.leadingAnchor),guide.widthAnchor.constraint(equalToConstant:0),guide.heightAnchor.constraint(equalToConstant:0)])
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo:view.topAnchor),header.leadingAnchor.constraint(equalTo:view.leadingAnchor),header.trailingAnchor.constraint(equalTo:view.trailingAnchor),
            back.leadingAnchor.constraint(equalTo:header.contentView.leadingAnchor,constant:far),back.widthAnchor.constraint(equalToConstant:tall),back.heightAnchor.constraint(equalToConstant:tall),back.bottomAnchor.constraint(equalTo:header.contentView.bottomAnchor,constant:nativeTopBar ? -4:-2),
            middle,roomy,crest.heightAnchor.constraint(equalToConstant:44),crest.centerYAnchor.constraint(equalTo:back.centerYAnchor),
            crest.leadingAnchor.constraint(greaterThanOrEqualTo:back.trailingAnchor,constant:8),crest.trailingAnchor.constraint(lessThanOrEqualTo:duo.leadingAnchor,constant:nativeTopBar ? -6:-8),
            avatar.centerYAnchor.constraint(equalTo:crest.centerYAnchor),avatar.widthAnchor.constraint(equalToConstant:36),avatar.heightAnchor.constraint(equalToConstant:36),
            titles.centerYAnchor.constraint(equalTo:crest.centerYAnchor),
            duo.trailingAnchor.constraint(equalTo:header.contentView.trailingAnchor,constant:-far),duo.heightAnchor.constraint(equalToConstant:tall),duo.centerYAnchor.constraint(equalTo:back.centerYAnchor),
            phone.leadingAnchor.constraint(equalTo:twins.leadingAnchor,constant:nativeTopBar ? 0:2),phone.topAnchor.constraint(equalTo:twins.topAnchor),phone.bottomAnchor.constraint(equalTo:twins.bottomAnchor),phone.trailingAnchor.constraint(equalTo:twins.centerXAnchor),
            dots.topAnchor.constraint(equalTo:twins.topAnchor),dots.bottomAnchor.constraint(equalTo:twins.bottomAnchor),dots.trailingAnchor.constraint(equalTo:twins.trailingAnchor,constant:nativeTopBar ? 0:-2),
            huntBox.leadingAnchor.constraint(equalTo:header.contentView.leadingAnchor,constant:far),huntBox.trailingAnchor.constraint(equalTo:huntClose.leadingAnchor,constant:-8),huntBox.heightAnchor.constraint(equalToConstant:tall),huntBox.centerYAnchor.constraint(equalTo:back.centerYAnchor),
            huntClose.trailingAnchor.constraint(equalTo:duo.trailingAnchor),huntClose.widthAnchor.constraint(equalToConstant:tall),huntClose.heightAnchor.constraint(equalToConstant:tall),huntClose.centerYAnchor.constraint(equalTo:back.centerYAnchor),
            huntLens.leadingAnchor.constraint(equalTo:huntBox.leadingAnchor,constant:12),huntLens.widthAnchor.constraint(equalToConstant:22),huntLens.centerYAnchor.constraint(equalTo:huntBox.centerYAnchor),
            huntInput.leadingAnchor.constraint(equalTo:huntLens.trailingAnchor,constant:7),huntInput.trailingAnchor.constraint(equalTo:huntBox.trailingAnchor,constant:-10),huntInput.topAnchor.constraint(equalTo:huntBox.topAnchor),huntInput.bottomAnchor.constraint(equalTo:huntBox.bottomAnchor),
            huntCount.leadingAnchor.constraint(equalTo:dock.contentView.leadingAnchor,constant:12),huntCount.heightAnchor.constraint(equalToConstant:40),huntCount.bottomAnchor.constraint(equalTo:field.bottomAnchor),
            huntLabel.leadingAnchor.constraint(equalTo:huntCount.leadingAnchor,constant:16),huntLabel.trailingAnchor.constraint(equalTo:huntCount.trailingAnchor,constant:-16),huntLabel.centerYAnchor.constraint(equalTo:huntCount.centerYAnchor),
            huntDown.trailingAnchor.constraint(equalTo:dock.contentView.trailingAnchor,constant:-12),huntDown.widthAnchor.constraint(equalToConstant:40),huntDown.heightAnchor.constraint(equalToConstant:40),huntDown.bottomAnchor.constraint(equalTo:field.bottomAnchor),
            huntUp.trailingAnchor.constraint(equalTo:huntDown.leadingAnchor,constant:-8),huntUp.widthAnchor.constraint(equalToConstant:40),huntUp.heightAnchor.constraint(equalToConstant:40),huntUp.bottomAnchor.constraint(equalTo:field.bottomAnchor),
            table.topAnchor.constraint(equalTo:view.topAnchor,constant:-overscan),table.leadingAnchor.constraint(equalTo:view.leadingAnchor),table.trailingAnchor.constraint(equalTo:view.trailingAnchor),table.bottomAnchor.constraint(equalTo:view.bottomAnchor,constant:overscan),
            topGlass.leadingAnchor.constraint(equalTo:view.leadingAnchor),topGlass.trailingAnchor.constraint(equalTo:view.trailingAnchor),topGlass.topAnchor.constraint(equalTo:view.topAnchor),topGlass.bottomAnchor.constraint(equalTo:header.bottomAnchor,constant:40),
            bottomGlass.leadingAnchor.constraint(equalTo:view.leadingAnchor),bottomGlass.trailingAnchor.constraint(equalTo:view.trailingAnchor),bottomGlass.topAnchor.constraint(equalTo:input.topAnchor,constant:-18),bottomGlass.bottomAnchor.constraint(equalTo:guide.topAnchor,constant:34),
            dock.leadingAnchor.constraint(equalTo:view.leadingAnchor),dock.trailingAnchor.constraint(equalTo:view.trailingAnchor),dock.bottomAnchor.constraint(equalTo:guide.topAnchor),
            replyBar.leadingAnchor.constraint(equalTo:field.leadingAnchor,constant:8),replyBar.trailingAnchor.constraint(equalTo:field.trailingAnchor,constant:-8),
            field.topAnchor.constraint(equalTo:dock.contentView.topAnchor,constant:6),field.leadingAnchor.constraint(equalTo:attach.trailingAnchor,constant:6),field.trailingAnchor.constraint(equalTo:sendButton.leadingAnchor,constant:-6),field.bottomAnchor.constraint(equalTo:dock.contentView.bottomAnchor,constant:-8),
            sendButton.trailingAnchor.constraint(equalTo:dock.contentView.trailingAnchor,constant:-12),sendButton.widthAnchor.constraint(equalToConstant:40),sendButton.heightAnchor.constraint(equalToConstant:40),sendButton.bottomAnchor.constraint(equalTo:field.bottomAnchor),
            attach.leadingAnchor.constraint(equalTo:dock.contentView.leadingAnchor,constant:12),attach.widthAnchor.constraint(equalToConstant:40),attach.heightAnchor.constraint(equalToConstant:40),attach.bottomAnchor.constraint(equalTo:field.bottomAnchor),
            input.leadingAnchor.constraint(equalTo:field.leadingAnchor),input.trailingAnchor.constraint(equalTo:field.trailingAnchor),input.topAnchor.constraint(equalTo:attachmentBar.bottomAnchor),input.bottomAnchor.constraint(equalTo:field.bottomAnchor),
            attachmentBar.leadingAnchor.constraint(equalTo:field.leadingAnchor,constant:10),attachmentBar.trailingAnchor.constraint(equalTo:field.trailingAnchor,constant:-10),attachmentBar.topAnchor.constraint(equalTo:replyBar.bottomAnchor),
            placeholder.leadingAnchor.constraint(equalTo:input.leadingAnchor,constant:12),placeholder.topAnchor.constraint(equalTo:input.topAnchor,constant:9)
        ])
        let rest:CGFloat=nativeTopBar ? 20:24;statusBack=status.rightAnchor.constraint(equalTo:statusLine.rightAnchor)
        fromLeft=[statusStart,typingDots.rightAnchor.constraint(equalTo:status.leftAnchor,constant:-4),avatar.leftAnchor.constraint(equalTo:crest.leftAnchor,constant:5),titles.leftAnchor.constraint(equalTo:avatar.rightAnchor,constant:8),titles.rightAnchor.constraint(equalTo:crest.rightAnchor,constant:-rest)]
        fromRight=[statusBack,typingDots.leftAnchor.constraint(equalTo:status.rightAnchor,constant:4),avatar.rightAnchor.constraint(equalTo:crest.rightAnchor,constant:-5),titles.rightAnchor.constraint(equalTo:avatar.leftAnchor,constant:-8),titles.leftAnchor.constraint(equalTo:crest.leftAnchor,constant:rest)]
        headNames=titles;NSLayoutConstraint.activate(fromLeft)
        if nativeSoftEdges(table,top:header) {topGlass.isHidden=true}
        let swipe=UIPanGestureRecognizer(target:self,action:#selector(panBack(_:)));swipe.delegate=self;view.addGestureRecognizer(swipe)
        let replySwipe=UIPanGestureRecognizer(target:self,action:#selector(swipeReply(_:)));replySwipe.maximumNumberOfTouches=1;replySwipe.delegate=self;table.addGestureRecognizer(replySwipe);table.panGestureRecognizer.require(toFail:replySwipe);table.panGestureRecognizer.require(toFail:swipe)
        let hold=UILongPressGestureRecognizer(target:self,action:#selector(holdMessage(_:)));hold.minimumPressDuration=0.3;table.addGestureRecognizer(hold)
        let emptyTap=UITapGestureRecognizer(target:self,action:#selector(dismissKeyboardOnTap(_:)));emptyTap.cancelsTouchesInView=false;emptyTap.delegate=self;table.addGestureRecognizer(emptyTap)
        for surface in surfaces {
            let glass=UIVisualEffectView(effect:UIBlurEffect(style:.systemThinMaterial))
            glass.isUserInteractionEnabled=false;glass.frame=surface.bounds;glass.autoresizingMask=[.flexibleWidth,.flexibleHeight]
            surface.insertSubview(glass,at:0);surface.clipsToBounds=surface !== crest;if surface===crest {glass.layer.cornerRadius=22;glass.clipsToBounds=true}
            let rim=nativeRimView(surface.layer.cornerRadius,glass.contentView.bounds);glass.contentView.addSubview(rim)
            glassViews.append(glass);glassRims.append(rim)
        }
        for (button,glyph) in glyphs.map({($0.1,$0.2)})+[(sendButton,sendGlyph),(dots,dotsGlyph),(phone,phoneGlyph)] {
            glyph.translatesAutoresizingMaskIntoConstraints=false;glyph.contentMode = .scaleAspectFit;glyph.isUserInteractionEnabled=false
            button.addSubview(glyph)
            NSLayoutConstraint.activate([glyph.centerXAnchor.constraint(equalTo:button.centerXAnchor),glyph.centerYAnchor.constraint(equalTo:button.centerYAnchor),glyph.widthAnchor.constraint(equalToConstant:24),glyph.heightAnchor.constraint(equalToConstant:24)])
        }
        refreshSend();sendButton.addGestureRecognizer(micHold)
        NotificationCenter.default.addObserver(self,selector:#selector(voiceMoved),name:NativeVoicePlayer.moved,object:nil);NotificationCenter.default.addObserver(self,selector:#selector(voiceAway),name:UIApplication.willResignActiveNotification,object:nil);NotificationCenter.default.addObserver(self,selector:#selector(callCame),name:CallDesk.began,object:nil);NotificationCenter.default.addObserver(self,selector:#selector(voiceBack),name:UIApplication.didBecomeActiveNotification,object:nil)
    }
    func apply(_ data:[String:Any], optimistic:Bool=false) {
        loadViewIfNeeded()
        view.layoutIfNeeded()
        let rawRows=(data["rows"] as? [[String:Any]] ?? [])
        if !optimistic && rawRows.count < pendingNativeCount && Date().timeIntervalSince1970 < pendingNativeDeadline {return}
        if !optimistic && sendAnimator != nil {deferredPayload=data;return}
        if !optimistic {pendingNativeCount=0}
        latestPayload=data;let partWas=part,turned=takeParts(data);var partOld:UIView?=nil
        if turned {stopSendMotion(growing:true);stopIncomingFollow();calmJelly();let stage:UIView=partWas != 2 ? partsShelf ?? table:table;if let shot=stage.snapshotView(afterScreenUpdates:false) {shot.frame=stage.frame;shot.isUserInteractionEnabled=false;view.insertSubview(shot,aboveSubview:partsShelf ?? table);partOld=shot};bottomPinned=part==2;hasApplied=false}
        bounce=data["bounce"] as? Bool ?? true;flyMotion=data["motion"] as? Bool ?? true;if !bounce {calmJelly()}
        sway=data["sway"] as? Bool ?? true
        attachmentThumbnail.accessibilityLabel=word("view","Preview photo")
        attachmentClose.accessibilityLabel=word("remove","Remove photo")
        let dark=data["dark"] as? Bool ?? false
        let wall=(data["wall"] as? NSNumber)?.intValue ?? 0
        let icons=(data["wallIcons"] as? Bool ?? true) ? 1:0
        let drawn=data["wallDraw"] as? [String:Any] ?? [:],own=data["wallOwn"] as? String ?? "",plainWall=own.isEmpty ? "\(dark ? "dark":"light")-\(wall)-\(icons)":"own-"+own
        let softWall=drawn.isEmpty && data["wallBlur"] as? Bool == true,hour=drawn.isEmpty ? data["wallHour"] as? String ?? "":""
        let wallpaperKey=drawn.isEmpty ? plainWall+(softWall ? "|soft":"")+(hour.isEmpty ? "":"|"+hour):nativeDrawnWallKey(drawn,wall:wall,dark:dark)
        let themeKey=wallpaperKey+"|"+(data["accent"] as? String ?? "")+"|"+(data["theme"] as? String ?? "")+"|"+(data["look"] as? String ?? "")+(sway ? "":"|still")
        let themeChanged=themeKey != appearanceKey
        if themeChanged {
        appearanceKey=themeKey
        darkMode=dark;wallNumber=wall
        overrideUserInterfaceStyle=dark ? .dark : .light
        view.backgroundColor=dark ? .black:UIColor(red:0.88,green:0.92,blue:0.96,alpha:1)
        ink=nativeColor(dark ? "#F3F3F3":"#171B20",dark ? .white:.black)
        accent=nativeColor((data["look"] as? String ?? "").isEmpty ? (dark ? "#43A4EB":"#2386CF"):data["accent"] as? String,.systemBlue)
        inColor=nativeColor(data["theirFill"] as? String,dark ? UIColor(white:0.14,alpha:1):.white)
        // Exact pre-Swift CSS wallpaper palette, indexed by the existing wallpaper preference.
        let dayPalette=["#DCF5FF","#1175D9","#E2F6D2","#FFF0D6","#DFEDFF","#ECEFF8","#E5FFCB","#E3F2FF","#FFF0D7","#E0FACD","#D8FAF9","#F1E5FF","#FFE8D6","#D9F9EE","#FFF1D2","#FFE4EF","#E8F9C9","#EEE6FF","#FFEACF","#D8F6F5","#E3FACC","#FFE5F2","#D9FDD3","#D9F5ED","#F6EDD6","#E1EFEB","#F2E7D8","#E2EEF8","#F1E7F4","#E2F0DB","#D9FDD3","#D6F1F5","#F5E8D3","#E3E9EF"]
        let nightPalette=["#216E9B","#115FAE","#396F40","#8B6038","#315987","#4B5364","#386E43","#395FA7","#8D653D","#376B42","#146F83","#7950A7","#A24B37","#206E64","#946128","#A03968","#3F7546","#7054BC","#A15136","#186C76","#396F40","#963E76","#005C4B","#164B4D","#5E4D35","#304B49","#62513B","#345A78","#69547D","#386A41","#005C4B","#174E65","#6A4D32","#3D5063"]
        let tone=min(dayPalette.count-1,max(0,(data["wall"] as? NSNumber)?.intValue ?? 0))
        outColor=nativeColor(data["mineFill"] as? String,nativeColor((dark ? nightPalette:dayPalette)[tone],.systemBlue))
        let metaPalette=["#14668A","#356379","#386233","#80502A","#315E91","#515975","#28723B","#286591","#895025","#2B713D","#136970","#704399","#974728","#176957","#805218","#903658","#286E38","#654399","#904D25","#156670","#316D39","#913E68","#477557","#326D67","#866E48","#456C63","#7B654A","#356789","#79538E","#426A3C","#477557","#386A76","#805A36","#536A7C"]
        NativeBubbleCell.mineTint=(data["mineTint"] as? String).flatMap{$0.isEmpty ? nil:nativeColor($0,accent)}
        NativeBubbleCell.voiceTint=(data["voiceTint"] as? String).flatMap{$0.isEmpty ? nil:nativeColor($0,accent)}
        wash=(data["mineWash"] as? [String] ?? []).map{nativeColor($0,outColor).cgColor}
        outgoingMeta=nativeIsDark(outColor) ? UIColor.white.withAlphaComponent(0.94):nativeColor(metaPalette[tone],accent)
                placeholder.textColor=dark ? UIColor.white.withAlphaComponent(0.48):UIColor.black.withAlphaComponent(0.46)
        input.textColor=ink;input.tintColor=accent;input.keyboardAppearance=dark ? .dark:.light
        back.tintColor=accent;attach.tintColor=dark ? UIColor(white:0.95,alpha:1):.black
        for (i,surface) in surfaces.enumerated() {
            surface.backgroundColor = .clear
            surface.layer.borderWidth=dark && surface !== crest ? 0.5:0;surface.layer.borderColor=UIColor.white.withAlphaComponent(0.10).cgColor
            if i<glassViews.count { glassViews[i].effect=dark ? UIBlurEffect(style:.systemUltraThinMaterialDark):nativeClearGlass;glassViews[i].contentView.backgroundColor=glassTint;glassRims[i].isHidden=dark }
        }
        dressParts();jump.style(dark:dark,tint:glassTint);let day=nativeDateTint(data["datePill"],dark);NativeBubbleCell.dayTint=day;datePill.backgroundColor=day;for case let cell as NativeBubbleCell in table.visibleCells {cell.dayLabel.backgroundColor=day};replyMark.style(nativePill(dark))
        for g in [backGlyph,dotsGlyph,phoneGlyph,huntCloseGlyph,huntUpGlyph,huntDownGlyph] {g.tintColor=dark ? .white:.black}
        huntLens.tintColor = .secondaryLabel;huntInput.textColor=ink;huntInput.tintColor=accent;huntInput.keyboardAppearance=dark ? .dark:.light;huntLabel.textColor=dark ? .white:.black
        attachGlyph.tintColor=dark ? UIColor(white:0.72,alpha:1):UIColor(white:0.32,alpha:1)
        for (i,b,g) in glyphs where nativeLiquid(b,g) {
            b.layer.borderWidth=0
            if i<glassViews.count {glassViews[i].isHidden=true}
        }
        if glassViews.count==surfaces.count {
            for (i,r) in [(1,CGFloat(22)),(3,20),(4,20),(5,21),(6,nativeTopBar ? 22:21),(8,20)] where nativeLiquid(glassViews[i],radius:r) {surfaces[i].layer.borderWidth=0;glassRims[i].isHidden=true}
        }
        replyBar.backgroundColor = .clear;replyRail.backgroundColor=accent;replyTitle.textColor=accent;replyText.textColor=ink.withAlphaComponent(0.82);replyClose.setImage(UIImage(systemName:"xmark",withConfiguration:UIImage.SymbolConfiguration(pointSize:13,weight:.semibold)),for:.normal);replyClose.tintColor = .secondaryLabel;attachmentClose.setImage(nativeCross(20,true),for:.normal)
        let material=UIBlurEffect(style:dark ? .systemUltraThinMaterialDark:.systemUltraThinMaterialLight)
        for glass in [topGlass,bottomGlass] {glass.backgroundColor = .clear;glass.effect=material;glass.alpha=1}
        // The bar is a blur; a light tint keeps the name readable when messages pass under it.
        topGlass.contentView.backgroundColor=dark ? UIColor.black.withAlphaComponent(0.18):UIColor.white.withAlphaComponent(0.28)
        // The dark blur of the system is a grey mist on a black chat: black over it makes it a shade.
        bottomGlass.contentView.backgroundColor=dark ? UIColor.black.withAlphaComponent(0.64):UIColor.white.withAlphaComponent(0.06)
        field.layer.borderColor=UIColor(white:0.38,alpha:0.65).cgColor;replyBar.layer.borderWidth=0
        if wallpaperKey != wallKey {
            wallKey=wallpaperKey;defer{hourWall=hour.isEmpty ? "":plainWall}
            if !drawn.isEmpty,let picture=nativeDrawnWall(drawn,wall:wall,dark:dark) {
                wallpaper.image=picture;UserDefaults.standard.set(["draw":drawn,"wall":wall,"dark":dark],forKey:"intouch.wall")
            } else if softWall || !hour.isEmpty {
                let next=nativePhotoWall(plainWall,hour:hour,soft:softWall)
                // The hour goes on while one looks: the light changes softly.
                if hasApplied,!hour.isEmpty,plainWall==hourWall {UIView.transition(with:wallpaper,duration:0.8,options:[.transitionCrossDissolve,.allowUserInteraction]){self.wallpaper.image=next}} else {wallpaper.image=next}
                UserDefaults.standard.removeObject(forKey:"intouch.wall")
            } else {
                let url=nativeWallpaper(plainWall) ?? nativeWallpaper("\(dark ? "dark":"light")-\(wall)-1")
                wallpaper.image=url.flatMap{UIImage(contentsOfFile:$0.path)};UserDefaults.standard.removeObject(forKey:"intouch.wall")
            }
        }
        }
        let living=(data["liveWall"] as? Bool ?? false) && LiveWallpaperView.program(wall) != nil ? wall:0
        let look=hour+(softWall ? "~":"")
        lean(data["wallMove"] as? Bool == true && drawn.isEmpty && (wall>=94 || (31...63).contains(wall) || (82...88).contains(wall)))
        func paper()->CGImage? {softWall ? nativePhotoWall(plainWall,hour:hour,soft:false,small:true)?.cgImage:wallpaper.image?.cgImage}
        if living>0,living==liveWallpaper?.wall,look != liveWallpaper?.look,let picture=paper() {liveWallpaper?.dress(look,picture)}
        if living != (liveWallpaper?.wall ?? 0) {
            liveWallpaper?.removeFromSuperview();liveWallpaper=nil
            if living>0,let picture=paper() {
                let moving=LiveWallpaperView(wall:living,look:look,picture:picture);moving.paused=wallpaperRests
                moving.frame=wallpaper.bounds;moving.autoresizingMask=[.flexibleWidth,.flexibleHeight];wallpaper.addSubview(moving);liveWallpaper=moving
            }
        }
        refreshMenu()
        turnHead(["ar","fa","he"].contains(data["uiLanguage"] as? String ?? ""))
        let crestWas=crest.frame
        name.text=data["name"] as? String;name.textColor=darkMode ? ink:.black
        let nextStatus=data["status"] as? String ?? "",nextTyping=data["typing"] as? Bool == true
        if hasApplied,shownStatus != nil,shownStatus! != (nextStatus,nextTyping) {slideStatus()}
        shownStatus=(nextStatus,nextTyping)
        status.text=data["status"] as? String;status.accessibilityLabel=status.text;status.textColor=(data["live"] as? Bool == true) ? accent:.secondaryLabel
        let timed = (data["typing"] as? Bool != true) && status.text?.rangeOfCharacter(from:.decimalDigits) != nil
        let targetSize:CGFloat = timed ? 12 : 13
        if status.font.pointSize != targetSize {status.font = .systemFont(ofSize:targetSize)}
        // The dots stand where the word began, the word moves behind them.
        statusLimit.constant=(data["typing"] as? Bool == true) ? -21 : 0
        statusStart.constant=(data["typing"] as? Bool == true) ? 21 : 0;statusBack.constant = -statusStart.constant
        typingDots.setActive(data["typing"] as? Bool == true,color:accent)
        crest.accessibilityLabel=[name.text,status.text].compactMap{$0}.joined(separator:", ")
        fitCrest(from:crestWas)
        let avatarRaw=data["avatarImage"] as? String ?? ""
        let nextAvatarKey="\(dark)|\(name.text ?? "")|\(avatarRaw.hashValue)"
        if nextAvatarKey != avatarKey {avatarKey=nextAvatarKey
            avatar.backgroundColor=dark ? UIColor(white:0.31,alpha:1):UIColor(white:0.65,alpha:1);avatar.setTitleColor(.white,for:.normal)
            if let img=nativeImage(avatarRaw) {avatar.setImage(img.withRenderingMode(.alwaysOriginal),for:.normal);avatar.setTitle(nil,for:.normal);avatar.imageView?.contentMode = .scaleAspectFill}
            else {avatar.setImage(nil,for:.normal);let parts=(name.text ?? "").split(separator:" ");let initials=parts.count>1 ? "\(parts.first?.first.map(String.init) ?? "")\(parts.last?.first.map(String.init) ?? "")" : (parts.first?.first.map(String.init) ?? "");avatar.setTitle(initials.uppercased(),for:.normal)}
        }
        placeholder.text=data["placeholder"] as? String ?? "Message"
        if !hasApplied && !turned {input.text=data["draft"] as? String ?? "";refreshSend()}
        takeAnswer(data)
        let next=rawRows.map(NativeMessage.init)
        let key=wallpaperKey + "|" + next.map{"\($0.index)|\($0.text)|\($0.time)|\($0.date)|\($0.read)|\($0.photo)|\($0.quote)|\($0.quoteImage)|\($0.voice)|\($0.wave)|\($0.fresh)|\($0.call)|\($0.callSub)|\($0.file)|\($0.fileKey)|\($0.fileSub)|\($0.fileSt)|\($0.re.joined())|\($0.reMine)|\($0.can)|\($0.fwd)|\($0.post)|\($0.big)|\($0.postText)|\($0.pub)|\($0.pubName)|\($0.pubFace)"}.joined(separator:"\u{1F}")
        if key != lastRowsKey || !hasApplied || themeChanged {
            let previousRows=rows
            let old=rows.count, wasFollowing=part==2 && (bottomPinned || isNearBottom() || !hasApplied)
            let grown=next.count-old
            let olderCame=hasApplied && old>0 && grown>0 && next[grown].text==previousRows[0].text && !(next[0].text==previousRows[0].text && next[0].time==previousRows[0].time && next[0].date==previousRows[0].date) && zip(previousRows,next[grown...]).allSatisfy{$0.0.text == $0.1.text && $0.0.mine == $0.1.mine && $0.0.time == $0.1.time && $0.0.date == $0.1.date}
            let gone=hasApplied && !themeChanged ? missing(previousRows,next):nil
            let sentNow=part==2 && next.count>old && !olderCame && next[old...].contains{$0.mine}
            let follow=wasFollowing || sentNow
            if !follow && next.count>old && prefixSame(previousRows,next) {unseen += next.count-old}
            if follow {bottomPinned=true}
            // Recompute the last tail when a same-sender row joins its series; geometry remains fixed.
            let prefixStable=hasApplied && next.count>=old && stableRunEnds.count==old && zip(previousRows,next).allSatisfy{$0.0.index == $0.1.index && $0.0.text == $0.1.text && $0.0.mine == $0.1.mine && $0.0.date == $0.1.date}
            func runEnd(_ i:Int)->Bool {i+1==next.count || next[i+1].mine != next[i].mine || next[i+1].parted(from:next[i])}
            if prefixStable {if old>0 {stableRunEnds[old-1]=runEnd(old-1)};for i in old..<next.count {stableRunEnds.append(runEnd(i))}}
            else {stableRunEnds=next.indices.map{runEnd($0)}}
            if !prefixStable || !zip(previousRows,next).allSatisfy({$0.0.text == $0.1.text && $0.0.photo == $0.1.photo && $0.0.quote == $0.1.quote && $0.0.fwd == $0.1.fwd && $0.0.quoteImage == $0.1.quoteImage && $0.0.post == $0.1.post && $0.0.postText == $0.1.postText && $0.0.big == $0.1.big && $0.0.tale == $0.1.tale && $0.0.date == $0.1.date && $0.0.time == $0.1.time}) {layoutCache.removeAll(keepingCapacity:true)}
            let signed=prefixStable ? previousRows.indices.filter{next.indices.contains($0) && previousRows[$0].re != next[$0].re}:[];for i in signed {layoutCache[i]=nil}
            let source=sendSource
            let outgoingAppend=hasApplied && !olderCame && next.count == old+1 && next[old].mine && source?.text == next[old].text && zip(previousRows,next).allSatisfy{$0.0.index == $0.1.index && $0.0.text == $0.1.text}
            if outgoingAppend, let source=source {
                view.layoutIfNeeded()
                var before:[Int:CGRect]=[:]
                for p in table.indexPathsForVisibleRows ?? [] {
                    if let cell=table.cellForRow(at:p) as? NativeBubbleCell {let frame=cell.contentView.layer.presentation()?.frame ?? cell.contentView.frame;before[p.row]=cell.convert(frame,to:view)}
                }
                let fieldFrame=field.layer.presentation()?.frame ?? field.frame
                let oldField=dock.contentView.convert(fieldFrame,to:view)
                let oldAttach=attach.convert(attach.bounds,to:view),oldSend=sendButton.convert(sendButton.bounds,to:view)
                let oldGlassFrame=bottomGlass.layer.presentation()?.frame ?? bottomGlass.frame
                // Far up: pictures of what is on the screen leave upwards while the end of the chat, the new message in it, comes from below.
                endSlide()
                let farHeight=table.bounds.height,farFrom=table.contentOffset.y;var farOld:UIView?=nil,farTop:CGFloat=0,farEnd=farHeight
                if bottomOffset()-farFrom>farHeight*0.7,!UIAccessibility.isReduceMotionEnabled {
                    let sheet=UIView(frame:CGRect(x:0,y:0,width:table.bounds.width,height:farHeight));sheet.isUserInteractionEnabled=false
                    for cell in table.visibleCells {guard let picture=cell.snapshotView(afterScreenUpdates:false) else{continue};picture.frame=cell.frame.offsetBy(dx:0,dy:-farFrom);sheet.addSubview(picture);farTop=min(farTop,picture.frame.minY);farEnd=max(farEnd,picture.frame.maxY)}
                    farOld=sheet
                }
                let priorFlightRow=flyingRow,priorFlightFrame=flyingCell?.layer.presentation()?.frame ?? flyingCell?.frame
                if let pending=deferredPayload, ((pending["rows"] as? [[String:Any]])?.count ?? 0)<next.count {deferredPayload=nil}
                stopSendMotion(growing:true)
                preparingSendMotion=true
                sendSource=nil
                rows=next;lastRowsKey=key
                if old>0,let cell=table.cellForRow(at:IndexPath(row:old-1,section:0)) as? NativeBubbleCell {configureCell(cell,old-1);cell.layoutIfNeeded()}
                UIView.performWithoutAnimation {
                    self.replyHeight.constant=0;self.replyTop.constant=0;self.inputHeight.constant=40
                    self.replyBar.alpha=0;self.replying=false;self.clearAttachmentPreview()
                    self.table.insertRows(at:[IndexPath(row:old,section:0)],with:.none)
                    self.view.layoutIfNeeded();self.table.layoutIfNeeded()
                    self.updateBottomInset();self.scrollBottom(animated:false);self.table.layoutIfNeeded();self.updateBottomInset();self.scrollBottom(animated:false)
                }
                preparingSendMotion=false
                guard !UIAccessibility.isReduceMotionEnabled else {refreshSend();hasApplied=true;return}
                var moving:[NativeBubbleCell]=[]
                // Telegram's send curves: up along one, sideways along the other.
                // Without the animation the message comes from its own side of the screen, together with the list.
                if (table.indexPathsForVisibleRows ?? []).contains(where:{before[$0.row] != nil}) {farOld=nil}
                let far=farOld != nil,flies=flyMotion && !far
                let duration:TimeInterval=far ? 0.5:flyMotion ? 0.32:0.3,rise=far ? (CGPoint(x:0.38,y:0.7),CGPoint(x:0.125,y:1)):flyMotion ? (CGPoint(x:0.1992,y:0.0106),CGPoint(x:0.2792,y:0.9103)):(CGPoint(x:0.3,y:0.15),CGPoint(x:0.15,y:1))
                let timing=CAMediaTimingFunction(controlPoints:Float(rise.0.x),Float(rise.0.y),Float(rise.1.x),Float(rise.1.y)),sideways=CAMediaTimingFunction(controlPoints:0.23,1,0.32,1)
                func layerMotion(_ layer:CALayer,_ key:String,_ from:Any,_ to:Any){let a=CABasicAnimation(keyPath:key);a.fromValue=from;a.toValue=to;a.duration=duration;a.timingFunction=timing;a.preferredFrameRateRange=CAFrameRateRange(minimum:80,maximum:120,preferred:120);layer.add(a,forKey:"it257-send-"+key)}
                let flightGeneration=sendSourceGeneration
                CATransaction.begin()
                CATransaction.setCompletionBlock { [weak self] in
                    guard let self=self,self.sendSourceGeneration==flightGeneration,self.sendAnimator != nil else{return}
                    UIView.performWithoutAnimation {
                        CATransaction.begin();CATransaction.setDisableActions(true)
                        // Handoff in one disabled-actions transaction: the same bubble view returns to its row.
                        for cell in self.movingCells {cell.endGrow()};self.movingCells.removeAll();self.clearFlyingRow()
                        self.endSlide()
                        self.flightQuoteBox?.alpha=1;self.flightQuoteBox=nil;self.flightQuoteTarget=nil
                        self.flyingCell?.removeFromSuperview();self.flyingCell=nil;self.replyGhost?.removeFromSuperview();self.replyGhost=nil
                        CATransaction.commit()
                    }
                    self.sendAnimator=nil
                    self.view.layoutIfNeeded();self.table.layoutIfNeeded();self.updateBottomInset()
                    if self.bottomPinned && !self.table.isDragging && !self.table.isDecelerating {self.scrollBottom(animated:false)}
                    if let data=self.deferredPayload{self.deferredPayload=nil;UIView.performWithoutAnimation{self.apply(data)}}
                }
                let visible=table.indexPathsForVisibleRows ?? []
                var farShift:CGFloat=0
                if let sheet=farOld {
                    var top:CGFloat=0;for cell in table.visibleCells {top=min(top,cell.frame.minY-table.contentOffset.y)}
                    farShift=farEnd-top;sheet.frame.origin.y=table.contentOffset.y
                    UIView.performWithoutAnimation {table.insertSubview(sheet,at:0);sheet.transform=CGAffineTransform(translationX:0,y:-farShift)}
                    leapTurn += 1;leapOld=sheet;jumping=true;layerMotion(sheet.layer,"transform.translation.y",CGFloat(0),-farShift)
                }
                let listShift=far ? farShift:visible.compactMap { p -> CGFloat? in
                    guard p.row<old,let prior=before[p.row],let cell=self.table.cellForRow(at:p) as? NativeBubbleCell else{return nil}
                    return prior.minY-cell.contentView.convert(cell.contentView.bounds,to:view).minY
                }.first ?? 0
                // Every previous message travels the exact same distance, at the exact same rate.
                for p in visible where p.row<old {
                    guard let cell=table.cellForRow(at:p) as? NativeBubbleCell else{continue}
                    // No view transforms: keep UIKit's real frames fixed and translate the presentation layer.
                    if abs(listShift)>0.25 {layerMotion(cell.contentView.layer,"transform.translation.y",listShift,CGFloat(0));cell.glideWash(by:listShift,duration:duration,timing:timing)}
                    if p.row==priorFlightRow,let previous=priorFlightFrame {
                        let target=cell.bubble.convert(cell.bubble.bounds,to:view)
                        if target.width>0 {
                            let scale=min(1,max(0.15,previous.width/target.width))
                            let from=CGAffineTransform(translationX:previous.midX-target.midX,y:previous.midY-target.midY-listShift).scaledBy(x:scale,y:scale)
                            layerMotion(cell.bubble.layer,"transform",NSValue(caTransform3D:CATransform3DMakeAffineTransform(from)),NSValue(caTransform3D:CATransform3DIdentity))
                        }
                    }
                    moving.append(cell)
                }
                // Compute the final bubble from row geometry even when the first row is not yet materialized.
                let newPath=IndexPath(row:old,section:0),rowRect=table.rectForRow(at:newPath)
                let (day,startFlag,_)=flags(old),layout=NativeBubbleLayout.calculate(rows[old],width:table.bounds.width,showDay:day,start:startFlag)
                let newCell=table.cellForRow(at:newPath) as? NativeBubbleCell
                newCell?.layoutIfNeeded()
                let end=newCell.map{$0.bubble.convert($0.bubble.bounds,to:view)} ?? table.convert(layout.bubble.offsetBy(dx:rowRect.minX,dy:rowRect.minY),to:view)
                let textFrame=layout.text
                if end.width>0 && end.height>0 {
                    let isPhoto = !rows[old].photo.isEmpty || rows[old].big
                    // Text: the field and the bubble share their bottom edge at the start. Photo: it grows from its preview.
                    let dx:CGFloat = far ? 0:!flyMotion ? view.bounds.width-end.minX+12:isPhoto ? source.frame.midX-end.midX:0
                    let dy:CGFloat = !flies ? listShift:isPhoto ? source.frame.midY-end.midY:source.frame.maxY-end.maxY
                    lastFlightDX=dx;lastFlightDY=dy
                    // Move the real, fully rendered bubble above the composer. Never replace it with a second
                    // rendered copy at the finish. This preserves the exact text, quote, tick and tail.
                    let flight=UIView(frame:end);flight.backgroundColor = .clear;flight.isOpaque=false;flight.isUserInteractionEnabled=false
                    CATransaction.begin();CATransaction.setDisableActions(true)
                    let host:NativeBubbleCell
                    if let newCell=newCell {host=newCell;hiddenBubbleCell=newCell}
                    else {
                        let template=NativeBubbleCell(style:.default,reuseIdentifier:nil)
                        template.overrideUserInterfaceStyle=darkMode ? .dark:.light
                        template.frame=CGRect(x:0,y:0,width:table.bounds.width,height:layout.height)
                        UIView.performWithoutAnimation {self.configureCell(template,old);template.setNeedsLayout();template.layoutIfNeeded()}
                        host=template
                    }
                    host.bubble.removeFromSuperview();host.bubble.frame=flight.bounds;host.bubble.alpha=1;host.quoteBox.alpha=1;flight.addSubview(host.bubble)
                    let flightScale:CGFloat=isPhoto && flies ? min(1,max(0.2,source.frame.width/end.width)):1
                    flyingRow=old;flyingCell=flight;if flies {view.addSubview(flight)} else {view.insertSubview(flight,aboveSubview:table)};host.paintWash()
                    let originTransform=CGAffineTransform(translationX:dx,y:dy).scaledBy(x:flightScale,y:flightScale)
                    layerMotion(flight.layer,"transform",NSValue(caTransform3D:CATransform3DMakeAffineTransform(originTransform)),NSValue(caTransform3D:CATransform3DIdentity))
                    if !isPhoto && flies {
                        let from:CGRect=source.frame.offsetBy(dx:-end.minX,dy:-end.minY-dy)
                        let textX:CGFloat=from.minX+12-textFrame.minX,textY:CGFloat=from.minY+9-textFrame.minY
                        var quoteFrom:CGPoint?=nil
                        if let bar=source.quote {
                            // From rail to rail, title to title.
                            let quoteX:CGFloat=bar.minX+5-end.minX-layout.quote.minX,quoteY:CGFloat=bar.minY-end.minY-dy-layout.quote.minY
                            quoteFrom=CGPoint(x:quoteX,y:quoteY)
                        }
                        host.grow(from:from,text:CGPoint(x:textX,y:min(0,textY)),quote:quoteFrom,duration:duration,vertical:timing,horizontal:sideways)
                        let hint=CABasicAnimation(keyPath:"opacity");hint.fromValue=CGFloat(0);hint.toValue=CGFloat(1);hint.duration=duration;placeholder.layer.add(hint,forKey:"it257-send-opacity")
                    }
                    CATransaction.commit()
                }
                movingCells=moving
                let finalField=field.frame
                let oldFieldLocal=view.convert(oldField,to:dock.contentView)
                let fieldDelta=oldFieldLocal.height-finalField.height
                // Animate only presentation layers. Auto Layout retains final geometry throughout.
                if abs(fieldDelta)>0.5 {
                    layerMotion(field.layer,"bounds",NSValue(cgRect:CGRect(origin:field.bounds.origin,size:oldFieldLocal.size)),NSValue(cgRect:field.bounds))
                    layerMotion(field.layer,"position",NSValue(cgPoint:CGPoint(x:oldFieldLocal.midX,y:oldFieldLocal.midY)),NSValue(cgPoint:field.layer.position))
                    for child in [input as UIView,placeholder as UIView] {let p=child.layer.position;layerMotion(child.layer,"position",NSValue(cgPoint:CGPoint(x:p.x,y:p.y+fieldDelta)),NSValue(cgPoint:p))}
                }
                attach.transform=CGAffineTransform(translationX:0,y:oldAttach.minY-attach.convert(attach.bounds,to:view).minY)
                sendButton.transform=CGAffineTransform(translationX:0,y:oldSend.minY-sendButton.convert(sendButton.bounds,to:view).minY)
                // Preserve real material sampling: never scale the live blur layer during send.
                let finalGlassFrame=bottomGlass.frame
                if oldGlassFrame.height>1 && finalGlassFrame.height>1 && abs(oldGlassFrame.minY-finalGlassFrame.minY)>0.5 {
                    bottomGlass.frame=oldGlassFrame;fitBottomMask()
                }
                let animator=UIViewPropertyAnimator(duration:duration,controlPoint1:rise.0,controlPoint2:rise.1) {
                    self.bottomGlass.frame=finalGlassFrame;self.fitBottomMask()
                    for item in [self.attach,self.sendButton] {item.transform = .identity}
                }
                sendAnimator=animator;animator.startAnimation()
                CATransaction.commit()
            } else if let gone=gone {
                stopIncomingFollow();calmJelly()
                let lost=previousRows[gone].voice;if !lost.isEmpty && lost==NativeVoicePlayer.shared.key {NativeVoicePlayer.shared.stop()}
                let cell=table.cellForRow(at:IndexPath(row:gone,section:0)) as? NativeBubbleCell,soft=cell != nil && view.window != nil && !UIAccessibility.isReduceMotionEnabled
                if soft,let cell=cell {plop(cell,previousRows[gone].mine);cell.dayLabel.isHidden=true;sendHaptic.impactOccurred(intensity:0.6)}
                rows=next;lastRowsKey=key;coveredRow=nil
                let close={
                    self.table.performBatchUpdates({self.table.deleteRows(at:[IndexPath(row:gone,section:0)],with:.none)})
                    self.updateBottomInset();if follow {self.scrollBottom(animated:false)};self.table.layoutIfNeeded()
                }
                if soft {UIView.animate(withDuration:0.55,delay:0.18,usingSpringWithDamping:1,initialSpringVelocity:0,options:[.allowUserInteraction],animations:close)} else {UIView.performWithoutAnimation(close)}
                UIView.performWithoutAnimation {for p in self.table.indexPathsForVisibleRows ?? [] {if let c=self.table.cellForRow(at:p) as? NativeBubbleCell {self.configureCell(c,p.row);c.layoutIfNeeded()}};self.paintWashes()}
            } else if olderCame {
                // What is on the screen stays where it is, the older messages join above it.
                stopIncomingFollow()
                let below=table.contentSize.height-table.contentOffset.y
                rows=next;lastRowsKey=key;coveredRow=nil;huntHits=huntHits.map{$0+grown}
                UIView.performWithoutAnimation {
                    self.table.reloadData();self.table.layoutIfNeeded();self.updateBottomInset()
                    if !self.sway {self.stayShift -= self.table.rectForRow(at:IndexPath(row:grown,section:0)).minY}
                    self.table.setContentOffset(CGPoint(x:0,y:self.table.contentSize.height-below),animated:false);self.table.layoutIfNeeded();self.paintWashes()
                }
            } else if hasApplied && next.count>old && prefixStable && next[old...].allSatisfy({!$0.mine}) {
                // Keep the new rows in the actual table; never animate independent bubbles.
                // A frame-synchronized bottom target survives UIKit's keyboard/inset relayout.
                stopIncomingFollow();let origin=table.contentOffset
                if follow && !UIAccessibility.isReduceMotionEnabled {incomingPending.formUnion(old..<next.count)}
                rows=next;lastRowsKey=key
                if old>0,let cell=table.cellForRow(at:IndexPath(row:old-1,section:0)) as? NativeBubbleCell {configureCell(cell,old-1);cell.layoutIfNeeded()}
                UIView.performWithoutAnimation {
                    CATransaction.begin();CATransaction.setDisableActions(true)
                    self.table.insertRows(at:(old..<next.count).map{IndexPath(row:$0,section:0)},with:.none)
                    self.table.layoutIfNeeded()
                    self.updateBottomInset()
                    self.table.setContentOffset(origin,animated:false)
                    self.table.layoutIfNeeded()
                    CATransaction.commit()
                }
                if follow {startIncomingFollow(from:origin.y,duration:0.44,spring:true)}
            } else if hasApplied && next.count == old+1 {
                rows=next;lastRowsKey=key
                if old>0,let cell=table.cellForRow(at:IndexPath(row:old-1,section:0)) as? NativeBubbleCell {configureCell(cell,old-1);cell.layoutIfNeeded()}
                table.performBatchUpdates({table.insertRows(at:[IndexPath(row:old,section:0)],with:.none)},completion:{[weak self] _ in
                    guard let self=self else{return};self.updateBottomInset()
                    if follow {self.scrollBottom(animated:true)}
                })
            } else if hasApplied && !themeChanged && previousRows.count == next.count && zip(previousRows,next).allSatisfy({$0.0.index == $0.1.index && $0.0.text == $0.1.text && $0.0.call == $0.1.call && $0.0.callSub == $0.1.callSub && ($0.0.photo == $0.1.photo || $0.0.photo.hasPrefix("wait:") && NativePhotoCache.size($0.0.photo) == NativePhotoCache.size($0.1.photo)) && $0.0.quote.isEmpty == $0.1.quote.isEmpty && $0.0.date == $0.1.date}) {
                rows=next;lastRowsKey=key
                for p in table.indexPathsForVisibleRows ?? [] where previousRows.indices.contains(p.row) && next.indices.contains(p.row) {let a=previousRows[p.row],b=next[p.row];if a.read != b.read || a.photo != b.photo || a.voice != b.voice || a.wave != b.wave || a.fresh != b.fresh || a.quote != b.quote || a.quoteImage != b.quoteImage || a.post != b.post || a.time != b.time || a.author != b.author || a.re != b.re {if let cell=table.cellForRow(at:p) as? NativeBubbleCell {configureCell(cell,p.row,animatedRead:true)}}}
                if signed.contains(where:{previousRows[$0].re.isEmpty != next[$0].re.isEmpty}) {
                    stopIncomingFollow();calmJelly()
                    var far:CGFloat=0;if let first=table.indexPathsForVisibleRows?.first?.row {for i in signed where i<first {if next[i].re.isEmpty {far -= NativeBubbleLayout.chipRoom} else if previousRows[i].re.isEmpty {far += NativeBubbleLayout.chipRoom}}}
                    let settle={
                        self.table.performBatchUpdates(nil);self.table.layoutIfNeeded();self.updateBottomInset()
                        if follow {self.scrollBottom(animated:false);self.table.layoutIfNeeded();self.scrollBottom(animated:false)} else if far != 0 {self.table.contentOffset.y += far}
                        self.table.layoutIfNeeded();self.paintWashes()
                    }
                    if view.window==nil || UIAccessibility.isReduceMotionEnabled || !signed.contains(where:{table.cellForRow(at:IndexPath(row:$0,section:0)) != nil}) {UIView.performWithoutAnimation(settle)}
                    else {UIView.animate(withDuration:0.36,delay:0,usingSpringWithDamping:0.92,initialSpringVelocity:0,options:[.allowUserInteraction,.beginFromCurrentState],animations:settle){[weak self] _ in if let s=self,follow,s.bottomPinned,!s.table.isDragging,!s.table.isDecelerating {s.updateBottomInset();s.scrollBottom(animated:true)}}}
                }
            } else {
                if next.isEmpty && old>0 && hasApplied {let fade=CATransition();fade.type = .fade;fade.duration=0.22;table.layer.add(fade,forKey:"wipe")}
                rows=next;lastRowsKey=key;table.reloadData();table.layoutIfNeeded();updateBottomInset();if follow {scrollBottom(animated:false)}}
        }
        if saved {
            if part != 2 {fitShelf();partsShelf?.set(next,part)}
            let none=rows.isEmpty;if none != !(partsNone?.isHidden ?? true) {partsNone?.isHidden = !none}
            if turned {if part != 2 {UIView.performWithoutAnimation{updateBottomInset();table.contentOffset=CGPoint(x:0,y:-table.contentInset.top);table.layoutIfNeeded()}};turnParts(partOld,part>partWas ? 1:-1)}
        }
        refreshSend();hasApplied=true;rowsChanged();heldStays()
        if part==2,!wantLeap.isEmpty {let to=wantLeap;wantLeap="";DispatchQueue.main.asyncAfter(deadline:.now()+0.12){[weak self] in guard let s=self else{return};if to=="?" {s.startHunt()} else if let r=s.rows.firstIndex(where:{$0.key==to}) {s.leap(to:r,lit:true)}}}
        if let w=voiceWanted,let m=rows.first(where:{$0.index==w}),!m.voice.hasPrefix("wait:") {voiceWanted=nil;if !m.voice.isEmpty && recorder==nil {NativeVoicePlayer.shared.toggle(m.voice)}}
    }
    // As in Telegram: the old status leaves downwards while the new one arrives from above.
    private var shownStatus:(String,Bool)?
    private func slideStatus(){
        guard !UIAccessibility.isReduceMotionEnabled,view.window != nil,let line=status.superview,let holder=line.superview else{return}
        let ease=CAMediaTimingFunction(controlPoints:0.3,0.7,0.15,1),long=0.3
        func move(_ layer:CALayer,_ alpha:[CGFloat],_ from:CGFloat,_ to:CGFloat){
            // The words let each other pass: the old ones are gone before the new ones have quite come.
            let fade=CAKeyframeAnimation(keyPath:"opacity");fade.values=alpha;fade.keyTimes=[0,0.3,0.8,1]
            let slide=CABasicAnimation(keyPath:"transform.translation.y");slide.fromValue=from;slide.toValue=to;slide.timingFunction=ease
            let both=CAAnimationGroup();both.animations=[fade,slide];both.duration=long;both.fillMode = .both;both.isRemovedOnCompletion=alpha.last == 1
            layer.add(both,forKey:"status")
        }
        if let old=line.snapshotView(afterScreenUpdates:false) {
            old.frame=line.frame;old.isUserInteractionEnabled=false;holder.addSubview(old)
            CATransaction.begin();CATransaction.setCompletionBlock{old.removeFromSuperview()}
            move(old.layer,[1,0.45,0,0],0,9)
            CATransaction.commit()
        }
        move(line.layer,[0,0.25,1,1],-9,0)
    }
    private func prefixSame(_ a:[NativeMessage],_ b:[NativeMessage])->Bool {
        b.count>=a.count && zip(a,b).allSatisfy{$0.0.index == $0.1.index && $0.0.date == $0.1.date}
    }
    // MARK: floating date
    private func rowsChanged(){
        dayRows=rows.indices.filter{$0==0 || rows[$0-1].date != rows[$0].date}
        if rows.isEmpty {showDate(false,instant:true)}
        if hunting {let row=huntHits.indices.contains(huntAt) ? huntHits[huntAt]:-1;findHits();huntAt=huntHits.firstIndex(of:row) ?? 0;showHits();let now=huntHits.indices.contains(huntAt) ? rows[huntHits[huntAt]].index:-1;if now != NativeBubbleCell.huntedAt {NativeBubbleCell.huntedAt=now;repaintRows()}}
        paintDate();refreshJump()
    }
    private func dayY(_ row:Int)->CGFloat {table.rectForRow(at:IndexPath(row:row,section:0)).minY-table.contentOffset.y+tableTop+6+jellyShift(table.rectForRow(at:IndexPath(row:row,section:0)).midY)}
    private func cover(_ row:Int?){
        guard row != coveredRow else{return}
        let old=coveredRow;coveredRow=row
        for r in [old,row] {if let r=r,r<rows.count {(table.cellForRow(at:IndexPath(row:r,section:0)) as? NativeBubbleCell)?.dayLabel.alpha=r==row ? 0:1}}
    }
    private func paintDate(){
        guard hasApplied,!dayRows.isEmpty,dayRows.last!<rows.count,table.numberOfRows(inSection:0)==rows.count,leapOld==nil else{return}
        let line=header.bounds.height+4+stripRoom+partsRoom
        var left=0,right=dayRows.count
        while left<right {let mid=(left+right)/2;if dayY(dayRows[mid])<=line {left=mid+1} else {right=mid}}
        guard left>0 else {cover(nil);showDate(false,instant:true);return}
        let row=dayRows[left-1],away=line-dayY(row)
        UIView.performWithoutAnimation {
            self.datePill.text=self.rows[row].day
            // The next day pushes the parked pill out from under the header.
            let push=left<self.dayRows.count ? min(0,self.dayY(self.dayRows[left])-NativeBubbleLayout.dayRow-line):0
            self.datePill.center=CGPoint(x:self.view.bounds.midX,y:line+12+push)
        }
        cover(away<NativeBubbleLayout.dayRow*2 ? row:nil)
        let near=away<NativeBubbleLayout.dayRow/2
        showDate(dateActive || near,instant:near && !dateShown)
    }
    private func showDate(_ visible:Bool,instant:Bool=false){
        guard visible != dateShown || instant && datePill.alpha != (visible ? 1:0) else{return}
        dateShown=visible
        if instant {datePill.layer.removeAllAnimations();UIView.performWithoutAnimation{self.datePill.alpha=visible ? 1:0};return}
        UIView.animate(withDuration:visible ? 0.3:0.4,delay:0,options:[.beginFromCurrentState,.allowUserInteraction,.overrideInheritedDuration,.overrideInheritedCurve,.curveEaseInOut],animations:{self.datePill.alpha=visible ? 1:0})
    }
    private func settleDate(){
        dateGeneration += 1;let generation=dateGeneration
        DispatchQueue.main.asyncAfter(deadline:.now()+0.3){[weak self] in
            guard let self=self,self.dateGeneration==generation,!self.table.isDragging,!self.table.isDecelerating else{return}
            self.dateActive=false;self.paintDate()
        }
    }
    // MARK: jelly
    // As in Messages: on a quick scroll the bubbles pull apart towards the edge they come from and spring back together.
    // One spring for the whole list; a bubble moves by the stretch times its distance from the leading edge, so bubbles never overlap.
    private var jellyLink:CADisplayLink?,jellyStretch:CGFloat=0,jellySpeed:CGFloat=0,jellyPull:CGFloat=0,jellyOffset:CGFloat=0,jellyTime:CFTimeInterval=0
    private var scrolledByHand:Bool {table.isDragging || table.isDecelerating}
    private func wakeJelly(){
        guard bounce,jellyLink==nil,scrolledByHand,sendAnimator==nil,!jumping,view.window != nil,!UIAccessibility.isReduceMotionEnabled else{return}
        jellyOffset=table.contentOffset.y;jellyTime=0;jellyPull=0
        let link=CADisplayLink(target:self,selector:#selector(jellyFrame(_:)))
        link.preferredFrameRateRange=CAFrameRateRange(minimum:80,maximum:120,preferred:120)
        jellyLink=link;link.add(to:.main,forMode:.common)
    }
    @objc private func jellyFrame(_ link:CADisplayLink){
        guard jellyLink===link,view.window != nil else{calmJelly();return}
        let y=table.contentOffset.y,dt=jellyTime==0 ? link.duration:link.timestamp-jellyTime
        jellyTime=link.timestamp
        guard dt>0 else{return}
        let speed=scrolledByHand ? (y-jellyOffset)/CGFloat(dt):0;jellyOffset=y
        jellyPull += (speed-jellyPull)*min(1,CGFloat(dt)*30)
        let target=0.18*tanh(jellyPull/3400),steps=max(1,Int((dt/0.004).rounded(.up))),h=min(0.05,CGFloat(dt))/CGFloat(steps)
        for _ in 0..<steps {
            jellySpeed += (300*(target-jellyStretch)-19*jellySpeed)*h
            jellyStretch += jellySpeed*h
        }
        if !scrolledByHand && abs(jellyStretch)<0.0004 && abs(jellySpeed)<0.004 {calmJelly();return}
        drawJelly();paintDate();paintWashes()
    }
    // How far a row whose middle is at this place of the list is pulled by the jelly now.
    private func jellyShift(_ middle:CGFloat)->CGFloat {
        guard jellyStretch != 0 else{return 0}
        let y=middle-table.contentOffset.y+tableTop,height=view.bounds.height
        return jellyStretch*min(height,max(0,jellyStretch>0 ? y:height-y))
    }
    private func drawJelly(){
        guard jellyLink != nil else{return}
        UIView.performWithoutAnimation {for case let cell as NativeBubbleCell in self.table.visibleCells {self.drawJelly(cell)}}
    }
    private func drawJelly(_ cell:NativeBubbleCell){
        guard cell !== swipeCell else{return}
        // The list moves up: it is pulled from its top, and the bubbles below come later. Moving down is the mirror of it.
        cell.drift(jellyShift(cell.frame.midY))
    }
    private func calmJelly(){
        jellyLink?.invalidate();jellyLink=nil
        guard jellyStretch != 0 || jellySpeed != 0 else{return}
        jellyStretch=0;jellySpeed=0;jellyPull=0
        UIView.performWithoutAnimation {for case let cell as NativeBubbleCell in self.table.visibleCells where cell !== self.swipeCell {cell.drift(0)}}
        paintWashes()
    }
    // MARK: jump to the latest message
    private func placeFloating(){
        jump.center=CGPoint(x:view.bounds.width-32,y:dock.frame.minY-26)
    }
    private func refreshJump(){
        guard hasApplied else{return}
        let away=bottomOffset()-table.contentOffset.y
        if away<40 {unseen=0}
        jump.count=unseen
        jump.set(part==2 && !jumping && !hunting && sendAnimator==nil && (jump.shown ? away>60:away>100),animated:true)
    }
    func toBeginning(){
        let top = -table.contentInset.top,from=table.contentOffset.y;guard !rows.isEmpty,!recLocked,leapOld==nil,from>top+1 else{return}
        table.setContentOffset(table.contentOffset,animated:false);stopIncomingFollow();calmJelly()
        bottomPinned=false;dateGeneration += 1;dateActive=true
        if UIAccessibility.isReduceMotionEnabled {table.setContentOffset(CGPoint(x:0,y:top),animated:false);settleDate();return}
        if from-top<=view.bounds.height*1.4 {table.setContentOffset(CGPoint(x:0,y:top),animated:true);settleDate();return}
        slide(to:top,duration:0.45){[weak self] in self?.paintDate();self?.refreshJump();self?.settleDate()}
    }
    @objc fileprivate func jumpToLatest(){
        guard !rows.isEmpty else{return}
        endSlide()
        // Take the list out of its fling first, then own it until the end is reached.
        table.setContentOffset(table.contentOffset,animated:false)
        stopIncomingFollow();updateBottomInset()
        jumping=true;bottomPinned=true;unseen=0;calmJelly();dateGeneration += 1;dateActive=true
        refreshJump()
        let from=table.contentOffset.y,target=bottomOffset(),screen=view.bounds.height
        if UIAccessibility.isReduceMotionEnabled || abs(target-from)<1 {scrollBottom(animated:false);jumping=false;settleDate();return}
        if target-from<=screen*1.4 {startIncomingFollow(from:from,duration:0.4,spring:true);return}
        // Far away: the old screen leaves upwards while the newest one arrives from below.
        slide(to:target,duration:0.45){[weak self] in
            guard let self=self else{return}
            self.updateBottomInset();if self.bottomPinned {self.scrollBottom(animated:false)}
            self.paintDate();self.refreshJump();self.settleDate()
        }
    }
    // Pictures of the old bubbles and the new cells move inside the list, so the list itself, its edges and the wallpaper stand still.
    private func slide(to target:CGFloat,duration:CFTimeInterval,done:@escaping()->Void){
        endSlide()
        let from=table.contentOffset.y,height=table.bounds.height
        var oldTop:CGFloat=0,oldEnd=height
        let old=UIView(frame:CGRect(x:0,y:target,width:table.bounds.width,height:height));old.isUserInteractionEnabled=false
        for cell in table.visibleCells {
            guard let picture=cell.snapshotView(afterScreenUpdates:false) else{continue}
            picture.frame=cell.frame.offsetBy(dx:0,dy:-from);old.addSubview(picture)
            oldTop=min(oldTop,picture.frame.minY);oldEnd=max(oldEnd,picture.frame.maxY)
        }
        jumping=true;leapTurn += 1;let turn=leapTurn
        UIView.performWithoutAnimation {
            table.setContentOffset(CGPoint(x:0,y:target),animated:false);table.layoutIfNeeded()
            table.insertSubview(old,at:0)
        }
        // The two screens meet edge to edge: bubbles that stick out at the seam never lie on each other.
        var newTop:CGFloat=0,newEnd=height
        for cell in table.visibleCells {newTop=min(newTop,cell.frame.minY-target);newEnd=max(newEnd,cell.frame.maxY-target)}
        let travel=target>from ? oldEnd-newTop:oldTop-newEnd
        UIView.performWithoutAnimation {old.transform=CGAffineTransform(translationX:0,y:-travel)}
        leapOld=old;table.isUserInteractionEnabled=false
        func move(_ layer:CALayer,_ from:CGFloat,_ to:CGFloat){
            let a=CABasicAnimation(keyPath:"transform.translation.y");a.fromValue=from;a.toValue=to;a.duration=duration
            a.timingFunction=CAMediaTimingFunction(controlPoints:0.38,0.7,0.125,1);layer.add(a,forKey:"slide")
        }
        CATransaction.begin()
        CATransaction.setCompletionBlock{[weak self] in
            guard let self=self,self.leapTurn==turn,self.leapOld != nil else{return}
            self.endSlide();done()
        }
        move(old.layer,0,-travel)
        for cell in table.visibleCells {move(cell.layer,travel,0)}
        CATransaction.commit()
    }
    private func endSlide(){
        guard let old=leapOld else{return}
        old.removeFromSuperview();leapOld=nil
        for cell in table.visibleCells {cell.layer.removeAnimation(forKey:"slide")}
        table.isUserInteractionEnabled=true;jumping=false
    }
    // MARK: the menu of the chat
    // The pill takes its new size in one move; the words inside are never stretched.
    private func fitCrest(from old:CGRect){
        guard hasApplied,view.window != nil,!UIAccessibility.isReduceMotionEnabled,old.width>1,glassViews.count>1 else{return}
        UIView.performWithoutAnimation {self.header.contentView.layoutIfNeeded()}
        let new=crest.frame,dx=old.minX-new.minX
        guard abs(old.width-new.width)>0.5 else{return}
        let glass=glassViews[1],inside=[avatar as UIView,name.superview].compactMap{$0}
        UIView.performWithoutAnimation {glass.frame=CGRect(x:dx,y:0,width:old.width,height:new.height);for v in inside {v.transform=CGAffineTransform(translationX:dx,y:0)}}
        nativeGlide(0.32) {glass.frame=self.crest.bounds;for v in inside {v.transform = .identity}}
    }
    private func refreshMenu(){
        let words=["search","wall","block","wipe"].map{word($0,$0)},key=words.joined(separator:"|")+(saved ? "|own":"")
        guard key != menuKey else{return}
        menuKey=key
        func item(_ title:String,_ icon:String,_ red:Bool=false,_ run:@escaping()->Void)->UIAction {UIAction(title:title,image:UIImage(systemName:icon),attributes:red ? .destructive:[]){_ in run()}}
        dots.accessibilityLabel=word("more","More");phone.accessibilityLabel=word("call","Call")
        var block:[UIAction]=[]
        if !saved {block=[item(words[2],"hand.raised"){[weak self] in guard let self=self else{return};self.sure(self.word("askBlock","Block?"),self.name.text ?? "",words[2]){self.leave("block")}}]}
        dots.menu=UIMenu(children:[
            item(words[0],"magnifyingglass"){[weak self] in self?.startHunt()},
            item(words[1],"photo"){[weak self] in self?.leave("wallpapers")},
        ]+block+[
            item(words[3],"trash",true){[weak self] in guard let self=self else{return};self.sure(words[3],self.word("askWipe","Delete all messages?"),self.word("clear","Clear")){self.action?("wipe","")}}
        ])
    }
    @objc private func ring(){if recorder != nil || saved {return};view.endEditing(true);action?("call","")}
    private func leave(_ what:String){draftTimer?.invalidate();view.endEditing(true);action?("draft",input.text ?? "");action?(what,"")}
    private func sure(_ title:String,_ text:String,_ yes:String,_ run:@escaping()->Void){
        let a=UIAlertController(title:title,message:text,preferredStyle:.alert);a.overrideUserInterfaceStyle=darkMode ? .dark:.light
        a.addAction(UIAlertAction(title:word("cancel","Cancel"),style:.cancel));a.addAction(UIAlertAction(title:yes,style:.destructive){_ in run()})
        present(a,animated:true)
    }
    // MARK: search in the chat
    @objc fileprivate func startHunt(){
        guard !hunting else{huntInput.becomeFirstResponder();return}
        if part != 2 {wantLeap="?";action?("part",2);return}
        hunting=true;huntText="";huntHits=[];huntAt=0;huntInput.text="";huntInput.placeholder=word("search","Search")
        showHits();swapBars();refreshJump()
        huntInput.becomeFirstResponder()
        action?("history","")
    }
    @objc fileprivate func endHunt(){
        guard hunting else{return}
        hunting=false;huntTimer?.invalidate();huntInput.resignFirstResponder();huntText="";huntHits=[]
        NativeBubbleCell.hunted="";NativeBubbleCell.huntedAt = -1;repaintRows();swapBars();refreshJump()
    }
    private func swapBars(){
        let on=hunting,usual:[UIView]=[back,crest,duo,attach,field,sendButton],search:[UIView]=[huntBox,huntClose,huntUp,huntDown]
        for v in search+[huntCount] where v !== huntClose || !nativeTopBar {v.isHidden=false}
        barTurned?()
        nativeGlide(0.3,{
            for v in usual {v.alpha=on ? 0:1}
            for v in search {v.alpha=on ? 1:0}
            if !on {self.huntCount.alpha=0}
        }){[weak self] in
            guard let self=self,!self.hunting else{return}
            for v in search+[self.huntCount] {v.isHidden=true}
        }
    }
    func textFieldShouldReturn(_ textField:UITextField)->Bool {huntTimer?.fire();textField.resignFirstResponder();return true}
    @objc fileprivate func huntTyped(){
        huntTimer?.invalidate()
        huntTimer=Timer.scheduledTimer(withTimeInterval:0.12,repeats:false){[weak self] _ in self?.hunt()}
    }
    private func hunt(){
        let text=(huntInput.text ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
        guard hunting,text != huntText else{return}
        huntText=text;NativeBubbleCell.hunted=nativeFold(text)
        // The newest message with these words comes first, the arrow up goes to the older ones.
        findHits();huntAt=0;repaintRows();showHits()
        if let row=huntHits.first {leap(to:row)}
    }
    private func findHits(){
        let q=NativeBubbleCell.hunted
        huntHits=q.isEmpty ? []:rows.indices.reversed().filter{rows[$0].system.isEmpty && (nativeFold(rows[$0].text) as NSString).range(of:q,options:.literal).location != NSNotFound}
    }
    private func showHits(){
        let some = !huntHits.isEmpty
        huntLabel.text=some ? word("of","{a} / {b}").replacingOccurrences(of:"{a}",with:"\(huntAt+1)").replacingOccurrences(of:"{b}",with:"\(huntHits.count)"):word("none","No results")
        huntUp.isEnabled=huntAt+1<huntHits.count;huntDown.isEnabled=huntAt>0 && some
        for (b,g) in [(huntUp,huntUpGlyph),(huntDown,huntDownGlyph)] {g.alpha=b.isEnabled ? 1:0.35}
        let alpha:CGFloat=hunting && !huntText.isEmpty ? 1:0
        if huntCount.alpha != alpha {UIView.animate(withDuration:0.18){self.huntCount.alpha=alpha}}
    }
    @objc fileprivate func huntOlder(){huntStep(1)}
    @objc fileprivate func huntNewer(){huntStep(-1)}
    private func huntStep(_ by:Int){
        guard huntHits.indices.contains(huntAt+by) else{return}
        huntAt += by;showHits();leap(to:huntHits[huntAt])
    }
    private func repaintRows(){for p in table.indexPathsForVisibleRows ?? [] {if let cell=table.cellForRow(at:p) as? NativeBubbleCell {configureCell(cell,p.row)}}}
    // Brings a message to the middle of the free part of the screen.
    private weak var litBand:UIView?
    private func light(_ key:String){
        litBand?.removeFromSuperview()
        guard let row=rows.firstIndex(where:{$0.key==key}),let cell=table.cellForRow(at:IndexPath(row:row,section:0)) as? NativeBubbleCell else{return}
        let b=cell.bubble.convert(cell.bubble.bounds,to:cell.contentView),full=cell.contentView.bounds,chip=rows[row].re.isEmpty ? 0:NativeBubbleLayout.chipRoom
        let band=UIView(frame:CGRect(x:0,y:b.minY-3,width:full.width,height:b.height+6+chip));band.backgroundColor=nativeColor("#2F9BFF",.systemBlue).withAlphaComponent(darkMode ? 0.34:0.28);band.isUserInteractionEnabled=false;band.autoresizingMask=[.flexibleWidth];band.alpha=0
        cell.contentView.addSubview(band);litBand=band
        UIView.animate(withDuration:0.16,delay:0,options:[.allowUserInteraction,.curveEaseOut],animations:{band.alpha=1}){_ in
            UIView.animate(withDuration:0.45,delay:0.6,options:[.allowUserInteraction,.curveEaseInOut],animations:{band.alpha=0}){_ in band.removeFromSuperview()}
        }
    }
    private func leap(to row:Int,lit:Bool=false){
        guard rows.indices.contains(row) else{return}
        let aim=rows[row].key
        if !lit {NativeBubbleCell.huntedAt=rows[row].index;repaintRows()}
        endSlide();leapTurn += 1;let turn=leapTurn
        jumping=false
        stopIncomingFollow();incomingPending.removeAll();calmJelly()
        table.setContentOffset(table.contentOffset,animated:false);updateBottomInset()
        let middle=(header.bounds.height+dock.frame.minY)/2,from=table.contentOffset.y,end=bottomOffset()
        let target=max(-table.adjustedContentInset.top,min(end,table.rectForRow(at:IndexPath(row:row,section:0)).midY+tableTop-middle))
        bottomPinned=abs(target-end)<1;dateGeneration += 1;dateActive=true
        let light={[weak self] in
            guard let self=self,self.leapTurn==turn else{return}
            self.settleDate();if lit {self.light(aim)}
        }
        if abs(target-from)<1 {light();return}
        if UIAccessibility.isReduceMotionEnabled {table.setContentOffset(CGPoint(x:0,y:target),animated:false);light();return}
        if abs(target-from)<view.bounds.height*0.9 {
            table.setContentOffset(CGPoint(x:0,y:target),animated:true)
            DispatchQueue.main.asyncAfter(deadline:.now()+0.3,execute:light);return
        }
        // Far away: the old screen leaves while the place of the message arrives.
        slide(to:target,duration:0.4){[weak self] in self?.paintDate();self?.refreshJump();self?.settleDate();if lit {self?.light(aim)}}
    }
    // MARK: message menu
    private weak var away:UIView?
    private weak var held:NativeHeld?
    private var heldRow:NativeMessage?
    private func place(_ m:NativeMessage)->Int? {rows.firstIndex{m.key.isEmpty ? $0.index==m.index:$0.key==m.key}}
    private func bubbleCell(_ m:NativeMessage)->NativeBubbleCell? {place(m).flatMap{table.cellForRow(at:IndexPath(row:$0,section:0)) as? NativeBubbleCell}}
    private func outlineBox(_ c:NativeBubbleCell)->CGRect {(c.outline?.bounds ?? c.bubble.bounds).union(c.bubble.bounds).integral}
    @objc private func holdMessage(_ g:UILongPressGestureRecognizer){
        switch g.state {
        case .began:
            guard held==nil,recorder==nil,presentedViewController==nil,sendAnimator==nil,let p=table.indexPathForRow(at:g.location(in:table)),rows.indices.contains(p.row),let cell=table.cellForRow(at:p) as? NativeBubbleCell else{return}
            guard rows[p.row].system.isEmpty,cell.bubble.superview===cell.contentView,cell.bubble.bounds.insetBy(dx:-10,dy:-4).contains(g.location(in:cell.bubble)) else{return}
            hold(p.row,cell);held?.slide(g.location(in:held))
        case .changed:held?.slide(g.location(in:held))
        case .ended:held?.lift(g.location(in:held))
        default:break
        }
    }
    private func hold(_ row:Int,_ cell:NativeBubbleCell){
        guard let over=view.window else{return}
        // over the whole screen: the buttons of the bar lie above the chat and grow soft with it
        let m=rows[row],b=cell.bubble,box=outlineBox(cell),full=b.convert(b.bounds,to:over)
        // One more bubble like it lies on top: a voice in it plays on, everything in it moves as before.
        let twin=NativeBubbleCell(style:.default,reuseIdentifier:nil),live=UIView(frame:b.convert(box,to:over));twin.overrideUserInterfaceStyle=darkMode ? .dark:.light;live.isUserInteractionEnabled=false
        UIView.performWithoutAnimation{
            twin.frame=CGRect(x:0,y:0,width:table.bounds.width,height:table.rectForRow(at:IndexPath(row:row,section:0)).height);configureCell(twin,row);twin.setNeedsLayout();twin.layoutIfNeeded()
            twin.bubble.removeFromSuperview();twin.bubble.transform = .identity;twin.bubble.frame.origin=CGPoint(x:-box.minX,y:-box.minY);live.addSubview(twin.bubble)
        }
        var list=part != 2 ? []:[NativeHeld.Choice(title:word("reply","Reply"),sign:"arrowshape.turn.up.left",red:false,quick:false){[weak self] in if let s=self,let r=s.place(m) {s.reply(s.rows[r])}}]
        if !m.text.isEmpty {list.append(NativeHeld.Choice(title:word("copy","Copy"),sign:"doc.on.doc",red:false,quick:true){UIPasteboard.general.string=m.text})}
        if m.can && m.call.isEmpty {list.append(NativeHeld.Choice(title:word("forward","Forward"),sign:"arrowshape.turn.up.right",red:false,quick:false){[weak self] in self?.view.endEditing(true);self?.action?("forward",m.key)})}
        list.append(NativeHeld.Choice(title:word("delete","Delete"),sign:"trash",red:true,quick:false){[weak self] in self?.askDelete(m)})
        let top=view.safeAreaInsets.top+8,floor=min(view.bounds.height-view.safeAreaInsets.bottom,dock.frame.maxY)-8
        let room=CGRect(x:0,y:top,width:view.bounds.width,height:max(100,floor-top))
        let h=NativeHeld(frame:over.bounds,picture:live,from:b.convert(box,to:over),edge:(full.minX,full.maxX),low:full.maxY+(m.re.isEmpty ? 0:NativeBubbleLayout.chipRoom),room:room,dark:darkMode,mine:m.mine,ink:darkMode ? .white:UIColor(white:0.08,alpha:1),choices:list,worn:m.reMine,react:m.can && m.call.isEmpty ? {[weak self] e in self?.react(m,e)}:nil);h.twin=twin
        h.home={[weak self] in guard let s=self,let c=s.bubbleCell(m) else{return nil};return c.bubble.convert(s.outlineBox(c),to:s.view.window)}
        h.gone={[weak self] in self?.away?.layer.opacity=1;self?.away=nil;self?.heldRow=nil}
        heldRow=m;held=h;stopIncomingFollow();table.setContentOffset(table.contentOffset,animated:false)
        over.addSubview(h);twin.paintWash();away=b;b.layer.opacity=0;swipeHaptic.impactOccurred(intensity:0.8);h.open()
        UIAccessibility.post(notification:.screenChanged,argument:h)
    }
    override func viewWillDisappear(_ animated:Bool){super.viewWillDisappear(animated);if let h=held {h.gone?();h.removeFromSuperview()}}
    // The list has changed behind the held message: another cell may carry it now, or it is gone.
    private func heldStays(){
        guard let h=held,let m=heldRow else{return}
        guard place(m) != nil else{h.home=nil;h.close();return}
        if let r=place(m),let t=h.twin {configureCell(t,r);t.paintWash()}
        let b=bubbleCell(m)?.bubble;if b !== away {away?.layer.opacity=1;away=b;b?.layer.opacity=0}
    }
    private func react(_ m:NativeMessage,_ e:String){guard !e.isEmpty else{return};swipeHaptic.impactOccurred(intensity:0.6);action?("react",["key":m.key,"e":e])}
    private func askDelete(_ m:NativeMessage){
        guard place(m) != nil else{return}
        let a=UIAlertController(title:word("askDelete","Delete this message?"),message:nil,preferredStyle:.alert);a.overrideUserInterfaceStyle=darkMode ? .dark:.light
        let name:Any=m.key.isEmpty ? m.index:m.key
        if saved {a.addAction(UIAlertAction(title:word("delete","Delete"),style:.destructive){[weak self] _ in self?.action?("delete",name)});a.addAction(UIAlertAction(title:word("cancel","Cancel"),style:.cancel));present(a,animated:true);return}
        a.addAction(UIAlertAction(title:word("deleteBoth","Delete for Everyone"),style:.destructive){[weak self] _ in self?.action?("deleteboth",name)})
        a.addAction(UIAlertAction(title:word("deleteMe","Delete for Me"),style:.destructive){[weak self] _ in self?.action?("delete",name)})
        a.addAction(UIAlertAction(title:word("cancel","Cancel"),style:.cancel));present(a,animated:true)
    }
    // Which one message is missing now, when nothing else has changed.
    private func missing(_ a:[NativeMessage],_ b:[NativeMessage])->Int? {
        guard b.count==a.count-1 else{return nil}
        let same={(x:NativeMessage,y:NativeMessage) in x.text==y.text && x.time==y.time && x.date==y.date && x.mine==y.mine && x.voice==y.voice && x.file==y.file && x.photo==y.photo && x.quote==y.quote}
        let k=zip(a,b).prefix{same($0.0,$0.1)}.count
        return zip(a[(k+1)...],b[k...]).allSatisfy{same($0.0,$0.1)} ? k:nil
    }
    // A deleted bubble draws in a little and all of it comes apart at once into quick thin streaks of its own colour, which stay near.
    private func plop(_ cell:NativeBubbleCell,_ mine:Bool){
        let b=cell.bubble,box=b.bounds.insetBy(dx:-8,dy:-2);guard box.width>4,box.height>4,box.height<2000 else{return}
        let picture=UIGraphicsImageRenderer(bounds:box).image(actions:{c in b.layer.render(in:c.cgContext)}),w=b.bounds.width,h=b.bounds.height
        // The bubble lies under its neighbours, the streaks fly over them.
        let place=b.convert(box,to:view),body=UIImageView(image:picture),host=UIView(frame:place);body.frame=place
        for v in [body,host] {v.isUserInteractionEnabled=false};view.insertSubview(body,belowSubview:table);view.insertSubview(host,belowSubview:header);b.alpha=0
        // only so much lighter or darker that a grey one is seen on its ground
        let own=Self.colour(picture,CGRect(x:box.width*0.3,y:5,width:box.width*0.4,height:3)),ink=mine ? own:Self.mixed(own,darkMode ? .white:UIColor(red:0.11,green:0.15,blue:0.2,alpha:1),darkMode ? 0.22:0.16)
        let start=host.layer.convertTime(CACurrentMediaTime(),from:nil),mid=CGPoint(x:host.bounds.midX,y:host.bounds.midY)
        CATransaction.begin();CATransaction.setDisableActions(true);CATransaction.setCompletionBlock{body.removeFromSuperview();host.removeFromSuperview()}
        func keep(_ a:CAAnimation,_ late:Double,_ long:Double,_ l:CALayer,_ name:String){a.beginTime=start+late;a.duration=long;a.fillMode = .both;a.isRemovedOnCompletion=false;l.add(a,forKey:name)}
        let draw=CAKeyframeAnimation(keyPath:"transform.scale"),pale=CAKeyframeAnimation(keyPath:"opacity"),pace=[CAMediaTimingFunction(name:.easeOut),CAMediaTimingFunction(name:.easeIn)]
        draw.values=[1,0.95,0.99];pale.values=[1,1,0];for a in [draw,pale] {a.keyTimes=[0,0.55,1];a.timingFunctions=pace}
        keep(draw,0,0.19,body.layer,"draw");keep(pale,0,0.19,body.layer,"pale")
        // Evenly from all of its face, away from the middle: pointed at both ends, they grow shorter and thinner on their way. One layer draws them all.
        struct Streak {let x,y,g,go,z,s,late,long:CGFloat}
        func some(_ a:CGFloat,_ b:CGFloat)->CGFloat {CGFloat.random(in:a...b)}
        let step=max(11.5,sqrt(w*h/420)),nx=max(3,Int((w/step).rounded())),ny=max(2,Int((h/step).rounded()))
        var bits:[Streak]=[]
        for i in 0..<nx*ny {
            let x:CGFloat=(CGFloat(i%nx)+some(0.12,0.88))/CGFloat(nx)*w-w/2
            let y:CGFloat=(CGFloat(i/nx)+some(0.12,0.88))/CGFloat(ny)*h-h/2
            let ax:CGFloat=x*2/w,ay:CGFloat=y*2/h
            let g:CGFloat=atan2(ay*0.9+some(-0.25,0.25),ax*1.1+some(-0.25,0.25)),go:CGFloat=5+min(1,hypot(ax,ay))*9+some(0,13)
            bits.append(Streak(x:x,y:y,g:g,go:go,z:some(0.5,1.02),s:some(9,20),late:some(0,0.035),long:some(0.3,0.52)))
        }
        let whole:CGFloat=0.56,n=28
        func shape(_ t:CGFloat)->CGPath {
            let p=CGMutablePath()
            for d in bits {
                let q:CGFloat=min(1,max(0,(t-d.late)/d.long)),out:CGFloat=d.go*(1-pow(1-q,2.6)),seen=q>0 && q<1
                let z:CGFloat=seen ? d.z*(1-q*q*q)*min(1,0.35+(1-q)*1.6):0,l:CGFloat=seen ? d.s*min(1,0.3+q*6)*pow(1-q,0.7)+1:0
                let m=CGAffineTransform(translationX:mid.x+d.x+cos(d.g)*out,y:mid.y+d.y+sin(d.g)*out).rotated(by:d.g)
                p.move(to:CGPoint(x:l*0.35,y:0),transform:m);p.addQuadCurve(to:CGPoint(x:-l*0.65,y:0),control:CGPoint(x:0,y:z*2),transform:m);p.addQuadCurve(to:CGPoint(x:l*0.35,y:0),control:CGPoint(x:0,y:-z*2),transform:m);p.closeSubpath()
            }
            return p
        }
        let burst=CAShapeLayer(),fly=CAKeyframeAnimation(keyPath:"path");burst.fillColor=ink.cgColor;burst.path=shape(0);host.layer.addSublayer(burst)
        fly.values=(0...n).map{shape(whole*CGFloat($0)/CGFloat(n))};keep(fly,0.1,Double(whole),burst,"fly")
        CATransaction.commit()
    }
    private static func colour(_ p:UIImage,_ r:CGRect)->UIColor {
        guard let c=p.cgImage?.cropping(to:CGRect(x:r.minX*p.scale,y:r.minY*p.scale,width:r.width*p.scale,height:r.height*p.scale)) else{return .systemBlue}
        var b=[UInt8](repeating:0,count:4);guard let x=CGContext(data:&b,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return .systemBlue}
        x.interpolationQuality = .medium;x.draw(c,in:CGRect(x:0,y:0,width:1,height:1));return b[3]>60 ? UIColor(red:CGFloat(b[0])/CGFloat(b[3]),green:CGFloat(b[1])/CGFloat(b[3]),blue:CGFloat(b[2])/CGFloat(b[3]),alpha:1):.systemBlue
    }
    private static func mixed(_ a:UIColor,_ b:UIColor,_ k:CGFloat)->UIColor {
        var x=(CGFloat(0),CGFloat(0),CGFloat(0),CGFloat(0)),y=x;a.getRed(&x.0,green:&x.1,blue:&x.2,alpha:&x.3);b.getRed(&y.0,green:&y.1,blue:&y.2,alpha:&y.3)
        return UIColor(red:x.0+(y.0-x.0)*k,green:x.1+(y.1-x.1)*k,blue:x.2+(y.2-x.2)*k,alpha:1)
    }
    private func makeReplyGhost(frame:CGRect)->UIView {
        let ghost=UIView(frame:frame);ghost.backgroundColor=field.backgroundColor;ghost.layer.cornerRadius=20;ghost.layer.borderWidth=replyBar.layer.borderWidth;ghost.layer.borderColor=replyBar.layer.borderColor;ghost.clipsToBounds=true
        let rail=UIView(frame:CGRect(x:0,y:0,width:6,height:frame.height));rail.tag=901;rail.backgroundColor=replyRail.backgroundColor;ghost.addSubview(rail)
        for (i,label) in [replyTitle,replyText].enumerated() {let copy=UILabel(frame:label.frame);copy.tag=902+i;copy.font=label.font;copy.textColor=label.textColor;copy.attributedText=label.attributedText;copy.lineBreakMode=label.lineBreakMode;ghost.addSubview(copy)}
        return ghost
    }
    private func clearFlyingRow(growing:Bool=false){
        CATransaction.begin();CATransaction.setDisableActions(true)
        if let cell=hiddenBubbleCell,cell.bubble.superview === flyingCell {cell.restoreBubble(growing:growing)}
        if let n=flyingRow,let cell=table.cellForRow(at:IndexPath(row:n,section:0)) as? NativeBubbleCell {cell.bubble.alpha=1}
        flyingRow=nil;hiddenBubbleCell=nil
        CATransaction.commit()
    }
    private func stopSendMotion(growing:Bool=false) {
        stopIncomingFollow();endSlide()
        replyGhost?.removeFromSuperview();replyGhost=nil
        sendAnimator?.stopAnimation(true);sendAnimator=nil;bottomGlass.transform = .identity
        for v in [field,input,placeholder] {v.layer.removeAnimation(forKey:"it257-send-bounds");v.layer.removeAnimation(forKey:"it257-send-position")};placeholder.layer.removeAnimation(forKey:"it257-send-opacity")
        clearFlyingRow(growing:growing);flightQuoteBox?.alpha=1;flightQuoteBox=nil;flightQuoteTarget=nil;flyingCell?.removeFromSuperview();flyingCell=nil
        for cell in movingCells {cell.contentView.layer.removeAnimation(forKey:"it257-send-transform.translation.y");cell.bubble.layer.removeAnimation(forKey:"it257-send-transform");cell.contentView.transform = .identity;cell.bubble.transform = .identity;cell.bubble.alpha=1;cell.stopWash();if !growing {cell.endGrow()}}
        movingCells.removeAll()
        for item in [field,attach,sendButton] {item.transform = .identity}
    }
    private func animateSentBubble(_ cell:NativeBubbleCell,from source:CGRect) {
        let destination=cell.bubble.convert(cell.bubble.bounds,to:view)
        guard destination.width>0,destination.height>0 else{return}
        // Construct a lightweight bubble from its laid-out labels. Never synchronously capture a rendered frame.
        let moving=UIView(frame:destination);moving.backgroundColor=outColor;moving.layer.cornerRadius=16
        for label in [cell.bodyLabel,cell.timeLabel] where !label.isHidden {
            let copy=UILabel(frame:label.frame);copy.text=label.text;copy.font=label.font;copy.textColor=label.textColor;copy.numberOfLines=label.numberOfLines;copy.textAlignment=label.textAlignment;copy.lineBreakMode=label.lineBreakMode;if let rich=label.attributedText{copy.attributedText=rich};moving.addSubview(copy)
        }
        let tick=NativeTickView(frame:cell.tick.frame);tick.configure(read:false,color:outgoingMeta,animated:false);moving.addSubview(tick)

        let start=CGRect(x:source.minX+8,y:source.minY+max(0,(source.height-destination.height)/2),width:min(source.width-8,destination.width),height:destination.height)
        guard start.width>0 else{return}
        moving.frame=destination;moving.clipsToBounds=false
        let dx=start.midX-destination.midX,dy=start.midY-destination.midY
        moving.transform=CGAffineTransform(translationX:dx,y:dy).scaledBy(x:0.94,y:0.94)
        view.addSubview(moving);cell.bubble.alpha=0
        let animator=UIViewPropertyAnimator(duration:0.29,controlPoint1:CGPoint(x:0.18,y:0.78),controlPoint2:CGPoint(x:0.24,y:1)) { moving.transform = .identity }
        animator.addCompletion{_ in cell.bubble.alpha=1;moving.removeFromSuperview()};animator.startAnimation()
    }
    // The mask reaches far below the blur: while a tall field is shrinking the bottom of the screen stays blurred.
    private func fitBottomMask(){
        let height=max(1,bottomGlass.bounds.height),box=CGRect(x:0,y:0,width:bottomGlass.bounds.width,height:height+260)
        bottomGlass.mask?.frame=box;bottomMask.frame=box
        bottomMask.locations=[0,NSNumber(value:Double(0.58*height/box.height)),NSNumber(value:Double(height/box.height))]
    }
    override func viewDidLayoutSubviews(){
        super.viewDidLayoutSubviews()
        CATransaction.begin();CATransaction.setDisableActions(true)
        topGlass.mask?.frame=topGlass.bounds;fitBottomMask()
        topMask.frame=topGlass.bounds
        // The blur dies away along an even curve, so there is no line where it ends.
        topMask.colors=[1,1,0.86,0.6,0.32,0.11,0].map{UIColor.black.withAlphaComponent($0).cgColor};let full=max(60,topGlass.bounds.height);topMask.locations=[0]+[50,40,29,18,8,0].map{NSNumber(value:Double((full-$0)/full))}
        bottomMask.colors=[UIColor.clear.cgColor,UIColor.black.withAlphaComponent(0.65).cgColor,UIColor.black.cgColor]
        CATransaction.commit()
        // The chosen photo keeps its own shape here too.
        var preview=CGSize(width:58,height:58)
        if let img=attachmentThumbnail.image,img.size.width>0,img.size.height>0 {let k=min(140/img.size.width,58/img.size.height);preview=CGSize(width:(img.size.width*k).rounded(),height:(img.size.height*k).rounded())}
        attachmentThumbnail.frame=CGRect(x:0,y:6+((58-preview.height)/2).rounded(),width:preview.width,height:preview.height)
        attachmentClose.frame=CGRect(x:preview.width-15,y:2,width:22,height:22)
        let rw=replyBar.bounds.width
        replyBar.bringSubviewToFront(replyRail);let replyX:CGFloat=replyThumbnail.isHidden ? 15:57;replyThumbnail.frame=CGRect(x:14,y:5,width:35,height:35);replyTitle.frame=CGRect(x:replyX,y:4,width:max(0,rw-replyX-36),height:18);replyText.frame=CGRect(x:replyX,y:23,width:max(0,rw-replyX-36),height:18);replyClose.frame=CGRect(x:max(0,rw-34),y:0,width:34,height:46)
        let newDockHeight=max(0,tableBottom-dock.frame.minY)+8
        placeFloating();paintWashes();fitShelf()
        guard abs(lastTableHeight-table.bounds.height)>0.5 || abs(lastDockHeight-newDockHeight)>0.5 else{return}
        let follow=lastTableHeight == 0 || bottomPinned
        let ride=lastTableHeight == 0 ? 0:newDockHeight-lastDockHeight
        lastTableHeight=table.bounds.height;lastDockHeight=newDockHeight
        let before=table.contentOffset.y
        updateBottomInset()
        guard !preparingSendMotion,sendAnimator == nil,incomingFollowLink == nil else{return}
        if follow {scrollBottom(animated:false)}
        else if abs(ride)>0.25,!table.isTracking {
            let y=min(bottomOffset(),max(-table.adjustedContentInset.top,before+ride))
            if abs(table.contentOffset.y-y)>0.25 {table.setContentOffset(CGPoint(x:0,y:y),animated:false)}
        }
    }
    private func updateBottomInset(){
        guard !adjusting else{return};adjusting=true
        let bottom=part==2 ? max(8,tableBottom-dock.frame.minY+8):overscan+view.safeAreaInsets.bottom+12
        let roof=header.bounds.height+10+stripRoom+partsRoom+overscan,top=part==2 ? max(roof,table.bounds.height-table.contentSize.height-bottom):roof
        if abs(table.contentInset.top-top)>0.5 || abs(table.contentInset.bottom-bottom)>0.5 {table.contentInset=UIEdgeInsets(top:top,left:0,bottom:bottom,right:0)}
        adjusting=false
    }
    private func isNearBottom()->Bool {
        table.contentSize.height+table.adjustedContentInset.bottom-(table.contentOffset.y+table.bounds.height)<80
    }
    private func bottomOffset()->CGFloat {
        guard !rows.isEmpty else{return -table.adjustedContentInset.top}
        let row=table.rectForRow(at:IndexPath(row:rows.count-1,section:0))
        let visibleHeight=max(1,dock.frame.minY>0 ? dock.frame.minY-tableTop-8 : table.bounds.height-table.adjustedContentInset.bottom)
        return max(-table.adjustedContentInset.top,max(table.contentSize.height,row.maxY)-visibleHeight)
    }
    private func scrollBottom(animated:Bool){
        guard !rows.isEmpty else{return}
        let y=bottomOffset()
        if abs(table.contentOffset.y-y)>0.25 {table.setContentOffset(CGPoint(x:0,y:y),animated:animated)}
    }
    private func stopIncomingFollow(){
        incomingFollowLink?.invalidate();incomingFollowLink=nil
    }
    private func startIncomingFollow(from origin:CGFloat,duration:CFTimeInterval=0.285,spring:Bool=false){
        stopIncomingFollow();bottomPinned=true;followDuration=duration;followSpring=spring
        incomingFollowFrom=origin;incomingFollowStart=CACurrentMediaTime();incomingSettleFrames=0
        if UIAccessibility.isReduceMotionEnabled {view.layoutIfNeeded();table.layoutIfNeeded();updateBottomInset();scrollBottom(animated:false);return}
        let link=CADisplayLink(target:self,selector:#selector(incomingFollowFrame(_:)))
        link.preferredFrameRateRange=CAFrameRateRange(minimum:80,maximum:120,preferred:120)
        incomingFollowLink=link;link.add(to:.main,forMode:.common)
    }
    @objc private func incomingFollowFrame(_ link:CADisplayLink){
        guard incomingFollowLink===link else{link.invalidate();return}
        // Recompute the final visible bottom from the real composer every frame.
        view.layoutIfNeeded();table.layoutIfNeeded();updateBottomInset()
        let t=CGFloat(min(1,max(0,(link.timestamp-incomingFollowStart)/followDuration)))
        let ease=followSpring ? nativeSpring(t):1-(1-t)*(1-t)*(1-t),target=bottomOffset()
        UIView.performWithoutAnimation {
            self.table.setContentOffset(CGPoint(x:0,y:self.incomingFollowFrom+(target-self.incomingFollowFrom)*ease),animated:false)
            self.table.layoutIfNeeded()
        }
        animateArrivingBubbles(force:t>=1)
        if t>=1 {
            incomingSettleFrames += 1
            if incomingSettleFrames>=3 {stopIncomingFollow();updateBottomInset();scrollBottom(animated:false);bottomPinned=true;incomingPending.removeAll();jumping=false;settleDate()}
        }
    }
    private func animateArrivingBubbles(force:Bool=false){
        guard !incomingPending.isEmpty else{return}
        for path in table.indexPathsForVisibleRows ?? [] where incomingPending.contains(path.row) {
            guard let cell=table.cellForRow(at:path) as? NativeBubbleCell else{continue}
            let frame=cell.bubble.convert(cell.bubble.bounds,to:view)
            if !force && frame.minY>dock.frame.minY+10 {continue}
            incomingPending.remove(path.row)
            // Only the new message glides in; old messages remain rigid in the scrolling table.
            incomingBubbleMotion(cell,holding:false)
        }
    }
    private func incomingBubbleMotion(_ cell:NativeBubbleCell,holding:Bool){
        // Presentation-only translation keeps layoutSubviews from ever modifying bubble geometry.
        let duration:CFTimeInterval=holding ? 1:0.36
        let x=CABasicAnimation(keyPath:"transform.translation.x");let away:CGFloat=flyMotion ? -4:-(holding || cell.bubble.frame.maxX<1 ? view.bounds.width:cell.bubble.frame.maxX+12);x.fromValue=away;x.toValue=holding ? away:0;x.duration=duration
        let y=CABasicAnimation(keyPath:"transform.translation.y");let low:CGFloat=flyMotion ? 12:0;y.fromValue=low;y.toValue=holding ? low:0;y.duration=duration
        let group=CAAnimationGroup();group.animations=[x,y];group.duration=duration;group.timingFunction=CAMediaTimingFunction(controlPoints:0.22,0.60,0.24,1)
        if holding {group.fillMode = .both;group.isRemovedOnCompletion=false}
        cell.bubble.layer.removeAnimation(forKey:"it255-incoming");cell.bubble.layer.add(group,forKey:"it255-incoming")
    }
    func scrollViewWillBeginDragging(_ scrollView:UIScrollView){if scrollView===table {stopIncomingFollow();jumping=false;dateGeneration += 1;dateActive=true;wakeJelly();animateArrivingBubbles(force:true);incomingPending.removeAll()}}
    func tableView(_ tableView:UITableView,numberOfRowsInSection section:Int)->Int{rows.count}
    // Photos are loaded when their place comes to the screen.
    private var askedPhotos:[Int]=[],voiceWanted:Int?
    private func askPhoto(_ row:Int){
        guard rows.indices.contains(row),rows[row].photo.hasPrefix("wait:") || rows[row].voice.hasPrefix("wait:") else{return}
        if askedPhotos.isEmpty {DispatchQueue.main.asyncAfter(deadline:.now()+0.03){[weak self] in guard let self=self else{return};let list=self.askedPhotos;self.askedPhotos=[];self.action?("photos",list)}}
        askedPhotos.append(rows[row].index)
    }
    func tableView(_ tableView:UITableView,cellForRowAt indexPath:IndexPath)->UITableViewCell{
        let cell=tableView.dequeueReusableCell(withIdentifier:"bubble",for:indexPath) as! NativeBubbleCell
        askPhoto(indexPath.row);configureCell(cell,indexPath.row);cell.bubble.alpha=flyingRow==indexPath.row ? 0:1;cell.bubble.transform = .identity;if incomingPending.contains(indexPath.row){incomingBubbleMotion(cell,holding:true)};return cell
    }
    private func restTop(_ index:Int)->CGFloat? {
        guard rows.indices.contains(index),table.numberOfRows(inSection:0)==rows.count,let l=layoutCache[index] else{return nil}
        return table.rectForRow(at:IndexPath(row:index,section:0)).minY+l.bubble.minY+stayShift
    }
    private func flags(_ index:Int)->(Bool,Bool,Bool){let m=rows[index];let day=index==0 || m.parted(from:rows[index-1]);let start=day || rows[index-1].mine != m.mine;let end=stableRunEnds.indices.contains(index) ? stableRunEnds[index] : true;return(day,start,end)}
    private func configureCell(_ cell:NativeBubbleCell,_ index:Int,animatedRead:Bool=false){guard rows.indices.contains(index) else{return};let (day,start,end)=flags(index);cell.ready=layoutCache[index].map{(layoutCacheWidth,$0)};cell.dayLabel.alpha=coveredRow==index ? 0:1;cell.washSpace=view;cell.washAll=wash;cell.washRest=sway ? nil:{[weak self] in self?.restTop(index)};cell.configure(rows[index],day:day,start:start,end:end,inColor:inColor,outColor:outColor,ink:ink,accent:accent,outgoingMeta:outgoingMeta,dark:darkMode,wash:wash,animatedRead:animatedRead)}
    func tableView(_ tableView:UITableView,heightForRowAt indexPath:IndexPath)->CGFloat{let w=tableView.bounds.width;if abs(layoutCacheWidth-w)>0.5 {layoutCacheWidth=w;layoutCache.removeAll(keepingCapacity:true)};if let cached=layoutCache[indexPath.row]{return cached.height};let (day,start,_)=flags(indexPath.row);let l=NativeBubbleLayout.calculate(rows[indexPath.row],width:w,showDay:day,start:start);layoutCache[indexPath.row]=l;return l.height}
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === table else{return}
        if table.isDragging || table.isDecelerating {
            if !adjusting {bottomPinned=isNearBottom()}
            wakeJelly();dateActive=true
        }
        drawJelly();paintDate();refreshJump();paintWashes()
    }
    // Colours of the wash behind own messages; empty in every theme but the standard one.
    private var wash:[CGColor]=[]
    private func paintWashes(){
        guard !wash.isEmpty else{return}
        for case let cell as NativeBubbleCell in table.visibleCells {cell.paintWash()}
    }
    func tableView(_ tableView:UITableView,willDisplay cell:UITableViewCell,forRowAt indexPath:IndexPath){if jellyLink != nil,let cell=cell as? NativeBubbleCell {drawJelly(cell)}}
    func scrollViewDidEndDragging(_ scrollView:UIScrollView,willDecelerate decelerate:Bool){if scrollView===table && !decelerate {settleDate()}}
    func scrollViewDidEndDecelerating(_ scrollView:UIScrollView){if scrollView===table {settleDate()}}
    func scrollViewWillEndDragging(_ scrollView: UIScrollView,withVelocity velocity:CGPoint,targetContentOffset:UnsafeMutablePointer<CGPoint>) {
        guard scrollView === table,input.isFirstResponder || huntInput.isFirstResponder else{return}
        let pan=table.panGestureRecognizer;let v=pan.velocity(in:view),t=pan.translation(in:view)
        if t.y>28 && abs(t.y)>abs(t.x) || v.y>380 && v.y>abs(v.x) {view.endEditing(true)}
    }
    func textViewDidBeginEditing(_ textView:UITextView) {
        // The dock carries the list up; the reading position is never thrown to the end.
    }
    func textViewDidChange(_ textView:UITextView){
        action?("typing",!(textView.text ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
        let size=input.sizeThatFits(CGSize(width:max(1,input.bounds.width),height:1000))
        let height=min(130,max(40,ceil(size.height)))
        input.isScrollEnabled=size.height>130
        if abs(inputHeight.constant-height)>0.5 {inputHeight.constant=height;UIView.animate(withDuration:0.24,delay:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{self.view.layoutIfNeeded()})}
        refreshSend()
        draftTimer?.invalidate();draftTimer=Timer.scheduledTimer(withTimeInterval:0.15,repeats:false){[weak self] _ in guard let self=self else{return};self.action?("draft",self.input.text ?? "")}
    }
    // The wallpaper leans with the hand, as if it lay behind the glass: the same count as in the preview.
    private var hand:CMMotionManager?,handRest:(Double,Double)?,handSoft=(0.0,0.0),handAt=0.0,handFrom=0.0
    private static let wallZoom:CGFloat=1/(1-0.078)
    private func lean(_ on:Bool){
        guard on != wallLeans else{return}
        wallLeans=on;handRest=nil;handSoft=(0,0);handFrom=CACurrentMediaTime()+0.34
        let move={self.wallpaper.transform=on ? CGAffineTransform(scaleX:Self.wallZoom,y:Self.wallZoom):.identity}
        if hasApplied {UIView.animate(withDuration:0.32,delay:0,options:[.allowUserInteraction,.curveEaseInOut],animations:move)} else {move();handFrom=0}
        hand?.stopDeviceMotionUpdates();hand=nil
        guard on,!UIAccessibility.isReduceMotionEnabled else{return}
        let sense=CMMotionManager();guard sense.isDeviceMotionAvailable else{return}
        hand=sense;sense.deviceMotionUpdateInterval=1/60
        sense.startDeviceMotionUpdates(to:.main){[weak self] now,_ in if let g=now?.gravity {self?.leaned(asin(max(-1,min(1,g.x))),asin(max(-1,min(1,-g.z))))}}
    }
    private func leaned(_ x:Double,_ y:Double){
        guard wallLeans,!wallpaperRests,view.window != nil,UIApplication.shared.applicationState == .active else{return}
        let now=CACurrentMediaTime(),dt=min(0.1,now-handAt);handAt=now;guard var rest=handRest,now>=handFrom else{handRest=(x,y);return}
        let k=min(1,dt*0.35),e=min(1,dt*9);rest.0+=(x-rest.0)*k;rest.1+=(y-rest.1)*k;handRest=rest
        let was=handSoft,wantX:Double=tanh((x-rest.0)/0.34)*0.034,wantY:Double=tanh((y-rest.1)/0.34)*0.022
        handSoft.0+=(wantX-was.0)*e;handSoft.1+=(wantY-was.1)*e
        guard abs(handSoft.0-was.0)+abs(handSoft.1-was.1)>0.00004 else{return}
        let b=wallpaper.bounds.size,p=wallpaper.image?.size ?? b,cover=max(b.width/max(1,p.width),b.height/max(1,p.height)),z=Self.wallZoom
        let farX=b.width*(z-1)/2,farY=b.height*(z-1)/2
        let wide:CGFloat=p.width*cover*z,high:CGFloat=p.height*cover*z,goX:CGFloat = -CGFloat(handSoft.0)*wide,goY:CGFloat = -CGFloat(handSoft.1)*high
        let dx:CGFloat=max(-farX,min(farX,goX)),dy:CGFloat=max(-farY,min(farY,goY))
        wallpaper.transform=CGAffineTransform(a:z,b:0,c:0,d:z,tx:dx,ty:dy)
    }
    private var glassTint:UIColor {nativeGlassTint(dark:darkMode,wall:wallNumber)}
    private var sendLit=false,sendTheme="",sendMic=false
    private static let micSign=UIImage(systemName:"mic",withConfiguration:UIImage.SymbolConfiguration(pointSize:19,weight:.medium)),planeSign=nativePlane(25)
    // MARK: voice messages
    fileprivate var recorder:NativeVoiceRecorder?,recBar:NativeVoiceBar?,recLocked=false,recRest=false,recTimer:Timer?,recGlow:UIView?,recLock:UIView?,recPause:UIButton?,recFrom=CGPoint.zero
    private lazy var micHold:UILongPressGestureRecognizer={let g=UILongPressGestureRecognizer(target:self,action:#selector(holdMic(_:)));g.minimumPressDuration=0.17;g.delegate=self;return g}()
    private var nothingTyped:Bool {(input.text ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && pendingPhoto.isEmpty}
    @objc private func holdMic(_ g:UILongPressGestureRecognizer){
        let at=g.location(in:view)
        switch g.state {
        case .began:recFrom=at;startVoice(locked:false)
        case .changed:
            guard recorder != nil,!recLocked else{return}
            var x=min(0,at.x-recFrom.x),y=min(0,at.y-recFrom.y);if abs(x)>abs(y) {y=0} else {x=0}
            sendButton.transform=CGAffineTransform(translationX:x,y:0).scaledBy(x:Self.recBig,y:Self.recBig);recBar?.slide(x);recLock?.transform=CGAffineTransform(translationX:0,y:y*0.35)
            if x < -105 {sendHaptic.impactOccurred(intensity:0.8);endVoice(send:false)} else if y < -62 {sendHaptic.impactOccurred(intensity:0.8);lockVoice()}
        case .ended:if !recLocked {endVoice(send:true)}
        case .cancelled,.failed:if recorder != nil && !recLocked {lockVoice()}
        default:break
        }
    }
    // The button under the finger keeps its size, only a soft ring around it breathes with the voice.
    private static let recBig:CGFloat=1
    private func startVoice(locked:Bool){
        guard recorder==nil,sendAnimator==nil,!CallDesk.on else{return}
        if !NativeVoiceRecorder.pretend {
            let session=AVAudioSession.sharedInstance()
            if session.recordPermission == .undetermined {session.requestRecordPermission{_ in};return}
            if session.recordPermission != .granted {
                let a=UIAlertController(title:word("micOff","No access to the microphone"),message:nil,preferredStyle:.alert);a.overrideUserInterfaceStyle=darkMode ? .dark:.light
                a.addAction(UIAlertAction(title:word("cancel","Cancel"),style:.cancel));a.addAction(UIAlertAction(title:word("settings","Settings"),style:.default){_ in if let u=URL(string:UIApplication.openSettingsURLString) {UIApplication.shared.open(u)}});present(a,animated:true);return
            }
        }
        NativeVoicePlayer.shared.stop()
        let r=NativeVoiceRecorder();guard r.start() else{return}
        recorder=r;recLocked=false;recRest=false;sendHaptic.impactOccurred(intensity:0.8);sendHaptic.prepare();UIApplication.shared.isIdleTimerDisabled=true
        let host=dock.contentView,bar=NativeVoiceBar(accent:accent,ink:ink,tint:glassTint,hint:word("slide","Slide to cancel"),cancel:word("cancel","Cancel"))
        bar.translatesAutoresizingMaskIntoConstraints=false;host.insertSubview(bar,belowSubview:sendButton);bar.stop.addAction(UIAction{[weak self] _ in self?.endVoice(send:false)},for:.touchUpInside)
        NSLayoutConstraint.activate([bar.leadingAnchor.constraint(equalTo:attach.leadingAnchor),bar.trailingAnchor.constraint(equalTo:field.trailingAnchor),bar.bottomAnchor.constraint(equalTo:sendButton.bottomAnchor),bar.heightAnchor.constraint(equalToConstant:40)])
        let glow=UIView();glow.backgroundColor=accent.withAlphaComponent(0.28);glow.layer.cornerRadius=20;glow.isUserInteractionEnabled=false;glow.bounds=CGRect(x:0,y:0,width:40,height:40);host.insertSubview(glow,belowSubview:sendButton);glow.center=sendButton.center
        recBar=bar;recGlow=glow;UIView.performWithoutAnimation{host.layoutIfNeeded()}
        bar.alpha=0;bar.transform=CGAffineTransform(translationX:26,y:0);glow.transform=CGAffineTransform(scaleX:0.4,y:0.4)
        if !locked {
            let l=UIVisualEffectView(effect:UIBlurEffect(style:.systemThinMaterial));l.isUserInteractionEnabled=false;l.layer.cornerRadius=20;l.clipsToBounds=true;if !nativeLiquid(l,radius:20) {l.contentView.backgroundColor=glassTint}
            let at=sendButton.convert(sendButton.bounds,to:view);l.frame=CGRect(x:at.midX-20,y:at.minY-112,width:40,height:70)
            for (i,n) in ["lock.fill","chevron.up"].enumerated() {let v=UIImageView(image:UIImage(systemName:n,withConfiguration:UIImage.SymbolConfiguration(pointSize:i==0 ? 16:13,weight:.semibold)));v.tintColor=ink.withAlphaComponent(i==0 ? 0.9:0.55);v.contentMode = .center;v.frame=CGRect(x:0,y:i==0 ? 8:40,width:40,height:24);l.contentView.addSubview(v)}
            view.addSubview(l);recLock=l;l.alpha=0;l.transform=CGAffineTransform(translationX:0,y:24)
        }
        UIView.animate(withDuration:0.34,delay:0,usingSpringWithDamping:0.86,initialSpringVelocity:0,options:[.allowUserInteraction,.beginFromCurrentState],animations:{
            bar.alpha=1;bar.transform = .identity;self.field.alpha=0;self.attach.alpha=0;self.recLock?.alpha=1;self.recLock?.transform = .identity;glow.transform=CGAffineTransform(scaleX:1.4,y:1.4);self.sendButton.transform=CGAffineTransform(scaleX:Self.recBig,y:Self.recBig)})
        recTimer=Timer(timeInterval:0.05,repeats:true){[weak self] _ in
            guard let self=self,let r=self.recorder else{return};let v=r.level();self.recBar?.time(r.secs)
            UIView.animate(withDuration:0.12,delay:0,options:[.beginFromCurrentState,.allowUserInteraction,.curveLinear],animations:{self.recGlow?.transform=self.sendButton.transform.scaledBy(x:1.12+v*0.85,y:1.12+v*0.85)})
            if r.secs>900 {self.endVoice(send:true)}
        }
        if let t=recTimer {RunLoop.main.add(t,forMode:.common)}
        if locked {lockVoice()} else {refreshSend()}
    }
    private func lockVoice(){
        guard recorder != nil,!recLocked else{return};recLocked=true;recBar?.lock();refreshSend();showPause()
        let l=recLock;recLock=nil;UIView.animate(withDuration:0.25,animations:{l?.alpha=0;l?.transform=CGAffineTransform(translationX:0,y:-16);self.sendButton.transform=CGAffineTransform(scaleX:Self.recBig,y:Self.recBig)}){_ in l?.removeFromSuperview()}
    }
    // Once it goes on by itself, a pause stands where the lock was.
    private func showPause(){
        let b=UIButton(type:.custom),g=UIVisualEffectView(effect:UIBlurEffect(style:.systemThinMaterial));g.isUserInteractionEnabled=false;g.layer.cornerRadius=21;g.clipsToBounds=true;if !nativeLiquid(g,radius:21) {g.contentView.backgroundColor=glassTint}
        let at=dock.contentView.convert(sendButton.center,to:view);b.frame=CGRect(x:at.x-21,y:at.y-98,width:42,height:42);g.frame=b.bounds;b.addSubview(g)
        let i=UIImageView(frame:b.bounds);i.contentMode = .center;i.tintColor=ink;let sign={(on:Bool) in i.image=UIImage(systemName:on ? "mic.fill":"pause.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:17,weight:.semibold))};sign(false);b.addSubview(i)
        b.addAction(UIAction{[weak self] _ in guard let self=self,let r=self.recorder else{return};self.recRest = !self.recRest;r.hold(self.recRest);sign(self.recRest);self.recBar?.paused(self.recRest);self.sendHaptic.impactOccurred(intensity:0.5)},for:.touchUpInside)
        view.addSubview(b);recPause=b;b.alpha=0;b.transform=CGAffineTransform(scaleX:0.6,y:0.6);UIView.animate(withDuration:0.32,delay:0.1,usingSpringWithDamping:0.8,initialSpringVelocity:0,options:[.allowUserInteraction],animations:{b.alpha=1;b.transform = .identity})
    }
    private func endVoice(send:Bool){
        guard let r=recorder else{return};recorder=nil;recLocked=false;recTimer?.invalidate();recTimer=nil;UIApplication.shared.isIdleTimerDisabled=false
        let made=r.finish(send),bar=recBar,glow=recGlow,l=recLock,from=bar?.convert(bar?.bounds ?? .zero,to:view) ?? .zero;recBar=nil;recGlow=nil;recLock=nil;let rest=recPause;recPause=nil;UIView.animate(withDuration:0.2,animations:{rest?.alpha=0;rest?.transform=CGAffineTransform(scaleX:0.6,y:0.6)}){_ in rest?.removeFromSuperview()}
        let still=UIAccessibility.isReduceMotionEnabled,bin=made==nil && !still
        UIView.animate(withDuration:0.26,delay:0,options:[.allowUserInteraction,.beginFromCurrentState],animations:{
            if !bin {bar?.alpha=0;self.field.alpha=1;self.attach.alpha=1};glow?.alpha=0;glow?.transform=CGAffineTransform(scaleX:0.4,y:0.4);l?.alpha=0;self.sendButton.transform = .identity
        }){_ in if !bin {bar?.removeFromSuperview()};glow?.removeFromSuperview();l?.removeFromSuperview()}
        if bin {
            bar?.throwAway(ink){[weak self] in self?.sendHaptic.impactOccurred(intensity:0.6)}
            UIView.animate(withDuration:0.24,delay:0.74,options:[.allowUserInteraction],animations:{bar?.alpha=0}){_ in bar?.removeFromSuperview()}
            DispatchQueue.main.asyncAfter(deadline:.now()+0.72){[weak self] in guard let self=self,self.recorder==nil else{return};UIView.animate(withDuration:0.24,delay:0,options:[.allowUserInteraction],animations:{self.field.alpha=1;self.attach.alpha=1})}
        }
        refreshSend()
        if let (data,secs,wave)=made {launch("","",["voice":"data:audio/mp4;base64,"+data.base64EncodedString(),"secs":(secs*10).rounded()/10,"wave":wave],from:from)}
    }
    private var strip:NativeVoiceStrip?,stripKey="",stripRoom:CGFloat=0
    // "Saved": media, files, the chat, links, voices. The page says which part is shown and gives only its messages.
    private var saved=false,part=2,partsRoom:CGFloat=0,wantLeap="",partsGlass:UIVisualEffectView?,partsShelf:NativeShelf?,partsBack:UIView?,partsNone:UIVisualEffectView?
    private var partWords:[CGFloat]=[]
    private let parts=UISegmentedControl(),noneText=UILabel(),noneSign=UIImageView(image:UIImage(systemName:"bookmark.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:32,weight:.black)))
    private func makeParts(){
        saved=true;partsRoom=46;phone.isHidden=true;status.isHidden=true;crest.isUserInteractionEnabled=false;name.transform=CGAffineTransform(translationX:0,y:8)   // alone, without the line under it
        pairWide?.constant=40;duoWide?.constant=42;NSLayoutConstraint.deactivate(dotsHalf);NSLayoutConstraint.activate([dots.leadingAnchor.constraint(equalTo:(nativeTopBar ? pair:duo).leadingAnchor)])
        let glass=UIVisualEffectView(effect:UIBlurEffect(style:.systemThinMaterial));glass.translatesAutoresizingMaskIntoConstraints=false;glass.layer.cornerRadius=19;glass.clipsToBounds=true;view.insertSubview(glass,belowSubview:header);partsGlass=glass
        parts.translatesAutoresizingMaskIntoConstraints=false;glass.contentView.addSubview(parts)
        parts.addAction(UIAction{[weak self] _ in
            guard let s=self else{return};guard s.recorder==nil else{s.parts.selectedSegmentIndex=s.part;return}
            s.draftTimer?.invalidate();s.action?("draft",s.input.text ?? "");s.action?("part",s.parts.selectedSegmentIndex)
        },for:.valueChanged)
        let shelf=NativeShelf();shelf.isHidden=true;shelf.translatesAutoresizingMaskIntoConstraints=false;view.insertSubview(shelf,aboveSubview:table);partsShelf=shelf;for (l,t) in [(shelf as UIScrollView,header as UIView),(shelf,glass),(table,glass)] {_=nativeSoftEdges(l,top:t)}
        let back=UIView();back.alpha=0;back.isUserInteractionEnabled=false;back.frame=view.bounds;back.autoresizingMask=[.flexibleWidth,.flexibleHeight];view.insertSubview(back,belowSubview:shelf);partsBack=back
        for g in view.gestureRecognizers ?? [] where g is UIPanGestureRecognizer {shelf.panGestureRecognizer.require(toFail:g)}
        shelf.want={[weak self] i in guard let s=self,let r=s.rows.firstIndex(where:{$0.index==i}) else{return};s.askPhoto(r)}
        shelf.tapped={[weak self] item,cell,at in
            guard let s=self,s.presentedViewController==nil else{return};let m=item.m
            if s.part==3 {if m.links.indices.contains(item.n),m.links[item.n].count==6,let to=URL(string:m.links[item.n][3]) ?? URL(string:m.links[item.n][3].addingPercentEncoding(withAllowedCharacters:.urlFragmentAllowed) ?? "") {UIApplication.shared.open(to)};return}
            if s.part==4 {if m.voice.hasPrefix("wait:") {s.voiceWanted=m.index;s.action?("photos",[m.index])} else if let v=(cell as? NativeSoundCell)?.voice,let shelf=s.partsShelf {v.tap(shelf.convert(at,to:v))};return}
            if !m.file.isEmpty {s.action?("file",m.index);return}
            guard let image=NativePhotoCache.image(m.photo) else{s.action?("photos",[m.index]);return};let box=cell.picture
            let viewer=NativeMediaViewer(image:image,source:box,sourceRect:box.convert(box.bounds,to:nil),closeLabel:s.word("close","Close"),saveLabel:s.word("savePhoto","Save photo"));viewer.says=NativePhotoCache.voice(m.photo);viewer.modalPresentationStyle = .overFullScreen;viewer.modalPresentationCapturesStatusBarAppearance=true;s.present(viewer,animated:false)
        }
        shelf.choices={[weak self] item in
            guard let s=self else{return nil};let m=item.m
            var list=[UIAction(title:s.word("forward","Forward"),image:UIImage(systemName:"arrowshape.turn.up.right")){_ in s.action?("forward",m.key)}]
            if m.links.indices.contains(item.n),m.links[item.n].count==6 {let to=m.links[item.n][3];list.append(UIAction(title:s.word("copy","Copy"),image:UIImage(systemName:"doc.on.doc")){_ in UIPasteboard.general.string=to})}
            list.append(UIAction(title:s.word("delete","Delete"),image:UIImage(systemName:"trash"),attributes:.destructive){_ in s.askDelete(m)});return UIMenu(children:list)
        }
        let none=UIVisualEffectView(effect:UIBlurEffect(style:.systemThinMaterial));none.translatesAutoresizingMaskIntoConstraints=false;none.layer.cornerRadius=22;none.layer.cornerCurve = .continuous;none.clipsToBounds=true;none.isHidden=true;none.isUserInteractionEnabled=false;view.insertSubview(none,aboveSubview:shelf);partsNone=none
        noneText.numberOfLines=0;noneText.textAlignment = .center;noneText.font = .systemFont(ofSize:15);noneSign.contentMode = .center
        let pile=UIStackView(arrangedSubviews:[noneSign,noneText]);pile.axis = .vertical;pile.spacing=8;pile.translatesAutoresizingMaskIntoConstraints=false;none.contentView.addSubview(pile)
        NSLayoutConstraint.activate([
            glass.leadingAnchor.constraint(equalTo:view.leadingAnchor,constant:12),glass.trailingAnchor.constraint(equalTo:view.trailingAnchor,constant:-12),glass.topAnchor.constraint(equalTo:crest.bottomAnchor,constant:8),glass.heightAnchor.constraint(equalToConstant:38),
            parts.leadingAnchor.constraint(equalTo:glass.contentView.leadingAnchor,constant:2),parts.trailingAnchor.constraint(equalTo:glass.contentView.trailingAnchor,constant:-2),parts.topAnchor.constraint(equalTo:glass.contentView.topAnchor,constant:2),parts.bottomAnchor.constraint(equalTo:glass.contentView.bottomAnchor,constant:-2),
            shelf.leadingAnchor.constraint(equalTo:view.leadingAnchor),shelf.trailingAnchor.constraint(equalTo:view.trailingAnchor),shelf.topAnchor.constraint(equalTo:view.topAnchor),shelf.bottomAnchor.constraint(equalTo:view.bottomAnchor),
            none.centerXAnchor.constraint(equalTo:view.centerXAnchor),none.centerYAnchor.constraint(equalTo:view.centerYAnchor,constant:-20),none.widthAnchor.constraint(lessThanOrEqualToConstant:290),
            pile.leadingAnchor.constraint(equalTo:none.contentView.leadingAnchor,constant:20),pile.trailingAnchor.constraint(equalTo:none.contentView.trailingAnchor,constant:-20),pile.topAnchor.constraint(equalTo:none.contentView.topAnchor,constant:18),pile.bottomAnchor.constraint(equalTo:none.contentView.bottomAnchor,constant:-18)
        ])
    }
    // True when another part has come: its messages are drawn anew.
    private func takeParts(_ data:[String:Any])->Bool {
        guard data["saved"] as? Bool==true else{return false}
        if !saved {makeParts()}
        let words=data["parts"] as? [String] ?? [],next=min(4,max(0,(data["part"] as? NSNumber)?.intValue ?? 2)),was=part
        if words.count==5,(0..<parts.numberOfSegments).map({parts.titleForSegment(at:$0) ?? ""}) != words {
            parts.removeAllSegments();for (i,w) in words.enumerated() {parts.insertSegment(withTitle:w,at:i,animated:false)}
            var size:CGFloat=13.5;let room=view.bounds.width-24-4-5*15
            while size>10,words.reduce(CGFloat(0),{$0+ceil(($1 as NSString).size(withAttributes:[.font:UIFont.systemFont(ofSize:size,weight:.semibold)]).width)})>room {size -= 0.5}
            partWords=words.map{ceil(($0 as NSString).size(withAttributes:[.font:UIFont.systemFont(ofSize:size,weight:.semibold)]).width)}
            for state in [UIControl.State.normal,.selected] {parts.setTitleTextAttributes([.font:UIFont.systemFont(ofSize:size,weight:.semibold)],for:state)}
        }
        evenParts();part=next;if parts.selectedSegmentIndex != next {parts.selectedSegmentIndex=next}
        noneText.text=data["nothing"] as? String
        return hasApplied && was != next
    }
    // The two words before "Chat" get as much room as the two after it, so "Chat" stands in the middle.
    private func evenParts(){
        guard partWords.count==5,parts.numberOfSegments==5 else{return}
        let all=max(200,view.bounds.width-28),pad:CGFloat=14,side=max(partWords[0]+partWords[1],partWords[3]+partWords[4])+pad*2,mid=partWords[2]+pad
        let more=max(0,all-side*2-mid)/5,room=((all-mid-more)/2).rounded(.down)
        for (i,k) in [(0,1),(3,4)] {let first=((room-partWords[i]-partWords[k])/2+partWords[i]).rounded();parts.setWidth(first,forSegmentAt:i);parts.setWidth(room-first,forSegmentAt:k)}
        parts.setWidth(all-room*2,forSegmentAt:2)
    }
    private func dressParts(){
        guard saved,let glass=partsGlass else{return}
        if !nativeLiquid(glass,radius:19) {glass.effect=UIBlurEffect(style:darkMode ? .systemUltraThinMaterialDark:.systemThinMaterialLight);glass.contentView.backgroundColor=glassTint}
        NativeShelfCell.ink=darkMode ? .white:.black;NativeShelfCell.accent=accent;let page=darkMode ? UIColor(white:0.043,alpha:1):.white;partsBack?.backgroundColor=page;partsShelf?.paper=page
        parts.overrideUserInterfaceStyle=darkMode ? .dark:.light;partsNone?.effect=UIBlurEffect(style:darkMode ? .systemThinMaterialDark:.systemThinMaterialLight);noneText.textColor=darkMode ? UIColor(white:0.93,alpha:1):UIColor(white:0.14,alpha:1);noneSign.tintColor=accent
    }
    private func fitShelf(){
        guard let shelf=partsShelf else{return}
        let inset=UIEdgeInsets(top:header.frame.maxY+stripRoom+partsRoom+8,left:0,bottom:view.safeAreaInsets.bottom+12,right:0)
        if shelf.contentInset != inset {let top=shelf.contentOffset.y <= -shelf.contentInset.top+1;shelf.contentInset=inset;if top {shelf.contentOffset.y = -inset.top}}
    }
    // The old part goes aside and the new one comes from where its word stands.
    private func turnParts(_ old:UIView?,_ way:CGFloat){
        let chat=part==2,grid = !chat;view.endEditing(true)
        partsShelf?.isHidden = !grid;table.isHidden=grid;fitShelf()
        if grid {partsShelf?.contentOffset.y = -(partsShelf?.contentInset.top ?? 0)}
        dock.isUserInteractionEnabled=chat;UIView.animate(withDuration:0.22,delay:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{self.dock.alpha=chat ? 1:0;self.bottomGlass.alpha=chat ? 1:0;self.partsBack?.alpha=chat ? 0:1})
        guard let stage:UIView=grid ? partsShelf:table,!UIAccessibility.isReduceMotionEnabled else{old?.removeFromSuperview();return}
        let k=view.effectiveUserInterfaceLayoutDirection == .rightToLeft ? -way:way
        func move(_ l:CALayer,_ a:CGFloat,_ b:CGFloat,_ from:Float,_ to:Float,_ time:Double){
            let x=CABasicAnimation(keyPath:"transform.translation.x");x.fromValue=a;x.toValue=b;let o=CABasicAnimation(keyPath:"opacity");o.fromValue=from;o.toValue=to
            let g=CAAnimationGroup();g.animations=[x,o];g.duration=time;g.timingFunction=CAMediaTimingFunction(controlPoints:0.2,0.8,0.25,1);g.preferredFrameRateRange=CAFrameRateRange(minimum:80,maximum:120,preferred:120);l.add(g,forKey:"part")
        }
        move(stage.layer,40*k,0,0,1,0.3)
        if let old=old {move(old.layer,0,-40*k,1,0,0.2);old.alpha=0;DispatchQueue.main.asyncAfter(deadline:.now()+0.22){old.removeFromSuperview()}}
    }
    @objc private func voiceMoved(){
        let key=NativeVoicePlayer.shared.key;guard key != stripKey || strip != nil else{return}
        if key == stripKey {strip?.beat();return}
        stripKey=key
        if key.isEmpty {
            let old=strip;strip=nil;stripRoom=0;old?.fold{old?.removeFromSuperview()}
        } else {
            let fresh=strip==nil,bar=strip ?? NativeVoiceStrip(frame:CGRect(x:0,y:0,width:view.bounds.width-24,height:40)),m=rows.first{$0.voice==key}
            if fresh {
                bar.translatesAutoresizingMaskIntoConstraints=false;view.insertSubview(bar,belowSubview:header);strip=bar;stripRoom=48
                NSLayoutConstraint.activate([bar.leadingAnchor.constraint(equalTo:view.leadingAnchor,constant:12),bar.trailingAnchor.constraint(equalTo:view.trailingAnchor,constant:-12),bar.topAnchor.constraint(equalTo:crest.bottomAnchor,constant:8+partsRoom),bar.heightAnchor.constraint(equalToConstant:40)])
            }
            if let m=m,m.fresh {action?("heard",m.index)}
            let mine=latestPayload["selfName"] as? String ?? "";bar.paint(m?.mine==true && !mine.isEmpty ? mine:m?.author.isEmpty==false ? m!.author:(name.text ?? ""),word("voice","Voice message"),ink:ink,tint:glassTint);bar.beat()
            if fresh {
                UIView.performWithoutAnimation{view.layoutIfNeeded()};bar.unfold()
            }
        }
        updateBottomInset();fitShelf();UIView.animate(withDuration:0.3,delay:0,options:[.allowUserInteraction,.beginFromCurrentState],animations:{self.paintDate()})
    }
    @objc private func callCame(){if recorder != nil {lockVoice();if !recRest {recPause?.sendActions(for:.touchUpInside)}}}
    @objc private func voiceAway(){if recorder != nil {lockVoice();recorder?.hold(true)}}
    @objc private func voiceBack(){if !recRest {recorder?.hold(false)}}
    private func refreshSend(){
        let mic=nothingTyped && !recLocked,empty=mic && recorder==nil,sign=mic ? Self.micSign:Self.planeSign,other=sendMic != mic;sendMic=mic
        sendButton.accessibilityLabel=mic ? word("voice","Voice message"):nil
        placeholder.isHidden = !(input.text ?? "").isEmpty
        let glyph:UIColor=empty ? (darkMode ? .white:.black):.white,plate:UIColor=empty ? glassTint:accent
        let changed=sendLit != !empty,soft=(changed || other) && hasApplied && view.window != nil && !UIAccessibility.isReduceMotionEnabled
        sendLit = !empty
        guard glassViews.count>4 else{sendGlyph.tintColor=glyph;sendGlyph.image=sign;return}
        if nativeHasGlass {
            // The system turns the clear glass into blue glass by itself.
            guard changed || other || sendGlyph.tintColor != glyph || sendTheme != appearanceKey else{return}
            sendTheme=appearanceKey
            let paint={_=nativeLiquid(self.glassViews[4],radius:20,tint:empty ? nil:self.accent)}
            if soft {
                UIView.animate(withDuration:0.26,delay:0,options:[.beginFromCurrentState,.allowUserInteraction,.curveEaseInOut,.overrideInheritedDuration],animations:paint)
                UIView.transition(with:sendGlyph,duration:0.26,options:[.transitionCrossDissolve,.allowUserInteraction,.overrideInheritedDuration],animations:{self.sendGlyph.tintColor=glyph;self.sendGlyph.image=sign})
            } else {paint();sendGlyph.tintColor=glyph;sendGlyph.image=sign}
            return
        }
        let surface=glassViews[4].contentView,rim=glassRims[4],shine:CGFloat=empty ? 1:0
        if soft {
            UIView.animate(withDuration:0.26,delay:0,options:[.beginFromCurrentState,.allowUserInteraction,.curveEaseInOut,.overrideInheritedDuration],animations:{surface.backgroundColor=plate;rim.alpha=shine})
            UIView.transition(with:sendGlyph,duration:0.26,options:[.transitionCrossDissolve,.allowUserInteraction,.overrideInheritedDuration],animations:{self.sendGlyph.tintColor=glyph;self.sendGlyph.image=sign})
        } else if surface.layer.animation(forKey:"backgroundColor")==nil {surface.backgroundColor=plate;rim.alpha=shine;sendGlyph.tintColor=glyph;sendGlyph.image=sign}
    }
    private func clearAttachmentPreview(){
        pendingPhoto="";attachmentHeight.constant=0;attachmentBar.isHidden=true;attachmentThumbnail.image=nil
    }
    @objc private func openPendingPhoto(){
        guard !pendingPhoto.isEmpty,let image=attachmentThumbnail.image,presentedViewController==nil else{return}
        let origin=attachmentThumbnail.convert(attachmentThumbnail.bounds,to:nil)
        let viewer=NativeMediaViewer(image:image,source:attachmentThumbnail,sourceRect:origin,closeLabel:word("close","Close"),saveLabel:word("savePhoto","Save photo"))
        viewer.modalPresentationStyle = .overFullScreen;viewer.modalPresentationCapturesStatusBarAppearance=true
        input.resignFirstResponder();present(viewer,animated:false)
    }
    @objc private func removePendingPhoto(){
        bottomPinned=true;clearAttachmentPreview();refreshSend()
        UIView.animate(withDuration:0.26,delay:0,options:[.beginFromCurrentState,.allowUserInteraction,.curveEaseOut],animations:{self.view.layoutIfNeeded()})
    }
    private func word(_ key: String, _ fallback: String) -> String {
        return (latestPayload["uiWords"] as? [String:String])?[key] ?? fallback
    }
    @objc private func sendText(){
        if recorder != nil {if recLocked {endVoice(send:true)};return}
        let t=(input.text ?? "").trimmingCharacters(in:.whitespacesAndNewlines),photo=pendingPhoto
        guard !t.isEmpty || !photo.isEmpty else{startVoice(locked:true);return}
        launch(t,photo,nil,from:.zero)
    }
    private func launch(_ t:String,_ photo:String,_ voice:[String:Any]?,from bar:CGRect){
        sendHaptic.impactOccurred(intensity:0.65);sendHaptic.prepare();calmJelly()
        stopIncomingFollow();animateArrivingBubbles(force:true);incomingPending.removeAll();bottomPinned=true
        view.layoutIfNeeded();table.layoutIfNeeded()
        sendSourceGeneration += 1
        let generation=sendSourceGeneration
        let quoteStart = replying ? replyBar.convert(replyBar.bounds,to:view) : nil
        sendSource=(t,voice != nil || bar != .zero ? bar:photo.isEmpty ? input.convert(input.bounds,to:view):attachmentThumbnail.convert(attachmentThumbnail.bounds,to:view),quoteStart)
        pendingPhoto=""
        DispatchQueue.main.asyncAfter(deadline:.now()+1.0){[weak self] in guard let self=self,self.sendSourceGeneration == generation,self.sendSource != nil else{return};self.sendSource=nil;self.replying=false;self.replyHeight.constant=0;self.replyTop.constant=0;self.inputHeight.constant=40;self.clearAttachmentPreview();UIView.animate(withDuration:0.25){self.replyBar.alpha=0;self.view.layoutIfNeeded()}}
        draftTimer?.invalidate();UIView.performWithoutAnimation{self.input.text="";self.input.isScrollEnabled=false};refreshSend()
        // Insert the local outgoing row immediately, independently of WebKit scheduling.
        if var raw=latestPayload["rows"] as? [[String:Any]] {
            let clock=DateFormatter();clock.locale=Locale(identifier:"en_US_POSIX");clock.dateFormat="yyyy-MM-dd";let day=clock.string(from:Date());clock.dateFormat="HH:mm";let stamp=clock.string(from:Date())
            let quoted=replying ? exactReplyQuote : "";let quoteImage=replying ? exactReplyImage : ""
            let today=latestPayload["today"] as? String ?? (rows.last?.date==day ? (rows.last?.day ?? "Today") : (Locale.current.languageCode=="ru" ? "Сегодня":"Today"))
            var fresh:[String:Any]=["i":raw.count,"text":t,"time":stamp,"mine":true,"read":saved,"date":day,"day":today,"system":"","quote":quoted,"quoteImage":quoteImage,"photo":photo,"author":latestPayload["selfName"] as? String ?? "You"]
            if replying && !answerPost.isEmpty {fresh["post"]=answerPost;fresh["postText"]=answerWords;if answerBare {fresh["quoteImage"]=""}}
            if replying && answerTale {fresh["tale"]=true;fresh["big"]=photo.isEmpty && voice==nil && nativeSigns(t)}
            answerPost="";answerWords="";answerTale=false
            if let v=voice {for (k,x) in v {fresh[k]=x}};raw.append(fresh)
            var local=latestPayload;local["rows"]=raw;local["draft"]="";pendingNativeCount=raw.count;pendingNativeDeadline=Date().timeIntervalSince1970+2
            apply(local,optimistic:true)
            if let v=voice,let file=v["file"] {action?("fileSend",["name":file,"type":v["type"] ?? "","time":stamp,"date":day])} else if let v=voice {action?("voice",v.merging(["time":stamp,"date":day]){a,_ in a})} else {action?("send",["text":t,"time":stamp,"date":day,"photo":photo,"tint":photoTint])}
            DispatchQueue.main.asyncAfter(deadline:.now()+2.1){[weak self] in guard let self=self,self.pendingNativeCount>0,Date().timeIntervalSince1970>=self.pendingNativeDeadline else{return};self.pendingNativeCount=0;self.action?("sync","")}
        } else if let v=voice {action?("voice",v)} else {clearAttachmentPreview();action?("send",["text":t,"photo":photo,"tint":photoTint])}
    }
    @objc private func goBack(){endVoice(send:false);NativeVoicePlayer.shared.stop();holdGeometry(true);DispatchQueue.main.asyncAfter(deadline:.now()+1){[weak self] in self?.releaseGeometry()};draftTimer?.invalidate();action?("draft",input.text ?? "");action?("back","")}
    @objc private func openProfile(){if saved {return};endVoice(send:false);action?("profile","")}
    private func takeAnswer(_ data:[String:Any]){
        guard let a=data["answer"] as? [String:Any],let n=a["key"] as? Int else{return}
        let key="\(data["id"] ?? "")|\(n)";guard key != answerKey else{return}
        answerKey=key;replying=true;answerPost=a["post"] as? String ?? "";answerWords=a["postText"] as? String ?? "";answerBare=a["bare"] as? Bool ?? false;answerTale=a["tale"] as? Bool ?? false
        replyTitle.text=a["name"] as? String ?? "";replyText.text=(a["text"] as? String ?? "").trimmingCharacters(in:.whitespaces)
        if !answerPost.isEmpty || answerTale,let sign=UIImage(systemName:"arrowshape.turn.up.left.circle",withConfiguration:UIImage.SymbolConfiguration(pointSize:14.5,weight:.regular))?.withRenderingMode(.alwaysTemplate) {
            let line=NSMutableAttributedString(attachment:NSTextAttachment(image:sign));line.append(NSAttributedString(string:" "+(replyText.text ?? "")));line.addAttributes([.font:replyText.font as Any,.foregroundColor:replyText.textColor as Any],range:NSRange(location:0,length:line.length));replyText.attributedText=line
        }
        exactReplyQuote=answerTale ? "\(a["name"] as? String ?? ""): \((a["text"] as? String ?? "").trimmingCharacters(in:.whitespaces))":"";exactReplyImage=NativePhotoCache.keep(a["image"] as? String ?? "");replyThumbnail.image=NativePhotoCache.image(exactReplyImage);replyThumbnail.isHidden=replyThumbnail.image==nil
        UIView.performWithoutAnimation {self.replyBar.layoutIfNeeded()}
        replyHeight.constant=45;replyTop.constant=4;view.setNeedsLayout()
        if hasApplied {nativeGlide(0.4) {self.replyBar.alpha=1;self.view.layoutIfNeeded()}} else {replyBar.alpha=1}
        // The keyboard comes once the page has slid in.
        DispatchQueue.main.asyncAfter(deadline:.now()+(hasApplied ? 0.05:0.45)){[weak self] in guard let self=self,self.replying,self.answerKey==key,self.view.window != nil else{return};self.input.becomeFirstResponder()}
    }
    @objc private func cancelReply(){
        answerPost="";answerWords="";answerTale=false
        replying=false;replyHeight.constant=0;replyTop.constant=0
        view.setNeedsLayout()
        nativeGlide(0.4) {self.replyBar.alpha=0;self.view.layoutIfNeeded()}
        action?("cancelReply","")
    }
    private func reply(_ m:NativeMessage){
        answerPost="";answerWords="";answerTale=false
        replying=true;replyTitle.text=m.author.isEmpty ? (m.mine ? (latestPayload["selfName"] as? String ?? "You"):name.text):m.author;let photoLabel=latestPayload["photoLabel"] as? String ?? "Photo";exactReplyImage=m.photo;replyThumbnail.image=NativePhotoCache.image(m.photo);replyThumbnail.isHidden=replyThumbnail.image==nil;let quoteText = !m.call.isEmpty ? m.call:!m.voice.isEmpty ? word("voice","Voice message"):!m.file.isEmpty ? m.file:m.photo.isEmpty ? m.text:photoLabel;replyText.text=quoteText.isEmpty ? photoLabel:quoteText;exactReplyQuote="\(replyTitle.text ?? ""): \(quoteText)"
        UIView.performWithoutAnimation {self.replyBar.layoutIfNeeded()}
        replyHeight.constant=45;replyTop.constant=4;view.setNeedsLayout()
        nativeGlide(0.4) {self.replyBar.alpha=1;self.view.layoutIfNeeded();self.replyBar.layoutIfNeeded()}
        action?("reply",m.index);input.becomeFirstResponder()
    }
    @objc private func swipeReply(_ g:UIPanGestureRecognizer){
        switch g.state {
        case .began:
            guard let p=table.indexPathForRow(at:g.location(in:table)),rows.indices.contains(p.row),rows[p.row].system.isEmpty,let cell=table.cellForRow(at:p) as? NativeBubbleCell else{return}
            swipeCell=cell;swipeMessage=rows[p.row];swipeReady=false;swipeHaptic.prepare();replyMark.begin()
        case .changed:
            guard let cell=swipeCell,let m=swipeMessage else{return}
            let raw=max(0,-g.translation(in:view.superview ?? view).x),limit:CGFloat=m.mine ? 60:45,over=raw-limit
            // Free up to the threshold, then a rubber band.
            let x=over<=0 ? raw:min(180,limit+(1-1/(over*0.4/100+1))*100)
            cell.bubble.transform=CGAffineTransform(translationX:-x,y:0)
            let r=cell.bubble.convert(cell.bubble.bounds,to:view)
            replyMark.center=CGPoint(x:view.bounds.width+(m.mine ? 10:-24)-x+16.5,y:r.midY)
            replyMark.update(min(1,raw/limit))
            if raw>limit && !swipeReady {swipeReady=true;swipeHaptic.impactOccurred();replyMark.pop()}
            if raw<=limit {swipeReady=false}
        case .ended,.cancelled,.failed:
            let cell=swipeCell,m=swipeMessage,commit=g.state == .ended && swipeReady
            swipeCell=nil;swipeMessage=nil;swipeReady=false
            nativeGlide(0.3){cell?.bubble.transform = .identity}
            replyMark.finish()
            if commit,let m=m {reply(m)}
        default:break
        }
    }
    @objc private func dismissKeyboardOnTap(_ g: UITapGestureRecognizer) {
        let point=g.location(in:table)
        if let p=table.indexPathForRow(at:point),let cell=table.cellForRow(at:p) as? NativeBubbleCell,!cell.chip.isHidden,rows.indices.contains(p.row),rows[p.row].can,cell.chip.bounds.insetBy(dx:-8,dy:-5).contains(g.location(in:cell.chip)) {
            let m=rows[p.row];react(m,m.reMine.isEmpty ? m.re.first ?? "":m.reMine);return
        }
        if let p=table.indexPathForRow(at:point),let cell=table.cellForRow(at:p) as? NativeBubbleCell,cell.bubble.bounds.contains(g.location(in:cell.bubble)) {
            if let to=cell.address(at:g.location(in:cell.bodyLabel)) {input.resignFirstResponder();UIApplication.shared.open(to);return}
            if let nick=cell.mention(at:g.location(in:cell.bodyLabel)){
                draftTimer?.invalidate()
                action?("draft",input.text ?? "")
                input.resignFirstResponder()
                action?("mention",nick)
                return
            }
            if !cell.postLine.isHidden,rows.indices.contains(p.row),!rows[p.row].postFwd,cell.postLine.bounds.insetBy(dx:-6,dy:-6).contains(g.location(in:cell.postLine)) {action?("noted",rows[p.row].index);return}
            if !cell.quoteBox.isHidden,rows.indices.contains(p.row),rows[p.row].tale,cell.quoteBox.bounds.insetBy(dx:-6,dy:-5).contains(g.location(in:cell.quoteBox)) {input.resignFirstResponder();action?("tale498",rows[p.row].index);return}
            if !cell.quoteBox.isHidden,rows.indices.contains(p.row),!rows[p.row].to.isEmpty,cell.quoteBox.bounds.insetBy(dx:-6,dy:-5).contains(g.location(in:cell.quoteBox)) {
                let to=rows[p.row].to;if part != 2 {wantLeap=to;action?("part",2)} else if let row=rows.firstIndex(where:{$0.key==to}) {leap(to:row,lit:true)};return
            }
            if !cell.card.isHidden {ring();return}
            if !cell.paper.isHidden,rows.indices.contains(p.row) {action?("file",rows[p.row].index);return}
            if !cell.voice.isHidden,rows.indices.contains(p.row) {if rows[p.row].voice.hasPrefix("wait:") {voiceWanted=rows[p.row].index;action?("photos",[rows[p.row].index])} else if recorder==nil {cell.voice.tap(g.location(in:cell.voice))};return}
            if rows.indices.contains(p.row),rows[p.row].pub=="film" {if cell.bubble.bounds.contains(g.location(in:cell.bubble)) {action?("file",rows[p.row].index)};return}
            if !cell.imageBox.isHidden,cell.imageBox.bounds.contains(g.location(in:cell.imageBox)),let image=cell.imageBox.image,presentedViewController==nil {
                let start=cell.imageBox.convert(cell.imageBox.bounds,to:nil)
                stopIncomingFollow();animateArrivingBubbles(force:true);incomingPending.removeAll()
                let viewer=NativeMediaViewer(image:image,source:cell.imageBox,sourceRect:start,closeLabel:word("close","Close"),saveLabel:word("savePhoto","Save photo"))
                viewer.modalPresentationStyle = .overFullScreen;viewer.modalPresentationCapturesStatusBarAppearance=true;if rows.indices.contains(p.row) {viewer.says=NativePhotoCache.voice(rows[p.row].photo)}
                input.resignFirstResponder();present(viewer,animated:false)
            }
            return
        }
        if input.isFirstResponder || huntInput.isFirstResponder {view.endEditing(true)}
    }
    func gestureRecognizerShouldBegin(_ gestureRecognizer:UIGestureRecognizer)->Bool {
        if held != nil {return false}
        if gestureRecognizer===micHold {return nothingTyped && recorder==nil}
        if recorder != nil && !recLocked {return false}
        if let p=gestureRecognizer as? UIPanGestureRecognizer {let v=p.velocity(in:view);if p.view === table {return part==2 && v.x < -abs(v.y)*1.5 && table.indexPathForRow(at:p.location(in:table)) != nil};return v.x>abs(v.y)*1.5 && v.x>0 && !input.bounds.contains(p.location(in:input))}
        return true
    }
    func gestureRecognizer(_ gestureRecognizer:UIGestureRecognizer,shouldRecognizeSimultaneouslyWith otherGestureRecognizer:UIGestureRecognizer)->Bool{false}
    @objc private func panBack(_ g:UIPanGestureRecognizer){
        guard !leaving else{return}
        let space=view.superview ?? view,width=max(1,view.bounds.width)
        let x=max(0,min(width,g.translation(in:space).x+backPanStart))
        let velocity=g.velocity(in:space).x
        switch g.state {
        case .began:
            backPanStart=view.layer.presentation()?.affineTransform().tx ?? view.transform.tx
            view.layer.removeAllAnimations();holdGeometry(true)
        case .changed:
            view.transform=CGAffineTransform(translationX:x,y:0)
            onPanProgress?(x/width)
        case .ended:
            if x+max(0,velocity)*0.12>width*0.32 {
                // It leaves at once, with the speed of the finger; the page is told meanwhile and takes the screen over when the chat is out.
                leaving=true;view.isUserInteractionEnabled=false
                nativeGlide(width-x,velocity,{self.view.transform=CGAffineTransform(translationX:width,y:0);self.onPanProgress?(1)}){[weak self] _ in
                    guard let self=self else{return}
                    self.left=true;let run=self.whenLeft;self.whenLeft=nil;run?()
                    DispatchQueue.main.asyncAfter(deadline:.now()+1.5){[weak self] in guard let self=self,self.left,self.parent != nil else{return};self.leaving=false;self.left=false;self.view.isUserInteractionEnabled=true;UIView.animate(withDuration:0.3){self.view.transform = .identity;self.onPanProgress?(0)}}
                }
                goBack()
            } else {
                nativeGlide(-x,velocity,{self.view.transform = .identity;self.onPanProgress?(0)}){[weak self] done in if done {self?.releaseGeometry()}}
            }
        case .cancelled,.failed: nativeGlide(-x,0,{self.view.transform = .identity;self.onPanProgress?(0)}){[weak self] done in if done {self?.releaseGeometry()}}
        default:break
        }
    }
    @objc private func chooseAttachment(){
        var list:[(String,String,()->Void)]=[]
        if UIImagePickerController.isSourceTypeAvailable(.camera){list.append((word("camera","Camera"),"camera",{[weak self] in self?.pick(.camera)}))}
        list.append((word("photos","Photo library"),"photo.on.rectangle",{[weak self] in self?.pick(.photoLibrary)}))
        list.append((word("file","File"),"doc",{[weak self] in self?.pickFile()}))
        let panel=NativePanel(list,cancel:word("cancel","Cancel"),dark:darkMode,accent:accent)
        present(panel,animated:true)
    }
    private func pick(_ type:UIImagePickerController.SourceType){guard UIImagePickerController.isSourceTypeAvailable(type) else{return};let p=UIImagePickerController();p.sourceType=type;p.delegate=self;present(p,animated:true)}
    func imagePickerControllerDidCancel(_ picker:UIImagePickerController){picker.dismiss(animated:true)}
    // A photo goes to the page where it can be worked on, and comes back ready. Without that page it waits over the field, as before.
    var edit:((String,String,String,UIViewController?,@escaping()->Void)->Void)?
    func edited(_ photo:String,_ text:String){
        if photo.isEmpty {if (input.text ?? "") != text {input.text=text;textViewDidChange(input)};return}
        clearAttachmentPreview();if let i=photo.firstIndex(of:","),let d=Data(base64Encoded:String(photo[photo.index(after:i)...])),let v=UIImage(data:d) {photoTint=Self.mean(v)}
        launch(text,photo,nil,from:input.convert(input.bounds,to:view))
    }
    // Its main colour fills the friend's screen until the photo has loaded.
    private static func mean(_ v:UIImage)->String {
        var dot=[UInt8](repeating:0,count:4)
        if let c=CGContext(data:&dot,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),let g=v.cgImage {c.interpolationQuality = .medium;c.draw(g,in:CGRect(x:0,y:0,width:1,height:1))}
        return String(format:"%02x%02x%02x",dot[0],dot[1],dot[2])
    }
    private static func fitted(_ img:UIImage,_ side:CGFloat)->UIImage {
        let k=min(1,side/max(img.size.width*img.scale,img.size.height*img.scale)),size=CGSize(width:(img.size.width*img.scale*k).rounded(),height:(img.size.height*img.scale*k).rounded())
        let format=UIGraphicsImageRendererFormat();format.scale=1;return UIGraphicsImageRenderer(size:size,format:format).image{_ in img.draw(in:CGRect(origin:.zero,size:size))}
    }
    func imagePickerController(_ picker:UIImagePickerController,didFinishPickingMediaWithInfo info:[UIImagePickerController.InfoKey:Any]){
        guard let img=info[.originalImage] as? UIImage,img.size.width>0,img.size.height>0 else{picker.dismiss(animated:true);return}
        let wait={[weak self] in guard let self=self else{return};self.stage(img);picker.dismiss(animated:true)}
        guard let edit=edit,let big=Self.fitted(img,2048).jpegData(compressionQuality:0.93) else{wait();return}
        picker.view.isUserInteractionEnabled=false;edit("data:image/jpeg;base64,"+big.base64EncodedString(),input.text ?? "",latestPayload["name"] as? String ?? "",picker,wait)
    }
    private func stage(_ img:UIImage){
        let resized=Self.fitted(img,1280);guard let d=resized.jpegData(compressionQuality:0.8) else{return}
        photoTint=Self.mean(resized);pendingPhoto="data:image/jpeg;base64,"+d.base64EncodedString()
        attachmentThumbnail.image=resized;attachmentThumbnail.layer.cornerRadius=min(10,max(4,min(resized.size.width*58/resized.size.height,58)*0.2));view.setNeedsLayout();attachmentBar.isHidden=false;attachmentHeight.constant=70
        bottomPinned=true;refreshSend()
        UIView.performWithoutAnimation{self.view.layoutIfNeeded();self.updateBottomInset();self.scrollBottom(animated:false)}
    }
}


// Choices on a sheet that lies against the edges of the screen, with the system's own list in it.
private final class NativePanel:UIViewController,NativeEdged,UITableViewDataSource,UITableViewDelegate,UIViewControllerTransitioningDelegate {
    private let list:[(String,String,()->Void)],cancel:String,accent:UIColor
    private let table=UITableView(frame:.zero,style:.insetGrouped),grabber=UIView(),row:CGFloat=52
    init(_ list:[(String,String,()->Void)],cancel:String,dark:Bool,accent:UIColor){
        self.list=list;self.cancel=cancel;self.accent=accent;super.init(nibName:nil,bundle:nil)
        overrideUserInterfaceStyle=dark ? .dark:.light;modalPresentationStyle = .custom;transitioningDelegate=self
    }
    required init?(coder:NSCoder){fatalError()}
    // The grabber, the rows, the way out, and the bottom of the phone.
    var roll:UIScrollView? {nil}
    func tall(_ safe:CGFloat,_ high:CGFloat,_ grown:Bool)->CGFloat {24+CGFloat(list.count)*row+16+row+max(16,safe)}
    override func viewDidLoad(){
        super.viewDidLoad();let dark=overrideUserInterfaceStyle == .dark
        view.backgroundColor=dark ? UIColor(red:0.11,green:0.11,blue:0.118,alpha:1):.systemGroupedBackground
        view.layer.cornerRadius=nativeHasGlass ? 34:12;view.layer.cornerCurve = .continuous;view.layer.maskedCorners=[.layerMinXMinYCorner,.layerMaxXMinYCorner];view.clipsToBounds=true
        table.dataSource=self;table.delegate=self;table.isScrollEnabled=false;table.backgroundColor = .clear;table.rowHeight=row;table.contentInsetAdjustmentBehavior = .never
        table.sectionHeaderHeight=0;table.sectionFooterHeight=0;table.register(UITableViewCell.self,forCellReuseIdentifier:"row");view.addSubview(table)
        grabber.backgroundColor = .tertiaryLabel;grabber.layer.cornerRadius=2.5;view.addSubview(grabber)
    }
    override func viewDidLayoutSubviews(){
        super.viewDidLayoutSubviews();grabber.frame=CGRect(x:view.bounds.midX-18,y:6,width:36,height:5);table.frame=CGRect(x:0,y:24,width:view.bounds.width,height:view.bounds.height-24)
    }
    func numberOfSections(in tableView:UITableView)->Int {2}
    func tableView(_ tableView:UITableView,numberOfRowsInSection section:Int)->Int {section==0 ? list.count:1}
    func tableView(_ tableView:UITableView,heightForHeaderInSection section:Int)->CGFloat {section==0 ? 0.01:16}
    func tableView(_ tableView:UITableView,heightForFooterInSection section:Int)->CGFloat {0.01}
    func tableView(_ tableView:UITableView,viewForHeaderInSection section:Int)->UIView? {UIView()}
    func tableView(_ tableView:UITableView,viewForFooterInSection section:Int)->UIView? {UIView()}
    func tableView(_ tableView:UITableView,cellForRowAt at:IndexPath)->UITableViewCell {
        let cell=tableView.dequeueReusableCell(withIdentifier:"row",for:at);var look=cell.defaultContentConfiguration()
        if at.section==0 {
            look.text=list[at.row].0;look.image=UIImage(systemName:list[at.row].1);look.imageProperties.tintColor=accent;look.imageProperties.reservedLayoutSize=CGSize(width:30,height:0)
            look.imageProperties.preferredSymbolConfiguration=UIImage.SymbolConfiguration(pointSize:19,weight:.regular)
        } else {look.text=cancel;look.textProperties.color=accent;look.textProperties.alignment = .center;look.textProperties.font = .systemFont(ofSize:17,weight:.semibold)}
        cell.contentConfiguration=look
        if overrideUserInterfaceStyle == .dark {cell.backgroundColor=UIColor(red:0.173,green:0.173,blue:0.184,alpha:1)}
        cell.accessibilityTraits = .button;return cell
    }
    func tableView(_ tableView:UITableView,didSelectRowAt at:IndexPath){
        tableView.deselectRow(at:at,animated:true);let go=at.section==0 ? list[at.row].2:nil
        dismiss(animated:true){go?()}
    }
    func presentationController(forPresented presented:UIViewController,presenting:UIViewController?,source:UIViewController)->UIPresentationController? {NativeEdgeSheet(presentedViewController:presented,presenting:presenting)}
    func animationController(forPresented presented:UIViewController,presenting:UIViewController,source:UIViewController)->UIViewControllerAnimatedTransitioning? {NativeEdgeSlide(up:true)}
    func animationController(forDismissed dismissed:UIViewController)->UIViewControllerAnimatedTransitioning? {NativeEdgeSlide(up:false)}
}
private final class NativeEdgeSlide:NSObject,UIViewControllerAnimatedTransitioning {
    let up:Bool
    init(up:Bool){self.up=up}
    func transitionDuration(using c:UIViewControllerContextTransitioning?)->TimeInterval {up ? 0.46:0.32}
    func animateTransition(using c:UIViewControllerContextTransitioning){
        guard let page=c.view(forKey:up ? .to:.from) else{c.completeTransition(false);return}
        if up {c.containerView.addSubview(page);if let v=c.viewController(forKey:.to){page.frame=c.finalFrame(for:v)};page.layoutIfNeeded();page.transform=CGAffineTransform(translationX:0,y:page.bounds.height)}
        let run=UIViewPropertyAnimator(duration:transitionDuration(using:c),controlPoint1:CGPoint(x:0.38,y:0.7),controlPoint2:CGPoint(x:0.125,y:1)){
            page.transform=self.up ? .identity:CGAffineTransform(translationX:0,y:page.bounds.height)
        }
        run.addCompletion{_ in c.completeTransition(!c.transitionWasCancelled)};run.startAnimation()
    }
}
private final class NativeEdgeSheet:UIPresentationController,UIGestureRecognizerDelegate {
    private let shade=UIView();private var grown=false,held=false,from:CGFloat=0,sink:CGFloat=0
    private lazy var hand=UIPanGestureRecognizer(target:self,action:#selector(drag(_:)))
    private var page:NativeEdged? {presentedViewController as? NativeEdged}
    private func tall(_ grown:Bool)->CGFloat {guard let box=containerView else{return 300};return page?.tall(box.safeAreaInsets.bottom,box.bounds.height,grown) ?? 300}
    private func place(_ tall:CGFloat)->CGRect {
        guard let box=containerView else{return .zero};let wide=min(box.bounds.width,560)
        return CGRect(x:(box.bounds.width-wide)/2,y:box.bounds.height-tall,width:wide,height:tall)
    }
    override var frameOfPresentedViewInContainerView:CGRect {place(tall(grown))}
    override func presentationTransitionWillBegin(){
        guard let box=containerView else{return}
        shade.backgroundColor=UIColor.black.withAlphaComponent(presentedViewController.overrideUserInterfaceStyle == .dark ? 0.42:0.22);shade.frame=box.bounds;shade.autoresizingMask=[.flexibleWidth,.flexibleHeight];shade.alpha=0;box.insertSubview(shade,at:0)
        shade.addGestureRecognizer(UITapGestureRecognizer(target:self,action:#selector(away)))
        hand.delegate=self;presentedView?.addGestureRecognizer(hand)
        presentedViewController.loadViewIfNeeded();if let l=page?.roll {l.panGestureRecognizer.require(toFail:hand)}
        presentedViewController.transitionCoordinator?.animate(alongsideTransition:{_ in self.shade.alpha=1})
    }
    override func dismissalTransitionWillBegin(){presentedView?.endEditing(true);presentedViewController.transitionCoordinator?.animate(alongsideTransition:{_ in self.shade.alpha=0})}
    override func containerViewDidLayoutSubviews(){super.containerViewDidLayoutSubviews();if !held,let page=presentedView,page.transform.isIdentity {page.frame=frameOfPresentedViewInContainerView}}
    @objc private func away(){presentedViewController.dismiss(animated:true)}
    func grow(_ on:Bool){guard grown != on,!held else{return};grown=on;rest()}
    private func rest(_ speed:CGFloat=0){
        guard let page=presentedView else{return};held=true
        UIView.animate(withDuration:0.4,delay:0,usingSpringWithDamping:0.92,initialSpringVelocity:min(6,abs(speed)/600),options:[.allowUserInteraction,.beginFromCurrentState],animations:{page.transform = .identity;page.frame=self.place(self.tall(self.grown));page.layoutIfNeeded();self.shade.alpha=1}){_ in self.held=false}
    }
    // A list in the sheet is rolled by the finger only when the sheet is grown and the list has where to go.
    func gestureRecognizerShouldBegin(_ g:UIGestureRecognizer)->Bool {
        guard let box=containerView,g===hand else{return true};let v=hand.velocity(in:box);guard abs(v.y)>=abs(v.x) else{return false}
        guard let l=page?.roll,l.bounds.contains(hand.location(in:l)) else{return true}
        return !grown || (l.contentOffset.y<=0.5 && v.y>0)
    }
    // The sheet goes with the finger: up it grows, down it leaves.
    @objc private func drag(_ pan:UIPanGestureRecognizer){
        guard let page=presentedView else{return};let y=pan.translation(in:containerView).y,small=tall(false),big=max(small,tall(true)),grows=big>small+1
        if pan.state == .began {held=true;from=page.bounds.height;page.endEditing(true)}
        let want=from-y,high=max(small,min(big,want));sink=max(0,small-want)
        switch pan.state {
        case .began,.changed:
            if grows {page.transform = .identity;page.frame=place(high+max(0,want-big)*0.12)}
            page.transform=CGAffineTransform(translationX:0,y:sink);shade.alpha=1-max(0,min(1,sink/small))
        case .ended,.cancelled:
            let speed=pan.velocity(in:containerView).y,goal=high-sink-speed*0.16
            if pan.state == .ended,goal<small*0.6,sink>0 || speed>1400 {held=false;away();return}
            grown=grows && goal>(small+big)/2;rest(speed)
        default:break
        }
    }
}

private final class NativePhotoKeys:UIView {
    private var keys:[String:UIButton]=[:],busy=false
    var tap:((String)->Void)?
    override init(frame:CGRect){
        super.init(frame:frame);backgroundColor = .clear;overrideUserInterfaceStyle = .dark
        for (k,sign,first) in [("back","xmark",true),("save","square.and.arrow.down",false),("erase","trash",false)] {
            let b=UIButton(type:.system),image=UIImage(systemName:sign,withConfiguration:UIImage.SymbolConfiguration(pointSize:18,weight:.semibold))
            #if compiler(>=6.2)
            if #available(iOS 26.0,*) {var look=UIButton.Configuration.glass();look.cornerStyle = .capsule;look.contentInsets = .zero;look.baseForegroundColor = .white;b.configuration=look}
            else {Self.plain(b)}
            #else
            Self.plain(b)
            #endif
            b.configuration?.image=image;b.translatesAutoresizingMaskIntoConstraints=false;addSubview(b);keys[k]=b
            b.addAction(UIAction{[weak self] _ in self?.tap?(k)},for:.touchUpInside)
            NSLayoutConstraint.activate([b.widthAnchor.constraint(equalToConstant:44),b.heightAnchor.constraint(equalToConstant:44),b.topAnchor.constraint(equalTo:safeAreaLayoutGuide.topAnchor),first ? b.leadingAnchor.constraint(equalTo:leadingAnchor,constant:16):b.trailingAnchor.constraint(equalTo:trailingAnchor,constant:k=="save" ? -16:-70)])
        }
        keys["erase"]?.isHidden=true;keys["erase"]?.configuration?.baseForegroundColor=UIColor(red:1,green:0.36,blue:0.4,alpha:1)
    }
    required init?(coder:NSCoder){nil}
    private static func plain(_ b:UIButton){var look=UIButton.Configuration.plain();look.background.visualEffect=UIBlurEffect(style:.systemThinMaterialDark);look.background.cornerRadius=22;look.cornerStyle = .capsule;look.contentInsets = .zero;look.baseForegroundColor = .white;b.configuration=look}
    override func point(inside p:CGPoint,with e:UIEvent?)->Bool {alpha>0.3 && keys.values.contains{!$0.isHidden && $0.frame.insetBy(dx:-6,dy:-6).contains(p)}}
    func say(_ words:[String],save:Bool,erase:Bool){
        for (k,w) in zip(["back","save","erase"],words) {keys[k]?.accessibilityLabel=w};keys["save"]?.isHidden = !save;keys["erase"]?.isHidden = !erase
    }
    // The arrow of the button gives way to a tick for a moment.
    func saved(_ ok:Bool){
        guard let b=keys["save"],!busy else{return};busy=true
        UINotificationFeedbackGenerator().notificationOccurred(ok ? .success:.error)
        func put(_ sign:String){UIView.transition(with:b,duration:0.22,options:[.transitionCrossDissolve,.allowUserInteraction]){b.configuration?.image=UIImage(systemName:sign,withConfiguration:UIImage.SymbolConfiguration(pointSize:18,weight:.semibold))}}
        put(ok ? "checkmark":"exclamationmark.triangle")
        DispatchQueue.main.asyncAfter(deadline:.now()+1.4){[weak self] in put("square.and.arrow.down");self?.busy=false}
    }
}
// A photo goes to the gallery of the phone; the system itself asks for the permission the first time.
private final class NativePhotoSaver:NSObject {
    private static var works:[NativePhotoSaver]=[]
    private let done:(Bool)->Void
    private init(_ done:@escaping(Bool)->Void){self.done=done}
    static func save(_ image:UIImage,_ done:@escaping(Bool)->Void){let w=NativePhotoSaver(done);works.append(w);UIImageWriteToSavedPhotosAlbum(image,w,#selector(over(_:error:context:)),nil)}
    static func film(_ data:Data,_ done:@escaping(Bool)->Void){
        let file=FileManager.default.temporaryDirectory.appendingPathComponent("InTouch-\(UUID().uuidString).mp4")
        guard (try? data.write(to:file)) != nil,UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(file.path) else{try? FileManager.default.removeItem(at:file);done(false);return}
        let w=NativePhotoSaver{ok in try? FileManager.default.removeItem(at:file);done(ok)};works.append(w);UISaveVideoAtPathToSavedPhotosAlbum(file.path,w,#selector(filmed(_:error:context:)),nil)
    }
    @objc private func filmed(_ path:NSString,error:Error?,context:UnsafeRawPointer?){let ok=error==nil;DispatchQueue.main.async{self.done(ok);Self.works.removeAll{$0===self}}}
    @objc private func over(_ image:UIImage,error:Error?,context:UnsafeRawPointer?){let ok=error==nil;DispatchQueue.main.async{self.done(ok);Self.works.removeAll{$0===self}}}
}
private final class NativeMediaViewer:UIViewController,UIScrollViewDelegate,UIGestureRecognizerDelegate {
    private let scroll=UIScrollView(),page=UIView(),photo=UIImageView(),close=NativePhotoKeys(),shade=UIView()
    private weak var source:UIImageView?
    private let closeLabel:String,saveLabel:String
    private let sourceRect:CGRect
    private var entering=true,closing=false,opened=false
    private var flight:UIView?
    private var hiddenSource:UIImageView?
    private var strip:NativeSaidLine?
    var says:(Data,Double,[CGFloat])?
    init(image:UIImage,source:UIImageView,sourceRect:CGRect,closeLabel:String,saveLabel:String=""){self.closeLabel=closeLabel;self.saveLabel=saveLabel;self.source=source;self.sourceRect=sourceRect;super.init(nibName:nil,bundle:nil);photo.image=image}
    required init?(coder:NSCoder){fatalError()}
    override var preferredStatusBarStyle:UIStatusBarStyle{.lightContent}
    override func viewDidLoad(){
        super.viewDidLoad();view.backgroundColor = .clear
        shade.frame=view.bounds;shade.autoresizingMask=[.flexibleWidth,.flexibleHeight];shade.backgroundColor = .black;shade.alpha=0;view.addSubview(shade)
        scroll.translatesAutoresizingMaskIntoConstraints=false;scroll.delegate=self;scroll.minimumZoomScale=1;scroll.maximumZoomScale=4;scroll.showsVerticalScrollIndicator=false;scroll.showsHorizontalScrollIndicator=false;scroll.contentInsetAdjustmentBehavior = .never
        scroll.backgroundColor = .clear;scroll.isHidden=true;view.addSubview(scroll);photo.contentMode = .scaleAspectFit;photo.isUserInteractionEnabled=true;scroll.addSubview(page);page.addSubview(photo)
        close.frame=view.bounds;close.autoresizingMask=[.flexibleWidth,.flexibleHeight];close.alpha=0;close.say([closeLabel,saveLabel,""],save:true,erase:false);view.addSubview(close)
        close.tap={[weak self] k in guard let self=self else{return};if k=="back" {self.closeViewer()} else if k=="save",let image=self.photo.image {NativePhotoSaver.save(image){[weak self] ok in self?.close.saved(ok)}}}
        NSLayoutConstraint.activate([scroll.leadingAnchor.constraint(equalTo:view.leadingAnchor),scroll.trailingAnchor.constraint(equalTo:view.trailingAnchor),scroll.topAnchor.constraint(equalTo:view.topAnchor),scroll.bottomAnchor.constraint(equalTo:view.bottomAnchor)])
        let tap=UITapGestureRecognizer(target:self,action:#selector(doubleTap(_:)));tap.numberOfTapsRequired=2;scroll.addGestureRecognizer(tap)
        let pan=UIPanGestureRecognizer(target:self,action:#selector(dismissPan(_:)));pan.delegate=self;pan.maximumNumberOfTouches=1;scroll.addGestureRecognizer(pan);scroll.panGestureRecognizer.require(toFail:pan)
    }
    override func viewDidLayoutSubviews(){
        super.viewDidLayoutSubviews()
        if scroll.zoomScale==1 {page.frame=CGRect(origin:.zero,size:scroll.bounds.size);photo.frame=wholeRect();scroll.contentSize=scroll.bounds.size}
    }
    override func viewDidAppear(_ animated:Bool){super.viewDidAppear(animated);if !opened{opened=true;if let v=says,let s=NativeSaidLine(v) {strip=s;s.frame=CGRect(x:0,y:photo.bounds.height-44,width:photo.bounds.width,height:44);s.autoresizingMask=[.flexibleTopMargin,.flexibleWidth];photo.addSubview(s);s.begin()};openFromThumbnail()}}
    override func viewWillDisappear(_ animated:Bool){super.viewWillDisappear(animated);strip?.stop()}
    // A tall picture stays clear of the close button and of the home indicator.
    private func wholeRect()->CGRect {
        let all=CGRect(origin:.zero,size:scroll.bounds.size),full=imageRect(in:all,fill:false),safe=view.safeAreaInsets
        let area=all.inset(by:UIEdgeInsets(top:safe.top+60,left:0,bottom:safe.bottom+8,right:0))
        guard area.height>100,full.minY<area.minY || full.maxY>area.maxY else{return full}
        return imageRect(in:area,fill:false)
    }
    private func imageRect(in bounds:CGRect,fill:Bool)->CGRect {
        guard let image=photo.image,image.size.width>0,image.size.height>0,bounds.width>0,bounds.height>0 else{return bounds}
        let a=bounds.width/image.size.width,b=bounds.height/image.size.height,k=fill ? max(a,b):min(a,b)
        let w=image.size.width*k,h=image.size.height*k
        return CGRect(x:bounds.midX-w/2,y:bounds.midY-h/2,width:w,height:h)
    }
    private func actualSource()->UIImageView? {
        guard let s=source,s.window != nil,s.image===photo.image else{return nil}
        return s
    }
    private func hideSource(){if let s=actualSource(){s.alpha=0;hiddenSource=s}}
    private func restoreSource(){hiddenSource?.alpha=1;hiddenSource=nil}
    private func makeFlight(frame:CGRect,inner:CGRect,radius:CGFloat)->(UIView,UIImageView){
        let shell=UIView(frame:frame);shell.backgroundColor = .clear;shell.clipsToBounds=true;shell.layer.cornerRadius=radius;shell.layer.cornerCurve = .continuous
        let image=UIImageView(image:photo.image);image.contentMode = .scaleToFill;image.frame=inner;shell.addSubview(image);view.addSubview(shell);flight=shell
        return(shell,image)
    }
    private func openFromThumbnail(){
        view.layoutIfNeeded()
        let start=view.convert(sourceRect,from:nil),end=wholeRect()
        guard start.width>0,start.height>0,end.width>0,end.height>0,!UIAccessibility.isReduceMotionEnabled else {shade.alpha=1;scroll.isHidden=false;close.alpha=1;entering=false;return}
        let radius=actualSource().map{$0.layer.cornerRadius>0 ? $0.layer.cornerRadius:14} ?? 14
        let (shell,image)=makeFlight(frame:start,inner:imageRect(in:CGRect(origin:.zero,size:start.size),fill:true),radius:radius)
        hideSource()
        let animator=UIViewPropertyAnimator(duration:0.36,controlPoint1:CGPoint(x:0.38,y:0.7),controlPoint2:CGPoint(x:0.125,y:1)){
            self.shade.alpha=1;shell.frame=end;shell.layer.cornerRadius=0;image.frame=CGRect(origin:.zero,size:end.size);self.close.alpha=1
        }
        animator.addCompletion{[weak self] _ in guard let self=self else{return};UIView.performWithoutAnimation{self.scroll.isHidden=false;shell.removeFromSuperview();self.flight=nil;self.restoreSource();self.entering=false};self.view.bringSubviewToFront(self.close)}
        animator.startAnimation()
    }
    func viewForZooming(in scrollView:UIScrollView)->UIView?{page}
    func gestureRecognizerShouldBegin(_ gestureRecognizer:UIGestureRecognizer)->Bool {
        guard !entering,!closing,scroll.zoomScale<=1.01,let p=gestureRecognizer as? UIPanGestureRecognizer else{return false}
        let v=p.velocity(in:view);return v.y>0 && v.y>abs(v.x)*1.15
    }
    @objc private func dismissPan(_ g:UIPanGestureRecognizer){
        guard !entering,!closing else{return}
        let t=g.translation(in:view),dy=max(0,t.y),progress=min(1,dy/max(1,view.bounds.height*0.5))
        switch g.state {
        case .changed:
            let k=1-progress*0.22
            scroll.transform=CGAffineTransform(translationX:t.x*0.5,y:dy).scaledBy(x:k,y:k)
            shade.alpha=1-progress*0.72;close.alpha=1-progress
        case .ended:
            if dy>view.bounds.height*0.14 || g.velocity(in:view).y>650 {closeViewer()}
            else {returnToFullSize()}
        case .cancelled,.failed:returnToFullSize()
        default:break
        }
    }
    private func returnToFullSize(){UIView.animate(withDuration:0.27,delay:0,options:[.curveEaseOut,.beginFromCurrentState,.allowUserInteraction],animations:{self.scroll.transform = .identity;self.shade.alpha=1;self.close.alpha=1})}
    @objc private func closeViewer(){
        guard !entering,!closing else{return};closing=true;strip?.stop();UIView.animate(withDuration:0.14){self.strip?.alpha=0}
        let full=photo.convert(imageRect(in:photo.bounds,fill:false),to:view),start=full.intersection(view.bounds)
        let target=actualSource().map{view.convert($0.convert($0.bounds,to:nil),from:nil)} ?? view.convert(sourceRect,from:nil)
        guard !UIAccessibility.isReduceMotionEnabled,!start.isNull,!start.isEmpty,target.width>0,target.height>0 else{restoreSource();dismiss(animated:false);return}
        let (shell,image)=makeFlight(frame:start,inner:full.offsetBy(dx:-start.minX,dy:-start.minY),radius:0)
        hideSource();scroll.isHidden=true
        let radius=actualSource().map{$0.layer.cornerRadius>0 ? $0.layer.cornerRadius:14} ?? 14
        let animator=UIViewPropertyAnimator(duration:0.33,controlPoint1:CGPoint(x:0.38,y:0.7),controlPoint2:CGPoint(x:0.125,y:1)){
            self.shade.alpha=0;self.close.alpha=0;shell.frame=target;shell.layer.cornerRadius=radius;image.frame=self.imageRect(in:CGRect(origin:.zero,size:target.size),fill:true)
        }
        animator.addCompletion{[weak self] _ in guard let self=self else{return};self.restoreSource();shell.removeFromSuperview();self.flight=nil;self.dismiss(animated:false)}
        animator.startAnimation()
    }
    @objc private func doubleTap(_ gesture:UITapGestureRecognizer){guard !entering,!closing else{return};if scroll.zoomScale>1.01{scroll.setZoomScale(1,animated:true)}else{let p=gesture.location(in:page),w=scroll.bounds.width/2.5,h=scroll.bounds.height/2.5;scroll.zoom(to:CGRect(x:p.x-w/2,y:p.y-h/2,width:w,height:h),animated:true)}}
}

// MARK: Telegram-like motion and controls
// The system list curve, used for everything that moves together with the list.
private func nativeGlide(_ duration:TimeInterval,_ changes:@escaping()->Void,_ done:(()->Void)?=nil){
    if UIAccessibility.isReduceMotionEnabled {UIView.performWithoutAnimation(changes);done?();return}
    let a=UIViewPropertyAnimator(duration:duration,controlPoint1:CGPoint(x:0.38,y:0.7),controlPoint2:CGPoint(x:0.125,y:1),animations:changes)
    if let done=done {a.addCompletion{_ in done()}}
    a.startAnimation()
}
// Critically damped spring, normalised to one.
private func nativeSpring(_ t:CGFloat)->CGFloat {t>=1 ? 1:1-(1+9.13*t)*exp(-9.13*t)}

// Buttons of a light chat are clear glass, as in Telegram: the wallpaper shines through brighter, with a thin dark line around and light along the edge.
private let nativeClearGlass=UIBlurEffect(style:.light)
// Nearly white wallpapers: clear glass would vanish on them, so it keeps a trace of grey there.
private let nativePaleWalls:Set<Int>=[1,5,26,27,28,29,41,89,90,91,92,93]
private func nativeGlassTint(dark:Bool,wall:Int)->UIColor {
    if dark {return UIColor(red:40/255,green:41/255,blue:45/255,alpha:0.36)}
    return nativePaleWalls.contains(wall) ? UIColor(white:0,alpha:0.06):UIColor(white:1,alpha:0.2)
}
private var nativeRims:[CGFloat:UIImage]=[:]
// The edge is one stretching picture, so it follows a growing field without being redrawn.
private func nativeRim(_ radius:CGFloat)->UIImage {
    if let ready=nativeRims[radius] {return ready}
    let side=radius*2,box=CGRect(x:0,y:0,width:side,height:side)
    let image=UIGraphicsImageRenderer(size:box.size).image{context in
        let c=context.cgContext
        c.saveGState()
        c.addEllipse(in:box.insetBy(dx:0.9,dy:0.9));c.setLineWidth(0.9);c.replacePathWithStrokedPath();c.clip()
        let light=[0.95,0.3,0.3,0.8].map{UIColor(white:1,alpha:CGFloat($0)).cgColor} as CFArray
        if let g=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:light,locations:[0,0.42,0.6,1]) {c.drawLinearGradient(g,start:.zero,end:CGPoint(x:0,y:side),options:[])}
        c.restoreGState()
        c.setStrokeColor(UIColor(white:0,alpha:0.26).cgColor);c.setLineWidth(0.5);c.strokeEllipse(in:box.insetBy(dx:0.25,dy:0.25))
    }.resizableImage(withCapInsets:UIEdgeInsets(top:radius-0.5,left:radius-0.5,bottom:radius-0.5,right:radius-0.5),resizingMode:.stretch)
    nativeRims[radius]=image;return image
}
private func nativeRimView(_ radius:CGFloat,_ bounds:CGRect)->UIImageView {
    let v=UIImageView(image:nativeRim(radius));v.frame=bounds;v.autoresizingMask=[.flexibleWidth,.flexibleHeight];v.isUserInteractionEnabled=false;return v
}

private final class NativeJumpButton:UIControl {
    private let glass=UIVisualEffectView(effect:UIBlurEffect(style:.systemUltraThinMaterial)),arrow=CAShapeLayer(),plate=UIView(),badge=UILabel(),rim=nativeRimView(20,CGRect(x:0,y:0,width:40,height:40))
    private(set) var shown=true
    var count=0 {didSet{
        guard count != oldValue else{return}
        let live=shown && window != nil && !UIAccessibility.isReduceMotionEnabled
        guard count>0 else{
            guard live else{plate.isHidden=true;return}
            nativeGlide(0.24,{self.plate.alpha=0;self.plate.transform=CGAffineTransform(scaleX:0.3,y:0.3)}){[weak self] in if self?.count==0 {self?.plate.isHidden=true}}
            return
        }
        let text=count>999 ? "999+":"\(count)"
        let w=count<10 ? 20:max(20,ceil((text as NSString).size(withAttributes:[.font:badge.font as Any]).width)+11)
        let fresh=plate.isHidden || oldValue==0
        if fresh || !live {
            UIView.performWithoutAnimation{
                if self.plate.isHidden || !live {self.plate.alpha=live ? 0:1;self.plate.transform=live ? CGAffineTransform(scaleX:0.3,y:0.3):CGAffineTransform.identity}
                self.place(w);self.badge.text=text;self.plate.isHidden=false
            }
            if live {UIView.animate(withDuration:0.42,delay:0,usingSpringWithDamping:0.72,initialSpringVelocity:0,options:[.beginFromCurrentState,.allowUserInteraction],animations:{self.plate.alpha=1;self.plate.transform = .identity})}
            return
        }
        // The digits roll while the plate follows their width.
        let roll=CATransition();roll.type = .push;roll.subtype=count>oldValue ? .fromTop:.fromBottom;roll.duration=0.3;roll.timingFunction=CAMediaTimingFunction(controlPoints:0.25,0.6,0.2,1)
        badge.layer.add(roll,forKey:"roll");badge.text=text
        nativeGlide(0.3,{self.place(w)})
        let bump=CAKeyframeAnimation(keyPath:"transform.scale");bump.values=[1,1.1,1];bump.keyTimes=[0,0.35,1];bump.duration=0.3
        bump.timingFunctions=[CAMediaTimingFunction(name:.easeOut),CAMediaTimingFunction(name:.easeInEaseOut)];plate.layer.add(bump,forKey:"bump")
    }}
    // Bounds and centre, so a running scale never distorts the frame.
    private func place(_ w:CGFloat){
        plate.bounds=CGRect(x:0,y:0,width:w,height:20);plate.center=CGPoint(x:20,y:3);badge.frame=plate.bounds
    }
    init(){
        super.init(frame:CGRect(x:0,y:0,width:40,height:40))
        glass.frame=bounds;glass.layer.cornerRadius=20;glass.clipsToBounds=true;glass.isUserInteractionEnabled=false;glass.contentView.addSubview(rim);addSubview(glass)
        let p=UIBezierPath();p.move(to:CGPoint(x:12.8,y:17.3));p.addLine(to:CGPoint(x:20,y:24.5));p.addLine(to:CGPoint(x:27.2,y:17.3))
        arrow.path=p.cgPath;arrow.fillColor=nil;arrow.lineWidth=1.8;arrow.lineCap = .round;arrow.lineJoin = .round;layer.addSublayer(arrow)
        badge.font = .systemFont(ofSize:13);badge.textColor = .white;badge.textAlignment = .center;plate.layer.cornerRadius=10;plate.clipsToBounds=true;plate.isHidden=true;plate.isUserInteractionEnabled=false;plate.addSubview(badge);addSubview(plate)
        accessibilityIdentifier="jump";isAccessibilityElement=true;accessibilityTraits = .button
    }
    required init?(coder:NSCoder){fatalError()}
    func style(dark:Bool,tint:UIColor){
        glass.effect=dark ? UIBlurEffect(style:.systemUltraThinMaterialDark):nativeClearGlass;glass.contentView.backgroundColor=tint
        glass.layer.borderWidth=dark ? 0.5:0;glass.layer.borderColor=UIColor.white.withAlphaComponent(0.12).cgColor;rim.isHidden=dark
        if nativeLiquid(glass,radius:20) {glass.layer.borderWidth=0;rim.isHidden=true}
        arrow.strokeColor=(dark ? UIColor.white:.black).cgColor;plate.backgroundColor=nativeColor(dark ? "#43A4EB":"#2386CF",.systemBlue)
    }
    func set(_ visible:Bool,animated:Bool){
        guard visible != shown else{return}
        shown=visible;isUserInteractionEnabled=visible
        let change={self.alpha=visible ? 1:0;self.transform=visible ? .identity:CGAffineTransform(scaleX:0.2,y:0.2)}
        if animated {nativeGlide(0.3,change)} else {UIView.performWithoutAnimation(change)}
    }
    override func point(inside point:CGPoint,with event:UIEvent?)->Bool{bounds.insetBy(dx:-8,dy:-8).contains(point)}
}

private final class NativeDatePill:UIView {
    private let label=UILabel()
    var text="" {didSet{
        guard text != oldValue else{return}
        label.text=text;let w=ceil(label.intrinsicContentSize.width)+20
        bounds=CGRect(x:0,y:0,width:w,height:24);label.frame=bounds
    }}
    init(){
        super.init(frame:.zero)
        layer.cornerRadius=12;clipsToBounds=true;isUserInteractionEnabled=false
        label.font=NativeBubbleLayout.dayFont;label.textColor = .white;label.textAlignment = .center;addSubview(label)
        label.accessibilityIdentifier="floatingDate"
    }
    required init?(coder:NSCoder){fatalError()}
}

private final class NativeReplyMark:UIView {
    private let disc=UIView(),ring=CAShapeLayer(),arrow=UIImageView(image:UIImage(systemName:"arrowshape.turn.up.left.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:14,weight:.regular)))
    init(){
        super.init(frame:CGRect(x:0,y:0,width:33,height:33));isUserInteractionEnabled=false
        disc.frame=bounds;disc.layer.cornerRadius=16.5;addSubview(disc)
        ring.frame=bounds;ring.path=UIBezierPath(arcCenter:CGPoint(x:16.5,y:16.5),radius:15.5,startAngle:-.pi/2,endAngle:.pi*1.5,clockwise:true).cgPath
        ring.fillColor=nil;ring.lineWidth=2;ring.lineCap = .round;layer.addSublayer(ring)
        arrow.tintColor = .white;arrow.contentMode = .center;arrow.frame=bounds;addSubview(arrow)
    }
    required init?(coder:NSCoder){fatalError()}
    func style(_ color:UIColor){disc.backgroundColor=color;ring.strokeColor=color.cgColor}
    func begin(){layer.removeAllAnimations();isHidden=false;alpha=1;transform = .identity;update(0)}
    func update(_ p:CGFloat){
        let q=min(1,p*1.2)
        CATransaction.begin();CATransaction.setDisableActions(true)
        ring.strokeEnd=p;disc.alpha=p;arrow.alpha=q
        transform=CGAffineTransform(scaleX:0.65+0.35*q,y:0.65+0.35*q);arrow.transform=CGAffineTransform(scaleX:max(0.01,q),y:max(0.01,q))
        CATransaction.commit()
    }
    func pop(){
        let a=CAKeyframeAnimation(keyPath:"transform.scale");a.values=[1,1.1,1];a.keyTimes=[0,0.57,1];a.duration=0.35;a.timingFunction=CAMediaTimingFunction(name:.easeInEaseOut);disc.layer.add(a,forKey:"pop");arrow.layer.add(a,forKey:"pop")
    }
    func finish(){
        nativeGlide(0.3,{self.alpha=0;self.transform=CGAffineTransform(scaleX:0.2,y:0.2)}){[weak self] in if self?.alpha==0 {self?.isHidden=true}}
    }
}

// The page draws a switch at rest; over it lies the system's own, unseen until it is touched. So the finger always holds the real one,
// with everything the system does to it: the glass, the pull, the knock.
final class SwitchPads:UIView,UIGestureRecognizerDelegate {
    var say:((String,String,Bool)->Void)?,painted:((@escaping()->Void)->Void)?,melts:(()->Bool)?
    final class Pad:UISwitch {let plate=UIView();var ground:UIColor?,shade:UIColor?,key="",later:(CGPoint,Bool,Bool)?,held=false,gone=false,off=false,was=false,turn=0;weak var press:UIGestureRecognizer?;weak var pull:UIGestureRecognizer?}
    private(set) var pads:[String:Pad]=[:];private weak var list:UIScrollView?;private var from:CGFloat=0;private weak var web:UIView?
    static let rest:CGFloat=0.011
    var live:Bool {pads.values.contains{$0.held && !$0.off}}
    // The one that is still glass is left alone: a glass that is changed on its way loses its shape. A moment later it is a plate again and its track takes the new colours softly.
    func dress(_ dark:Bool){
        let style:UIUserInterfaceStyle=dark ? .dark:.light;tone=style
        for s in pads.values where s.overrideUserInterfaceStyle != style {
            if s.held {let c=s.later?.0 ?? s.center;s.later=(c,s.isOn,dark);recolour(s,style)} else {s.overrideUserInterfaceStyle=style}
        }
    }
    private var tone=UIUserInterfaceStyle.unspecified
    private func recolour(_ s:Pad,_ style:UIUserInterfaceStyle,_ tries:Int=0){
        DispatchQueue.main.asyncAfter(deadline:.now()+0.14){[weak self,weak s] in
            guard let self=self,let s=s,s.held,self.tone==style,s.overrideUserInterfaceStyle != style else{return}
            if !self.quiet(s) {if tries<20 {self.recolour(s,style,tries+1)};return}
            if !UIAccessibility.isReduceMotionEnabled {let t=CATransition();t.type = .fade;t.duration=0.16;t.timingFunction=CAMediaTimingFunction(name:.easeInEaseOut);s.layer.add(t,forKey:"dress")}
            s.overrideUserInterfaceStyle=style
        }
    }
    // What lies under a glass in the old picture of the screen: only its ground, not a second switch.
    func patch(_ picture:UIView){
        for s in pads.values where s.held && !s.off {
            guard let c=s.ground ?? s.plate.backgroundColor else{continue}
            let one=UIView(frame:convert(s.frame,to:nil).insetBy(dx:-0.5,dy:-0.5));one.backgroundColor=c;one.layer.cornerRadius=one.bounds.height/2;picture.addSubview(one)
        }
    }
    override init(frame:CGRect){super.init(frame:frame);backgroundColor = .clear;accessibilityElementsHidden=true}
    required init?(coder:NSCoder){fatalError()}
    override func hitTest(_ p:CGPoint,with e:UIEvent?)->UIView?{let v=super.hitTest(p,with:e);return v===self ? nil:v}
    func lay(_ given:[[String:Any]],over web:UIView,dark:Bool){
        guard let w=web.window else{return}
        self.web=web;if superview !== w && !given.isEmpty {frame=w.bounds;autoresizingMask=[.flexibleWidth,.flexibleHeight];w.addSubview(self)}
        var left=Set(pads.keys)
        for one in given {
            guard let k=one["k"] as? String,let a=one["at"] as? [Double],a.count==4 else{continue}
            left.remove(k);let on=one["on"] as? Bool == true
            let s=pads[k] ?? make(k);s.gone=false;s.isUserInteractionEnabled=true
            s.shade=(one["c"] as? [Double]).flatMap{$0.count==3 ? UIColor(red:$0[0]/255,green:$0[1]/255,blue:$0[2]/255,alpha:1):nil}
            if s.held {tinge(s)} else {tint(s)}
            s.ground=(one["bg"] as? [Double]).flatMap{$0.count==3 ? UIColor(red:$0[0]/255,green:$0[1]/255,blue:$0[2]/255,alpha:1):nil}
            s.later=(web.convert(CGPoint(x:a[0]+a[2]/2,y:a[1]+a[3]/2),to:self),on,dark);if !s.held {s.plate.backgroundColor=s.ground;stand(s)}
        }
        for k in left {guard let s=pads[k] else{continue};if s.held && busy(s) {s.gone=true;s.isUserInteractionEnabled = !quiet(s)} else {drop(s)}}
    }
    private func tint(_ s:Pad){if let c=s.shade,s.onTintColor != c {s.onTintColor=c}}
    // Under the finger or while it is still glass it keeps the colour it has; the new one comes softly when it is a plate again.
    private func tinge(_ s:Pad,_ tries:Int=0){
        guard let c=s.shade,s.onTintColor != c else{return}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.16){[weak self,weak s] in
            guard let self=self,let s=s,let now=s.shade,s.onTintColor != now else{return}
            if s.held,!self.quiet(s) {if tries<20 {self.tinge(s,tries+1)};return}
            if s.held,!UIAccessibility.isReduceMotionEnabled {let t=CATransition();t.type = .fade;t.duration=0.16;s.layer.add(t,forKey:"tinge")}
            s.onTintColor=now
        }
    }
    private func stand(_ s:Pad){tint(s)
        guard let (c,on,dark)=s.later else{return}
        s.later=nil;s.isHidden=false;let style:UIUserInterfaceStyle=dark ? .dark:.light;if s.overrideUserInterfaceStyle != style {s.overrideUserInterfaceStyle=style}
        if s.center != c {s.center=c};s.plate.frame=s.frame;if s.isOn != on {s.setOn(on,animated:false)}
    }
    func leave(){for s in pads.values where !busy(s) {drop(s)}}
    private func quiet(_ s:Pad)->Bool {s.press?.state != .began && s.press?.state != .changed}
    private func busy(_ s:Pad)->Bool {!quiet(s) || s.pull?.state == .began || s.pull?.state == .changed}
    private func drop(_ s:Pad){if s.held {s.held=false;say?("it478Hold",s.key,false)};s.plate.removeFromSuperview();s.removeFromSuperview();pads[s.key]=nil}
    private func make(_ k:String)->Pad {
        let s=Pad();s.key=k;s.alpha=Self.rest;s.onTintColor=UIColor(red:35/255,green:134/255,blue:207/255,alpha:1);pads[k]=s;s.plate.isUserInteractionEnabled=false;s.plate.isHidden=true;s.plate.layer.cornerRadius=s.frame.height/2;addSubview(s.plate);addSubview(s)
        s.addTarget(self,action:#selector(turned),for:.valueChanged)
        let press=UILongPressGestureRecognizer(target:self,action:#selector(touched));press.minimumPressDuration=0;press.allowableMovement=10000;press.cancelsTouchesInView=false;press.delegate=self;s.addGestureRecognizer(press);s.press=press
        let pull=UIPanGestureRecognizer(target:self,action:#selector(pulled));pull.cancelsTouchesInView=false;pull.delegate=self;s.addGestureRecognizer(pull);s.pull=pull
        return s
    }
    func gestureRecognizer(_ g:UIGestureRecognizer,shouldRecognizeSimultaneouslyWith o:UIGestureRecognizer)->Bool {true}
    override func gestureRecognizerShouldBegin(_ g:UIGestureRecognizer)->Bool {true}
    func gestureRecognizer(_ g:UIGestureRecognizer,shouldReceive t:UITouch)->Bool {true}
    @objc private func touched(_ g:UIGestureRecognizer){
        guard let s=g.view as? Pad else{return}
        if g.state == .began {
            // The plate covers the page's drawing for the moment until it is gone, so that the two never shine through each other.
            s.turn += 1;let turn=s.turn;s.held=true;s.off=false;s.was=s.isOn;s.plate.isHidden=false;s.alpha=1;say?("it478Hold",s.key,true)
            (painted ?? {$0()}){[weak s] in if let s=s,s.turn==turn || s.held {s.plate.isHidden=true}}
        }
        else if g.state != .changed {settle(s)}
    }
    // The glass has become a white plate again: the page's picture takes its place.
    private func settle(_ s:Pad,_ wait:Double=0.75){
        s.turn += 1;let turn=s.turn
        DispatchQueue.main.asyncAfter(deadline:.now()+wait){[weak self,weak s] in
            guard let self=self,let s=s,s.turn==turn,s.held else{return}
            if self.melts?()==true {self.settle(s,0.1);return}
            s.plate.backgroundColor=s.ground;s.plate.isHidden=false;self.say?("it478Hold",s.key,false)
            (self.painted ?? {$0()}){[weak self,weak s] in guard let s=s,s.turn==turn else{return};s.held=false;s.off=false;s.alpha=Self.rest;s.plate.isHidden=true;s.isHidden=false;if s.gone {self?.drop(s)} else {self?.stand(s)}}
        }
    }
    @objc private func turned(_ s:Pad){if s.off {s.setOn(s.was,animated:false);return};say?("it478Set",s.key,s.isOn);settle(s)}
    // A finger that goes up or down from a switch moves the page, as in the system's lists.
    @objc private func pulled(_ g:UIPanGestureRecognizer){
        guard let s=g.view as? Pad,let web=web else{return}
        let t=g.translation(in:self),v=g.velocity(in:self)
        if g.state == .began {
            list=nil;guard abs(v.y)>abs(v.x)*1.3,let l=scroller(web,at:s.center),l.contentSize.height>l.bounds.height+1 else{return}
            list=l;from=l.contentOffset.y+t.y;s.off=true;if s.isOn != s.was {s.setOn(s.was,animated:false);say?("it478Set",s.key,s.was)}
            func stop(_ v:UIView){for one in v.gestureRecognizers ?? [] where one !== s.press && one !== s.pull {one.isEnabled=false;one.isEnabled=true};v.subviews.forEach(stop)};stop(s)
            s.isHidden=true;s.plate.isHidden=true;say?("it478Hold",s.key,false)
        } else if let l=list {
            let low = -l.adjustedContentInset.top,high=max(low,l.contentSize.height-l.bounds.height+l.adjustedContentInset.bottom),to=min(high,max(low,from-t.y))
            if g.state == .changed {l.contentOffset.y=to} else {
                list=nil;let end=min(high,max(low,to-v.y*0.32));UIView.animate(withDuration:0.75,delay:0,usingSpringWithDamping:1,initialSpringVelocity:0,options:[.allowUserInteraction]){l.contentOffset.y=end}
            }
        }
    }
    private func scroller(_ v:UIView,at p:CGPoint)->UIScrollView? {
        for one in v.subviews.reversed() where !one.isHidden {if let l=scroller(one,at:p) {return l}}
        if let l=v as? UIScrollView,l.isScrollEnabled,l.superview.map({!($0 is UIWindow)}) == true,l.contentSize.height>l.bounds.height+1,l.convert(l.bounds,to:self).contains(p) {return l}
        return nil
    }
}

// The sounds of messages. One chosen by hand is heard even when the phone is set to silent; one that comes with a message obeys the phone.
final class Tones:NSObject,AVAudioPlayerDelegate {
    private var player:AVAudioPlayer?,mine=false
    func play(_ body:[String:Any]){
        guard !CallDesk.on,!NativeVoicePlayer.shared.going,let text=body["data"] as? String,text.count<200_000,let data=Data(base64Encoded:text) else{return}
        player?.stop();mine=body["mine"] as? Bool == true
        let s=AVAudioSession.sharedInstance()
        if mine {try? s.setCategory(.playback,mode:.default,options:[.mixWithOthers])} else {try? s.setCategory(.ambient,mode:.default)}
        try? s.setActive(true)
        guard let p=try? AVAudioPlayer(data:data) else{return}
        player=p;p.delegate=self;p.prepareToPlay();p.play()
    }
    func audioPlayerDidFinishPlaying(_ p:AVAudioPlayer,successfully:Bool){
        guard p===player else{return};player=nil;guard mine,!CallDesk.on,!NativeVoicePlayer.shared.going else{return}
        try? AVAudioSession.sharedInstance().setCategory(.ambient,mode:.default)
    }
}

// The newest photo or film of the phone, small, for the round button beside the shutter of a story. Asked once.
enum LastPhoto {
    static func look(_ done:@escaping(String)->Void){
        guard Bundle.main.object(forInfoDictionaryKey:"NSPhotoLibraryUsageDescription") != nil else{return}
        let state=PHPhotoLibrary.authorizationStatus(for:.readWrite)
        if state == .notDetermined {PHPhotoLibrary.requestAuthorization(for:.readWrite){s in if s == .authorized || s == .limited {DispatchQueue.main.async{look(done)}}};return}
        guard state == .authorized || state == .limited else{return}
        DispatchQueue.global(qos:.userInitiated).async{
            let how=PHFetchOptions();how.sortDescriptors=[NSSortDescriptor(key:"creationDate",ascending:false)];how.fetchLimit=1;how.predicate=NSPredicate(format:"mediaType = %d OR mediaType = %d",PHAssetMediaType.image.rawValue,PHAssetMediaType.video.rawValue)
            guard let one=PHAsset.fetchAssets(with:how).firstObject else{return}
            let wish=PHImageRequestOptions();wish.deliveryMode = .highQualityFormat;wish.resizeMode = .exact;wish.isNetworkAccessAllowed=false
            PHImageManager.default().requestImage(for:one,targetSize:CGSize(width:132,height:132),contentMode:.aspectFill,options:wish){v,_ in
                guard let v=v else{return};let f=UIGraphicsImageRendererFormat();f.scale=1;let k=max(132/v.size.width,132/v.size.height),w=v.size.width*k,h=v.size.height*k
                guard let d=Optional(UIGraphicsImageRenderer(size:CGSize(width:132,height:132),format:f).jpegData(withCompressionQuality:0.82){_ in v.draw(in:CGRect(x:(132-w)/2,y:(132-h)/2,width:w,height:h))}) else{return}
                DispatchQueue.main.async{done("data:image/jpeg;base64,"+d.base64EncodedString())}
            }
        }
    }
}

/// The phone's own signs for the page of moments, as pictures the page can colour itself.
enum PageSigns {
    static let all:[(String,String)]=[("back","chevron.left"),("again","arrow.clockwise"),("write","square.and.pencil"),("smile","face.smiling"),("save","bookmark"),("saved","bookmark.fill"),("up","arrow.up"),("flip","arrow.triangle.2.circlepath"),("bolt","bolt.fill"),("speed","speedometer"),("grid","grid"),("fire","flame.fill"),("timer","timer"),("down","chevron.down"),("gallery","photo.on.rectangle"),("mic","mic.fill"),("camera","camera.fill"),("brush","paintbrush.pointed.fill"),("text","textformat"),("check","checkmark"),("close","xmark"),("keep","square.and.arrow.down"),("next","arrow.right"),("size","textformat.size"),("line","lineweight"),("undo","arrow.uturn.backward"),("trash","trash"),("lock","lock.fill"),("open","lock.open.fill"),("sound","speaker.wave.2.fill"),("mute","speaker.slash.fill"),("reply","arrowshape.turn.up.left"),("chat","bubble.right"),("dots","ellipsis"),("note","music.note"),("fwd","arrowshape.turn.up.right"),("share","square.and.arrow.up"),("hide","eye.slash"),("flag","exclamationmark.bubble"),("plus","plus"),("folder","folder"),("find","magnifyingglass"),("cut","scissors"),("pen","pencil"),("globe","globe"),("quarter","rotate.left"),("scribble","scribble.variable"),("crop","crop"),("filters","camera.filters"),("sliders","slider.horizontal.3"),("mirror","arrow.left.and.right.righttriangle.left.righttriangle.right"),("eye","eye"),("heart","heart"),("friends","person.2.fill"),("star","star.fill"),("some","person.crop.circle.badge.checkmark")].compactMap {k,n in
        let c=UIImage.SymbolConfiguration(pointSize:26,weight:["arrow.up","arrow.right","checkmark","xmark","chevron.down","chevron.left","arrow.clockwise"].contains(n) ? .semibold : .regular)
        guard let i=UIImage(systemName:n,withConfiguration:c)?.withTintColor(.black,renderingMode:.alwaysOriginal) else {return nil}
        let f=UIGraphicsImageRendererFormat();f.scale=3;f.opaque=false
        let d=UIGraphicsImageRenderer(size:i.size,format:f).pngData {_ in i.draw(at:.zero)}
        return (k,"data:image/png;base64,"+d.base64EncodedString())
    }
}
