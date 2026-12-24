// Does a page opened from a file inside an app get the system's own encryption? Prints one line.
import Cocoa
import WebKit
final class P:NSObject,WKNavigationDelegate{
  let web=WKWebView(frame:.zero)
  func go(){let d=FileManager.default.temporaryDirectory.appendingPathComponent("p.html");try! "<!doctype html><p>x</p>".write(to:d,atomically:true,encoding:.utf8);web.navigationDelegate=self;web.loadFileURL(d,allowingReadAccessTo:d.deletingLastPathComponent())}
  func webView(_ w:WKWebView,didFinish n:WKNavigation!){
    w.callAsyncJavaScript("""
    const o={protocol:location.protocol,secure:isSecureContext,subtle:!!(window.crypto&&crypto.subtle)};const X=crypto.subtle,c={name:'ECDH',namedCurve:'P-256'};
    const a=await X.generateKey(c,true,['deriveBits']),b=await X.generateKey(c,true,['deriveBits']);const j=await X.exportKey('jwk',a.privateKey),r=await X.exportKey('raw',a.publicKey);
    const k=await X.importKey('jwk',{kty:'EC',crv:'P-256',x:j.x,y:j.y,d:j.d},c,false,['deriveBits']),p=await X.importKey('raw',new Uint8Array(r),c,false,[]);
    const s=new Uint8Array(await X.deriveBits({name:'ECDH',public:b.publicKey},k,256)),t=new Uint8Array(await X.deriveBits({name:'ECDH',public:p},b.privateKey,256));o.same=s.join()===t.join();
    const h=await X.importKey('raw',s,'HKDF',false,['deriveBits']),e=await X.deriveBits({name:'HKDF',hash:'SHA-256',salt:new Uint8Array(3),info:new Uint8Array(3)},h,256),g=await X.importKey('raw',e,'AES-GCM',false,['encrypt','decrypt']);
    const iv=new Uint8Array(12),x=await X.encrypt({name:'AES-GCM',iv,additionalData:iv},g,new Uint8Array(9));o.opened=(await X.decrypt({name:'AES-GCM',iv,additionalData:iv},g,x)).byteLength;
    const q=performance.now();await X.deriveKey({name:'PBKDF2',hash:'SHA-256',salt:iv,iterations:600000},await X.importKey('raw',iv,'PBKDF2',false,['deriveKey']),{name:'AES-GCM',length:256},false,['encrypt']);o.password=Math.round(performance.now()-q);return JSON.stringify(o);
    """,arguments:[:],in:nil,in:.page){r in switch r{case .success(let v):print("PROBE",v);case .failure(let e):print("PROBE failed",e)};exit(0)}
  }
}
let p=P();NSApplication.shared.setActivationPolicy(.prohibited);p.go();DispatchQueue.main.asyncAfter(deadline:.now()+60){print("PROBE timeout");exit(1)};NSApplication.shared.run()
