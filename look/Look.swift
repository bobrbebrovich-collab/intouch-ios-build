
// Simulator only: plays a short script in slow motion so that every frame can be looked at.
final class Look {
    static var mark:UILabel!
    static let part="new" // "pill": the pill, the three dots, search, blocking; "insta": the bars, the days and the jelly; "photos": loading and sending photos; "bar": the bar with the keyboard; "glass": the buttons on several wallpapers; "": the whole script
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
    fileprivate func play(_ w:UIWindow){
        guard let chat=nativeChat else {DispatchQueue.main.asyncAfter(deadline:.now()+0.3){self.play(w)};return}
        DispatchQueue.main.async{Look.run(w)}
        func step(_ name:String,_ wait:Double,_ speed:Float=1,_ run:@escaping()->Void){
            Look.plan.append((name,wait,speed,run))
        }
        func js(_ s:String){self.web.evaluateJavaScript(s,completionHandler:nil)}
        let slow:Float=0.12
        if Look.part=="new" {
            step("L ready hours",2){js("post({type:'wallReady',photo:true,key:'dark-94-1',blur:false,hour:'1-2-60'})")}
            for (n,h) in [("morning","0-0-0"),("day","1-1-0"),("evening","1-2-60"),("night","3-3-0")] {step("L \(n)",3){js("look('dark');look('days');look('extra',{wall:94,wallHour:'\(h)',liveWall:true})")}}
            step("L hour blurred",3){js("look('extra',{wall:94,wallHour:'2-2-0',wallBlur:true,liveWall:true})")}
            step("L hour leans",3){js("look('extra',{wall:94,wallHour:'2-2-0',wallBlur:false,wallMove:true,liveWall:true})")}
            step("L own kept",1.5){js("post({type:'ownWall',stamp:'1700000000001',data:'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/gaKaCQpLG3VWBwRXyGYYGWCqaaxez/Q/qngjjGhxZl7cko14W549PKUfJ/g9H0biooorzz7cKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKACTgCitr4d6QuueN9M02Rco92rOMdVX5j+gq6cHUmorq7HNjMVTwWEqYifwwi5P0Su/wAj3X4YeE4/B/g6104xgTyIJrpu5kYZI/AYH4V0NFFffU6caVNQjsj+I8fja+ZY2piq7vObcn6t3/4byCiiirOQKKKKACiiigArx39o7wlHZ6lbeLrSPC3f7m6wP+Wij5W/FeP+A17FXL/GXSF1f4daghXLW6CdOOhQ5P6ZrizGiq+Dkuq1XyPr+BM3qZPxTh6qdozkoS84zdtfR2fyPneiiiviD+wQooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigArrfgeEPxL0/zPSTH18tq5Kt74YammkePtLvZThPtQRj6Bsr/AFrfCyUcTBvuvzPF4jo1MRw/i6UN5UppevKz6Sooor70/ikKKKKACiiigAooooAKyvHSxt4M1VZOn9ny/wDoBrVrm/i5qiaV8O9TmY8yweSn1chf6mscRJRoTb7P8j08kozxGc4alDeVSCXzkj5zooor4E/t0KKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKVHeNxJGxDKcqR2NJRQDSaPpjwF4mh8XeFLPW43Bd4gtwufuyDhh+fP0IrYrwb4K/EZPBusnStWn26desBI7HiGToH+nY/ge1e8ghgGUggjgivtsvxccXh0/tLR/wBeZ/IHHHDNbhnPJ0kv3U25U30s/s+sdn8n1Ciiiu4+OCiiigAooooAK8m/aS8UxsbPwfbS5Kn7RdAHpwQgP6n8q9D8aeL9M8E6BLrepODtG2CHPMshHCj+voATXzfrms3/AIh1a41rUpd89zIXc9hnsPYDgfSvEznFxp0fYxest/Jf8E/XvCfhmrjs0/tWtH91Svy/3p2tp5RTu/O3mVaKKK+WP6SCiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAr0T4UfGqTwvEnhzxQXlsAcQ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'})")}
            step("L own",3){js("look('extra',{wall:95,wallOwn:'1700000000001',wallHour:'',wallMove:false,wallBlur:false})")}
            step("L own blurred",3){js("look('extra',{wall:95,wallOwn:'1700000000001',wallBlur:true,wallMove:true})")}
            step("L tilt",2){js("post({type:'tilt',on:true})")}
            step("L tilt off",1){js("post({type:'tilt',on:false});for(const k of ['wall','wallHour','wallBlur','wallMove','wallOwn','liveWall'])delete extra[k]")}
            step("L gallery",6){js("post({type:'pickWall'})")}
            step("L gallery away",2){Look.notes += "GALLERY \(self.presentedViewController.map{String(describing:type(of:$0))} ?? "none")\n";self.presentedViewController?.dismiss(animated:true)}
            step("S list",3){js("look('dark');screenName='list';publish();look('sys','messages')")}
            step("S rolled",2){js("look('roll',300)")}
            step("S classes",1){var t="";func say(_ v:UIView,_ d:Int){t += String(repeating:" ",count:d)+String(describing:type(of:v))+" \(v.frame.integral)\n";if d<9 {v.subviews.forEach{say($0,d+1)}}};say(self.web,0);Look.notes += t}
            step("S settings",2){js("look('sys','settings')")}
            step("S rolled 2",2){js("look('roll',400)")}
            step("S deeper slow",4,0.2){js("look('sys','looks')")}
            step("S deeper",1.5){js("look('sys','wallpapers')")}
            step("S rolled 3",2){js("look('roll',500)")}
            step("S back slow",4,0.2){js("look('sys','looks')")}
            step("S back tabs",2){js("look('sys','settings')")}
            step("S friends",2){js("look('sys','contacts')")}
            step("S ask",2.5){js("post({type:'sysAsk',style:'alert',title:'Удалить чат?',body:'Сообщения исчезнут с этого телефона.',list:[{text:'Отмена',cancel:true},{text:'Удалить',red:true}]})")}
            step("S asked",1.5){self.presentedViewController?.dismiss(animated:true)}
            step("S sheet",2.5){js("post({type:'sysAsk',style:'sheet',title:'',body:'',list:[{text:'Выбрать фото'},{text:'Удалить фото',red:true},{text:'Отмена',cancel:true}]})")}
            step("S sheet away",1.5){self.presentedViewController?.dismiss(animated:true)}
            step("S light list",2.5){js("look('light');look('sys','messages')")}
            step("S light rolled",2){js("look('roll',300)")}
            step("S light deep",2){js("look('sys','looks')")}
            step("S light deep rolled",2){js("look('roll',300)")}
            step("S own veil",2){SystemBars.ownVeil=true;js("look('sys','settings')")}
            step("S own veil rolled",2){js("look('roll',300)")}
            step("S own veil dark",2){js("look('dark');look('sys','messages')")}
            step("S own veil dark rolled",3){js("look('roll',300)")}
            step("S chat over it slow",4,0.3){js("screenName='chat';document.getElementById('sys').style.display='none';publish()")}
            step("S chat",1){}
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
