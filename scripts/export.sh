#!/bin/bash
set -euo pipefail
umask 077
export AUTH="$RUNNER_TEMP/AuthKey_$KID.p8"
trap 'rm -f "$AUTH"' EXIT
if [[ "$KEY" == *"BEGIN PRIVATE KEY"* ]]; then
  printf '%b\n' "$KEY" > "$AUTH"
else
  printf %s "$KEY" | base64 -D > "$AUTH"
fi
unset KEY
openssl pkcs8 -topk8 -nocrypt -in "$AUTH" -out "$AUTH.clean"
mv "$AUTH.clean" "$AUTH"
test -s "$AUTH"
python3 - <<'PY'
import os,plistlib
plistlib.dump(dict(method='app-store-connect',teamID=os.environ['TEAM'],signingStyle='manual',signingCertificate='Apple Distribution',provisioningProfiles=dict(line.strip().split('=') for line in open(os.environ['PROFILES'])),manageAppVersionAndBuildNumber=False,testFlightInternalTestingOnly=False),open('options.plist','wb'))
PY
xcodebuild -exportArchive -archivePath build/TGYou.xcarchive -exportPath build/export -exportOptionsPlist options.plist

ipa=(build/export/*.ipa)
test -f "${ipa[0]}"
ditto -x -k "${ipa[0]}" audit
python3 scripts/verify_release.py
export API_PRIVATE_KEYS_DIR="$RUNNER_TEMP"
xcrun altool --upload-app -f "${ipa[0]}" -t ios --apiKey "$KID" --apiIssuer "$ISS" > "$RUNNER_TEMP/upload.log" 2>&1 || {
  grep -Eo 'ITMS-[0-9]+|[A-Za-z ]{3,50}\(-?[0-9]+\)' "$RUNNER_TEMP/upload.log" || true
  exit 1
}
echo '上传已完成，查询苹果处理结果'
EXTERNAL=1 POLL=1 ruby scripts/asc.rb
