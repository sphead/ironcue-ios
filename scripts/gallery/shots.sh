#!/bin/bash
# Pictures of every page in the simulator (test data only). Run after the simulator build.
set -u
APP=build/Build/Products/Debug-iphonesimulator/Ironcue.app; ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Info.plist"); OUT=${OUT:-shots}; mkdir -p "$OUT"
/usr/libexec/PlistBuddy -c "Add :NSAppTransportSecurity dict" "$APP/Info.plist" 2>/dev/null; /usr/libexec/PlistBuddy -c "Add :NSAppTransportSecurity:NSAllowsLocalNetworking bool true" "$APP/Info.plist"
python3 scripts/gallery/fake_api.py 2> "$OUT/api.log" & API=$!
for i in $(seq 30); do curl -sf http://127.0.0.1:8787/test/solo && break; sleep 1; done; THEME=${THEME:-dark}
TOKEN=$(python3 -c "import json;print(json.load(open('scripts/gallery/people.json'))['token'])"); USER_ID=$(python3 -c "import json;print(json.load(open('scripts/gallery/people.json'))['userId'])")
DEV=$(xcrun simctl create shots "$(xcrun simctl list devicetypes | grep -o "^iPad[^(]*([A-Z0-9]*)" | head -1)"); xcrun simctl boot "$DEV"; xcrun simctl bootstatus "$DEV" -b >/dev/null
xcrun simctl ui "$DEV" appearance $THEME; xcrun simctl install "$DEV" "$APP"
shot() { # name, end?, wait
  M="$(xcrun simctl get_app_container "$DEV" "$ID" data)/Documents/gallery.txt"; rm -f "$M"
  xcrun simctl launch --terminate-running-process "$DEV" "$ID" -gallery "$1" -galleryEnd "$2" -galleryToken "$TOKEN" -galleryUser "$USER_ID" -AppleLanguages "(en)" -AppleLocale en_CA >/dev/null || echo "LAUNCH FAILED $1"
  for i in $(seq 60); do [ -s "$M" ] && break; sleep 1; done
  if [ -s "$M" ]; then echo "$2 $(cat "$M"), after $i s" >> "$OUT/times.log"; else echo "$2 $1 NOT SHOWN" >> "$OUT/times.log"; sample "$(pgrep -f "Ironcue.app/Ironcue" | head -1)" 2 2>/dev/null | grep -m 60 -E "^ +[+!:| ]*[0-9]+ " | cut -c1-260 > "$OUT/hang-$1.log"; fi
  sleep "$3"; f="$OUT/$1$([ "$2" = YES ] && echo -end).png"; xcrun simctl io "$DEV" screenshot "$f" >/dev/null 2>&1
  xcrun simctl spawn "$DEV" launchctl list | grep -q "$ID" || echo "CRASHED $1"
  sips -Z 900 -s format jpeg "$f" --out "${f%.png}.jpg" >/dev/null && rm "$f"
}
shot new-home NO 25
for p in ${PAGES:-new-home new-you new-history new-community home train progress history community you today workout finish programs quiz routine picker howto exercise own plates ask strength records badges badge level founder goals goal-new muscles recovery month balance review share-week detail settings training look health data help account delete body privacy notifications pro invite edit-profile crew crew-manage welcome recap compete challenges boards friends requests together duel compare make search saved shared report person bell post comments copy join offline celebrate one-set rest composer signin splash-1 splash-2 splash-3 kit1 kit2}; do
  case $p in new-*) ;; gift-ready) curl -sf http://127.0.0.1:8787/test/gift-ready >/dev/null;; gift-on|gift-pro) curl -sf http://127.0.0.1:8787/test/gift-on >/dev/null;; gift-end) curl -sf http://127.0.0.1:8787/test/gift-end >/dev/null;; *) curl -sf http://127.0.0.1:8787/test/full >/dev/null;; esac
  case $p in home|progress|community|exercise|one-set|rest|celebrate) w=6;; *) w=3;; esac; shot "$p" NO $w
  case $p in home|train|progress|history|community|you|today|records|badges|goals|balance|review|detail|training|data|privacy|notifications|pro|invite|edit-profile|crew|crew-manage|compete|challenges|boards|friends|compare|person|post|copy|muscles|celebrate|composer|kit1|kit2|exercise|records) shot "$p" YES 7;; esac
done
kill $API
ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i ironcue | head
