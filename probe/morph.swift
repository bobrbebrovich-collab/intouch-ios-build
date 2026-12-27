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
            bar.tintColor = .label;bar.frame=CGRect(x:0,y:90+CGFloat(i)*64,width:w.bounds.width,height:44);v.view.addSubview(bar);bars.append(bar)
            let t=UINavigationItem();bar.setItems([t],animated:false);t.setLeftBarButtonItems([sign("chevron.backward")],animated:false)
            var r=[sign("ellipsis"),sign("phone")]
            if i==1 {r.forEach{$0.width=40}}
            if i==2 {for (k,s) in ["ellipsis","phone"].enumerated() {r[k]=UIBarButtonItem(image:UIImage(systemName:s)?.withAlignmentRectInsets(UIEdgeInsets(top:0,left:4,bottom:0,right:4)),menu:nil)}}
            if i==3 {
                let box=UIView();for (k,s) in ["phone","ellipsis"].enumerated() {let b=UIButton(type:.system);b.setImage(UIImage(systemName:s,withConfiguration:UIImage.SymbolConfiguration(pointSize:19,weight:.medium)),for:.normal);b.frame=CGRect(x:CGFloat(k)*42,y:0,width:42,height:36);b.tintColor = .label;box.addSubview(b)}
                box.widthAnchor.constraint(equalToConstant:84).isActive=true;box.heightAnchor.constraint(equalToConstant:36).isActive=true;r=[UIBarButtonItem(customView:box)]
            }
            if i==4 {let d=UIBarButtonItem(title:"Готово",style:.plain,target:nil,action:nil);if #available(iOS 26,*) {d.style = .prominent};d.tintColor = .systemBlue;d.setTitleTextAttributes([.foregroundColor:UIColor.white],for:.normal);r=[d]}
            if i==5 {let d=sign("person.badge.plus");if #available(iOS 26,*) {var b=UIBarButtonItem.Badge.string("3");b.backgroundColor = .systemBlue;d.badge=b};r=[d];let z=UIBarButtonItem(title:"Удалить",style:.plain,target:nil,action:nil);z.tintColor = .systemRed;t.setLeftBarButtonItems([z],animated:false)}
            if i==6 {bar.directionalLayoutMargins=NSDirectionalEdgeInsets(top:0,leading:10,bottom:0,trailing:10);bar.preservesSuperviewLayoutMargins=false;bar.insetsLayoutMarginsFromSafeArea=false;r[0].isEnabled=false}
            t.setRightBarButtonItems(r,animated:false)
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+3){
            var s=""
            for (i,b) in self.bars.enumerated() {
                s += "bar \(i)\n";func walk(_ v:UIView,_ d:Int){let f=v.convert(v.bounds,to:b);s += String(repeating:" ",count:d)+"\(type(of:v)) \(Int(f.minX)) \(Int(f.minY)) \(Int(f.width)) \(Int(f.height)) \(v is UIControl ? "control":"")\n";if d<9 {v.subviews.forEach{walk($0,d+1)}}}
                if i<1 || i==3 {walk(b,0)}
                for x in [20,38,60,200,300,330,360,380] {let h=b.hitTest(CGPoint(x:x,y:22),with:nil);let f=h.map{$0.convert($0.bounds,to:b)};s += "hit \(x): \(h.map{String(describing:type(of:$0))} ?? "nil") \(f.map{"\($0)"} ?? "")\n"}
            }
            try? s.write(to:FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("s.txt"),atomically:true,encoding:.utf8)
        }
        return true
    }
    func sign(_ s:String)->UIBarButtonItem {UIBarButtonItem(image:UIImage(systemName:s),primaryAction:nil,menu:UIMenu(children:[UIAction(title:s){_ in}]))}
}
