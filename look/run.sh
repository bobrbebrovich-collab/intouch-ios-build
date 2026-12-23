# look/run.sh <swift file> <name>: builds a simulator copy with the stand-in page and records the script
set -e
B=/tmp/$2.app; rm -rf $B; mkdir -p $B/Web look/out
python3 - "$1" /tmp/$2.swift <<'P'
import sys
s=open(sys.argv[1]).read();a='        w.makeKeyAndVisible()\n';assert s.count(a)==1
open(sys.argv[2],'w').write(s.replace(a,a+'        Look.start(w)\n')+open('look/Look.swift').read())
P
xcrun --sdk iphonesimulator swiftc -swift-version 5 -parse-as-library -O -module-name InTouch -target x86_64-apple-ios15.0-simulator -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -framework UIKit -framework WebKit /tmp/$2.swift -o $B/InTouch 2>&1 | grep -E "error" || true
cp look/index.html $B/Web/
cat > $B/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleExecutable</key><string>InTouch</string><key>CFBundleIdentifier</key><string>com.intouch.look</string><key>CFBundleName</key><string>InTouch</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>CFBundleShortVersionString</key><string>1</string><key>MinimumOSVersion</key><string>15.0</string><key>UILaunchScreen</key><dict/><key>UIDeviceFamily</key><array><integer>1</integer></array></dict></plist>
P
codesign -s - $B
xcrun simctl uninstall $D com.intouch.look || true
xcrun simctl install $D $B
xcrun simctl io $D recordVideo --codec h264 --force /tmp/$2.mov & R=$!
sleep 3; xcrun simctl launch $D com.intouch.look; sleep 62
xcrun simctl io $D screenshot /tmp/$2.png || true
kill -INT $R; wait $R || true
cp /tmp/$2.mov look/out/; ls -la look/out
