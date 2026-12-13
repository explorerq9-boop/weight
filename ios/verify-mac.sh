#!/bin/bash
# No signing account or physical device is used. All records live on a new disposable simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/ios-results"
mkdir -p "$out"
build=$(mktemp -d "${TMPDIR:-/tmp}/qingqing.XXXXXXXX")
udid=''
cleanup() {
  if [[ -n "$udid" ]]; then
    python3 - "$udid" <<'PY'
import subprocess, sys
for action in ("shutdown","delete"):
    try: subprocess.run(["xcrun","simctl",action,sys.argv[1]],timeout=25,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    except subprocess.TimeoutExpired: print("Simulator cleanup timed out", action)
PY
  fi
  if [[ -d "$build" && "$build" == */qingqing.???????? ]]; then
    rm -rf -- "$build"
  fi
}
trap cleanup EXIT
report() { echo "$*" | tee -a "$out/check.txt"; }
mode=${1:-all}
case "$mode" in
  all|iphone) xcodebuild -version | tee "$out/check.txt" ;;
  simulator) xcodebuild -version | tee -a "$out/check.txt" ;;
  *) echo 'Usage: bash ios/verify-mac.sh [iphone|simulator]' >&2; exit 2 ;;
esac
project=(-project ios/QingQing.xcodeproj -scheme QingQing -derivedDataPath "$build")
for f in ios/QingQing/Info.plist ios/QingQing/PrivacyInfo.xcprivacy; do plutil -lint "$f"; done
if [[ "$mode" != "simulator" ]]; then
xcodebuild "${project[@]}" -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO -quiet build
app="$build/Build/Products/Release-iphoneos/QingQing.app"
test -x "$app/QingQing"
test -f "$app/Assets.car"
test -f "$app/PrivacyInfo.xcprivacy"
cmp "$app/www/index.html" www/index.html
xcrun lipo -archs "$app/QingQing" | grep -w arm64
report "PASS: unsigned iPhone arm64 release with bundled UI $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Info.plist")"
fi
if [[ "$mode" == "iphone" ]]; then exit 0; fi
# Ask simctl which runtimes and matching devices are actually installed.
pair=$(xcrun simctl list --json | python3 -c '
import json, sys
catalog = json.load(sys.stdin)
for runtime in sorted(catalog["runtimes"], key=lambda x:tuple(int(p) for p in x["version"].split(".")), reverse=True):
    key = runtime["identifier"]
    if ".iOS-" not in key or not runtime.get("isAvailable") or int(runtime["version"].split(".")[0]) < 16:
        continue
    phones = [d.get("deviceTypeIdentifier") for d in catalog["devices"].get(key,[]) if d.get("isAvailable") and d.get("name","").startswith("iPhone")]
    phones += [d["identifier"] for d in runtime.get("supportedDeviceTypes",[]) if "iPhone" in d["identifier"]]
    phones = [p for p in phones if p]
    if phones:
        print(next((p for p in phones if p.endswith(("iPhone-16","iPhone-17","iPhone-15"))),phones[0]),key)
        break
else:
    sys.exit("Install an iOS simulator runtime in Xcode before testing.")
')
read -r phone runtime <<< "$pair"
udid=$(xcrun simctl create "QingQing-Test-$$" "$phone" "$runtime")
report "Simulator: $phone ($runtime)"
xcrun simctl boot "$udid"
bundle="cn.qingqing.diary.citest"
xcodebuild "${project[@]}" -configuration Debug -destination "platform=iOS Simulator,id=$udid" PRODUCT_BUNDLE_IDENTIFIER="$bundle" -quiet build
sim="$build/Build/Products/Debug-iphonesimulator/QingQing.app"
cmp "$sim/www/index.html" www/index.html
report "PASS: simulator build"
python3 - "$udid" <<'PY'
import subprocess, sys
subprocess.run(["xcrun","simctl","bootstatus",sys.argv[1],"-b"],check=True,timeout=300)
PY
xcrun simctl install "$udid" "$sim"
run_check() {
  local what="$1"
  shift
  xcrun simctl launch "$udid" "$bundle" -QingQingSmoke "$@" -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN
  local data marker
  data=$(xcrun simctl get_app_container "$udid" "$bundle" data)
  marker="$data/Library/Caches/qq-$what.ok"
  for ((i=0;i<60;i++)); do
    if [[ -s "$marker" ]] && grep -q '^OK' "$marker"; then
      sleep 2
      xcrun simctl io "$udid" screenshot "$out/$what.png"
      report "PASS: $what"
      return 0
    fi
    sleep 1
  done
  xcrun simctl io "$udid" screenshot "$out/$what-timeout.png" || true
  report "FAIL: $what did not complete"
  return 1
}
run_check seed -QingQingSeed
xcrun simctl terminate "$udid" "$bundle"
xcrun simctl ui "$udid" appearance dark
run_check reopen
report 'PASS: 62.9 kg persisted across app launches.'
