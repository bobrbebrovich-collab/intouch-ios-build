
// Simulator only: plays a short script in slow motion so that every frame can be looked at.
final class Look {
    static var mark:UILabel!
    static let part="510" // "pill": the pill, the three dots, search, blocking; "insta": the bars, the days and the jelly; "photos": loading and sending photos; "bar": the bar with the keyboard; "glass": the buttons on several wallpapers; "": the whole script
    static var hand=false
    // One step after another: a slow machine must not make them run together. The time of the main thread is written down for each.
    static var plan:[(String,Double,Float,()->Void)]=[]
    // Two friends are chosen, as a finger does it.
    static func press492(_ v:UIView?){
        func find(_ v:UIView)->UICollectionView? {(v as? UICollectionView) ?? v.subviews.lazy.compactMap(find).first}
        guard let v=v,let g=find(v) else{notes += "NO GRID\n";return}
        for i in 0..<min(2,g.numberOfItems(inSection:0)) {g.delegate?.collectionView?(g,didSelectItemAt:IndexPath(item:i,section:0))}
    }
    static var notes="",before=("",0.0,0.0)
    static func busy()->Double {var t=timespec();clock_gettime(CLOCK_THREAD_CPUTIME_ID,&t);return Double(t.tv_sec)+Double(t.tv_nsec)/1e9}
    static func note(_ next:String){
        let wall=CACurrentMediaTime(),cpu=busy()
        if !before.0.isEmpty {notes += String(format:"%@: %.2f s, main thread %.2f s\n",before.0,wall-before.1,cpu-before.2)}
        before=(next,wall,cpu)
        try? next.write(toFile:NSHomeDirectory()+"/Documents/now.txt",atomically:true,encoding:.utf8)
        try? notes.write(toFile:NSHomeDirectory()+"/Documents/steps.txt",atomically:true,encoding:.utf8)
    }
    static func run(_ w:UIWindow){
        guard !plan.isEmpty else{note("");notes += "DONE\n";note("");return}
        let (name,wait,speed,go)=plan.removeFirst()
        note(name);w.bringSubviewToFront(mark);mark.text=name;w.layer.speed=speed;go()
        DispatchQueue.main.asyncAfter(deadline:.now()+wait){run(w)}
    }
    // A finger cannot be faked here, so the list is told that it is being dragged.
    static func handOverScrolling(){
        let m=class_getInstanceMethod(UIScrollView.self,#selector(getter:UIScrollView.isDragging))!
        let f:@convention(block)(UIScrollView)->Bool={_ in Look.hand}
        method_setImplementation(m,imp_implementationWithBlock(f))
    }
    static func start(_ w:UIWindow){
        let l=UILabel(frame:CGRect(x:4,y:0,width:220,height:14));l.font = .boldSystemFont(ofSize:11);l.textColor = .yellow;l.backgroundColor = .black;l.layer.zPosition=9999;w.addSubview(l);mark=l
        (w.rootViewController as! InTouchViewController).play(w)
    }
}
extension InTouchViewController {
    fileprivate func lookViewer(_ k:String){let w=view.window!;let x:CGFloat=k=="back" ? 38:w.bounds.width-38;Look.notes += "KEY \(k) \(String(describing:type(of:w.hitTest(CGPoint(x:x,y:w.safeAreaInsets.top+22),with:nil) ?? w)))\n";Finger.tap(CGPoint(x:x,y:w.safeAreaInsets.top+22),0.09)}
    fileprivate func lookSoften(){bars?.soften()}
    fileprivate func lookPals()->NativePals? {var v:UIViewController?=self;while let n=v?.presentedViewController {if let p=n as? NativePals {return p};v=n};return nil}
    // A real press: whatever stands at this place of the screen gets it.
    fileprivate func lookPress(_ w:UIWindow,_ x:CGFloat){
        let hit=w.hitTest(CGPoint(x:x,y:w.safeAreaInsets.top+22),with:nil);guard let c=hit as? UIControl else{Look.notes += "PRESS \(Int(x)): no button, \(hit.map{String(describing:type(of:$0))} ?? "nothing")\n";return}
        Look.notes += "PRESS \(Int(x)): \(c.accessibilityLabel ?? "-") \(c.isEnabled ? "on":"OFF")\n";if c.isEnabled {c.sendActions(for:.touchUpInside)}
    }
    fileprivate func play(_ w:UIWindow){
        guard let chat=nativeChat else {DispatchQueue.main.asyncAfter(deadline:.now()+0.3){self.play(w)};return}
        DispatchQueue.main.async{Look.run(w)}
        func step(_ name:String,_ wait:Double,_ speed:Float=1,_ run:@escaping()->Void){
            Look.plan.append((name,wait,speed,run))
        }
        func chat472()->NativeChatController? {self.nativeChat}
        func js(_ s:String){self.web.evaluateJavaScript(s,completionHandler:nil)}
        let slow:Float=0.12
        if Look.part=="473" {
            step("W small dark",3){js("look('dark');look('days');look('draw',{wall:79,ground:'#0e0e0e',art:4,ink:'#ffffff',alpha:0.5,way:'line'})")}
            step("W small light",2.5){js("look('light');look('days');look('draw',{wall:79,ground:'#ffffff',art:4,ink:'#000000',alpha:0.5,way:'line'})")}
            step("W dim",2.5){js("look('dark');look('days');look('draw',{wall:79,ground:'',art:-1,ink:'',alpha:1,way:'dim'})")}
            step("W cut",2.5){js("look('draw',{wall:79,ground:'',art:4,ink:'',alpha:1,way:'cut'})")}
            step("W off",1.5){js("look('draw',null);wall=0;publish()")}
        }
        if Look.part=="484" {
            func tell(_ n:String){Look.notes += "SAVED \(n) \(self.nativeChat?.lookParts() ?? "none")\n"}
            step("S list",2){js("post({type:'theme',dark:true});look('dark');screenName='list';publish()")}
            step("S open",2.4){js("look('saved');screenName='chat';look('dark')")};step("S told",0.3){tell("chat")}
            for (k,n) in [(0,"media"),(1,"files"),(3,"links"),(4,"voices"),(2,"back")] {step("S \(n)",1.8){self.nativeChat?.lookPart(k)};step("S told \(n)",0.3){tell(n)}}
            step("S media again",1.6){self.nativeChat?.lookPart(0)};step("S roll",1.8){self.nativeChat?.lookRoll()};step("S picture",1.8){self.nativeChat?.lookPicture()};step("S picture off",1.4){self.presentedViewController?.dismiss(animated:false);self.nativeChat?.presentedViewController?.dismiss(animated:false)}
            step("S chat",1.6){self.nativeChat?.lookPart(2)};step("S quote",2.4){self.nativeChat?.lookQuote(1)};step("S down",1.4){self.nativeChat?.jumpToLatest()}
            step("S hold",2){self.nativeChat?.lookHoldLast()};step("S let go",1){self.nativeChat?.lookLetGo()}
            step("S voices",1.4){self.nativeChat?.lookPart(4)};step("S pace",1){NativeVoicePlayer.shared.faster()};step("S play",1.6){NativeVoicePlayer.shared.toggle(self.nativeChat?.lookVoice() ?? "")};step("S played",0.3){tell("played")};step("S stop",0.8){NativeVoicePlayer.shared.stop()}
            step("S light",2){js("look('light')")};step("S light media",1.8){self.nativeChat?.lookPart(0)};step("S light files",1.6){self.nativeChat?.lookPart(1)};step("S light links",1.6){self.nativeChat?.lookPart(3)};step("S light voices",1.6){self.nativeChat?.lookPart(4)};step("S light chat",1.4){self.nativeChat?.lookPart(2)}
            step("S away",1.6){js("screenName='list';publish()")};step("S empty",2.2){js("look('saved',{empty:true,words:['Медиафайлы','Документы','Чат','Ссылки','Голосовые сообщения']});screenName='chat';look('light')")};step("S empty media",1.6){self.nativeChat?.lookPart(0)};step("S empty told",0.3){tell("empty")}
            step("S out",1.4){js("screenName='list';publish()")};step("S friend",2){js("extra={};screenName='chat';look('dark');look('days')")};step("S friend told",0.3){tell("friend")}
            func hear(_ n:String){Look.notes += "MENU \(n) \(self.nativeChat?.lookHeld() ?? "")\n"}
            step("R his",1.2){js("{const m=rows[rows.length-4];m.his='😂';m.re=['😂'];publish()}")};step("R his told",0.3){Look.notes += "GAP his \(self.nativeChat?.lookGap() ?? "")\n"}
            step("Q near",2.6){self.nativeChat?.lookQuote(1)};step("Q down",1.4){self.nativeChat?.jumpToLatest()};step("Q far",2.8){self.nativeChat?.lookQuote(2)};step("Q back",1.4){self.nativeChat?.jumpToLatest()}
            for (n,mine) in [("mine",true),("in",false)] {step("R hold \(n)",2){self.nativeChat?.lookHold(mine)};step("R told \(n)",0.3){hear(n)};step("R sign \(n)",2.2){self.nativeChat?.lookSign(mine ? 0:4)}}
            step("R change",1.6){self.nativeChat?.lookHold(true)};step("R changed",2){self.nativeChat?.lookSign(5)}
            step("R last",2){self.nativeChat?.lookHoldLast()};step("R last told",0.3){hear("last")};step("R last sign",2){self.nativeChat?.lookSign(1)};step("R last gap",0.3){Look.notes += "GAP last \(self.nativeChat?.lookGap() ?? "")\n"}
        }
        if Look.part=="483" {
            func tool(_ act:String,_ text:String="",_ off:Bool=false)->String {"{act:'\(act)',text:'\(text)',say:'\(act)',off:\(off)}"}
            func hear(_ n:String){Look.notes += "MENU \(n) \(self.nativeChat?.lookHeld() ?? "")\n"}
            step("E list",2.4){js("post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages');setTimeout(()=>toolBar(null,false),500)")}
            step("E edit",2){js("toolBar([\(tool("read","Прочитать все"))],true)")}
            step("E chosen",2){js("toolBar([\(tool("del")),\(tool("read","Прочитать")),\(tool("arch"))],true)")}
            step("E read off",1.4){js("toolBar([\(tool("del")),\(tool("read","Прочитать",true)),\(tool("back"))],true)")}
            step("E done",2){js("toolBar(null,false)")}
            step("E light",1.8){js("post({type:'theme',dark:false});look('light');look('sys','messages');setTimeout(()=>toolBar([\(tool("del")),\(tool("read","Прочитать")),\(tool("arch"))],true),300)")}
            step("R chat",3){js("screenName='chat';document.getElementById('sys')?.remove();post({type:'theme',dark:true});look('dark');look('days')")};step("R his",1.2){js("{const m=rows[rows.length-4];m.his='😂';m.re=['😂'];publish()}")}
            step("Q near",2.6){self.nativeChat?.lookQuote(1)};step("Q down",1.4){self.nativeChat?.jumpToLatest()};step("Q far",2.8){self.nativeChat?.lookQuote(2)};step("Q back",1.4){self.nativeChat?.jumpToLatest()}
            for (n,mine) in [("mine",true),("in",false)] {
                step("R hold \(n)",2){self.nativeChat?.lookHold(mine)};step("R told \(n)",0.3){hear(n)}
                step("R sign \(n)",2.2){self.nativeChat?.lookSign(mine ? 0:4)}
            }
            step("R change",1.6){self.nativeChat?.lookHold(true)};step("R changed",2){self.nativeChat?.lookSign(5)}
            step("R last",2){self.nativeChat?.lookHoldLast()};step("R last told",0.3){hear("last")};step("R last sign",2){self.nativeChat?.lookSign(1)}
            step("V voices",3){js("look('voices')")};step("V play",1.2){NativeVoicePlayer.shared.toggle(self.nativeChat?.lookVoice() ?? "")}
            step("V hold",3){self.nativeChat?.lookHoldVoice()};step("V held",0.3){hear("voice")};step("V off",1.4){self.nativeChat?.lookLetGo()};step("V stop",0.6){NativeVoicePlayer.shared.stop()}
            step("P days",1.6){js("look('days')")};step("P hold",1.6){self.nativeChat?.lookHold(false)};step("P sheet",2.6){self.nativeChat?.lookChoice(2)}
            step("P grow",1.8){self.lookPals()?.lookGrow(true)};step("P small",1.6){self.lookPals()?.lookGrow(false)};step("P pick",1.4){self.lookPals()?.lookPick(1);self.lookPals()?.lookPick(2)};step("P sent",1.2){self.lookPals()?.lookGo()};step("P said",1.6){self.web.evaluateJavaScript("window.palsSent||''"){v,_ in Look.notes += "PALS \(v ?? "-")\n"}}
            step("P light",1.4){js("look('light')")};step("P light hold",2){self.nativeChat?.lookHold(true)};step("P light sheet",2.4){self.nativeChat?.lookChoice(2)};step("P light away",1.4){self.dismiss(animated:true)}
            step("G red",2.6){js("look('dark');look('extra',{'wall': -1, 'look': 'blood', 'theme': 'app-blood', 'accent': '#ff8a80', 'mineFill': '#ab0325', 'mineInk': '#ffffff', 'theirFill': '#542728', 'mineWash': ['#d73431', '#d22e30', '#cc282e', '#c6222c', '#c11c2b', '#bc152a', '#b60f28', '#b00926', '#ab0325', '#a60326', '#a10226', '#9c0227', '#980228', '#930128', '#8e0129', '#890029', '#84002a'], 'mineTint': '#ffffff', 'voiceTint': '#ff8a80', 'liveWall': false, 'wallDraw': {'ground': '', 'fade': ['#5b0113', '#380007', '#190002'], 'art': -1, 'ink': '', 'alpha': 1, 'way': 'line'}})")}
            step("G hold",2){self.nativeChat?.lookHold(true)};step("G let",1.2){self.nativeChat?.lookLetGo()}
            step("G drawn",2.6){js("look('dark');look('extra',{'wall': -1,'again':1, 'look': 'blood', 'theme': 'app-blood', 'accent': '#ff8a80', 'mineFill': '#ab0325', 'mineInk': '#ffffff', 'theirFill': '#542728', 'mineWash': ['#d73431', '#d22e30', '#cc282e', '#c6222c', '#c11c2b', '#bc152a', '#b60f28', '#b00926', '#ab0325', '#a60326', '#a10226', '#9c0227', '#980228', '#930128', '#8e0129', '#890029', '#84002a'], 'mineTint': '#ffffff', 'voiceTint': '#ff8a80', 'liveWall': false, 'wallDraw': {'ground': '', 'fade': ['#5b0113', '#380007', '#190002'], 'art': 0, 'ink': '#e08a85', 'alpha': 0.27, 'way': 'line'}})")}
            step("G light",2.6){js("look('light');look('extra',{'wall': -1, 'look': 'blood', 'theme': 'app-blood', 'accent': '#b3132b', 'mineFill': '#c2152f', 'mineInk': '#ffffff', 'theirFill': '#ffffff', 'mineWash': ['#e6443d', '#e23e3b', '#dd383a', '#d83238', '#d42c36', '#d02734', '#cb2132', '#c61b31', '#c2152f', '#be1230', '#ba1031', '#b50d32', '#b10a32', '#ad0833', '#a80534', '#a40335', '#a00036'], 'mineTint': '#ffffff', 'voiceTint': '#b3132b', 'liveWall': false, 'wallDraw': {'ground': '', 'fade': ['#feebea', '#fed4d2', '#ffb9b8'], 'art': 0, 'ink': '#a5423f', 'alpha': 0.24, 'way': 'line'}})")}
            return
        }
        if Look.part=="474b" {
            // The buttons do what they say.
            func press(_ n:String,_ x:CGFloat,_ wait:Double=1.6){step("C "+n,wait){
                let h=w.hitTest(CGPoint(x:x,y:w.safeAreaInsets.top+22),with:nil)
                if #available(iOS 17.4,*),let c=h as? UIControl {Look.notes += "PRESS \(n): \(c.accessibilityLabel ?? "-") \(c.isEnabled ? "on":"OFF")\n";c.performPrimaryAction()} else {Look.notes += "PRESS \(n): \(h.map{String(describing:type(of:$0))} ?? "nothing")\n"}
            }}
            func tell(_ n:String){step("C told "+n,0.4){self.web.evaluateJavaScript("JSON.stringify([screenName,(window.taps||[]).join(' ')])"){v,_ in Look.notes += "TOLD \(n): \(v ?? "-") chat \(self.nativeChat != nil)\n"}}}
            step("C list",2.4){js("window.taps=[];window.it461=(a,b)=>{taps.push(a+b)};post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages')")}
            press("edit",60);press("compose",372);tell("list")
            step("C open",1.6){js("window.keepSys=true;look('files')")}
            step("C hunt",1.6){chat472()?.startHunt()}
            step("C hunt rests",3){}
            press("cross",372);tell("hunt off")
            press("call",316,2);step("C call off",1.4){js("look('call',null)")}
            press("back",38,1.8);tell("back")
            for k in 1...4 {
                step("C quick open \(k)",0.18){js("look('files')")}
                step("C quick back \(k)",0.5){chat472()?.barBack()}
            }
            step("C quick end",1.6){};tell("quick")
            step("C open again",1.6){js("look('files')")}
            step("C profile",1.6){js("it211Action('profile','')")}
            press("profile back",38);tell("profile back")
            step("C profile closes",1.6){js("post({type:'profileClose'})")}
            press("back again",38,1.8);tell("back again")
            step("C done",1.4){js("{const q=specOf('messages');q.nav.left=null;q.nav.right={text:'Готово',back:false,done:true,act:'x',say:'',badge:'',off:false};post({type:'sysBars',screen:'messages',depth:0,rtl:false,tint:'#1f7fd1',nav:q.nav,tabs:null})}")}
            press("done",360);tell("done")
            step("C none",1.2){js("post({type:'sysBars',screen:'messages',depth:0,rtl:false,tint:'#1f7fd1',nav:null,tabs:null})")}
            press("nothing",38,0.5)
            step("C rtl",1.6){js("{const q=specOf('looks');post({type:'sysBars',screen:'looks',depth:1,rtl:true,tint:'#1f7fd1',nav:q.nav,tabs:null})}")}
            press("rtl back",364);tell("end")
            return
        }
        if Look.part=="493" || Look.part=="497" || Look.part=="498" {
            // What the page cannot show here: the signs and faces of the phone, a film of a drawing, and an answer to a moment in the chat.
            step("T start",2.4){js("look('dark');screenName='list';publish();look('sys','messages')")}
            func keep492(_ n:String,_ v:UIView?=nil){
                guard let v=v ?? self.cameraKeys else{return};let f=UIGraphicsImageRendererFormat();f.opaque=false;f.scale=3
                let i=UIGraphicsImageRenderer(bounds:v.bounds,format:f).image{_ in v.drawHierarchy(in:v.bounds,afterScreenUpdates:true)}
                try? i.pngData()?.write(to:FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("k492-\(n).png"))
            }
            func whole492(_ n:String){step("T shot "+n,0.3){keep492("all-"+n,self.view.window)}}
            for g in ["000","fff"] {step("T faces \(g)",1){js("(()=>{const d=document.getElementById('sys');d.innerHTML='';d.style.background='#\(g)';const x=document.createElement('div');x.style.cssText='position:absolute;left:20px;top:300px;display:grid;grid-template-columns:repeat(4,90px);z-index:9';for(const e of ['❤️','👍','🔥','😂','😍','😮','😢'])x.innerHTML+='<span style=\"width:90px;height:90px;font:60px/90px -apple-system;text-align:center\">'+e+'</span>';d.append(x)})()")};whole492("faces-\(g)")}
            step("T film of a drawing",3){js("(()=>{const o=window.rec493=[];try{const c=document.createElement('canvas');c.width=720;c.height=1280;const x=c.getContext('2d');let n=0;const go=()=>{x.fillStyle='hsl('+(n++*4)+' 70% 50%)';x.fillRect(0,0,720,1280);if(n<150)requestAnimationFrame(go)};go();const s=c.captureStream(30);const a=new AudioContext(),d=a.createMediaStreamDestination(),q=a.createOscillator();q.connect(d);q.start();s.addTrack(d.stream.getAudioTracks()[0]);const t=['video/mp4;codecs=avc1.42E01E,mp4a.40.2','video/mp4'].find(t=>MediaRecorder.isTypeSupported(t));o.push(t);const r=new MediaRecorder(s,{mimeType:t,videoBitsPerSecond:3500000});let z=0;r.ondataavailable=e=>z+=e.data.size;r.onerror=e=>o.push('error');r.onstop=()=>o.push('size '+z+' frames '+n);r.start(250);setTimeout(()=>r.stop(),1800)}catch(e){o.push(String(e))}})()")}
            step("T film told",0.4){self.web.evaluateJavaScript("(window.rec493||[]).join(',')"){v,_ in Look.notes += "FILM 493 \(v ?? "-")\n"}}
            step("T signs",0.2){for (k,u) in PageSigns.all {if let d=Data(base64Encoded:u.components(separatedBy:",")[1]) {try? d.write(to:FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("k492-sf-\(k).png"))}}}
            step("T bars",0.4){js("window.B492={\"feed\":{\"type\":\"sysBars\",\"screen\":\"hmfeed\",\"depth\":0,\"rtl\":false,\"tint\":\"#43a4eb\",\"nav\":{\"title\":\"Лента\",\"left\":null,\"right\":{\"text\":\"\",\"back\":false,\"done\":false,\"act\":\"activity\",\"say\":\"Уведомления\",\"badge\":\"1\",\"off\":false}},\"tools\":null,\"tabs\":{\"at\":3,\"items\":[{\"go\":\"contacts\",\"title\":\"Друзья\",\"badge\":\"\"},{\"go\":\"messages\",\"title\":\"Сообщения\",\"badge\":\"\"},{\"go\":\"hmcamera\",\"title\":\"Камера\",\"badge\":\"\"},{\"go\":\"hmfeed\",\"title\":\"Лента\",\"badge\":\"\"},{\"go\":\"settings\",\"title\":\"Настройки\",\"badge\":\"\"}]}},\"activity\":{\"type\":\"sysBars\",\"screen\":\"hmactivity\",\"depth\":1,\"rtl\":false,\"tint\":\"#43a4eb\",\"nav\":{\"title\":\"Уведомления\",\"left\":{\"text\":\"\",\"back\":true,\"done\":false,\"act\":\"\",\"say\":\"Назад\",\"badge\":\"\",\"off\":false},\"right\":null},\"tools\":null,\"tabs\":null},\"camera\":{\"type\":\"sysBars\",\"screen\":\"hmcamera\",\"depth\":0,\"rtl\":false,\"tint\":\"#43a4eb\",\"nav\":null,\"tools\":null,\"tabs\":{\"at\":2,\"items\":[{\"go\":\"contacts\",\"title\":\"Друзья\",\"badge\":\"\"},{\"go\":\"messages\",\"title\":\"Сообщения\",\"badge\":\"\"},{\"go\":\"hmcamera\",\"title\":\"Камера\",\"badge\":\"\"},{\"go\":\"hmfeed\",\"title\":\"Лента\",\"badge\":\"\"},{\"go\":\"settings\",\"title\":\"Настройки\",\"badge\":\"\"}]}}};window.bar6=(k,g)=>{const d=document.getElementById('sys');d.innerHTML='';d.style.background=g;post({type:'cam492',on:false});post({type:'bar491',ink:g==='#fff'?'dark':'light'});post(B492[k])}")}
            step("T bars more",0.4){js("B492.feed.nav.title='';B492.feed.nav.seg={items:['Лента','Сохранённое'],at:0,gone:false};B492.target=JSON.parse(JSON.stringify(B492.activity));B492.target.screen='hmtarget';B492.target.nav.title='Кому отправить';B492.messages=JSON.parse(JSON.stringify(B492.feed));B492.messages.screen='messages';B492.messages.tabs.at=1;B492.messages.nav={title:'Сообщения',left:{text:'Изм.',back:false,done:false,act:'edit',say:'Изм.',badge:'',off:false},right:{text:'',back:false,done:false,act:'compose',say:'Новое сообщение',badge:'',off:false}}")}
            for k in ["camera","feed","activity","target","messages"] {for g in ["000","fff"] {step("T bar \(k) \(g)",1.4){js("bar6('\(k)','#\(g)')")};whole492("bar-\(k)-\(g)")}}
            if Look.part=="498" {
                // Answers to a story, the header read from the right, the bars of the settings, more faces in the header.
                step("V name",0.3){js("for(const q of Object.values(B492)){if(q.screen==='messages'){q.nav.title='Чаты';q.nav.left=null;q.nav.right={text:'Изм.',back:false,done:false,act:'edit',say:'Изменить',badge:'',off:false};q.nav.big=true}for(const t of q.tabs?.items||[])if(t.go==='messages')t.title='Чаты'}")}
                step("V heap",0.6){js("{const heap=n=>{const k=document.createElement('canvas');k.width=84+(n-1)*62;k.height=84;const x=k.getContext('2d'),c=['#32678e','#c9566b','#5a9966'];for(let i=n-1;i>=0;i--){x.beginPath();x.arc(42+i*62,42,40,0,7);x.fillStyle='#1f8bff';x.fill();x.beginPath();x.arc(42+i*62,42,33,0,7);x.fillStyle=c[i];x.fill()}return {src:k.toDataURL('image/png'),w:k.width/3}};B492.messages.nav.more={text:'',back:false,done:false,act:'story495',say:'История',badge:'',off:false};for(const n of [1,2,3]){const q=JSON.parse(JSON.stringify(B492.messages));q.nav.heap=heap(n);B492['tales'+n]=q}const copy=(from,to,f)=>{const q=JSON.parse(JSON.stringify(B492[from]));f(q);B492[to]=q};const low=q=>{delete q.nav.big;q.nav.left=q.nav.right;q.nav.right=q.nav.more;q.nav.more=null};copy('tales2','low2',low);copy('messages','low0',low);copy('messages','done',q=>{q.nav.right.done=true;q.nav.right.text='Готово'});copy('tales2','arab',q=>{q.rtl=true;q.nav.title='الدردشات'})}")}
                step("V bars",0.6){js("const add498="+##"{"settings":{"type":"sysBars","screen":"settings","depth":0,"rtl":false,"tint":"#43a4eb","nav":{"title":"Настройки","left":null,"right":{"text":"Изм.","back":false,"done":false,"act":"editme","say":"Изменить","badge":"","off":false},"more":null},"tools":null,"tabs":{"at":4,"items":[{"go":"contacts","title":"Друзья","badge":""},{"go":"messages","title":"Сообщения","badge":""},{"go":"hmcamera","title":"Камера","badge":""},{"go":"hmfeed","title":"Лента","badge":""},{"go":"settings","title":"Настройки","badge":""}]}},"editme":{"type":"sysBars","screen":"editme","depth":1,"rtl":false,"tint":"#43a4eb","nav":{"title":"Изменить профиль","left":{"text":"Отмена","back":false,"done":false,"act":"settings","say":"Отмена","badge":"","off":false},"right":{"text":"Сохр.","back":false,"done":true,"act":"saveme","say":"Сохранить","badge":"","off":false},"more":null},"tools":null,"tabs":null}}"##+";add498.settings.tabs.items[1].title='Чаты';Object.assign(B492,add498)")}
                for k in ["messages","tales2","low2","low0","done","settings","editme","feed","arab"] {for g in ["000","fff"] {step("V bar \(k) \(g)",3.4){js("post({type:'theme',dark:\(g=="000")});bar6('\(k)','#\(g)')")};whole492("bar8-\(k)-\(g)")}}
                step("V kept",1.2){js("post({type:'theme',dark:true});{const q=B492.keptfeed=JSON.parse(JSON.stringify(B492.feed));q.nav.seg.at=1;bar6('keptfeed','#000')}")};whole492("bar8-kept-000")
                step("V away",1.4){js("B492.keptfeed.nav.seg={items:['Лента','Сохранённое'],at:0,gone:true};bar6('keptfeed','#000')")};whole492("bar8-away-000")
                step("V away light",1.4){js("post({type:'theme',dark:false});bar6('keptfeed','#fff')")};whole492("bar8-away-fff")
                step("V small first",1.6){js("post({type:'theme',dark:true});bar6('low2','#000')")};step("V grows",0.13){js("bar6('tales2','#000')")};whole492("bar8-grows");step("V large",1){};step("V shrinks",0.13){js("bar6('low2','#000')")};whole492("bar8-shrinks")
                let pic="const pic=(a,b)=>{const k=document.createElement('canvas');k.width=264;k.height=352;const x=k.getContext('2d'),g=x.createLinearGradient(0,0,0,352);g.addColorStop(0,a);g.addColorStop(1,b);x.fillStyle=g;x.fillRect(0,0,264,352);x.fillStyle='#fffb';x.beginPath();x.arc(150,120,50,0,7);x.fill();return k.toDataURL('image/jpeg',.8)};",tale="const tale=(n,a,b,big)=>({tale:1,big:!!big,quote:n+': История',quoteOwn:n!=='Кепка',quoteImage:a?pic(a,b):''});"
                step("V bare",1.2){js("{const q=B492.settings;window.was499=q.nav;q.nav={title:'',left:null,right:null};bar6('settings','#000')}")};whole492("bar8-bare")
                step("V bare back",0.14){js("B492.settings.nav=window.was499;bar6('settings','#000')")};whole492("bar8-bare-half")
                step("V bare done",1){};whole492("bar8-bare-back")
                for g in ["dark","light"] {step("V chat \(g)",3.2){js("screenName='chat';document.getElementById('sys')?.remove();post({type:'theme',dark:\(g=="dark")});look('\(g)');look('days');{\(pic)\(tale)rows.length=0;add('Как дела?',false,{});add('Где это?',true,{read:true,...tale('Кепка','#f3a177','#345')});add('О',false,tale('Маша','#8fc6f0','#dcb27a'));add('❤️',false,tale('Маша','#8fc6f0','#dcb27a',1));add('🔥',true,{read:true,...tale('Кепка','#f3a177','#345',1)});add('👍',false,tale('Маша','','',1));add('Очень красиво, поехали туда летом вместе',false,tale('Маша','#8fc6f0','#dcb27a'));publish()}")};whole492("tale-\(g)")}
                step("V answer",3){js("{\(pic)extra.answer={key:9,name:'Кепка',text:'История',image:pic('#f3a177','#345'),tale:true,post:'',postText:'',bare:false}}look('dark');screenName='chat';publish()")};whole492("tale-answer")
                step("V answer goes",0.12){self.nativeChat?.lookSend("😍")};whole492("tale-goes");step("V answer went",1.2){};whole492("tale-went")
                for g in ["dark","light"] {step("V arab \(g)",2.6){js("post({type:'theme',dark:\(g=="dark")});look('\(g)');extra.answer=null;extra.uiLanguage='ar';extra.name='Alex';extra.status='متصل الآن';publish()")};whole492("arab-\(g)")}
                step("V arab typing",1.6){js("extra.typing=true;extra.status='يكتب الآن';publish()")};whole492("arab-typing")
                step("V back",1.6){js("extra.typing=false;extra.uiLanguage='ru';extra.status='в сети';publish()")};whole492("arab-back")
                return
            }
            if Look.part=="497" {
                // Stories in the header, a photo with a voice, the photo on the whole screen, the editor in the page.
                step("U heap",0.6){js("{const k=document.createElement('canvas');k.width=156;k.height=84;const x=k.getContext('2d');for(const [i,c] of [[1,'#c9566b'],[0,'#32678e']]){x.beginPath();x.arc(42+i*62,42,40,0,7);x.fillStyle='#1f8bff';x.fill();x.beginPath();x.arc(42+i*62,42,33,0,7);x.fillStyle=c;x.fill()}B492.messages.nav.more={text:'',back:false,done:false,act:'story495',say:'История',badge:'',off:false};B492.tales=JSON.parse(JSON.stringify(B492.messages));B492.tales.nav.heap={src:k.toDataURL('image/png'),w:52};window.tale495={unroll(){window.unrolled=1}}}")}
                for (k,g) in [("tales","000"),("tales","fff"),("messages","fff"),("messages","000")] {step("U bar \(k) \(g)",1.6){js("post({type:'theme',dark:\(g=="000")});bar6('\(k)','#\(g)')")};whole492("bar7-\(k)-\(g)")}
                step("U bar again",1.2){js("bar6('tales','#000')")};step("U press heap",0.8){Finger.tap(CGPoint(x:w.bounds.midX-78,y:w.safeAreaInsets.top+22),0.08)}
                step("U told",0.4){self.web.evaluateJavaScript("String(window.unrolled||0)"){v,_ in Look.notes += "UNROLLED \(v ?? "-")\n"}}
                let row="const wav=()=>{const n=8000*3,b=new Uint8Array(44+n),d=new DataView(b.buffer),t=(o,s)=>{for(let i=0;i<s.length;i++)b[o+i]=s.charCodeAt(i)};t(0,'RIFF');d.setUint32(4,36+n,true);t(8,'WAVEfmt ');d.setUint32(16,16,true);d.setUint16(20,1,true);d.setUint16(22,1,true);d.setUint32(24,8000,true);d.setUint32(28,8000,true);d.setUint16(32,1,true);d.setUint16(34,8,true);t(36,'data');d.setUint32(40,n,true);for(let i=0;i<n;i++)b[44+i]=128+40*Math.sin(i/6);return b};const pic=(a,b,w,h)=>{const k=document.createElement('canvas');k.width=w;k.height=h;const x=k.getContext('2d'),g=x.createLinearGradient(0,0,0,h);g.addColorStop(0,a);g.addColorStop(1,b);x.fillStyle=g;x.fillRect(0,0,w,h);x.fillStyle='#fffb';x.beginPath();x.arc(w*.6,h*.4,w*.14,0,7);x.fill();return k.toDataURL('image/jpeg',.8)};const said=p=>{const j=Uint8Array.from(atob(p.slice(p.indexOf(',')+1)),c=>c.charCodeAt(0)),v=wav(),o=new Uint8Array(j.length+v.length+14);o.set(j);o.set(v,j.length);const n=v.length;o.set([n>>>24,n>>16&255,n>>8&255,n&255,0,30],j.length+n);for(let i=0;i<8;i++)o[j.length+n+6+i]='ITvoice1'.charCodeAt(i);let s='';for(let i=0;i<o.length;i+=9000)s+=String.fromCharCode.apply(null,o.subarray(i,i+9000));return 'data:image/jpeg;base64,'+btoa(s)};"
                for g in ["dark","light"] {step("U chat \(g)",3.2){js("screenName='chat';document.getElementById('sys')?.remove();post({type:'theme',dark:\(g=="dark")});look('\(g)');look('days');{\(row)rows.length=0;add('Как дела?',false,{});add('Послушай море',true,{read:true,photo:said(pic('#f3a177','#345',648,800))});add('',false,{photo:said(pic('#8fc6f0','#dcb27a',800,600))});add('Без голоса',false,{photo:pic('#5a9','#235',800,600)});publish()}")};whole492("said-\(g)")}
                step("U open",1.6){self.nativeChat?.lookSaid()};whole492("said-open");step("U later",1.2){};whole492("said-later");step("U end",1.5){};whole492("said-end")
                step("U shut",0.8){self.lookViewer("back")};whole492("said-shut")
                // The page takes the photo and gives it back; the page here only answers at once.
                step("U edit",1.6){js("{\(row)window.it495Native=(p,t,n)=>{window.asked=[p.length>9000,t,n].join('|');const d=document.createElement('div');d.id='ed';d.style.cssText='position:fixed;inset:0;background:#123;z-index:99';document.body.append(d);post({type:'edit495',on:true});setTimeout(()=>{d.remove();post({type:'edit495send',photo:said(pic('#e35bd8','#235',600,800)),text:'С подписью'})},2600)}}");self.nativeChat?.lookEdit()};whole492("edit-on")
                step("U edit back",2.6){};whole492("edit-sent");step("U edit told",0.4){self.web.evaluateJavaScript("window.asked"){v,_ in Look.notes += "EDIT \(v ?? "-")\n"}}
                step("U shield",0.8){js("screenName='list';publish();post({type:'shield496',on:true})")};step("U shielded",0.8){};whole492("shield");step("U shield off",0.8){js("post({type:'shield496',on:false})")};whole492("shield-off")
                step("U call",0.4){CallDesk.lookTones()}
                return
            }
            func shot493(_ n:String,_ mode:String){step("T chat \(n)",3.2){js("screenName='chat';document.getElementById('sys')?.remove();post({type:'theme',dark:\(mode=="dark")});look('\(mode)');look('days');{const pic=(a,b)=>{const k=document.createElement('canvas');k.width=264;k.height=422;const x=k.getContext('2d'),g=x.createLinearGradient(0,0,0,422);g.addColorStop(0,a);g.addColorStop(1,b);x.fillStyle=g;x.fillRect(0,0,264,422);x.fillStyle='#fffb';x.beginPath();x.arc(150,120,36,0,7);x.fill();x.fillStyle='#2b3a55';x.beginPath();x.moveTo(0,422);x.lineTo(0,300);x.lineTo(90,220);x.lineTo(170,310);x.lineTo(264,240);x.lineTo(264,422);x.fill();return k.toDataURL('image/jpeg',.8)};rows.length=0;add('Как дела?',false,{});add('Ого, где это?',false,{post:'Ответил(а) на вашу публикацию',postText:'',quoteImage:pic('#f3a177','#c9566b')});add('Красиво!',true,{read:true,post:'Вы ответили на публикацию',postText:'',quoteImage:pic('#8fc6f0','#4b7fc0')});add('Спасибо, приезжай в гости летом, покажу все места',true,{read:true,post:'Вы ответили на реакцию «❤️»',postText:''});add('Это старое',false,{post:'Ответил(а) на вашу публикацию',postText:''});publish()}")};whole492("post-\(n)")}
            shot493("dark","dark");shot493("light","light")
            for g in ["dark","light"] {step("T posts \(g)",3.2){js("screenName='chat';post({type:'theme',dark:\(g=="dark")});look('\(g)');look('days');{const pic=(a,b,w,h)=>{const k=document.createElement('canvas');k.width=w;k.height=h;const x=k.getContext('2d'),g=x.createLinearGradient(0,0,0,h);g.addColorStop(0,a);g.addColorStop(1,b);x.fillStyle=g;x.fillRect(0,0,w,h);x.fillStyle='#fffb';x.beginPath();x.arc(w*.6,h*.4,w*.14,0,7);x.fill();return k.toDataURL('image/jpeg',.8)};rows.length=0;const f={post:'Пересланная публикация',postFwd:1,postText:'',quoteImage:''};add('Глянь',false,{});add('Выходные за городом, было очень красиво',true,{...f,read:true,pub:'photo',pubName:'Emma',photo:pic('#f3a177','#345',648,1000)});add('',false,{...f,pub:'photo',pubName:'Кепка',pubFace:pic('#5a9','#235',90,90),photo:pic('#8fc6f0','#dcb27a',1000,640)});add('',true,{...f,read:true,pub:'film',pubName:'Daniel',photo:pic('#7a6bd8','#1d2a55',648,810)});add('',false,{...f,pub:'film',pubName:'Emma',photo:'wait:648,810,262c36'});add('',true,{...f,read:true,pub:'photo',pubName:'Emma',photo:pic('#2c7','#124',1600,900)});publish()}")};whole492("sent-\(g)")
                step("T posts up \(g)",1){self.nativeChat?.lookUp()};whole492("sentup-\(g)")}
            step("T hold post",2){self.nativeChat?.lookHoldLast()};whole492("post-hold");step("T let go",1){self.nativeChat?.lookLetGo()}
            // "Reply" in the notifications: the chat comes with the moment over the field.
            step("T away",1.2){js("screenName='list';publish()")}
            step("T answer",3){js("{const k=document.createElement('canvas');k.width=264;k.height=352;const x=k.getContext('2d');x.fillStyle='#e0876a';x.fillRect(0,0,264,352);x.fillStyle='#fffb';x.arc(150,120,60,0,7);x.fill();extra.answer={key:7,name:'Кепка',text:'Публикация',image:k.toDataURL('image/jpeg',.8),post:'Вы ответили на реакцию «❤️»',postText:'',bare:true}}look('dark');screenName='chat';publish()")};whole492("answer")
            step("T answer goes",0.25){self.nativeChat?.lookSend("Спасибо! Приезжай")};whole492("answer-goes");step("T answer went",1.2){};whole492("answer-went")
            step("T pals",1.8){js("post({type:'pals',title:'Переслать',search:'Поиск',every:'Выбрать всех',send:'Отправить',none:'Друзья не найдены',dark:true,tint:'#43a4eb',list:[{id:101,name:'Alex',nick:'alex',ini:'A',tone:'#32678e',pic:''},{id:102,name:'Daniel',nick:'daniel',ini:'D',tone:'#32678e',pic:''},{id:103,name:'Emma',nick:'emma',ini:'E',tone:'#32678e',pic:''}]})")};whole492("pals")
            step("T pals some",1){Look.press492(self.presentedViewController?.view)};whole492("pals-some");step("T pals away",1){self.presentedViewController?.dismiss(animated:false)}
            step("T lend",3){js("post({type:'shareFile',name:'InTouch.txt',data:'data:text/plain;base64,SW5Ub3VjaA=='})")};step("T lent",0.3){Look.notes += "SHARE \(String(describing:self.presentedViewController))\n"};whole492("lend")
            step("T lend away",1){self.presentedViewController?.dismiss(animated:false)}
            return
        }
        if Look.part=="492" {
            // The signs of the camera over a picture, over black and over paper; then each state by itself on nothing, for looking at closely.
            step("T start",2.4){js("""
            post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages');window.T492={"photo":{"type":"cam492","blue":"#43a4eb","on":true,"screen":"hmcamera","pale":false,"rec":false,"keys":[{"id":"flash","at":[348,72,46,46],"say":"Вспышка","tool":true,"on":false,"badge":"","ink":""},{"id":"grid","at":[348,122,46,46],"say":"Сетка","tool":true,"on":false,"badge":"","ink":""},{"id":"access","at":[348,172,46,46],"say":"Доступ к моменту: Обычный","tool":true,"on":false,"badge":"","ink":""},{"id":"file","at":[66,709,54,54],"say":"Галерея"},{"id":"retrycamera","at":[282,709,54,54],"say":"Камера"}],"wheel":{"at":[0,631,402,54],"list":[{"k":"voice","say":"Голос"},{"k":"photo","say":"Фото"},{"k":"graffiti","say":"Рисунок"},{"k":"text","say":"Текст"}],"now":1},"shutter":{"at":[162,697,78,78],"face":"photo","say":"Фото"}},"photoon":{"type":"cam492","blue":"#43a4eb","on":true,"screen":"hmcamera","pale":false,"rec":false,"keys":[{"id":"flash","at":[348,72,46,46],"say":"Вспышка","tool":true,"on":false,"badge":"","ink":""},{"id":"grid","at":[348,122,46,46],"say":"Сетка","tool":true,"on":true,"badge":"","ink":""},{"id":"access","at":[348,172,46,46],"say":"Доступ к моменту: Обычный","tool":true,"on":false,"badge":"","ink":""},{"id":"file","at":[66,709,54,54],"say":"Галерея"},{"id":"retrycamera","at":[282,709,54,54],"say":"Камера"}],"wheel":{"at":[0,631,402,54],"list":[{"k":"voice","say":"Голос"},{"k":"photo","say":"Фото"},{"k":"graffiti","say":"Рисунок"},{"k":"text","say":"Текст"}],"now":1},"shutter":{"at":[162,697,78,78],"face":"photo","say":"Фото"}},"film":{"type":"cam492","blue":"#43a4eb","on":true,"screen":"hmcamera","pale":false,"rec":true,"keys":[{"id":"flash","at":[348,72,46,46],"say":"Вспышка","tool":true,"on":false,"badge":"","ink":""},{"id":"grid","at":[348,122,46,46],"say":"Сетка","tool":true,"on":false,"badge":"","ink":""},{"id":"access","at":[348,172,46,46],"say":"Доступ к моменту: Обычный","tool":true,"on":false,"badge":"","ink":""},{"id":"file","at":[66,709,54,54],"say":"Галерея"},{"id":"retrycamera","at":[282,709,54,54],"say":"Камера"}],"wheel":{"at":[0,631,402,54],"list":[{"k":"voice","say":"Голос"},{"k":"photo","say":"Фото"},{"k":"graffiti","say":"Рисунок"},{"k":"text","say":"Текст"}],"now":1},"shutter":{"at":[162,697,78,78],"face":"photo","say":"Фото"}},"preview":{"type":"cam492","blue":"#43a4eb","on":true,"screen":"hmpreview","pale":false,"keys":[{"id":"retake","at":[14,70,44,44],"say":"Закрыть"},{"id":"keep491","at":[344,70,44,44],"say":"Сохранить"},{"id":"choose","at":[338,784,50,50],"say":"Далее","main":true}]},"voice":{"type":"cam492","blue":"#43a4eb","on":true,"screen":"hmcamera","pale":false,"rec":false,"keys":[{"id":"voiceonce","at":[348,72,46,46],"say":"Один просмотр","tool":true,"on":false,"badge":"","ink":""},{"id":"file","at":[66,709,54,54],"say":"Галерея"}],"wheel":{"at":[0,631,402,54],"list":[{"k":"voice","say":"Голос"},{"k":"photo","say":"Фото"},{"k":"graffiti","say":"Рисунок"},{"k":"text","say":"Текст"}],"now":0},"shutter":{"at":[162,697,78,78],"face":"voice","say":"Голос"}},"voicerec":{"type":"cam492","blue":"#43a4eb","on":true,"screen":"hmcamera","pale":false,"rec":true,"keys":[{"id":"voiceonce","at":[348,72,46,46],"say":"Один просмотр","tool":true,"on":false,"badge":"","ink":""},{"id":"file","at":[66,709,54,54],"say":"Галерея"}],"wheel":{"at":[0,631,402,54],"list":[{"k":"voice","say":"Голос"},{"k":"photo","say":"Фото"},{"k":"graffiti","say":"Рисунок"},{"k":"text","say":"Текст"}],"now":0},"shutter":{"at":[162,697,78,78],"face":"voice","say":"Голос"}},"graffiti":{"type":"cam492","blue":"#43a4eb","on":true,"screen":"hmcamera","pale":true,"rec":false,"keys":[{"id":"color","at":[348,72,46,46],"say":"Цвет","tool":true,"on":false,"badge":"","ink":"#1573cf"},{"id":"brush","at":[348,122,46,46],"say":"Размер","tool":true,"on":false,"badge":"","ink":""},{"id":"undo","at":[348,172,46,46],"say":"Отменить штрих","tool":true,"on":false,"badge":"","ink":""},{"id":"clear","at":[348,222,46,46],"say":"Очистить","tool":true,"on":false,"badge":"","ink":""},{"id":"access","at":[348,272,46,46],"say":"Доступ к моменту: Обычный","tool":true,"on":false,"badge":"","ink":""},{"id":"file","at":[66,709,54,54],"say":"Галерея"}],"wheel":{"at":[0,631,402,54],"list":[{"k":"voice","say":"Голос"},{"k":"photo","say":"Фото"},{"k":"graffiti","say":"Рисунок"},{"k":"text","say":"Текст"}],"now":2},"shutter":{"at":[162,697,78,78],"face":"graffiti","say":"Рисунок"}},"text":{"type":"cam492","blue":"#43a4eb","on":true,"screen":"hmcamera","pale":false,"rec":false,"keys":[{"id":"font","at":[348,72,46,46],"say":"Шрифт","tool":true,"on":false,"badge":"","ink":""},{"id":"size","at":[348,122,46,46],"say":"Размер","tool":true,"on":false,"badge":"","ink":""},{"id":"color","at":[348,172,46,46],"say":"Цвет","tool":true,"on":false,"badge":"","ink":"#ffffff"},{"id":"access","at":[348,222,46,46],"say":"Доступ к моменту: Обычный","tool":true,"on":false,"badge":"","ink":""},{"id":"file","at":[66,709,54,54],"say":"Галерея"}],"wheel":{"at":[0,631,402,54],"list":[{"k":"voice","say":"Голос"},{"k":"photo","say":"Фото"},{"k":"graffiti","say":"Рисунок"},{"k":"text","say":"Текст"}],"now":3},"shutter":{"at":[162,697,78,78],"face":"text","say":"Текст"}},"typing":{"type":"cam492","blue":"#43a4eb","on":true,"screen":"hmcamera","pale":false,"rec":false,"keys":[{"id":"font","at":[348,72,46,46],"say":"Шрифт","tool":true,"on":false,"badge":"","ink":""},{"id":"size","at":[348,122,46,46],"say":"Размер","tool":true,"on":false,"badge":"","ink":""},{"id":"color","at":[348,172,46,46],"say":"Цвет","tool":true,"on":false,"badge":"","ink":"#ffffff"},{"id":"access","at":[348,222,46,46],"say":"Доступ к моменту: Обычный","tool":true,"on":false,"badge":"","ink":""}],"wheel":null,"shutter":{"at":[162,786,78,78],"face":"text","say":"Текст"}},"pals":{"type":"pals","title":"Кому отправить","search":"Поиск","every":"Выбрать всех","send":"Отправить","none":"Друзья не найдены","dark":true,"tint":"#43a4eb","list":[{"id":101,"name":"Alex","nick":"alex","ini":"A","tone":"#32678e","pic":""},{"id":102,"name":"Daniel","nick":"daniel","ini":"D","tone":"#32678e","pic":""},{"id":103,"name":"Emma","nick":"emma","ini":"E","tone":"#32678e","pic":""}]}};
            window.rows5=[['contacts','Друзья',''],['messages','Сообщения','2'],['hmcamera','Камера',''],['hmfeed','Лента','1'],['settings','Настройки','']];window.it492=(a,b)=>{(window.told492=window.told492||[]).push(a+' '+b)};
            window.cam6=(k,ground,o)=>{const d=document.getElementById('sys');d.innerHTML='';d.style.background=ground;const v={...T492[k],...(o||{})};post({type:'sysBars',screen:v.screen,depth:0,rtl:false,tint:'#43a4eb',nav:null,tabs:v.screen==='hmcamera'?{at:2,items:rows5.map(r=>({go:r[0],title:r[1],badge:r[2]}))}:null});post({type:'bar491',ink:v.pale?'dark':'light'});post(v)};window.view6='linear-gradient(#6f8fb0,#c9a27c 45%,#3c3a34 80%,#23231f)';
            """)}
            func keep492(_ n:String,_ v:UIView?=nil){
                guard let v=v ?? self.cameraKeys else{return};let f=UIGraphicsImageRendererFormat();f.opaque=false;f.scale=3
                let i=UIGraphicsImageRenderer(bounds:v.bounds,format:f).image{_ in v.drawHierarchy(in:v.bounds,afterScreenUpdates:true)}
                try? i.pngData()?.write(to:FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("k492-\(n).png"))
            }
            func whole492(_ n:String){step("T shot "+n,0.3){keep492("all-"+n,self.view.window)}}
            for (n,k,g) in [("photo","photo","view6"),("on","photoon","view6"),("film","film","view6"),("graffiti","graffiti","'#fff'"),("text","text","'#1b2028'"),("typing","typing","'#1b2028'"),("voice","voice","'#000'"),("voicerec","voicerec","'#000'"),("preview","preview","view6")] {
                step("T "+n,1.5){js("cam6('\(k)',\(g))")};whole492(n);step("T alone "+n,0.3){keep492(n)}
            }
            step("T film again",7){js("cam6('film',view6)")};whole492("later")
            step("T back",1){js("cam6('photo',view6)")}
            step("T touch",0.5){
                func at(_ x:CGFloat,_ y:CGFloat)->String {let h=self.cameraKeys?.hitTest(CGPoint(x:x,y:y),with:nil);return h.map{"\(type(of:$0)) \($0.accessibilityLabel ?? "-")"} ?? "page"}
                Look.notes += "TOUCH tool \(at(371,95)) | wheel \(at(201,640)) | middle \(at(120,400)) | shutter \(at(201,715)) | flip \(at(330,715))\n"
                if let c=self.cameraKeys?.hitTest(CGPoint(x:371,y:95),with:nil) as? UIControl {c.sendActions(for:.touchUpInside)}
            }
            step("T told",0.4){self.web.evaluateJavaScript("(window.told492||[]).join(',')"){v,_ in Look.notes += "TOLD 492 \(v ?? "-")\n"}}
            for k in 0...30 {step("T wheel \(k)",0.08){if let (w,_)=self.cameraKeys?.still(CGFloat(k)/10) {keep492("wheel-\(k)",w)}}}
            // The header and the sections of the feed over black and over white.
            for g in ["000","fff"] {step("T faces \(g)",1){js("(()=>{const d=document.getElementById('sys');d.innerHTML='';d.style.background='#\(g)';const x=document.createElement('div');x.style.cssText='position:absolute;left:20px;top:300px;display:grid;grid-template-columns:repeat(4,90px);z-index:9';for(const e of ['❤️','👍','🔥','😂','😍','😮','😢'])x.innerHTML+='<span style=\"width:90px;height:90px;font:60px/90px -apple-system;text-align:center\">'+e+'</span>';d.append(x)})()")};whole492("faces-\(g)")}
            step("T film of a drawing",3){js("(()=>{const o=window.rec493=[];try{const c=document.createElement('canvas');c.width=720;c.height=1280;const x=c.getContext('2d');let n=0;const go=()=>{x.fillStyle='hsl('+(n++*4)+' 70% 50%)';x.fillRect(0,0,720,1280);if(n<150)requestAnimationFrame(go)};go();const s=c.captureStream(30);const a=new AudioContext(),d=a.createMediaStreamDestination(),q=a.createOscillator();q.connect(d);q.start();s.addTrack(d.stream.getAudioTracks()[0]);const t=['video/mp4;codecs=avc1.42E01E,mp4a.40.2','video/mp4'].find(t=>MediaRecorder.isTypeSupported(t));o.push(t);const r=new MediaRecorder(s,{mimeType:t,videoBitsPerSecond:3500000});let z=0;r.ondataavailable=e=>z+=e.data.size;r.onerror=e=>o.push('error');r.onstop=()=>o.push('size '+z+' frames '+n);r.start(250);setTimeout(()=>r.stop(),1800)}catch(e){o.push(String(e))}})()")}
            step("T film told",0.4){self.web.evaluateJavaScript("(window.rec493||[]).join(',')"){v,_ in Look.notes += "FILM 493 \(v ?? "-")\n"}}
            step("T signs",0.2){for (k,u) in PageSigns.all {if let d=Data(base64Encoded:u.components(separatedBy:",")[1]) {try? d.write(to:FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("k492-sf-\(k).png"))}}}
            step("T bars",0.4){js("window.B492={\"feed\":{\"type\":\"sysBars\",\"screen\":\"hmfeed\",\"depth\":0,\"rtl\":false,\"tint\":\"#43a4eb\",\"nav\":{\"title\":\"Лента\",\"left\":null,\"right\":{\"text\":\"\",\"back\":false,\"done\":false,\"act\":\"activity\",\"say\":\"Уведомления\",\"badge\":\"1\",\"off\":false}},\"tools\":null,\"tabs\":{\"at\":3,\"items\":[{\"go\":\"contacts\",\"title\":\"Друзья\",\"badge\":\"\"},{\"go\":\"messages\",\"title\":\"Сообщения\",\"badge\":\"\"},{\"go\":\"hmcamera\",\"title\":\"Камера\",\"badge\":\"\"},{\"go\":\"hmfeed\",\"title\":\"Лента\",\"badge\":\"\"},{\"go\":\"settings\",\"title\":\"Настройки\",\"badge\":\"\"}]}},\"activity\":{\"type\":\"sysBars\",\"screen\":\"hmactivity\",\"depth\":1,\"rtl\":false,\"tint\":\"#43a4eb\",\"nav\":{\"title\":\"Уведомления\",\"left\":{\"text\":\"\",\"back\":true,\"done\":false,\"act\":\"\",\"say\":\"Назад\",\"badge\":\"\",\"off\":false},\"right\":null},\"tools\":null,\"tabs\":null},\"camera\":{\"type\":\"sysBars\",\"screen\":\"hmcamera\",\"depth\":0,\"rtl\":false,\"tint\":\"#43a4eb\",\"nav\":null,\"tools\":null,\"tabs\":{\"at\":2,\"items\":[{\"go\":\"contacts\",\"title\":\"Друзья\",\"badge\":\"\"},{\"go\":\"messages\",\"title\":\"Сообщения\",\"badge\":\"\"},{\"go\":\"hmcamera\",\"title\":\"Камера\",\"badge\":\"\"},{\"go\":\"hmfeed\",\"title\":\"Лента\",\"badge\":\"\"},{\"go\":\"settings\",\"title\":\"Настройки\",\"badge\":\"\"}]}}};window.bar6=(k,g)=>{const d=document.getElementById('sys');d.innerHTML='';d.style.background=g;post({type:'cam492',on:false});post({type:'bar491',ink:g==='#fff'?'dark':'light'});post(B492[k])}")}
            for k in ["camera","feed","activity"] {for g in ["000","fff"] {step("T bar \(k) \(g)",1.4){js("bar6('\(k)','#\(g)')")};whole492("bar-\(k)-\(g)")}}
            step("T sheet",1.6){js("cam6('preview',view6);post({...T492.pals})")};whole492("sheet")
            step("T sheet some",1){Look.press492(self.presentedViewController?.view)};whole492("some")
            return
        }
        if Look.part=="491" {
            // The sections over plain black, over paper and over a picture: they are looked at at rest.
            step("R start",2.4){js("""
            post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages');
            window.rows5=[['contacts','Друзья',''],['messages','Сообщения','2'],['hmcamera','Камера',''],['hmfeed','Лента','1'],['settings','Настройки','']];
            window.cam5=(ground,ink)=>{const d=document.getElementById('sys');d.innerHTML='';d.style.background=ground;post({type:'sysBars',screen:'hmcamera',depth:0,rtl:false,tint:'#43a4eb',nav:null,tabs:{at:2,items:rows5.map(r=>({go:r[0],title:r[1],badge:r[2]}))}});post({type:'bar491',ink})};
            """)}
            step("R black",5){js("cam5('#000','light')")}
            step("R paper",5){js("cam5('#fff','dark')")}
            step("R picture",5){js("cam5('linear-gradient(#6f8fb0,#c9a27c 45%,#3c3a34 80%,#23231f)','light')")}
            step("R black again",3){js("cam5('#000','light')")}
            return
        }
        if Look.part=="490" {
            // Five sections; over the camera there is no header, and it goes and comes with the finger.
            step("Q five",2.4){js("""
            post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages');
            window.rows5=[['contacts','Друзья','1'],['messages','Сообщения','3'],['hmcamera','Камера',''],['hmfeed','Лента','2'],['settings','Настройки','']];
            window.five=v=>{const i=rows5.findIndex(r=>r[0]===v),b={text:'',back:false,done:false,say:'',badge:'',off:false};return {screen:v,depth:0,at:i,tabs:true,under:0,nav:v==='hmcamera'?null:{title:rows5[i][1],left:v==='messages'?{...b,text:'Изм.',act:'edit'}:null,right:v==='messages'?{...b,act:'compose'}:v==='hmfeed'?{...b,act:'activity',badge:'1'}:null}}};
            window.at5=(v,light)=>{const q=five(v),d=document.getElementById('sys');d.style.background=v==='hmcamera'?'linear-gradient(160deg,#c98a52,#2b4a78)':dark?'#080808':'#fff';d.style.color=dark?'#fff':'#111';[...d.children].forEach(c=>c.style.visibility=v==='hmcamera'?'hidden':'');post({type:'sysBars',screen:v,depth:0,rtl:false,tint:dark?'#43a4eb':'#1f7fd1',nav:q.nav,tabs:{at:q.at,items:rows5.map(r=>({go:r[0],title:r[1],badge:r[2]}))}});post({type:'bar491',ink:v==='hmcamera'?'light':''})};
            window.go5=(a,b)=>post({type:'sysDrag',phase:'start',p:0,way:1,from:five(a),to:five(b)});at5('messages')
            """)}
            for (n,a,b) in [("to camera","messages","hmcamera"),("to feed","hmcamera","hmfeed"),("back","hmfeed","hmcamera"),("to list","hmcamera","messages")] {
                step("Q \(n)",0.1){js("go5('\(a)','\(b)')")}
                for k in [0.15,0.35,0.5,0.7] {step("Q \(n) \(k)",0.7){js("post({type:'sysDrag',p:\(k)})")}}
                step("Q \(n) let",1.4){js("post({type:'sysDrag',phase:'end',done:true,ms:300,curve:[0.7,0.85,0.95,0.99,1]});setTimeout(()=>at5('\(b)'),320)")}
            }
            step("Q half",0.1){js("go5('messages','hmcamera')")}
            step("Q half 0.4",0.6){js("post({type:'sysDrag',p:0.4})")}
            step("Q half back",1.4){js("post({type:'sysDrag',phase:'end',done:false,ms:250,curve:[0.4,0.2,0.05,0]})")}
            step("Q light",1.6){js("post({type:'theme',dark:false});look('light');at5('messages')")}
            step("Q light camera",1.6){js("at5('hmcamera')")}
            step("Q light feed",1.6){js("at5('hmfeed')")}
            step("Q light paper",1.2){js("at5('hmcamera');document.getElementById('sys').style.background='#fff';post({type:'bar491',ink:'dark'})")}
            step("Q preview",1.6){js("post({type:'sysBars',screen:'hmpreview',depth:1,rtl:false,tint:'#1f7fd1',nav:null,tabs:null})")}
            step("Q film",2){js("""
            window.saved491=ok=>{window.kept=String(ok)};(async()=>{try{const c=document.createElement('canvas');c.width=360;c.height=640;const x=c.getContext('2d');let n=0;const t=setInterval(()=>{x.fillStyle='hsl('+(n++*9)+' 70% 50%)';x.fillRect(0,0,360,640)},33);const r=new MediaRecorder(c.captureStream(30),{mimeType:'video/mp4'}),d=[];r.ondataavailable=e=>d.push(e.data);r.start(200);await new Promise(o=>setTimeout(o,1500));await new Promise(o=>{r.onstop=o;r.stop()});clearInterval(t);const b=new Blob(d,{type:r.mimeType}),f=new FileReader;f.onload=()=>post({type:'savePhoto',data:f.result,video:true,own:true});f.readAsDataURL(b);window.kept='sent '+b.size+' '+b.type}catch(e){window.kept=String(e)}})()
            """)}
            for i in 1...3 {step("Q film told \(i)",2){self.web.evaluateJavaScript("String(window.kept)"){v,e in Look.notes += "FILM \(i) \(v ?? "-")\n"}}}
            step("Q end",0.5){}
            return
        }
        if Look.part=="490p" {
            // What the page itself may do with the camera and the microphone on this system.
            step("C ask",3){js("""
            window.cam={secure:isSecureContext,md:typeof navigator.mediaDevices,rec:typeof MediaRecorder,types:['audio/mp4','video/mp4','video/webm'].map(t=>{try{return MediaRecorder.isTypeSupported(t)}catch(e){return String(e)}}),at:location.protocol};
            (async()=>{const v=document.createElement('video');v.muted=true;v.playsInline=true;v.style.cssText='position:fixed;inset:0;width:100%;height:100%;object-fit:cover;z-index:99999;background:#000';document.body.append(v);
            try{cam.step='sound';const a0=await navigator.mediaDevices.getUserMedia({audio:true});cam.audio0=a0.getAudioTracks().length;const r0=new MediaRecorder(a0,{mimeType:'audio/mp4'}),c0=[];r0.ondataavailable=e=>c0.push(e.data);r0.start(250);await new Promise(o=>setTimeout(o,1500));await new Promise(o=>{r0.onstop=o;r0.stop()});cam.sound=new Blob(c0).size;a0.getTracks().forEach(t=>t.stop())}catch(e){cam.err0=e.name+' '+e.message}
            try{cam.step='ask';const t=performance.now(),s=await navigator.mediaDevices.getUserMedia({video:{facingMode:{ideal:'environment'},width:{ideal:1920},height:{ideal:1080}},audio:false});cam.step='video';cam.got=Math.round(performance.now()-t);v.srcObject=s;await v.play();cam.play=Math.round(performance.now()-t);cam.set=s.getVideoTracks()[0].getSettings();try{cam.cap=s.getVideoTracks()[0].getCapabilities()}catch(e){cam.cap=String(e)}
            const a=await navigator.mediaDevices.getUserMedia({audio:true});cam.audio=1;const r=new MediaRecorder(new MediaStream([...s.getVideoTracks(),...a.getAudioTracks()]),{mimeType:'video/mp4',videoBitsPerSecond:3e6}),c=[];r.ondataavailable=e=>c.push(e.data);r.start(250);await new Promise(o=>setTimeout(o,2500));const b=await new Promise(o=>{r.onstop=()=>o(new Blob(c,{type:r.mimeType}));r.stop()});cam.size=b.size;cam.mime=b.type;const u=URL.createObjectURL(b),w=document.createElement('video');w.muted=true;w.playsInline=true;w.src=u;await w.play();cam.again=[w.videoWidth,w.videoHeight,w.duration]}catch(e){cam.err=e.name+' '+e.message}})()
            """)}
            for i in 1...5 {step("C told \(i)",4){Look.notes += "ASKED \(i)\n";self.web.evaluateJavaScript("JSON.stringify(window.cam||null)"){v,e in Look.notes += "CAMERA \(i) \(v ?? "-") \(e.map{"\($0)"} ?? "")\n"}}}
            step("end",0.4){}
            return
        }
        if ["488","489"].contains(Look.part) {
            // The mark close to its words, "Chat" in the middle of "Saved", the way back from a new group.
            let mark="for(const m of rows){m.fwd='Пересланное сообщение';m.quote=''};publish()"
            for (n,mode) in [("dark","look('dark')"),("light","look('light')")] {
                step("F \(n) words",2.4){js("\(mode);rows.length=0;add('Ок',true,{read:true});add('Привет',false);add('Смотри какая погода сегодня, надо выбраться куда-нибудь вечером',false);add('Уже вышел, буду через пять минут на остановке',true,{read:true});screenName='chat';\(mark);add('Своё, не пересланное',true,{read:true});publish()")}
                step("F \(n) voices",2.4){js("look('voices');\(mark)")}
                step("F \(n) files",2.4){js("look('files');\(mark)")}
                step("F \(n) photos",2.6){js("rows.length=0;add('',false,{photo:photo(900,600)});add('Подпись к фото',true,{photo:photo(700,900),read:true});\(mark)")}
            }
            func parts(_ v:UIView)->[UISegmentedControl] {(v as? UISegmentedControl).map{[$0]} ?? v.subviews.flatMap(parts)}
            for (n,words) in [("ru","['Медиа','Файлы','Чат','Ссылки','Голосовые']"),("en","['Media','Files','Chat','Links','Voice']"),("de","['Medien','Dateien','Chat','Links','Sprache']"),("el","['Πολυμέσα','Αρχεία','Συνομιλία','Σύνδεσμοι','Φωνητικά']")] {
                step("P \(n)",2.6){js("look('saved',{words:\(words)});screenName='chat';look('dark')")}
                step("P \(n) told",0.4){for c in self.nativeChat.map({parts($0.view)}) ?? [] {let f=c.convert(c.bounds,to:nil);let w=(0..<c.numberOfSegments).map{c.widthForSegment(at:$0)};Look.notes += "PARTS \(n) \(f) widths \(w) middle \(w.count==5 ? f.minX+w[0]+w[1]+w[2]/2:0) of \(self.view.bounds.midX)\n"}}
            }
            step("G list",2){js("look('sys','settings')")}
            step("G group",2.2){js("post({type:'sysBars',screen:'group',depth:2,rtl:false,tint:'#43a4eb',nav:{title:'Новая группа',left:{text:'Назад',back:true,done:false,act:'groupback488',say:'Назад',badge:'',off:false},right:{text:'Созд.',back:false,done:true,act:'savegroup',say:'Создать',badge:'',off:false}},tools:null,tabs:null})")}
            step("end",0.4){}
            return
        }
        if Look.part=="487" {
            // Forwarded messages of every kind, the buttons over a photo.
            let mark="for(const m of rows){m.fwd='Пересланное сообщение';m.quote=''};publish()"
            for (n,mode) in [("dark","look('dark')"),("light","look('light')")] {
                step("F \(n) words",2.4){js("\(mode);rows.length=0;add('Ок',true,{read:true});add('Ок',false);add('Смотри какая погода сегодня, надо выбраться куда-нибудь вечером',false);add('Уже вышел, буду через пять минут на остановке',true,{read:true});screenName='chat';\(mark);add('Своё, не пересланное',true,{read:true});add('Ответ',false,{quote:'Me: Своё, не пересланное'});publish()")}
                step("F \(n) voices",2.4){js("look('voices');\(mark)")}
                step("F \(n) files",2.4){js("look('files');\(mark)")}
                step("F \(n) photos",2.6){js("rows.length=0;add('',false,{photo:photo(900,600)});add('Подпись к фото',true,{photo:photo(700,900),read:true});\(mark)")}
            }
            step("F grows",1.4){js("rows.length=0;add('Новое',true);publish()")};step("F grown",1.6){js("add('Прилетело',false,{fwd:'Пересланное сообщение'});publish()")};step("F mine",1.6){js("add('Улетело',true,{fwd:'Пересланное сообщение'});publish()")}
            step("F tall",2){js("add('',false,{photo:photo(200,900)});publish()")}
            step("V open",2.2){self.nativeChat?.lookOpen()}
            step("V save",2.6){self.nativeChat?.lookKey("save")};step("V back",1.8){self.nativeChat?.lookKey("back")}
            step("V page",1.4){js("screenName='profile';publish();post({type:'profileState',active:true});const q=document.createElement('img');q.id='big';q.src=photo(900,900);q.style.cssText='position:fixed;inset:0;z-index:99;width:100%;height:100%;object-fit:contain;background:#000';document.body.append(q);window.it487View=k=>{(window.said=window.said||[]).push(k);if(k==='back'){post({type:'viewer',on:false});document.getElementById('big').remove()}if(k==='save')post({type:'savePhoto',data:photo(300,300)})}")}
            step("V page keys",1.6){js("post({type:'viewer',on:true,save:true,erase:true,words:['Назад','Сохранить фото','Удалить']})")}
            step("V page save",2.4){self.lookViewer("save")};step("V page back",1.6){self.lookViewer("back")}
            step("V said",0.5){self.web.evaluateJavaScript("String(window.said)"){v,_ in Look.notes += "VIEWER \(v ?? "-")\n"}}
            return
        }
        if ["478","479","480","481","482","486"].contains(Look.part) {
            // The switch under a real finger: at rest the page's drawing is seen, during the touch the system's own.
            let css="<style>#sw input{appearance:none;-webkit-appearance:none;position:absolute;left:319px;width:63px;height:28px;margin:0;border:0;border-radius:14px;background:rgba(235,235,245,.3);transition:background .25s}#sw input:checked{background:rgb(213,110,20)}#sw input::before{content:'';position:absolute;left:2px;top:2px;width:37px;height:24px;border-radius:12px;background:#fff;transition:transform .3s cubic-bezier(.3,1.2,.4,1)}#sw input:checked::before{transform:translateX(22px)}#sw input.held{opacity:0;transition:none}#sw p{position:absolute;left:20px;margin:0;color:#888;font:17px -apple-system}#sw.lit{background:#f2f2f7!important}#sw.lit input:not(:checked){background:rgba(60,60,67,.3)}</style>"
            let page="look('sys','settings');const s=document.getElementById('sys');s.innerHTML=`\(css)<div id=sw style='position:relative;height:1500px;background:#1c1c1e'><p style='top:203px'>one</p><input type=checkbox id=a style='top:200px'><p style='top:263px'>two</p><input type=checkbox id=b checked style='top:260px'></div>`;s.style.overflowY='auto';window.it478Hold=(k,v)=>{document.getElementById(k).classList.toggle('held',v)};window.it478Set=(k,v)=>{document.getElementById(k).checked=v;window.sets=(window.sets||'')+k+v+' ';if(k=='a'&&window.flip){const r=document.getElementById('a').getBoundingClientRect();window.it472Melt=()=>{document.getElementById('sw').classList.toggle('lit');lay()};post({type:'melt',dark:document.getElementById('sw').classList.contains('lit'),at:[r.x,r.y,r.width,r.height]})}else lay()};window.lay=()=>post({type:'switches',list:['a','b'].map(k=>{const e=document.getElementById(k),r=e.getBoundingClientRect();return {k,at:[r.x,r.y,r.width,r.height],on:e.checked,c:[213,110,20],bg:document.getElementById('sw').classList.contains('lit')?[242,242,247]:[28,28,30]}})});s.addEventListener('scroll',()=>{post({type:'switches',list:[]});clearTimeout(window.lt);window.lt=setTimeout(lay,300)});setTimeout(lay,400)"
            func at(_ k:String)->CGPoint {self.lookPads.pads[k].map{self.lookPads.convert($0.center,to:nil)} ?? .zero}
            func tell(_ n:String){Look.notes += "PAD \(n) \(self.lookPads.pads.map{"\($0.key) \($0.value.frame) on \($0.value.isOn) held \($0.value.held) alpha \($0.value.alpha)"}.sorted())\n";self.web.evaluateJavaScript("JSON.stringify([window.sets,document.getElementById('sys').scrollTop,document.getElementById('a').checked,document.getElementById('b').checked])"){v,_ in Look.notes += "PAGE \(n) \(v ?? "-")\n"}}
            step("S list",2.4){js("post({type:'theme',dark:true});look('dark');screenName='list';publish();"+page)}
            if ["480","481","482"].contains(Look.part) {
                step("T rest",1){tell("rest")}
                step("T theme",2.6){js("window.flip=1");Finger.tap(at("a"),0.09)};step("T themed",0.4){tell("themed")}
                for i in 1...2 {step("T again \(i)",2.2){Finger.tap(at("a"),0.09)};step("T told \(i)",0.4){tell("again \(i)")}}
                step("T quick",0.55){Finger.tap(at("a"),0.09)};step("T quick back",2.6){Finger.tap(at("a"),0.09)};step("T quick told",0.4){tell("quick")}
                if Look.part=="482" {
                    step("H chat",3){js("document.getElementById('sys').remove();look('dark');look('voices')")};step("H days",2){js("look('days')");Look.notes += "CHAT \(self.nativeChat != nil)\n"}
                    for (n,mine) in [("mine",true),("in",false)] {
                        step("H hold \(n)",2.2){Finger.tap(self.nativeChat?.lookBubble(mine) ?? .zero,0.8)}
                        step("H seen \(n)",2){Look.notes += "MENU \(n) finger \(self.nativeChat?.lookHeld() ?? "")\n";self.nativeChat?.lookHold(mine)}
                        step("H open \(n)",0.6){Look.notes += "MENU \(n) \(self.nativeChat?.lookHeld() ?? "")\n"}
                        step("H close \(n)",1.4){Finger.tap(CGPoint(x:200,y:90),0.06)}
                        step("H closed \(n)",0.4){Look.notes += "MENU \(n) after: \(self.nativeChat?.lookHeld() ?? "")\n"}
                    }
                    step("H last",2){self.nativeChat?.lookHoldLast()};step("H last told",0.3){Look.notes += "MENU last \(self.nativeChat?.lookHeld() ?? "")\n"}
                    step("H delete",2){self.nativeChat?.lookChoice(-1)};step("H asked",0.3){Look.notes += "ASK \((self.nativeChat?.presentedViewController as? UIAlertController)?.actions.map{$0.title ?? ""} ?? [])\n"}
                    step("H ask off",1){self.nativeChat?.dismiss(animated:true)}
                    step("H light",1.4){js("look('light')")};step("H light hold",2.4){self.nativeChat?.lookHold(true)};step("H light reply",2.4){self.nativeChat?.lookChoice(0)}
                    step("H keys hold",2.4){self.nativeChat?.lookHold(false)};step("H keys told",0.3){Look.notes += "MENU keys \(self.nativeChat?.lookHeld() ?? "")\n"};step("H keys off",1.6){Finger.tap(CGPoint(x:200,y:90),0.06)}
                    step("H back",1){js("look('dark')")}
                }
                if Look.part=="481" {
                    func bar(_ n:String,_ t:String,_ left:String,_ right:String){step(n,1.4){js("post({type:'sysBars',screen:'x\(n)',depth:1,rtl:false,tint:'#43a4eb',nav:{title:'\(t)',left:\(left),right:\(right)},tabs:null})")}}
                    func key(_ t:String,_ done:Bool,_ act:String="x")->String {"{text:'\(t)',back:false,done:\(done),act:'\(act)',say:'\(t)',badge:'',off:false}"}
                    bar("B one","Сообщения",key("Изм.",false),"{text:'',back:false,done:false,act:'compose',say:'',badge:'',off:false}");bar("B two","Новая группа",key("Отмена",false),key("Созд.",true));bar("B three","Предпросмотр","{text:'',back:true,done:false,act:'b',say:'',badge:'',off:false}",key("",false,"dropwall460"))
                    step("H chat",3){js("document.getElementById('sys').remove();look('dark');look('voices')")};step("H days",2){js("look('days')");Look.notes += "CHAT \(self.nativeChat != nil)\n"}
                    step("H back",1){js("look('dark')")}
                }
                step("W chat",2){js("look('dark')")}
                step("W wall",7){js("look('wall',35)");self.nativeChat?.lookLive("first")};step("W none",1.5){js("look('wall',0)")}
                step("W again",5){js("look('wall',35)");self.nativeChat?.lookLive("again")}
                step("W end",0.5){}
                return
            }
            if Look.part=="479" {
                step("T rest",1){tell("rest")}
                step("T theme",1.6){js("window.flip=1");Finger.tap(at("a"),0.09)};step("T themed",0.4){tell("themed")}
                step("T theme dark",1.6){Finger.tap(at("a"),0.09)};step("T themed dark",0.4){tell("dark")}
                // the finger pulls the page away right after a touch
                step("T leave",0.45){Finger.tap(at("a"),0.09)};step("T left",1){js("webkit.messageHandlers.intouch.postMessage({type:'switches',list:[],go:true})");DispatchQueue.main.asyncAfter(deadline:.now()+0.1){tell("left");Look.notes += "OVER \(w.subviews.map{String(describing:type(of:$0))})\n"}}
                step("V chat",2){js("document.getElementById('sys').remove();look('dark');look('voices')")}
                let big=NativePlaySign(frame:CGRect(x:90,y:300,width:220,height:220)),small=NativePlaySign(frame:CGRect(x:40,y:340,width:44,height:44))
                step("V sign",0.8){w.addSubview(big);w.addSubview(small);for v in [big,small] {v.backgroundColor = .black;v.tint(.systemBlue)}}
                step("V play",3.6,0.15){for v in [big,small] {v.show(true,true)}}
                step("V pause",3.6,0.15){for v in [big,small] {v.show(false,true)}}
                step("V play real",0.12){for v in [big,small] {v.show(true,true)}};step("V broken off",0.8){for v in [big,small] {v.show(false,true)}}
                step("V waves",0.5){big.removeFromSuperview();small.removeFromSuperview()
                    var l:[Double]=[];for i in 0..<120 {let q=Double(i),a:Double=sin(q*1.1)*sin(q*0.37),b:Double=sin(q*2.7);l.append(i>40 && i<90 ? -24+14*a:-54+3*b)};Look.notes += "WAVES \(NativeVoiceRecorder.waves(l)) \(NativeVoiceRecorder.waves(l.map{min($0,-50)})) \(NativeVoiceRecorder.waves([]))\n"}
                step("V lean",0.6){self.nativeChat?.lookLean(0,0)};for i in 1...5 {step("V lean \(i)",0.4){self.nativeChat?.lookLean(i<4 ? 0.3:0,i<4 ? -0.3:0)}}
                step("V end",0.5){self.nativeChat?.lookLean(nil,nil)}
                return
            }
            if Look.part=="486" {
                step("S tap",2){Finger.tap(at("a"),0.09)};step("S tap slow",5,0.2){Finger.tap(at("a"),0.09)}
                step("S hold",2.6){Finger.tap(at("b"),1.2)}
                step("S drag",3){let p=at("b");Finger.draw([p,CGPoint(x:p.x+10,y:p.y),CGPoint(x:p.x+24,y:p.y),CGPoint(x:p.x+4,y:p.y),CGPoint(x:p.x+24,y:p.y)],1.6)};step("S dragged",0.5){tell("dragged")}
                step("S theme",2.4){js("window.flip=1");Finger.tap(at("a"),0.09)};step("S themed",0.5){tell("themed")}
                step("S chat",3){js("document.getElementById('sys').remove();look('dark');look('voices')")}
                step("P days",1.6){js("look('days')")};step("P hold",1.6){self.nativeChat?.lookHold(false)};step("P sheet",2.6){self.nativeChat?.lookChoice(2)}
                step("P grow",1.8){self.lookPals()?.lookGrow(true)};step("P small",1.6){self.lookPals()?.lookGrow(false)};step("P pick",1.4){self.lookPals()?.lookPick(1);self.lookPals()?.lookPick(2)};step("P sent",1.2){self.lookPals()?.lookGo()};step("P said",1.6){self.web.evaluateJavaScript("window.palsSent||''"){v,_ in Look.notes += "PALS \(v ?? "-")\n"}}
                step("P light",1.4){js("look('light')")};step("P light hold",2){self.nativeChat?.lookHold(true)};step("P light sheet",2.4){self.nativeChat?.lookChoice(2)};step("P light away",1.4){self.dismiss(animated:true)}
                step("G red",2.6){js("look('dark');look('extra',{'wall': -1, 'look': 'blood', 'theme': 'app-blood', 'accent': '#ff8a80', 'mineFill': '#ab0325', 'mineInk': '#ffffff', 'theirFill': '#542728', 'mineWash': ['#d73431', '#d22e30', '#cc282e', '#c6222c', '#c11c2b', '#bc152a', '#b60f28', '#b00926', '#ab0325', '#a60326', '#a10226', '#9c0227', '#980228', '#930128', '#8e0129', '#890029', '#84002a'], 'mineTint': '#ffffff', 'voiceTint': '#ff8a80', 'liveWall': false, 'wallDraw': {'ground': '', 'fade': ['#5b0113', '#380007', '#190002'], 'art': -1, 'ink': '', 'alpha': 1, 'way': 'line'}})")}
                step("G hold",2){self.nativeChat?.lookHold(true)};step("G let",1.2){self.nativeChat?.lookLetGo()}
                step("G drawn",2.6){js("look('dark');look('extra',{'wall': -1,'again':1, 'look': 'blood', 'theme': 'app-blood', 'accent': '#ff8a80', 'mineFill': '#ab0325', 'mineInk': '#ffffff', 'theirFill': '#542728', 'mineWash': ['#d73431', '#d22e30', '#cc282e', '#c6222c', '#c11c2b', '#bc152a', '#b60f28', '#b00926', '#ab0325', '#a60326', '#a10226', '#9c0227', '#980228', '#930128', '#8e0129', '#890029', '#84002a'], 'mineTint': '#ffffff', 'voiceTint': '#ff8a80', 'liveWall': false, 'wallDraw': {'ground': '', 'fade': ['#5b0113', '#380007', '#190002'], 'art': 0, 'ink': '#e08a85', 'alpha': 0.27, 'way': 'line'}})")}
                step("G light",2.6){js("look('light');look('extra',{'wall': -1, 'look': 'blood', 'theme': 'app-blood', 'accent': '#b3132b', 'mineFill': '#c2152f', 'mineInk': '#ffffff', 'theirFill': '#ffffff', 'mineWash': ['#e6443d', '#e23e3b', '#dd383a', '#d83238', '#d42c36', '#d02734', '#cb2132', '#c61b31', '#c2152f', '#be1230', '#ba1031', '#b50d32', '#b10a32', '#ad0833', '#a80534', '#a40335', '#a00036'], 'mineTint': '#ffffff', 'voiceTint': '#b3132b', 'liveWall': false, 'wallDraw': {'ground': '', 'fade': ['#feebea', '#fed4d2', '#ffb9b8'], 'art': 0, 'ink': '#a5423f', 'alpha': 0.24, 'way': 'line'}})")}
                return
            }
            step("S rest",1){tell("rest")}
            step("S real look",1){for s in self.lookPads.pads.values {s.alpha=1};js("for(const k of ['a','b'])it478Hold(k,true)")}
            step("S rest again",1){for s in self.lookPads.pads.values {s.alpha=SwitchPads.rest};js("for(const k of ['a','b'])it478Hold(k,false)")}
            step("S tap",2){Finger.tap(at("a"),0.09)};step("S tapped",0.5){tell("tapped")}
            step("S tap slow",6,0.2){Finger.tap(at("a"),0.09)};step("S tapped slow",0.5){tell("slow")}
            step("S hold",2.6){Finger.tap(at("b"),1.2)};step("S held",0.5){tell("held")}
            step("S drag",2.4){let p=at("b");Finger.draw([p,CGPoint(x:p.x+8,y:p.y),CGPoint(x:p.x+16,y:p.y),CGPoint(x:p.x+24,y:p.y)],0.8)};step("S dragged",0.5){tell("dragged")}
            step("S theme",2.4){js("window.flip=1");Finger.tap(at("a"),0.09)};step("S themed",0.5){tell("themed")}
            step("S theme slow",7,0.15){Finger.tap(at("a"),0.09)};step("S themed slow",0.5){tell("themed slow")}
            step("S theme light",2.5){Finger.tap(at("a"),0.09)};step("S theme dark",2.5){Finger.tap(at("a"),0.09)};step("S themed dark",0.5){tell("themed dark")}
            step("S scroll",2.4){let p=at("b");Finger.draw((0...12).map{CGPoint(x:p.x,y:p.y-CGFloat($0)*12)},0.25)};step("S scrolled",0.6){tell("scrolled")}
            step("S sound",1){Look.notes += "FINGER \(Finger.word)\n"}
            return
        }
        if Look.part=="477" {
            func bar(_ n:String,_ t:String,_ left:String,_ right:String){step(n,1.6){js("post({type:'sysBars',screen:'x\(n)',depth:1,rtl:false,tint:'#43a4eb',nav:{title:'\(t)',left:\(left),right:\(right)},tabs:null})")}}
            func key(_ t:String,_ done:Bool,_ act:String="x")->String {"{text:'\(t)',back:false,done:\(done),act:'\(act)',say:'\(t)',badge:'',off:false}"}
            let back="{text:'',back:true,done:false,act:'b',say:'',badge:'',off:false}"
            step("B list",2.4){js("post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages')")}
            bar("B one","Заблокированные пользователи",back,"null");bar("B two","Заблокированные пользователи",back,key("Изменить",false));bar("B three","Настройки",back,key("Сохранить",true));bar("B four","Заблокированные пользователи",key("Отменить",false),key("Сохранить",true));bar("B five","Обои",back,key("Готово",true,"applywall"))
            bar("B six","Заблокированные пользователи",back,"null")
            func hit()->String {let p=CGPoint(x:self.view.bounds.midX,y:20);return self.view.hitTest(p,with:nil).map{String(describing:type(of:$0))} ?? "none"}
            step("B top page",2){js("screenName='list';publish();look('sys','messages');window.it476Top=()=>{window.topped=1;document.getElementById('sys').scrollTo({top:0,behavior:'smooth'})};setTimeout(()=>document.getElementById('sys').scrollTop=500,300)")}
            step("B top page tap",2){Look.notes += "TOP page hit \(hit())\n";_=self.strip.scrollViewShouldScrollToTop(self.strip)}
            step("B top page after",1){self.web.evaluateJavaScript("JSON.stringify([window.topped,document.getElementById('sys').scrollTop])"){v,_ in Look.notes += "TOP page \(v ?? "-")\n"}}
            return
        }
        if Look.part=="476" {
            // Blurred living wallpapers, titles of one size.
            func bar(_ n:String,_ t:String,_ left:String,_ right:String){step(n,1.6){js("post({type:'sysBars',screen:'x\(n)',depth:1,rtl:false,tint:'#43a4eb',nav:{title:'\(t)',left:\(left),right:\(right)},tabs:null})")}}
            func key(_ t:String,_ done:Bool,_ act:String="x")->String {"{text:'\(t)',back:false,done:\(done),act:'\(act)',say:'\(t)',badge:'',off:false}"}
            let back="{text:'',back:true,done:false,act:'b',say:'',badge:'',off:false}"
            step("B list",2.4){js("post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages')")}
            bar("B one","Заблокированные пользователи",back,"null");bar("B two","Заблокированные пользователи",back,key("Изменить",false));bar("B three","Настройки",back,key("Сохранить",true));bar("B four","Заблокированные пользователи",key("Отменить",false),key("Сохранить",true));bar("B five","Обои",back,key("Готово",true,"applywall"))
            // Home and back: run.sh opens the app again when it reads this.
            // The strip above the header: one list answers the clock, and a tap takes the chat, then the page, to its beginning.
            func lists(_ v:UIView)->[String]{((v as? UIScrollView).map{$0.scrollsToTop && !$0.isHidden ? [String(describing:type(of:$0))]:[]} ?? [])+v.subviews.flatMap{lists($0)}}
            func hit()->String {let p=CGPoint(x:self.view.bounds.midX,y:20);return self.view.hitTest(p,with:nil).map{String(describing:type(of:$0))} ?? "none"}
            step("B top down",2){js("document.getElementById('sys')?.remove();look('dark');look('files');look('fill');look('fill');look('fill');look('fill')")}
            step("B top near",2){self.nativeChat?.lookFar();Look.notes += "TOP chat \(self.nativeChat?.lookAt() ?? -1) hit \(hit()) lists \(lists(self.view.window!))\n";_=self.strip.scrollViewShouldScrollToTop(self.strip)}
            step("B top after",2){Look.notes += "TOP chat after \(self.nativeChat?.lookAt() ?? -1)\n";self.nativeChat?.jumpToLatest()}
            step("B top page",2){js("look('sys','messages');window.it476Top=()=>{window.topped=1;document.getElementById('sys').scrollTo({top:0,behavior:'smooth'})};setTimeout(()=>document.getElementById('sys').scrollTop=500,300)")}
            step("B top page tap",2){Look.notes += "TOP page hit \(hit())\n";_=self.strip.scrollViewShouldScrollToTop(self.strip)}
            step("B top page after",1){self.web.evaluateJavaScript("JSON.stringify([window.topped,document.getElementById('sys').scrollTop])"){v,_ in Look.notes += "TOP page \(v ?? "-")\n"}}
            step("B rows",2){js("look('sys','messages')")}
            for n in 1...2 {step("B HOME \(n)",7){UIApplication.shared.perform(NSSelectorFromString("suspend"))};step("B back \(n)",2){}}
            step("B storm",9){js("wall=49;live=true;extra.wallBlur=false;look('files')")}
            step("B storm soft",12){js("extra.wallBlur=true;publish()")}
            step("B sharp again",4){js("extra.wallBlur=false;publish()")}
            step("B sea",3){js("wall=35;publish()")}
            step("B sea soft",4){js("extra.wallBlur=true;extra.wallMove=true;publish()")}
            step("B hours soft",4){js("wall=94;extra.wallHour='3-3-0';publish()")}
            step("B hours",4){js("extra.wallBlur=false;publish()")}
            return
        }
        if ["474","475"].contains(Look.part) {
            // The buttons of the header are the system's: every change slowly.
            let calm:Float=0.1
            func touch(_ n:String){step("B touch "+n,0.3){var t="";for x in [30,120,201,300,340,372] as [CGFloat] {let h=w.hitTest(CGPoint(x:x,y:w.safeAreaInsets.top+22),with:nil);t += "\(Int(x)):\(h.map{String(describing:type(of:$0))} ?? "-") "};Look.notes += n+" "+t+"\n"}}
            step("B list",2.4){js("post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages');look('roll',300);post({type:'sysUnder',v:1})")}
            touch("list")
            step("B open slow",5,calm){js("window.keepSys=true;look('files')")}
            step("B chat",1.4){};touch("chat")
            step("B hunt slow",4,calm){chat472()?.startHunt()}
            step("B hunt",1){};touch("hunt")
            step("B hunt off slow",4,calm){chat472()?.endHunt()}
            step("B menu",1.6){chat472()?.lookMenu()}
            step("B menu off",1){self.presentedViewController?.dismiss(animated:true);w.rootViewController?.dismiss(animated:false)}
            for f in [0.1,0.3,0.5,0.7,0.9] as [CGFloat] {step("B pull \(Int(f*100))",0.7){let x=w.bounds.width*f;chat472()?.view.transform=CGAffineTransform(translationX:x,y:0);chat472()?.onPanProgress?(f)}}
            step("B pull back",0.8){chat472()?.view.transform = .identity;chat472()?.onPanProgress?(0)}
            step("B profile slow",5,calm){js("it211Action('profile','')")}
            step("B profile",1){};touch("profile")
            step("B profile back slow",5,calm){js("post({type:'profileClose'})")}
            step("B chat again",1){}
            step("B close slow",5,calm){js("it211Action('back','')")}
            step("B list again",1.4){}
            step("B edit slow",4,calm){js("{const q=specOf('messages');q.nav.left={text:'Удалить',back:false,done:false,act:'dropall',say:'',badge:'',off:false};q.nav.right={text:'Готово',back:false,done:true,act:'x',say:'',badge:'',off:false};post({type:'sysBars',screen:'messages',depth:0,rtl:false,tint:'#43a4eb',nav:q.nav,tabs:null})}")}
            step("B edit",1){}
            step("B check slow",4,calm){js("{const q=specOf('wallpapers');q.nav.right={text:'',back:false,done:true,act:'applywall',say:'Готово',badge:'',off:false};post({type:'sysBars',screen:'wallpapers',depth:1,rtl:false,tint:'#43a4eb',nav:q.nav,tabs:null})}")}
            step("B check",1){};touch("check")
            step("B edit off slow",4,calm){js("look('sys','messages')")}
            for (to,way) in [("contacts",1),("messages",-1),("settings",-1)] {
                step("B turn \(to)",0.5){js("look('pull',{to:'\(to)',way:\(way)})")}
                for p in [0.25,0.5,0.75] {step("B turn \(to) \(p)",0.6){js("look('at',\(p))")}}
                step("B turn \(to) slow",4,calm){js("look('let',{done:true,ms:300});look('sys','\(to)')")}
            }
            step("B quick 1",0.25){js("look('pull',{to:'messages',way:1});look('at',0.7);look('let',{done:true,ms:380})")}
            step("B quick 2",0.12){js("look('pull',{to:'messages',way:1});look('at',0.95);look('let',{done:true,ms:0});screenName='messages';look('pull',{to:'contacts',way:1});look('at',0.2)")}
            step("B quick 3",1.4){js("look('at',0.7);look('let',{done:true,ms:300});look('sys','contacts')")}
            step("B thinks",0.5){js("look('pull',{to:'messages',way:-1});look('at',0.7)")}
            step("B thinks back",1.6){js("look('at',0.2);look('let',{done:false,ms:250})")}
            step("B home",1.4){js("look('sys','settings')")}
            step("B deeper slow",4,calm){js("look('sys','looks')")}
            step("B deeper",0.8){}
            step("B way back",0.5){js("look('pull',{to:'settings',way:1})")}
            for p in [0.2,0.5,0.8] {step("B way back \(p)",0.6){js("look('at',\(p))")}}
            step("B back slow",4,calm){js("look('let',{done:true,ms:300});look('sys','settings')")}
            step("B light",1.6){js("post({type:'theme',dark:false});look('light');look('sys','messages')")}
            step("B light open slow",5,calm){js("wall=6;look('files')")}
            step("B light chat",1){}
            step("B light close",2){js("it211Action('back','')")}
            return
        }
        if ["472","473"].contains(Look.part) {
            step("L list",2.4){js("post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages');post({type:'sysUnder',v:0})")}
            step("L rolled",1.6){js("look('roll',300);post({type:'sysUnder',v:1})")}
            step("S to settings 0",0.8){js("look('pull',{to:'settings',way:-1})")}
            step("S 30",1){js("look('at',0.3)")}
            step("S 50",1){js("look('at',0.5)")}
            step("S 70",1){js("look('at',0.7)")}
            step("S there",1.6,0.3){js("look('let',{done:true,ms:300});screenName='settings'")}
            step("S settings",1){js("look('sys','settings')")}
            step("S deep",2,0.3){js("look('sys','looks')")}
            step("S home",2){js("look('sys','messages');look('roll',300);post({type:'sysUnder',v:1})")}
            step("O open slow",4,0.12){js("window.keepSys=true;look('files')")}
            step("O chat",1.6){}
            step("O file going",1.6){js("post({type:'fileGo',key:'f3',st:'up',p:0.7,sub:'2,1 / 3 МБ'})")}
            step("O file gone",1){js("rows[3].fileSt='have';rows[3].fileSub='3 МБ';publish()")}
            for f in [0.15,0.35,0.5,0.65,0.85] as [CGFloat] {step("P pull \(Int(f*100))",0.8){let x=w.bounds.width*f;chat472()?.view.transform=CGAffineTransform(translationX:x,y:0);chat472()?.onPanProgress?(f)}}
            step("P pull back",0.8){chat472()?.view.transform = .identity;chat472()?.onPanProgress?(0)}
            step("P profile slow",4,0.12){js("it211Action('profile','')")}
            step("P profile",1.2){}
            step("P back slow",4,0.12){js("post({type:'profileClose'})")}
            step("P chat",1.2){}
            step("O close slow",4,0.12){js("it211Action('back','')")}
            step("O list",1.6){}
            step("V voices",2.2){js("look('voices')")}
            step("V strip slow",3,0.12){NativeVoicePlayer.shared.toggle(chat472()?.lookVoice() ?? "")}
            step("V strip",0.8){}
            step("V fold slow",3,0.12){NativeVoicePlayer.shared.stop()}
            step("V light",2){js("post({type:'theme',dark:false});look('light');wall=6;publish()")}
            step("V strip light",1.2){NativeVoicePlayer.shared.toggle(chat472()?.lookVoice() ?? "")}
            step("F light",1.6){NativeVoicePlayer.shared.stop();js("look('files')")}
            step("F plus",2){chat472()?.lookPlus()}
            step("F plus away",1){self.presentedViewController?.dismiss(animated:true)}
            step("F send",1.4){chat472()?.lookFile()}
            step("M list",2){js("it211Action('back','');dark=false;look('sys','settings')")}
            step("M melt slow",4,0.12){js("window.it472Melt=()=>{it472Melt=null;look('dark');post({type:'theme',dark:true});look('sys','settings')};post({type:'melt',dark:true})")}
            step("M dark",1){}
            step("Q open",3){js("const s='Привет! Это проверка файла.';post({type:'file',k:0,name:'Письмо.txt',part:btoa(unescape(encodeURIComponent(s))),end:true})")}
            step("Q away",1){self.presentedViewController?.dismiss(animated:true)}
            return
        }
        if Look.part=="new" {
            step("S list",3){js("post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages')")}
            step("S rolled",2){js("look('roll',300)")}
            step("S classes",1){var t="";func say(_ v:UIView,_ d:Int){t += String(repeating:" ",count:d)+String(describing:type(of:v))+" \(v.frame.integral)\n";if d<9 {v.subviews.forEach{say($0,d+1)}}};say(self.web,0);Look.notes += t}
            step("S first time",1.4){js("look('fresh','looks')")}
            step("S first rolled",2){js("look('roll',260)")}
            step("S back home",2){js("document.getElementById('sys').remove();look('sys','messages')")}
            step("S pull 0",1.5){js("look('pull',{to:'settings',way:-1})")}
            step("S pull 5",1.2){js("look('at',0.05)")}
            step("S pull 15",1.2){js("look('at',0.15)")}
            step("S pull 30",1.2){js("look('at',0.30)")}
            step("S pull 45",1.2){js("look('at',0.45)")}
            step("S pull 60",1.2){js("look('at',0.60)")}
            step("S pull 75",1.2){js("look('at',0.75)")}
            step("S pull 90",1.2){js("look('at',0.90)")}
            step("S pull 100",1.2){js("look('at',1.00)")}
            step("S let go",1.5){js("look('let',{done:true,ms:300});screenName='settings'")}
            step("S same bar",1.5){js("look('sys','settings')")}
            step("S pull back 0",1){js("look('pull',{to:'contacts',way:1})")}
            step("S pull back 50",1.2){js("look('at',0.5)")}
            step("S pull back 80",1.2){js("look('at',0.8)")}
            step("S given up slow",5,0.1){js("look('let',{done:false,ms:300})")}
            step("S deeper",2){js("look('sys','looks')")}
            step("S leave 0",1){js("look('pull',{to:'settings',way:1})")}
            step("S leave 30",1.2){js("look('at',0.3)")}
            step("S leave 60",1.2){js("look('at',0.6)")}
            step("S left",1.5){js("look('let',{done:true,ms:250});screenName='settings'")}
            step("S left bar",1.5){js("look('sys','settings')")}
            step("S friends slow",8,0.08){js("look('sys','contacts')")}
            step("S deep slow",8,0.08){js("look('sys','wallpapers')")}
            step("S tabs again",2){js("look('sys','contacts')")}
            step("S ask",2.5){js("post({type:'sysAsk',style:'alert',title:'Удалить чат?',body:'Сообщения исчезнут с этого телефона.',list:[{text:'Отмена',cancel:true},{text:'Удалить',red:true}]})")}
            step("S asked",1.5){self.presentedViewController?.dismiss(animated:true)}
            step("S sheet",2.5){js("post({type:'sysAsk',style:'sheet',title:'',body:'',list:[{text:'Выбрать фото'},{text:'Удалить фото',red:true},{text:'Отмена',cancel:true}]})")}
            step("S sheet away",1.5){self.presentedViewController?.dismiss(animated:true)}
            step("S light list",2.5){js("post({type:'theme',dark:false});look('light');look('sys','messages')")}
            step("S light rolled",2){js("look('roll',300)")}
            step("S light deep",2){js("look('sys','looks')")}
            step("S light deep rolled",2){js("look('roll',300)")}
            step("S own veil",2){SystemBars.ownVeil=true;js("look('sys','settings')")}
            step("S own veil rolled",2){js("look('roll',300)")}
            step("S own veil dark",2){js("post({type:'theme',dark:true});look('dark');look('sys','messages')")}
            step("S own veil dark rolled",3){js("look('roll',300)")}
            step("S chat over it slow",4,0.3){js("screenName='chat';document.getElementById('sys').style.display='none';publish()")}
            step("S chat",1){}
            return
        }
        if Look.part=="510" {
            // The new ways between the pages and the new screens of a call, slowly and in real time.
            let calm:Float=0.12
            func shot(_ n:String){step("K shot "+n,0.4){let f=UIGraphicsImageRendererFormat();f.scale=2;let i=UIGraphicsImageRenderer(bounds:w.bounds,format:f).image{_ in w.drawHierarchy(in:w.bounds,afterScreenUpdates:false)};try? i.pngData()?.write(to:FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("k492-\(n).png"))}}
            func keys(_ n:String){step("K keys "+n,0.2){func all(_ v:UIView)->[CallKey] {(v as? CallKey).map{[$0]} ?? v.subviews.flatMap(all)};let top=w.safeAreaInsets;for k in all(w) {let f=k.convert(k.bounds,to:nil);Look.notes += "KEY \(n) \(k.what) \(f.integral) of \(w.bounds.size) safe \(top.top) \(top.bottom)\n"}}}
            step("W list",2.4){js("post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages')")}
            step("W open slow",6,calm){js("window.keepSys=true;look('files')")}
            step("W chat",1.2){};shot("chat")
            step("W profile slow",6,calm){js("it211Action('profile','')")}
            step("W profile",1){};shot("profile")
            step("W profile back slow",6,calm){js("post({type:'profileClose'})")}
            step("W chat again",0.8){}
            step("W swipe away",2.6){self.nativeChat?.lookSwipe((0..<40).map{CGFloat($0*8)},500)}
            step("W list again",1){js("screenName='list';publish();look('sys','messages')")}
            step("W open real",1.4){js("look('files')")}
            step("W swipe and stay",2.6){self.nativeChat?.lookSwipe((0..<20).map{CGFloat($0*4)},0)}
            step("W close slow",6,calm){js("it211Action('back','')")}
            step("W list third",1){};shot("list")
            step("P photos",2.6){js("rows.length=0;add('',false,{photo:photo(900,600)});add('Подпись',true,{photo:photo(700,900),read:true});screenName='chat';publish()")}
            step("P open slow",5,calm){self.nativeChat?.lookPhoto510()}
            step("P open",0.8){};shot("photo")
            step("P close slow",5,calm){self.nativeChat?.presentedViewController?.dismiss(animated:true);self.presentedViewController?.dismiss(animated:true)}
            step("P chat",0.8){}
            step("P sheet slow",5,calm){js("it211Action('forward','')")}
            step("P sheet away slow",4,calm){(self.lookPals() ?? self.presentedViewController)?.dismiss(animated:true)}
            step("C chat",2){js("document.getElementById('sys').style.display='none';look('calls')")}
            step("C out slow",6,calm){js("look('call',{state:'out',status:'Вызов…'})")}
            step("C out",1){};shot("out");keys("out")
            step("C lit",1){js("it470('speaker');it470('mute')")};shot("lit")
            step("C live",1.6){js("look('call',{state:'live',secs:62})")};shot("live")
            step("C small slow",6,calm){js("it470('mini')")}
            step("C small",0.8){};shot("small")
            step("C big slow",6,calm){js("it470('open')")}
            step("C over now",1.2){js("look('call',{state:'over',status:'Звонок завершён'})")};shot("over")
            step("C over slow",4,calm){js("look('call',null)")}
            step("C face",0.6){js("window.callFace=photo(500,500)")}
            step("C in slow",6,calm){js("look('call',{state:'in',status:'Входящий звонок'})")}
            step("C in",1.2){};shot("in");keys("in")
            step("C answer slow",6,calm){js("it470('answer')")}
            step("C talk",1.4){js("look('call',{state:'live',secs:3})")};shot("talk")
            step("C photo out",1.4){js("look('call',null)")}
            step("C in long",1.6){js("look('call',{state:'in',status:'Eingehender Anruf',name:'Константин Константинопольский',words:{speaker:'Lautsprecher',mute:'Stumm',end:'Beenden',answer:'Annehmen',no:'Ablehnen',mail:'Nachricht'}})")};shot("in-long")
            step("C no",1.4){js("it470('no')")}
            step("C plain face",0.4){js("window.callFace=''")}
            step("C in letters",1.6){js("look('call',{state:'in',status:'Входящий звонок'})")};shot("in-letters")
            step("C light off",1){js("look('call',null)")}
            step("C light",1.6){js("post({type:'theme',dark:false});look('light');look('call',{state:'out',status:'Вызов…'})")};shot("out-light")
            step("C light gone",1.4){js("look('call',null)")}
            return
        }
        if Look.part=="call" {
            step("L list",2.2){js("post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages');post({type:'sysUnder',v:0})")}
            step("L light",1.6){js("post({type:'theme',dark:false});look('light');look('sys','messages')")}
            step("C chat",2.2){js("post({type:'theme',dark:true});look('dark');document.getElementById('sys').remove();look('calls')")}
            step("C out",1.8,0.3){self.lookPress(w,w.bounds.width-78)}
            step("C out real",0.8){}
            step("C live",2.4){js("look('call',{state:'live',secs:0})")}
            step("C small",1.6,0.4){self.lookPress(w,38)}
            step("C small real",1.5){}
            step("C big",1.6,0.4){js("it470('open')")}
            step("C end",1.8,0.3){js("it470('end')")}
            step("C chat again",0.8){}
            step("C in",1.8,0.3){js("look('call',{state:'in',status:'Входящий звонок'})")}
            step("C in real",1.6){}
            step("C answer",2,0.3){js("it470('answer')")}
            step("C talk",1.4){js("look('call',{state:'live',secs:62})")}
            step("C over",1.2){js("look('call',{state:'over',status:'Звонок завершён'})")}
            step("C gone",1.8,0.3){js("look('call',null)")}
            step("E engine",5){lookLine()}
            return
        }
        if Look.part=="voice" {
            var tape:NativeVoiceRecorder?
            step("B list",2.5){js("window.taps=[];window.it461=(w,i)=>taps.push(w+i);post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages')")}
            step("B rolled",1.5){js("look('roll',330)")}
            step("B press",0.6){self.lookPress(w,40);self.lookPress(w,w.bounds.width-38)}
            step("B deeper",1){js("look('sys','looks')")}
            step("B press back",0.6){self.lookPress(w,38)}
            step("B pull back",0.8){js("look('pull',{to:'settings',way:1})")}
            step("B pull half",0.8){js("look('at',0.5)")}
            step("B stays",1){js("look('let',{done:false,ms:200})")}
            step("B press again",0.6){self.lookPress(w,38)}
            step("B leaves",1){js("look('pull',{to:'settings',way:1});look('at',0.6);look('let',{done:true,ms:200});screenName='settings'")}
            step("B settings",1){js("look('sys','settings');look('roll',330)")}
            step("B press right",0.6){self.lookPress(w,w.bounds.width-50)}
            step("B turn",0.8){js("look('two');look('pull',{to:'messages',way:1})")}
            step("B turn 30",0.9){js("look('at',0.3)")}
            step("B turn 50",1.1){js("look('at',0.5)")}
            step("B turn let go",3,0.25){js("look('let',{done:true,ms:300});look('one');screenName='messages'")}
            step("B turned",1.2){js("look('sys','messages');look('roll',330)")}
            step("B press turned",0.6){self.lookPress(w,40);self.lookPress(w,w.bounds.width-38)}
            step("B taps",0.5){self.web.evaluateJavaScript("taps.join(' ')"){v,_ in Look.notes += "TAPS \(v ?? "none")\n"}}
            step("C chat over the list",2){js("look('voices')")}
            step("C pull",2.6){self.nativeChat?.lookSwipe((0..<60).map{CGFloat(min(200,$0*8))},0)}
            step("C list",1.2){js("look('sys','messages');look('roll',330)")}
            step("C light list",2){js("post({type:'theme',dark:false});look('light');look('sys','messages');look('roll',330)")}
            step("C dark",1.5){js("post({type:'theme',dark:true});look('dark');look('sys','messages');look('roll',330)")}
            step("V chat",2.2){js("document.getElementById('sys').remove();look('dark');look('voices')")}
            step("V water mine",6,0.18){js("it211Action('delete',2)")}
            step("V water text",6,0.18){js("it211Action('delete',0)")}
            step("V voices",1.6){js("look('voices')")}
            step("V water",1.6){js("it211Action('delete',4)")}
            step("V light",2){js("look('light');look('voices')")}
            step("V water light",6,0.18){js("it211Action('delete',2)")}
            step("V long",1.6){js("look('dark');look('fill');look('fill');look('fill')")}
            step("V far up",1.2){self.nativeChat?.lookFar();self.nativeChat?.lookReply()}
            step("V far slow",5,0.18){self.nativeChat?.lookSend("Отвечаю на то, что было давно")}
            step("V far up again",1){self.nativeChat?.lookFar();self.nativeChat?.lookReply()}
            step("V far real",1.6){self.nativeChat?.lookSend("И ещё раз")}
            step("V real",1.6){NativeVoiceRecorder.pretend=false;Look.notes += "MIC \(AVAudioSession.sharedInstance().recordPermission.rawValue)\n";let r=NativeVoiceRecorder();Look.notes += "START \(r.start())\n";tape=r;for i in 1...20 {DispatchQueue.main.asyncAfter(deadline:.now()+Double(i)*0.05){_=r.level()}}}
            step("V real end",1){let v=tape?.finish(true);Look.notes += "TAPE \(v.map{"\($0.0.count) bytes \($0.1) s \($0.2) \($0.0.prefix(12).map{String(format:"%02x",$0)}.joined())"} ?? "none")\n";if let d=v?.0 {let k=NativeVoices.keep("data:audio/mp4;base64,"+d.base64EncodedString()),p=NativeVoices.file(k).flatMap{try? AVAudioPlayer(contentsOf:$0)};Look.notes += "PLAYS \(p?.duration ?? -1)\n"}}
            return
        }
        if Look.part=="insta" {
            Look.handOverScrolling()
            step("I days",2){js("look('dark');look('wall',1);look('days')")}
            step("I typing",1.5){js("look('typing',true)")}
            step("I typing off",1){js("look('typing',false)")}
            step("I letter",1.5){chat.lookType("П")}
            step("I words",1.5){chat.lookType("Привет, это длинное сообщение, которое займёт больше одной строки")}
            step("I sent slow",3.5,0.2){chat.lookSend("Привет, как дела?")}
            step("I fling up",2.2){chat.lookFling(-5200)}
            step("I fling down",2.2){chat.lookFling(5200)}
            step("I drag",2){chat.lookFling(-1500)}
            step("I light",2){js("look('light')")}
            step("I light fling",2){chat.lookFling(-4000)}
            step("I green",2){js("look('wall',12)")}
            step("I blue",20){js("look('wall',11)")}
            return
        }
        if Look.part=="stamp" {
            step("T dark",3){js("look('dark');look('fill');look('photos')")}
            step("T dark up",2){chat.lookUp()}
            step("T own",1.5){chat.lookPick("")}
            step("T own sent",3){chat.lookSend("")}
            step("T light",3){js("look('light');look('wall',12)")}
            step("T end",2){}
            return
        }
        if Look.part=="live" {
            step("L file",2){js("file456()")}
            step("L file said",1){self.web.evaluateJavaScript("said456.join('\\n')"){v,e in Look.notes += "FILE "+((v as? String) ?? "\(String(describing:e))")+"\n"}}
            step("L ready",2){js("post({type:'wallReady',wall:1,dark:true,draw:{ground:'#203040',art:5,ink:'#ffffff',alpha:1,way:'line',lang:'de'}})")}
            step("L words",5){js("look('dark');look('days');look('extra',{wall:1,wallDraw:{ground:'#203040',art:5,ink:'#ffffff',alpha:1,way:'line',lang:'de'}})")}
            step("L words off",2){js("look('extra',{wallDraw:{ground:'#203040',art:5,ink:'#ffffff',alpha:1,way:'line'}})")}
            step("L no words",1){js("delete extra.wall;delete extra.wallDraw")}
            step("L dark bottom",4){js("look('dark');look('fill');look('wall',35)")}
            step("L dark up",4){self.nativeChat?.lookUp()}
            step("L dark down",4){self.nativeChat?.lookFling(5200)}
            step("L typing",3){self.nativeChat?.lookType("Привет")}
            step("L sent",3){self.nativeChat?.lookSend("Привет")}
            step("L plus slow",5,0.2){self.nativeChat?.lookPlus()}
            step("L plus",2){}
            step("L plus off slow",3,0.2){self.nativeChat?.dismiss(animated:true)}
            step("L pattern bottom",3){js("look('wall',1)")}
            step("L pattern up",3){self.nativeChat?.lookUp()}
            step("L light bottom",4){js("look('light');look('wall',12)");self.nativeChat?.lookFling(5200)}
            step("L light plus",3){self.nativeChat?.lookPlus()}
            step("L light plus off",1.5){self.nativeChat?.dismiss(animated:true)}
            step("L light up",4){self.nativeChat?.lookUp()}
            step("L bridge",6){js("look('dark');look('wall',61)");self.nativeChat?.lookFling(5200)}
            step("L end",2){}
            return
        }
        if Look.part=="bare" {
            Look.handOverScrolling()
            step("B dark",2.5){js("look('dark');look('wall',1);look('days')")}
            step("B photos",3){js("look('fill');look('photos')")}
            step("B days",2){js("look('days')")}
            step("B dark up",2.5){chat.lookFling(-900)}
            step("B dark drawing",2.5){js("look('wall',77)")}
            step("B dark photo",2.5){js("look('wall',79)")}
            step("B typing",2){js("look('typing',true)")}
            step("B typing off",1.5){js("look('typing',false)")}
            step("B light",2.5){js("look('light');look('wall',1)")}
            step("B light up",2.5){chat.lookFling(-700)}
            step("B yellow",2.5){js("look('wall',12)")}
            step("B blue",2.5){js("look('wall',11)")}
            step("B blue down",2.5){chat.lookFling(5200)}
            step("B search",3){chat.startHunt()}
            step("B search off",2){chat.endHunt()}
            step("B menu",3){chat.lookMenu()}
            step("B end",3){}
            return
        }
        if Look.part=="files" {step("F",2){};step("F end",1){};return}
        if Look.part=="status" {
            step("S still",2){js("look('light');look('days')")}
            step("S typing slow",4,slow){js("look('typing',true)")}
            step("S typing",2){}
            step("S over slow",4,slow){js("look('typing',false)")}
            step("S dark",2){js("look('dark')")}
            step("S on",1.5){js("look('typing',true)")}
            step("S off",1.5){js("look('typing',false)")}
            step("S quick",0.15){js("look('typing',true)")}
            step("S quick back",2){js("look('typing',false)")}
            step("S end",1){}
            return
        }
        if Look.part=="walls" {
            step("W light line",3){js("look('light');look('days');look('draw',{wall:64,ground:'',art:0,ink:'#582003',alpha:0.17,way:'line'})")}
            step("W light deep",2){js("look('draw',{wall:64,ground:'',art:0,ink:'#000000',alpha:0.29,way:'deep'})")}
            step("W light plain",2){js("look('draw',{wall:64,ground:'',art:-1,ink:'#000000',alpha:0.29,way:'deep'})")}
            step("W white",2){js("look('draw',{wall:1,ground:'#ffffff',art:0,ink:'#000000',alpha:0.27,way:'line'})")}
            step("W dark cut",2){js("look('dark');look('draw',{wall:64,ground:'',art:0,ink:'',alpha:1,way:'cut'})")}
            step("W dark plain",2){js("look('draw',{wall:64,ground:'',art:-1,ink:'',alpha:1,way:'cut'})")}
            step("W grey",2){js("look('draw',{wall:89,ground:'#0e0e0e',art:0,ink:'#ffffff',alpha:0.212,way:'line'})")}
            step("W same again",2){js("look('draw',{wall:64,ground:'',art:0,ink:'',alpha:1,way:'cut'})")}
            step("W old",2){js("look('light');look('draw',null);look('wall',12)")}
            step("W switches light",3){js("look('switches',0)")}
            step("W switches dark",3){js("look('switches',1)")}
            step("W end",1){}
            return
        }
        if Look.part=="plus" {
            step("Q days",3){js("look('dark');look('wall',1);look('days')")}
            step("Q plus",3){chat.lookPlus()}
            step("Q off",1.5){chat.dismiss(animated:true)}
            step("Q light",2){js("look('light')")}
            step("Q light plus",3){chat.lookPlus()}
            step("Q end",1){chat.dismiss(animated:false)}
            return
        }
        if Look.part=="looks" {
            Look.handOverScrolling()
            step("L days",3){js("look('dark');look('wall',1);look('days')")}
            step("L plus",3){chat.lookPlus()}
            step("L plus off",1.5){chat.dismiss(animated:true)}
            step("L sent slow",3.5,0.2){chat.lookSend("С полётом")}
            step("L reply bar",2){chat.lookReply()}
            step("L reply off",1){chat.lookReplyOff()}
            step("L theme",2){js("look('extra',{theme:'berry',mineFill:'#8a28e6'})")}
            step("L fling",2){chat.lookFling(-3000)}
            step("L back",2){chat.lookFling(5200)}
            step("L still",2){js("look('extra',{sway:false,bounce:false})")}
            step("L still fling",2.5){chat.lookFling(-3000)}
            step("L still back",2.5){chat.lookFling(5200)}
            step("L still older",3){chat.startHunt()}
            step("L still older off",2){chat.endHunt()}
            step("L side",1){js("look('extra',{motion:false})")}
            step("L side mine slow",3.5,0.2){chat.lookSend("Выезжает сбоку, и это сообщение длиннее одной строки")}
            step("L side theirs slow",3.5,0.2){js("look('in')")}
            step("L side real",1.5){chat.lookSend("Ок")}
            step("L side real in",1.5){js("look('in')")}
            step("L side photo",1.5){chat.lookPick("")}
            step("L side photo slow",3.5,0.2){chat.lookSend("")}
            step("L light",2){js("look('light')")}
            step("L light plus",3){chat.lookPlus()}
            step("L end",1){chat.dismiss(animated:false)}
            return
        }
        if Look.part=="pill" {
            Look.handOverScrolling()
            step("S wait",2){}
            step("S days",3){js("look('dark');look('wall',1);look('days')")}
            step("S search",5){chat.startHunt()}
            step("S words",3){chat.lookHunt("погода")}
            step("S far slow",8,0.12){chat.lookHunt("старое")}
            step("S far there",2){}
            step("S near slow",8,0.12){chat.lookHunt("согласен")}
            step("S search off",2){chat.endHunt()}
            step("S far again",3){chat.startHunt();chat.lookHunt("старое")}
            step("S off",2){chat.endHunt()}
            step("S jump slow",8,0.12){chat.jumpToLatest()}
            step("S jump there",2){}
            step("S light",4){js("look('light');look('wall',12)")}
            step("S light search",5){chat.startHunt()}
            step("S light words",4){chat.lookHunt("погода")}
            step("S light far slow",8,0.12){chat.lookHunt("старое")}
            step("S light off",2){chat.endHunt()}
            step("S light jump slow",8,0.12){chat.jumpToLatest()}
            step("S menu",3){chat.lookMenu()}
            step("S end",2){}
            return
        }
        if Look.part=="photos" {
            step("P fill",1.5){js("look('fill')")}
            step("P waits",6){js("look('waits')")}
            step("P own chosen",1.5){chat.lookPick("")}
            step("P own sent slow",4,0.2){chat.lookSend("")}
            step("P words chosen",1.5){chat.lookPick("С подписью")}
            step("P words sent slow",4,0.2){chat.lookSend("С подписью")}
            step("P read",1.5){js("look('in')")}
            step("P up",2){chat.lookUp()}
            step("P light",12){js("look('light');look('wall',12)")}
            return
        }
        if Look.part=="glass" {
            step("G fill",2){js("look('face');look('fill')")}
            step("G green",3){js("look('light');look('wall',12)")}
            step("G green up",3){chat.lookUp()}
            step("G blue",3){js("look('wall',11)")}
            step("G words",2){chat.lookType("Привет")}
            step("G lines",2){chat.lookType("Привет\nвторая строка\nтретья")}
            step("G empty",2){chat.lookType("")}
            step("G white",3){js("look('wall',1)")}
            step("G dark",3){js("look('dark');look('wall',77)")}
            step("G green again",20){js("look('light');look('wall',12)")}
            return
        }
        // the bar of a list with the keyboard: the first time on the built-in curve, then on the learned one
        let field=UITextField(frame:CGRect(x:0,y:60,width:10,height:10));field.alpha=0.02
        step("28 bar",1.5){js("look('bar')");self.view.addSubview(field)}
        for (name,slowly) in [("a",Float(1)),("b",1),("c slow",0.2)] {
            step("29 bar up "+name,slowly<1 ? 4:1.6,slowly){field.becomeFirstResponder()}
            step("30 bar down "+name,slowly<1 ? 4:1.6,slowly){field.resignFirstResponder()}
        }
        step("31 bar report",1){js("look('barReport')")}
        if Look.part=="bar" {step("END",6){};return}
        step("1 focus",2.5){chat.lookFocus()}
        step("2 first ever",5,slow){chat.lookSend("Привет")}
        step("3 reply in",4,slow){js("look('in')")}
        step("4 second",5,slow){chat.lookSend("Как дела, что делаешь сегодня вечером после работы?")}
        step("5 fill",2){js("look('fill')")}
        step("6 long chat",5,slow){chat.lookSend("Ок")}
        step("7 two quick a",1.2,slow){chat.lookSend("Раз")}
        step("7 two quick b",5,slow){chat.lookSend("Два")}
        step("8 real speed",1){chat.lookSend("Быстро")}
        step("8 real speed 2",1.5){chat.lookSend("Ещё раз быстро")}
        step("9 typing",2){js("look('typing',true)")}
        step("9 typing off",1){js("look('typing',false)")}
        step("10 photos",3){js("look('photos')")}
        step("10 tall one open",2.5){chat.lookOpen()}
        step("10 closed",1){chat.dismiss(animated:false)}
        step("10 chosen",2){chat.lookChoose()}
        step("10 number",0.8){chat.lookUp()}
        step("10 number 1",1){js("look('in')")}
        step("10 number 2",2){js("look('in')")}
        step("11 profile slow",5,slow){self.nativeAction("profile","")}
        step("12 back slow",5,slow){self.closeProfile()}
        step("13 profile real",1.5){self.nativeAction("profile","")}
        step("14 back real",1.5){self.closeProfile()}
        step("15 live wall on",5){js("look('wall',62)")}
        step("15 send over it",2){chat.lookSend("Вода")}
        step("16 profile over it",3){self.nativeAction("profile","")}
        step("16 back",3){self.closeProfile()}
        step("17 live off",2){js("look('live',false)")}
        step("17 live on",3){js("look('live',true)")}
        step("18 heic",2){js("look('wall',77)")}
        step("19 jpg",2){js("look('wall',79)")}
        step("20 heic shared",2){js("look('wall',78)")}
        step("21 light",2){js("look('wall',1);look('light')")}
        step("22 quotes dark",1.6){js("look('quotes',{dark:true,green:false})")}
        step("23 quotes dark green",1.6){js("look('quotes',{dark:true,green:true})")}
        step("24 quotes green",1.6){js("look('quotes',{dark:false,green:true})")}
        step("25 quotes light",1.6){js("look('quotes',{dark:false,green:false})")}
        step("21 light keys",3){chat.lookFocus()}
        step("22 list",2){js("look('list')")}
        step("23 open old way",3){js("look('open','late')")}
        step("24 list",2){js("look('list')")}
        step("25 open",3){js("look('open')")}
        step("26 list",2){js("look('list')")}
        step("27 open again",3){js("look('open')")}
        step("END",6){}
    }
}
// Two ends of a line inside one app: they find each other and sound goes through.
private var lookLines:[CallLine]=[]
private func lookLine(){
    let a=CallLine(),b=CallLine(),t0=CACurrentMediaTime();lookLines=[a,b]
    func say(_ t:String){Look.notes += String(format:"LINE %.2f ",CACurrentMediaTime()-t0)+t+"\n"}
    say("there \(CallLine.there)")
    a.event={v in if let i=v["ice"] {b.ask(["op":"ice","c":i]){_,e in if let e=e {say("ice b "+e)}}};if let s=v["state"] {say("a \(s)")}}
    b.event={v in if let i=v["ice"] {a.ask(["op":"ice","c":i]){_,e in if let e=e {say("ice a "+e)}}};if let s=v["state"] {say("b \(s)")}}
    a.ask(["op":"mic"]){_,e in say("mic "+(e ?? "ok"))
        a.ask(["op":"new"]){_,e in say("new "+(e ?? "ok"));b.ask(["op":"new"]){_,_ in
            a.ask(["op":"offer"]){o,e in let o=o as? String ?? "";say("offer \(o.count) "+(e ?? "ok"));a.ask(["op":"local","kind":"offer","sdp":o]){_,e in say("local "+(e ?? "ok"))
                b.ask(["op":"remote","kind":"offer","sdp":o]){_,e in say("remote "+(e ?? "ok"));b.ask(["op":"answer"]){n,e in let n=n as? String ?? "";b.ask(["op":"local","kind":"answer","sdp":n]){_,_ in a.ask(["op":"remote","kind":"answer","sdp":n]){_,e in say("answered "+(e ?? "ok"))}}}}
            }}
        }}
    }
    for i in 1...4 {DispatchQueue.main.asyncAfter(deadline:.now()+Double(i)*2){
        let s=AVAudioSession.sharedInstance();say("session \(s.category.rawValue) \(s.mode.rawValue) out \(s.currentRoute.outputs.map{$0.portType.rawValue})")
        a.lookStats{say("a \($0)")};b.lookStats{say("b \($0)")}
    }}
}
#if canImport(WebRTC)
extension CallLine {
    fileprivate func lookStats(_ done:@escaping(String)->Void){
        guard let p=lookPeer else{done("no line");return}
        p.statistics{r in var t="";for (_,s) in r.statistics where ["inbound-rtp","outbound-rtp","media-source"].contains(s.type) {t+=s.type+" "+["packetsReceived","packetsSent","audioLevel","totalAudioEnergy"].compactMap{k in s.values[k].map{"\(k)=\($0)"}}.joined(separator:" ")+"; "};DispatchQueue.main.async{done(t)}}
    }
}
#endif
extension NativeChatController {
    // A finger that is not there: the swipe back runs through its own code, and the place of the chat is written down in every frame.
    fileprivate func lookPhoto510(){for case let cell as NativeBubbleCell in table.visibleCells {if let image=cell.imageBox.image {
        let v=NativeMediaViewer(image:image,source:cell.imageBox,sourceRect:cell.imageBox.convert(cell.imageBox.bounds,to:nil),closeLabel:"x",saveLabel:"y");v.modalPresentationStyle = .overFullScreen;present(v,animated:false);return}}}
    fileprivate func lookSwipe(_ way:[CGFloat],_ speed:CGFloat){
        let pan=LookPan(target:nil,action:nil),t0=CACurrentMediaTime();var said="swipe \(speed):",at=0
        let hold=view!
        LookClock.run(1.3){_ in
            if at<way.count {pan.now=at==0 ? .began:.changed;pan.x=way[at];self.panBack(pan)} else if at==way.count {pan.now = .ended;pan.v=speed;self.panBack(pan);said+=" |"}
            at+=1
            said+=String(format:" %.0f@%.0f",hold.layer.presentation()?.affineTransform().tx ?? -1,(CACurrentMediaTime()-t0)*1000)
        } end:{Look.notes+=said+(hold.window==nil ? " gone":" stays")+"\n"}
    }
    fileprivate func lookVoice()->String {rows.first{!$0.voice.isEmpty && !$0.voice.hasPrefix("wait:")}?.voice ?? ""}
    fileprivate func lookFile(){sendFile("Новый файл.pdf","application/pdf",Data(count:1500000))}
    fileprivate func lookPlus(){chooseAttachment()}
    fileprivate func lookReply(){if let p=table.indexPathsForVisibleRows?.last {reply(rows[p.row])}}
    fileprivate func lookReplyOff(){cancelReply()}
    fileprivate func lookMenu(){if #available(iOS 17.4,*) {dots.performPrimaryAction()}}
    fileprivate func lookHunt(_ t:String){huntInput.text=t;huntTyped()}
    fileprivate func lookStep(_ n:Int){if n>0 {huntOlder()} else {huntNewer()}}
    fileprivate func lookFocus(){input.becomeFirstResponder()}
    fileprivate func lookPick(_ words:String){
        let f=UIGraphicsImageRendererFormat();f.scale=1
        let img=UIGraphicsImageRenderer(size:CGSize(width:1600,height:words.isEmpty ? 1100:2000),format:f).image{c in
            UIColor(red:0.16,green:0.55,blue:0.5,alpha:1).setFill();c.fill(CGRect(x:0,y:0,width:1600,height:2000));UIColor.white.setFill();c.cgContext.fillEllipse(in:CGRect(x:500,y:300,width:500,height:500))}
        input.text=words;imagePickerController(UIImagePickerController(),didFinishPickingMediaWithInfo:[.originalImage:img])
    }
    fileprivate func lookType(_ t:String){input.text=t;textViewDidChange(input)}
    fileprivate func lookVoice(_ row:Int){(table.cellForRow(at:IndexPath(row:row,section:0)) as? NativeBubbleCell)?.voice.tap(CGPoint(x:30,y:30))}
    fileprivate func lookMic(_ x:CGFloat){
        if x==0 {startVoice(locked:false)} else if x==1 {endVoice(send:true)} else if x==2 {lockVoice()} else if x < -105 {endVoice(send:false)} else {sendButton.transform=CGAffineTransform(translationX:x,y:0);recBar?.slide(x)}
    }
    fileprivate func lookSend(_ t:String){input.text=t;refreshSend();sendText()}
    fileprivate func lookFling(_ speed:CGFloat){
        var v=speed,last=CACurrentMediaTime();Look.hand=true;input.resignFirstResponder()
        Timer.scheduledTimer(withTimeInterval:1/60,repeats:true){t in
            let now=CACurrentMediaTime(),dt=CGFloat(now-last);last=now
            let y=self.table.contentOffset.y+v*dt,end=self.bottomOffset()
            self.table.contentOffset.y=min(end,max(0,y));v*=pow(0.13,dt)
            if abs(v)<120 || y>=end || y<=0 {t.invalidate();Look.hand=false}
        }
    }
    fileprivate func lookAt()->Int {Int(table.contentOffset.y+table.contentInset.top)}
    fileprivate func lookFar(){bottomPinned=false;table.setContentOffset(CGPoint(x:0,y:max(0,table.contentOffset.y-2600)),animated:false);table.layoutIfNeeded()}
    fileprivate func lookUp(){attachmentBar.isHidden=true;attachmentHeight.constant=0;attachmentThumbnail.image=nil;view.layoutIfNeeded();bottomPinned=false;table.setContentOffset(CGPoint(x:0,y:table.contentOffset.y-420),animated:false)}
    fileprivate func lookKey(_ k:String){guard let w=view.window else{return};Finger.tap(CGPoint(x:k=="back" ? 38:w.bounds.width-38,y:w.safeAreaInsets.top+22),0.09)}
    fileprivate func lookOpen(){
        for case let cell as NativeBubbleCell in table.visibleCells {if let image=cell.imageBox.image,image.size.height>image.size.width*3 {
            let viewer=NativeMediaViewer(image:image,source:cell.imageBox,sourceRect:cell.imageBox.convert(cell.imageBox.bounds,to:nil),closeLabel:"x",saveLabel:"y")
            viewer.modalPresentationStyle = .overFullScreen;present(viewer,animated:false);return}}
    }
    fileprivate func lookSaid(){for case let cell as NativeBubbleCell in table.visibleCells.reversed() {if let p=table.indexPath(for:cell),NativePhotoCache.secs(rows[p.row].photo)>0,let r=Optional(cell.imageBox.convert(cell.imageBox.bounds,to:nil)) {Look.notes += "SAID \(NativePhotoCache.secs(rows[p.row].photo)) \(NativePhotoCache.voice(rows[p.row].photo)?.0.count ?? 0)\n";Finger.tap(CGPoint(x:r.midX,y:r.midY),0.08);return}}}
    fileprivate func lookEdit(){
        let i=UIGraphicsImageRenderer(size:CGSize(width:900,height:1200)).image{c in UIColor.systemTeal.setFill();c.fill(CGRect(x:0,y:0,width:900,height:1200));UIColor.white.setFill();c.fill(CGRect(x:300,y:300,width:300,height:300))}
        input.text="Привет";imagePickerController(UIImagePickerController(),didFinishPickingMediaWithInfo:[.originalImage:i])
    }
    fileprivate func lookChoose(){
        for r in rows.reversed() where !r.photo.isEmpty {if let image=NativePhotoCache.image(r.photo),image.size.height>image.size.width*2 {attachmentThumbnail.image=image;attachmentBar.isHidden=false;attachmentHeight.constant=70;view.setNeedsLayout();return}}
    }
}

extension CallDesk {static func lookTones(){for k in ["out","ring","link","live","end","busy","in"] {Look.notes += "TONE \(k) \(files[k].flatMap{Bundle.main.url(forResource:$0.0,withExtension:"mp3")}.flatMap{try? AVAudioPlayer(contentsOf:$0)}?.duration ?? -1)\n"}}}
extension LiveWallpaperView {
    // Every drawing program is put together and draws one small picture with a made-up scene.
    static func lookAll(_ w:UIWindow)->String {
        guard let device=device,let picture=nativeWallpaper("dark-35-1").flatMap({UIImage(contentsOfFile:$0.path)?.cgImage}) else{return "no Metal\n"}
        var said="device \(device.name)\n";let sheet=UIView(frame:w.bounds);sheet.tag=4040;sheet.backgroundColor = .black;w.addSubview(sheet)
        for (i,n) in (Array(31...63)+Array(82...88)).enumerated() {
            guard let url=program(n),let text=try? String(contentsOf:url,encoding:.utf8) else{said+="\(n) no file\n";continue}
            do {_=try device.makeLibrary(source:text,options:nil)} catch {said+="\(n) FAILED \(error.localizedDescription.prefix(700))\n";continue}
            guard let kit=prepare(n,"",picture,nil),let order=queue?.makeCommandBuffer() else{said+="\(n) no kit\n";continue}
            let about=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:135,height:270,mipmapped:false);about.usage=[.renderTarget,.shaderRead];about.storageMode = .shared
            let pass=MTLRenderPassDescriptor();let own=MTLRenderPipelineDescriptor(),lib=try! device.makeLibrary(source:text,options:nil);own.vertexFunction=lib.makeFunction(name:"corner");own.fragmentFunction=lib.makeFunction(name:"paint");own.colorAttachments[0].pixelFormat = .rgba8Unorm
            guard let paper=device.makeTexture(descriptor:about),let pipe=try? device.makeRenderPipelineState(descriptor:own) else{said+="\(n) no paper\n";continue}
            pass.colorAttachments[0].texture=paper;pass.colorAttachments[0].storeAction = .store;let pen=order.makeRenderCommandEncoder(descriptor:pass)!
            var room=Room(res:SIMD2(135,270),img:SIMD2(Float(kit.picture.width),Float(kit.picture.height)),t:3,amt:1)
            pen.setRenderPipelineState(pipe);pen.setFragmentBytes(&room,length:MemoryLayout<Room>.stride,index:0);pen.setFragmentTexture(kit.picture,index:0);pen.setFragmentTexture(kit.map,index:1);pen.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3);pen.endEncoding();order.commit();order.waitUntilCompleted()
            var bytes=[UInt8](repeating:0,count:135*270*4);paper.getBytes(&bytes,bytesPerRow:540,from:MTLRegionMake2D(0,0,135,270),mipmapLevel:0)
            let c=CGContext(data:&bytes,width:135,height:270,bitsPerComponent:8,bytesPerRow:540,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
            let v=UIImageView(image:c.makeImage().map{UIImage(cgImage:$0)}),k=w.bounds.width/8;v.frame=CGRect(x:CGFloat(i%8)*k,y:60+CGFloat(i/8)*k*2,width:k,height:k*2);sheet.addSubview(v)
            said+="\(n) ok\(order.error.map{" \($0)"} ?? "")\n"
        }
        return said
    }
}

private final class LookPan:UIPanGestureRecognizer {
    var now=UIGestureRecognizer.State.possible,x:CGFloat=0,v:CGFloat=0
    override var state:UIGestureRecognizer.State {get{now} set{}}
    override func translation(in view:UIView?)->CGPoint {CGPoint(x:x,y:0)}
    override func velocity(in view:UIView?)->CGPoint {CGPoint(x:v,y:0)}
}
private final class LookClock:NSObject {
    var link:CADisplayLink?,until=0.0,each:((Double)->Void)?,last:(()->Void)?
    static func run(_ time:Double,_ each:@escaping(Double)->Void,end:@escaping()->Void){let c=LookClock();c.each=each;c.last=end;c.until=CACurrentMediaTime()+time;c.link=CADisplayLink(target:c,selector:#selector(beat));c.link?.add(to:.main,forMode:.common)}
    @objc func beat(){if CACurrentMediaTime()>until {link?.invalidate();last?();return};each?(CACurrentMediaTime())}
}

// A finger for this check only: the system gets the same events as from the glass of the screen.
enum Finger {
    static var word="-"
    private typealias Hand=@convention(c)(CFAllocator?,UInt64,UInt32,UInt32,UInt32,UInt32,UInt32,Double,Double,Double,Double,Double,Bool,Bool,UInt32)->Unmanaged<AnyObject>?
    private typealias Tip=@convention(c)(CFAllocator?,UInt64,UInt32,UInt32,UInt32,Double,Double,Double,Double,Double,Double,Double,Double,Double,Double,Bool,Bool,UInt32)->Unmanaged<AnyObject>?
    private typealias Put=@convention(c)(AnyObject,UInt32,Int)->Void
    private typealias Add=@convention(c)(AnyObject,AnyObject,UInt32)->Void
    private static let kit=dlopen("/System/Library/Frameworks/IOKit.framework/IOKit",RTLD_NOW) ?? dlopen(nil,RTLD_NOW)
    private static func find<T>(_ n:String,_ t:T.Type)->T? {guard let p=dlsym(kit,n) else{word="no \(n)";return nil};return unsafeBitCast(p,to:t)}
    private static func hid(_ p:CGPoint,_ phase:UITouch.Phase)->AnyObject? {
        guard let hand=find("IOHIDEventCreateDigitizerEvent",Hand.self),let tip=find("IOHIDEventCreateDigitizerFingerEventWithQuality",Tip.self),let put=find("IOHIDEventSetIntegerValue",Put.self),let add=find("IOHIDEventAppendEvent",Add.self) else{return nil}
        let now=mach_absolute_time(),down=phase != .ended
        guard let h=hand(nil,now,3,0,0,0,0,0,0,0,0,0,false,true,0)?.takeRetainedValue(),let f=tip(nil,now,1,2,phase == .moved ? 4:3,Double(p.x),Double(p.y),0,0,0,5,5,1,1,1,down,down,0)?.takeRetainedValue() else{word="no event";return nil}
        put(h,0xB0019,1);put(f,0xB0019,1);add(h,f,0);return h
    }
    private static func call(_ o:NSObject,_ n:String,_ run:(IMP,Selector)->Void){let s=NSSelectorFromString(n);guard o.responds(to:s),let m=o.method(for:s) else{word="no \(n)";return};run(m,s)}
    private static func send(_ t:UITouch,_ p:CGPoint,_ phase:UITouch.Phase){
        let app=UIApplication.shared,s=NSSelectorFromString("_touchesEvent");guard app.responds(to:s),let e=app.perform(s)?.takeUnretainedValue() as? UIEvent,let h=hid(p,phase) else{return}
        call(t,"setPhase:"){m,s in unsafeBitCast(m,to:(@convention(c)(AnyObject,Selector,Int)->Void).self)(t,s,phase.rawValue)}
        call(t,"setTimestamp:"){m,s in unsafeBitCast(m,to:(@convention(c)(AnyObject,Selector,Double)->Void).self)(t,s,ProcessInfo.processInfo.systemUptime)}
        call(t,"_setLocationInWindow:resetPrevious:"){m,s in unsafeBitCast(m,to:(@convention(c)(AnyObject,Selector,CGPoint,Bool)->Void).self)(t,s,p,phase == .began)}
        call(t,"_setHidEvent:"){m,s in unsafeBitCast(m,to:(@convention(c)(AnyObject,Selector,AnyObject)->Void).self)(t,s,h)}
        call(e,"_clearTouches"){m,s in unsafeBitCast(m,to:(@convention(c)(AnyObject,Selector)->Void).self)(e,s)}
        call(e,"_setHIDEvent:"){m,s in unsafeBitCast(m,to:(@convention(c)(AnyObject,Selector,AnyObject)->Void).self)(e,s,h)}
        call(e,"_addTouch:forDelayedDelivery:"){m,s in unsafeBitCast(m,to:(@convention(c)(AnyObject,Selector,AnyObject,Bool)->Void).self)(e,s,t,false)}
        app.sendEvent(e)
    }
    static func draw(_ path:[CGPoint],_ time:Double){
        guard let a=path.first,let w=UIApplication.shared.connectedScenes.compactMap({($0 as? UIWindowScene)?.windows.first}).first else{return}
        let t=UITouch(),v=w.hitTest(a,with:nil) ?? w;word="on \(type(of:v))"
        call(t,"setWindow:"){m,s in unsafeBitCast(m,to:(@convention(c)(AnyObject,Selector,AnyObject)->Void).self)(t,s,w)}
        call(t,"setTapCount:"){m,s in unsafeBitCast(m,to:(@convention(c)(AnyObject,Selector,Int)->Void).self)(t,s,1)}
        call(t,"setView:"){m,s in unsafeBitCast(m,to:(@convention(c)(AnyObject,Selector,AnyObject)->Void).self)(t,s,v)}
        call(t,"_setIsFirstTouchForView:"){m,s in unsafeBitCast(m,to:(@convention(c)(AnyObject,Selector,Bool)->Void).self)(t,s,true)}
        send(t,a,.began);let n=max(1,path.count-1)
        for (i,p) in path.enumerated().dropFirst() {DispatchQueue.main.asyncAfter(deadline:.now()+time*Double(i)/Double(n)){send(t,p,.moved)}}
        DispatchQueue.main.asyncAfter(deadline:.now()+time+0.03){send(t,path.last!,.ended)}
    }
    static func tap(_ p:CGPoint,_ time:Double){draw([p,p],time)}
}
extension NativeChatController {
    fileprivate func lookLive(_ n:String,_ from:Double=CACurrentMediaTime(),_ was:Int = -1){
        let old=was<0 ? (liveWallpaper?.wall ?? 0):was,now=liveWallpaper?.wall ?? 0,seen=Double(liveWallpaper?.layer.presentation()?.opacity ?? 0),gone=CACurrentMediaTime()-from
        if now != 0,now != old,seen>0.97 {Look.notes += String(format:"LIVE %@ wall %d after %.2f s\n",n,now,gone);return}
        if gone>(n=="first" ? 6.5:4.5) {Look.notes += "LIVE \(n) never: wall \(now) \(seen) \(liveWallpaper?.lookState() ?? "")\n";return}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.02){self.lookLive(n,from,old)}
    }
    fileprivate func lookLean(_ x:Double?,_ y:Double?){
        guard let x=x,let y=y else{lean(false);return}
        lean(true);for i in 0..<20 {DispatchQueue.main.asyncAfter(deadline:.now()+Double(i)/60){self.leaned(x,y);if i==19 {let t=self.wallpaper.transform;Look.notes += String(format:"LEAN %.1f zoom %.4f at %.2f %.2f of %.0f x %.0f\n",x,t.a,t.tx,t.ty,self.wallpaper.bounds.width,self.wallpaper.bounds.height)}}}
    }
}

extension NativeChatController {
    private func lookCell(_ mine:Bool)->NativeBubbleCell? {
        let l=(table.indexPathsForVisibleRows ?? []).filter{rows[$0.row].mine==mine && !rows[$0.row].text.isEmpty}.compactMap{table.cellForRow(at:$0) as? NativeBubbleCell}
        return l.first{let r=$0.bubble.convert($0.bubble.bounds,to:nil);return r.minY>160 && r.maxY<700}
    }
    fileprivate func lookBubble(_ mine:Bool)->CGPoint {lookCell(mine).map{$0.bubble.convert(CGPoint(x:$0.bubble.bounds.midX,y:$0.bubble.bounds.midY),to:nil)} ?? .zero}
    fileprivate func lookHold(_ mine:Bool){if held==nil,let c=lookCell(mine),let p=table.indexPath(for:c) {hold(p.row,c)}}
    fileprivate func lookHoldLast(){let n=rows.count-1;if held==nil,let c=table.cellForRow(at:IndexPath(row:n,section:0)) as? NativeBubbleCell {hold(n,c)}}
    fileprivate func lookHeld()->String {held.map{$0.lookState()} ?? "none, hidden \(away != nil)"}
    fileprivate func lookChoice(_ n:Int){held?.lookPick(n)}
    fileprivate func lookSign(_ n:Int){held?.lookSign(n)}
    fileprivate func lookQuote(_ back:Int){let to=rows[rows.count-back].to;if let r=rows.firstIndex(where:{$0.key==to}) {leap(to:r,lit:true)};DispatchQueue.main.asyncAfter(deadline:.now()+0.9){Look.notes += "QUOTE \(back) \(self.litBand?.convert(self.litBand!.bounds,to:nil).integral ?? .zero) \(self.litBand?.alpha ?? -1)\n"}}
    fileprivate func lookGap()->String {"\(Int(bottomOffset()-table.contentOffset.y)) pinned \(bottomPinned) near \(isNearBottom())"}
    fileprivate func lookPart(_ k:Int){parts.selectedSegmentIndex=k;parts.sendActions(for:.valueChanged)}
    fileprivate func lookRoll(){partsShelf?.setContentOffset(CGPoint(x:0,y:60),animated:true)}
    fileprivate func lookPicture(){if let s=partsShelf,let p=s.indexPathsForVisibleItems.sorted().dropFirst(4).first {s.collectionView(s,didSelectItemAt:p)}}
    fileprivate func lookParts()->String {"saved \(saved) part \(part) rows \(rows.count) shelf \(partsShelf.map{"\(!$0.isHidden) \($0.numberOfItems(inSection:0)) y \(Int($0.contentOffset.y)) top \(Int($0.contentInset.top))"} ?? "-") table \(!table.isHidden) y \(Int(table.contentOffset.y)) inset \(Int(table.contentInset.top)) dock \(dock.alpha) bar \(partsGlass.map{"\($0.frame)"} ?? "-") seg \((0..<parts.numberOfSegments).map{Int(parts.widthForSegment(at:$0))}) none \(partsNone.map{"\(!$0.isHidden) \($0.frame)"} ?? "-") strip \(strip.map{"\($0.frame)"} ?? "-") phone \(phone.isHidden) pair \(pair.bounds.width)"}
    fileprivate func lookLetGo(){held?.close()}
    fileprivate func lookHoldVoice(){if held==nil,let p=(table.indexPathsForVisibleRows ?? []).first(where:{!rows[$0.row].voice.isEmpty && rows[$0.row].voice==NativeVoicePlayer.shared.key}),let c=table.cellForRow(at:p) as? NativeBubbleCell {hold(p.row,c)}}
}

extension LiveWallpaperView {
    fileprivate func lookState()->String {"kit \(kit != nil) link \(link != nil) shown \(shown) drawing \(drawing) size \((layer as! CAMetalLayer).drawableSize) rests \(paused) slow \(slow)"}
}

extension NativeHeld {
    fileprivate func lookState()->String {"picture \(picture.frame.integral) choices \(plate.frame.integral) signs \(bar.superview==nil ? .zero:bar.frame.integral) of \(bounds.size) \(lines.map{$0.choice.title})"}
    fileprivate func lookPick(_ n:Int){choose(n<0 ? lines.last!:lines[n])}
    fileprivate func lookSign(_ n:Int){heat(n,false);DispatchQueue.main.asyncAfter(deadline:.now()+0.3){self.pick(n)}}
}
extension NativePals {
    fileprivate func lookPick(_ n:Int){collectionView(lookGrid,didSelectItemAt:IndexPath(item:n,section:0))}
    fileprivate func lookGo(){go()}
    fileprivate func lookGrow(_ on:Bool){(presentationController as? NativeEdgeSheet)?.grow(on)}
    private var lookGrid:UICollectionView {view.subviews.compactMap{$0 as? UICollectionView}.first!}
}
