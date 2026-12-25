// Simulator only: how the system's glass looks when the app is marked for the iOS 18 or the iOS 26 kit.
import UIKit
@main final class App:UIResponder,UIApplicationDelegate {
    var window:UIWindow?
    func application(_ a:UIApplication,didFinishLaunchingWithOptions o:[UIApplication.LaunchOptionsKey:Any]?)->Bool {
        let w=UIWindow(frame:UIScreen.main.bounds);window=w;let c=UIViewController();w.rootViewController=c;w.makeKeyAndVisible()
        for (n,dark) in [false,true].enumerated() {
            let v=UIView(frame:CGRect(x:0,y:CGFloat(n)*430,width:w.bounds.width,height:430));v.overrideUserInterfaceStyle=dark ? .dark:.light;v.backgroundColor=dark ? .black:.white;c.view.addSubview(v)
            for i in 0..<30 {let l=UILabel(frame:CGRect(x:CGFloat(i%3)*140,y:CGFloat(i/3)*42+20,width:135,height:36));l.text=" Сообщение \(i)";l.backgroundColor=i%2==0 ? .systemBlue:(dark ? .darkGray:.systemGray5);l.layer.cornerRadius=16;l.clipsToBounds=true;v.addSubview(l)}
            guard #available(iOS 26.0,*) else{continue}
            func add(_ s:UIView,_ r:CGRect){s.frame=r;v.addSubview(s)}
            for (k,name) in ["chevron.left","plus"].enumerated() {var g=UIButton.Configuration.glass();g.image=UIImage(systemName:name);let b=UIButton(configuration:g);add(b,CGRect(x:20+CGFloat(k)*70,y:90,width:44,height:44))}
            let e=UIGlassEffect(style:.regular);e.isInteractive=true;let f=UIVisualEffectView(effect:e);f.cornerConfiguration = .corners(radius:.fixed(20));add(f,CGRect(x:20,y:170,width:300,height:44))
            let e2=UIGlassEffect(style:.clear);let f2=UIVisualEffectView(effect:e2);f2.cornerConfiguration = .corners(radius:.fixed(20));add(f2,CGRect(x:20,y:240,width:300,height:70))
            // inside a clipping round parent, as the chat's buttons are now
            let box=UIView();box.layer.cornerRadius=21;box.clipsToBounds=true;add(box,CGRect(x:180,y:90,width:42,height:42));let f3=UIVisualEffectView(effect:UIGlassEffect(style:.regular));f3.frame=box.bounds;box.addSubview(f3)
        }
        return true
    }
}
