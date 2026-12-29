# look/run.sh <swift file> <name>: builds a simulator copy with the stand-in page and records the script
set -e
B=/tmp/$2.app; rm -rf $B; mkdir -p $B/Web look/out
python3 - "$1" /tmp/$2.swift <<'P'
import sys
s=open(sys.argv[1]).read();a='        w.makeKeyAndVisible()\n';assert s.count(a)==1
open(sys.argv[2],'w').write(s.replace(a,a+'        Look.start(w)\n')+open('look/Look.swift').read())
P
bash rtc.sh ios-x86_64_arm64-simulator; mkdir -p $B/Frameworks; cp -R /tmp/rtc/WebRTC.framework $B/Frameworks/; codesign -f -s - $B/Frameworks/WebRTC.framework
xcrun --sdk iphonesimulator swiftc -swift-version 5 -parse-as-library -O -module-name InTouch -target x86_64-apple-ios15.0-simulator -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -framework UIKit -framework WebKit -F /tmp/rtc -Xfrontend -disable-autolink-framework -Xfrontend WebRTC -Xlinker -weak_framework -Xlinker WebRTC -Xlinker -rpath -Xlinker @executable_path/Frameworks /tmp/$2.swift -o $B/InTouch 2>&1 | grep -E "error" || true
[ -x $B/InTouch ] || { echo 'DOES NOT COMPILE'; exit 1; }
cp look/index.html $B/Web/; cp -R look/w $B/Web/w; mkdir -p $B/Web/NativeWalls; cp look/walls/* look/live/*.txt $B/Web/NativeWalls/
for f in look/live/*.txt; do n=$(basename $f .txt); m=map; case $n in live-31|live-34|live-35|live-36|live-38|live-41|live-42|live-43|live-44|live-45|live-49|live-50|live-51|live-52|live-53|live-54|live-55|live-60|live-61|live-62|live-63|live-82|live-83|live-84|live-87|live-88|live-94) m=map2;; esac; cp look/live/$m.webp $B/Web/NativeWalls/$n.webp; done
cat > $B/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>ITSystem</key><true/><key>NSCameraUsageDescription</key><string>Camera</string><key>NSMicrophoneUsageDescription</key><string>Voice</string><key>NSPhotoLibraryAddUsageDescription</key><string>Photo</string><key>CFBundleExecutable</key><string>InTouch</string><key>CFBundleIdentifier</key><string>com.intouch.look</string><key>CFBundleName</key><string>InTouch</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>CFBundleShortVersionString</key><string>1</string><key>MinimumOSVersion</key><string>15.0</string><key>UILaunchScreen</key><dict/><key>UIDeviceFamily</key><array><integer>1</integer></array></dict></plist>
P
codesign -s - $B
xcrun simctl bootstatus $D | tail -2
xcrun simctl uninstall $D com.intouch.look || true
xcrun simctl install $D $B
xcrun simctl privacy $D grant microphone com.intouch.look || true
xcrun simctl privacy $D grant photos-add com.intouch.look || true
xcrun simctl io $D recordVideo --codec h264 --force /tmp/$2.mov & R=$!
trap 'kill -INT $R 2>/dev/null; cp ~/Library/Logs/DiagnosticReports/InTouch*.ips look/out/ 2>/dev/null' EXIT
sleep 3; ok=; for i in 1 2 3; do date +%T; if xcrun simctl launch $D com.intouch.look; then ok=1; break; fi; sleep 12; ls ~/Library/Logs/DiagnosticReports | tail -5; done
[ -n "$ok" ] || exit 1
T="$(xcrun simctl get_app_container $D com.intouch.look data)/Documents/steps.txt"
B=0; for i in $(seq 360); do sleep 0.5; grep -q DONE "$T" 2>/dev/null && break; N=$(cat "${T%steps.txt}now.txt" 2>/dev/null | grep -o "HOME [0-9]" | tail -c 2 || true); if [ -n "$N" ] && [ "$N" != "$B" ]; then B=$N; sleep 2.5; xcrun simctl launch $D com.intouch.look; fi; done; cat "$T" || true
rm -rf look/out/k492; if ls "${T%steps.txt}"k492-*.png >/dev/null 2>&1; then mkdir -p look/out/k492; cp "${T%steps.txt}"k492-*.png look/out/k492/; fi
xcrun simctl spawn $D launchctl list | grep intouch.look || echo "NOT RUNNING"
xcrun simctl io $D screenshot /tmp/$2.png || true
kill -INT $R; wait $R || true
# a moving wallpaper makes the raw recording too big for the repository
rm -f /tmp/$2-small.m4v; avconvert -p Preset1280x720 -s /tmp/$2.mov -o /tmp/$2-small.m4v --replace || true
rm -f look/out/$2.mov; if [ -s /tmp/$2-small.m4v ]; then cp /tmp/$2-small.m4v look/out/$2.mov; else cp /tmp/$2.mov look/out/; fi
[ $(stat -f %z look/out/$2.mov) -lt 95000000 ] || rm -f look/out/$2.mov
cp /tmp/$2.png look/out/ || true; ls -la look/out
