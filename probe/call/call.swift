import UIKit
import WebKit
import AVFoundation
@main final class A:UIResponder,UIApplicationDelegate{
    var window:UIWindow?
    func application(_ a:UIApplication,didFinishLaunchingWithOptions o:[UIApplication.LaunchOptionsKey:Any]?)->Bool{window=UIWindow(frame:UIScreen.main.bounds);window!.rootViewController=V();window!.makeKeyAndVisible();return true}
}
final class V:UIViewController,WKScriptMessageHandler,WKUIDelegate{
    var web:WKWebView!,log="",way=0
    let page="""
    <!doctype html><meta charset=utf-8><body style="font:16px monospace;white-space:pre-wrap"><audio id=a autoplay playsinline></audio><script>
    const say=t=>{document.body.append(t+'\\n');webkit.messageHandlers.t.postMessage(t)};
    (async()=>{say('origin '+location.origin+' secure '+isSecureContext+' devices '+!!navigator.mediaDevices+' rtc '+!!window.RTCPeerConnection+' subtle '+!!(crypto&&crypto.subtle));
     let s=null;try{s=await navigator.mediaDevices.getUserMedia({audio:{echoCancellation:true,noiseSuppression:true,autoGainControl:true}});say('mic ok '+s.getAudioTracks()[0].label)}catch(e){say('mic '+e.name+': '+e.message)}
     try{const x=new RTCPeerConnection(),y=new RTCPeerConnection();x.onicecandidate=e=>e.candidate&&y.addIceCandidate(e.candidate);y.onicecandidate=e=>e.candidate&&x.addIceCandidate(e.candidate);
      if(s)for(const t of s.getTracks())x.addTrack(t,s);else x.addTransceiver('audio');y.ontrack=e=>{a.srcObject=e.streams[0]||new MediaStream([e.track]);a.play().then(()=>say('playing'),e=>say('play '+e.name))};
      x.onconnectionstatechange=()=>say('state '+x.connectionState);const o=await x.createOffer();await x.setLocalDescription(o);await y.setRemoteDescription(o);const n=await y.createAnswer();await y.setLocalDescription(n);await x.setRemoteDescription(n);say('sdp '+o.sdp.length);
      setTimeout(async()=>{let t='';(await y.getStats()).forEach(r=>{if(r.type==='inbound-rtp')t+=' packets '+r.packetsReceived+' level '+r.audioLevel});say('stats'+t);say('end')},4000);
     }catch(e){say('rtc '+e.name+': '+e.message);say('end')}})();
    </script>
    """
    override func viewDidLoad(){super.viewDidLoad();go()}
    func go(){
        web?.removeFromSuperview();let c=WKWebViewConfiguration();c.allowsInlineMediaPlayback=true;c.mediaTypesRequiringUserActionForPlayback=[];c.userContentController.add(self,name:"t")
        web=WKWebView(frame:view.bounds,configuration:c);web.uiDelegate=self;view.addSubview(web);note("== way \(way)")
        let d=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0]
        if way==0 {let f=d.appendingPathComponent("p.html");try? page.write(to:f,atomically:true,encoding:.utf8);web.loadFileURL(f,allowingReadAccessTo:d)} else {web.loadHTMLString(page,baseURL:URL(string:"https://intouch.local/"))}
    }
    func note(_ t:String){log+=t+"\n";let s=AVAudioSession.sharedInstance();let r=s.currentRoute.outputs.map{$0.portType.rawValue}.joined(separator:","),i=s.currentRoute.inputs.map{$0.portType.rawValue}.joined(separator:",")
        log+="   [\(s.category.rawValue) \(s.mode.rawValue) \(s.categoryOptions.rawValue) out \(r) in \(i)]\n"
        try? log.write(to:FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("log.txt"),atomically:true,encoding:.utf8)}
    func userContentController(_ u:WKUserContentController,didReceive m:WKScriptMessage){
        let t=m.body as? String ?? "";note(t)
        if t=="playing" {DispatchQueue.main.asyncAfter(deadline:.now()+1){let s=AVAudioSession.sharedInstance();do{try s.overrideOutputAudioPort(.speaker);self.note("speaker ok")}catch{self.note("speaker \(error)")};do{try s.setCategory(.playAndRecord,mode:.voiceChat,options:[.allowBluetooth]);try s.overrideOutputAudioPort(.none);self.note("ear ok")}catch{self.note("ear \(error)")}}}
        if t=="end" {if way==0 {way=1;go()} else {note("ALL")}}
    }
    func webView(_ w:WKWebView,requestMediaCapturePermissionFor o:WKSecurityOrigin,initiatedByFrame f:WKFrameInfo,type:WKMediaCaptureType,decisionHandler d:@escaping(WKPermissionDecision)->Void){note("asked for \(o.protocol)://\(o.host) type \(type.rawValue)");d(.grant)}
}
