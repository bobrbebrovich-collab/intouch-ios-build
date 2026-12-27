
// Simulator only: plays a short script in slow motion so that every frame can be looked at.
final class Look {
    static var mark:UILabel!
    static let part="voice" // "pill": the pill, the three dots, search, blocking; "insta": the bars, the days and the jelly; "photos": loading and sending photos; "bar": the bar with the keyboard; "glass": the buttons on several wallpapers; "": the whole script
    static var hand=false
    // One step after another: a slow machine must not make them run together. The time of the main thread is written down for each.
    static var plan:[(String,Double,Float,()->Void)]=[]
    static var notes="",before=("",0.0,0.0)
    static func busy()->Double {var t=timespec();clock_gettime(CLOCK_THREAD_CPUTIME_ID,&t);return Double(t.tv_sec)+Double(t.tv_nsec)/1e9}
    static func note(_ next:String){
        let wall=CACurrentMediaTime(),cpu=busy()
        if !before.0.isEmpty {notes += String(format:"%@: %.2f s, main thread %.2f s\n",before.0,wall-before.1,cpu-before.2)}
        before=(next,wall,cpu)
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
    fileprivate func lookSoften(){bars?.soften()}
    fileprivate func play(_ w:UIWindow){
        guard let chat=nativeChat else {DispatchQueue.main.asyncAfter(deadline:.now()+0.3){self.play(w)};return}
        DispatchQueue.main.async{Look.run(w)}
        func step(_ name:String,_ wait:Double,_ speed:Float=1,_ run:@escaping()->Void){
            Look.plan.append((name,wait,speed,run))
        }
        func js(_ s:String){self.web.evaluateJavaScript(s,completionHandler:nil)}
        let slow:Float=0.12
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
        if Look.part=="voice" {
            var tape:NativeVoiceRecorder?
            step("H list",2.5){js("post({type:'theme',dark:true});look('dark');screenName='list';publish();look('sys','messages')")}
            step("H rolled",1.5){js("look('roll',330)")}
            step("H pull 0",1){js("look('two');look('pull',{to:'settings',way:-1})")}
            for p in [5,30,50,80] {step("H pull \(p)",0.9){js("look('at',\(Double(p)/100))")}}
            step("H given up",1.2){js("look('let',{done:false,ms:250});look('one')")}
            step("H seen",1.2){SystemBars.ownVeil=false;SystemBars.seen=true;self.lookSoften();js("look('sys','messages');look('roll',330)")}
            step("H seen pull 0",0.8){js("look('two');look('pull',{to:'settings',way:-1})")}
            step("H seen pull 30",0.9){js("look('at',0.3)")}
            step("H seen pull 60",0.9){js("look('at',0.6)")}
            step("H seen given up",1){js("look('let',{done:false,ms:250});look('one')")}
            step("H seen deep",1.2){js("look('sys','looks')")}
            step("H seen back 0",0.8){js("look('pull',{to:'settings',way:1})")}
            step("H seen back 50",1){js("look('at',0.5)")}
            step("H seen let go",1){js("look('let',{done:true,ms:200});screenName='settings'")}
            step("H veil",1.2){SystemBars.ownVeil=true;SystemBars.seen=false;self.lookSoften();js("look('sys','messages');look('roll',330)")}
            step("H veil pull 0",0.8){js("look('two');look('pull',{to:'settings',way:-1})")}
            step("H veil pull 30",0.9){js("look('at',0.3)")}
            step("H veil pull 60",0.9){js("look('at',0.6)")}
            step("H veil given up",1){js("look('let',{done:false,ms:250});look('one')")}
            step("H veil deep",1.2){js("look('sys','looks')")}
            step("H veil back 0",0.8){js("look('pull',{to:'settings',way:1})")}
            step("H veil back 50",1){js("look('at',0.5)")}
            step("H veil let go",1){js("look('let',{done:true,ms:200});screenName='settings'")}
            step("H system again",1){SystemBars.ownVeil=false;SystemBars.seen=false;self.lookSoften();js("look('sys','messages');look('roll',330)")}
            step("H tap",0.8,0.3){js("look('pull',{to:'contacts',way:1});look('let',{done:true,ms:380,curve:[0,0.12,0.3,0.48,0.62,0.74,0.83,0.9,0.95,0.98,1]});screenName='contacts'")}
            step("H tapped",1){js("look('sys','contacts')")}
            step("H settings",1){js("look('sys','settings')")}
            step("H deeper",1.5){js("look('sys','looks')")}
            step("H deep rolled",1.2){js("look('roll',330)")}
            step("H back 0",1){js("look('pull',{to:'settings',way:1})")}
            for p in [25,45,60,80] {step("H back \(p)",0.9){js("look('at',\(Double(p)/100))")}}
            step("H let go",1){js("look('let',{done:true,ms:200});screenName='settings'")}
            step("H home",1){js("look('sys','settings')")}
            step("H light",1.5){js("post({type:'theme',dark:false});look('light');look('sys','messages')")}
            step("H light rolled",1.5){js("look('roll',330)")}
            step("H light seen",1.2){SystemBars.seen=true;self.lookSoften()}
            step("H light veil",1.2){SystemBars.ownVeil=true;self.lookSoften()}
            step("H light off",1){SystemBars.ownVeil=false;self.lookSoften();js("post({type:'theme',dark:true})")}
            step("H gone",1){js("document.getElementById('sys').remove()")}
            step("V chat",3){js("look('dark');look('voices')")}
            step("V delete slow",5,0.2){js("it211Action('delete',2)")}
            step("V deleted",1){}
            step("V delete first",1.6){js("it211Action('delete',0)")}
            step("V delete last",1.6){js("it211Action('delete',2)")}
            step("V pink",2){js("look('extra',{mineWash:['#ff7ab8','#e0459b','#a030c0'],voiceTint:'#e0459b'});look('voices')")}
            step("V pink light",2){js("look('light');publish()")}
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
extension NativeChatController {
    // A finger that is not there: the swipe back runs through its own code, and the place of the chat is written down in every frame.
    fileprivate func lookSwipe(_ way:[CGFloat],_ speed:CGFloat){
        let pan=LookPan(target:nil,action:nil),t0=CACurrentMediaTime();var said="swipe \(speed):",at=0
        let hold=view!
        LookClock.run(1.3){_ in
            if at<way.count {pan.now=at==0 ? .began:.changed;pan.x=way[at];self.panBack(pan)} else if at==way.count {pan.now = .ended;pan.v=speed;self.panBack(pan);said+=" |"}
            at+=1
            said+=String(format:" %.0f@%.0f",hold.layer.presentation()?.affineTransform().tx ?? -1,(CACurrentMediaTime()-t0)*1000)
        } end:{Look.notes+=said+(hold.window==nil ? " gone":" stays")+"\n"}
    }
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
    fileprivate func lookUp(){attachmentBar.isHidden=true;attachmentHeight.constant=0;attachmentThumbnail.image=nil;view.layoutIfNeeded();bottomPinned=false;table.setContentOffset(CGPoint(x:0,y:table.contentOffset.y-420),animated:false)}
    fileprivate func lookOpen(){
        for case let cell as NativeBubbleCell in table.visibleCells {if let image=cell.imageBox.image,image.size.height>image.size.width*3 {
            let viewer=NativeMediaViewer(image:image,source:cell.imageBox,sourceRect:cell.imageBox.convert(cell.imageBox.bounds,to:nil),closeLabel:"x")
            viewer.modalPresentationStyle = .overFullScreen;present(viewer,animated:false);return}}
    }
    fileprivate func lookChoose(){
        for r in rows.reversed() where !r.photo.isEmpty {if let image=NativePhotoCache.image(r.photo),image.size.height>image.size.width*2 {attachmentThumbnail.image=image;attachmentBar.isHidden=false;attachmentHeight.constant=70;view.setNeedsLayout();return}}
    }
}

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
