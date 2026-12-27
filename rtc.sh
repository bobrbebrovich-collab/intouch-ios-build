# rtc.sh <slice>: the open sound engine for calls (WebRTC, BSD licence, built by github.com/stasel/WebRTC) goes to /tmp/rtc
set -e
curl -sSfL --retry 4 -o /tmp/rtc.zip https://github.com/stasel/WebRTC/releases/download/149.0.0/WebRTC-M149.xcframework.zip
echo "79c5a3e49a68de30a99baabaf5b4c0067dd7a0b66fdd4b8afb8ec337e746abba  /tmp/rtc.zip" | shasum -a 256 -c -
rm -rf /tmp/rtc /tmp/rtcx; unzip -q /tmp/rtc.zip "WebRTC.xcframework/$1/*" -d /tmp/rtcx; mv "/tmp/rtcx/WebRTC.xcframework/$1" /tmp/rtc
