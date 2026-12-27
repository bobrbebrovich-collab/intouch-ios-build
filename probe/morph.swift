import UIKit
// How the system itself changes the buttons of a bar that stands alone: A by the buttons, B by the pages, C in a glass box of our own.
@main final class App:UIResponder,UIApplicationDelegate {
    var window:UIWindow?;var a=UINavigationBar(),b=UINavigationBar(),n=0;let note=UILabel()
    func application(_ x:UIApplication,didFinishLaunchingWithOptions o:[UIApplication.LaunchOptionsKey:Any]?)->Bool {
        let w=UIWindow(frame:UIScreen.main.bounds),v=UIViewController();window=w;w.rootViewController=v;w.overrideUserInterfaceStyle = .dark;w.makeKeyAndVisible();v.view.backgroundColor = .black
        let g=CAGradientLayer();g.frame=v.view.bounds;g.colors=[UIColor.systemPurple.cgColor,UIColor.black.cgColor,UIColor.systemTeal.cgColor];v.view.layer.addSublayer(g)
        for (i,bar) in [a,b].enumerated() {
            let look=UINavigationBarAppearance();look.configureWithTransparentBackground();bar.standardAppearance=look;bar.scrollEdgeAppearance=look;bar.compactAppearance=look
            bar.tintColor = .label;bar.frame=CGRect(x:0,y:120+CGFloat(i)*110,width:w.bounds.width,height:44);v.view.addSubview(bar)
        }
        note.frame=CGRect(x:20,y:400,width:300,height:30);note.textColor = .white;v.view.addSubview(note)
        a.setItems([UINavigationItem()],animated:false);fill(a.topItem!,0,false);b.setItems([page(0)],animated:false)
        Timer.scheduledTimer(withTimeInterval:2.2,repeats:true){_ in self.step()};return true
    }
    func sign(_ s:String)->UIBarButtonItem {UIBarButtonItem(image:UIImage(systemName:s),primaryAction:nil,menu:nil)}
    func fill(_ i:UINavigationItem,_ k:Int,_ soft:Bool){
        switch k {
        case 0:i.setLeftBarButtonItems([],animated:soft);let c=sign("square.and.pencil");i.setRightBarButtonItems([c],animated:soft)
        case 1:i.setLeftBarButtonItems([sign("chevron.backward")],animated:soft);i.setRightBarButtonItems([sign("ellipsis"),sign("phone")],animated:soft)
        case 2:i.setLeftBarButtonItems([UIBarButtonItem(title:"Изм.",style:.plain,target:nil,action:nil)],animated:soft);i.setRightBarButtonItems([sign("person.badge.plus")],animated:soft)
        default:i.setLeftBarButtonItems([sign("chevron.backward")],animated:soft);let d=UIBarButtonItem(title:"Готово",style:.plain,target:nil,action:nil);if #available(iOS 26,*) {d.style = .prominent;d.tintColor = .systemBlue};i.setRightBarButtonItems([d],animated:soft)
        }
    }
    func page(_ k:Int)->UINavigationItem {let i=UINavigationItem();i.hidesBackButton=true;fill(i,k,false);return i}
    func step(){
        n += 1;let k=n%4;let slow=n>4;window?.layer.speed=slow ? 0.2:1;note.text="step \(k) \(slow ? "slow":"")"
        UIView.animate(withDuration:0.4){self.fill(self.a.topItem!,k,true)}
        if n%2==1 {b.pushItem(page(k),animated:true)} else {b.setItems([page(k)],animated:true)}
    }
}
