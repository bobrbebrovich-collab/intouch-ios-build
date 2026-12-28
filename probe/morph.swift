import UIKit
// Sizes of the system's buttons in a bar that stands alone, and what it does with touches.
final class Bar:UINavigationBar {}
@main final class App:UIResponder,UIApplicationDelegate {
    var window:UIWindow?;var bars:[UINavigationBar]=[],n=0
    func application(_ x:UIApplication,didFinishLaunchingWithOptions o:[UIApplication.LaunchOptionsKey:Any]?)->Bool {
        let w=UIWindow(frame:UIScreen.main.bounds),v=UIViewController();window=w;w.rootViewController=v;w.overrideUserInterfaceStyle = .dark;w.makeKeyAndVisible();v.view.backgroundColor = .black
        let g=CAGradientLayer();g.frame=v.view.bounds;g.colors=[UIColor.systemPurple.cgColor,UIColor.black.cgColor,UIColor.systemTeal.cgColor];v.view.layer.addSublayer(g)
        for i in 0..<7 {
            let bar=Bar(),look=UINavigationBarAppearance();look.configureWithTransparentBackground();bar.standardAppearance=look;bar.scrollEdgeAppearance=look;bar.compactAppearance=look
            bar.tintColor = .label;bar.frame=CGRect(x:0,y:90+CGFloat(i)*70,width:w.bounds.width,height:i==6 ? 36:44);if i==4,#available(iOS 17,*) {bar.traitOverrides.verticalSizeClass = .compact};v.view.addSubview(bar);bars.append(bar)
            let t=UINavigationItem();bar.setItems([t],animated:false);let q=pair(i);t.setLeftBarButtonItems([q.0],animated:false);t.setRightBarButtonItems([q.1],animated:false)
        }
        // from marks to words and back
        func turn(_ n:Int){DispatchQueue.main.asyncAfter(deadline:.now()+2){
            for (i,b) in self.bars.enumerated() {let q=self.pair(i);b.items?.first?.setLeftBarButtonItems([n%2==0 ? self.sign("chevron.backward"):q.0],animated:true);b.items?.first?.setRightBarButtonItems([n%2==0 ? self.sign("square.and.pencil"):q.1],animated:true)};if n<5 {turn(n+1)}
        }}
        DispatchQueue.main.asyncAfter(deadline:.now()+16){turn(0)}
        DispatchQueue.main.asyncAfter(deadline:.now()+3){
            var s=""
            for (i,b) in self.bars.enumerated() {
                s += "bar \(i)\n";func walk(_ v:UIView,_ d:Int){let f=v.convert(v.bounds,to:b);s += String(repeating:" ",count:d)+"\(type(of:v)) \(Int(f.minX)) \(Int(f.minY)) \(Int(f.width)) \(Int(f.height)) \(v is UIControl ? "control":"")\n";if d<9 {v.subviews.forEach{walk($0,d+1)}}}
                walk(b,0)
                for x in [20,38,60,200,300,330,360,380] {let h=b.hitTest(CGPoint(x:x,y:22),with:nil);let f=h.map{$0.convert($0.bounds,to:b)};s += "hit \(x): \(h.map{String(describing:type(of:$0))} ?? "nil") \(f.map{"\($0)"} ?? "")\n"}
            }
            try? s.write(to:FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("s.txt"),atomically:true,encoding:.utf8)
        }
        return true
    }
    func sign(_ s:String)->UIBarButtonItem {UIBarButtonItem(image:UIImage(systemName:s),primaryAction:nil,menu:UIMenu(children:[UIAction(title:s){_ in}]))}
    func pair(_ i:Int)->(UIBarButtonItem,UIBarButtonItem) {
        func words(_ t:String,_ done:Bool,_ size:CGFloat)->UIBarButtonItem {
            let d=UIBarButtonItem(title:t,style:.plain,target:nil,action:nil);if done,#available(iOS 26,*) {d.style = .prominent};if done {d.tintColor = .systemBlue}
            for s in [UIControl.State.normal,.highlighted] {d.setTitleTextAttributes([.foregroundColor:done ? UIColor.white:.label,.font:UIFont.systemFont(ofSize:size,weight:done ? .semibold:.medium)],for:s)};return d
        }
        func own(_ t:String,_ done:Bool,_ glass:Bool)->UIBarButtonItem {
            guard #available(iOS 26,*) else{return words(t,done,15)}
            var c:UIButton.Configuration=glass ? (done ? .prominentGlass():.glass()):.plain();c.attributedTitle=AttributedString(t,attributes:AttributeContainer([.font:UIFont.systemFont(ofSize:15,weight:done ? .semibold:.medium)]))
            c.contentInsets=NSDirectionalEdgeInsets(top:0,leading:glass ? 13:4,bottom:0,trailing:glass ? 13:4);c.cornerStyle = .capsule;if done {c.baseBackgroundColor = .systemBlue;c.baseForegroundColor = .white} else {c.baseForegroundColor = .label}
            let b=UIButton(configuration:c);b.heightAnchor.constraint(equalToConstant:34).isActive=true;let d=UIBarButtonItem(customView:b);if glass {d.hidesSharedBackground=true};return d
        }
        switch i {
        case 0:return (words("Изменить",false,17),words("Готово",true,17))
        case 1,4,6:return (words("Изменить",false,15),words("Готово",true,15))
        case 2:return (own("Изменить",false,false),own("Готово",true,false))
        case 3:return (own("Изменить",false,true),own("Готово",true,true))
        default:return (words("Отменить",false,13),words("Сохранить",true,15))
        }
    }
}
