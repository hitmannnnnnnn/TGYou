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
python3 - <<'PY'
import os,plistlib
plistlib.dump(dict(method='app-store-connect',teamID=os.environ['TEAM'],signingStyle='automatic',manageAppVersionAndBuildNumber=False,testFlightInternalTestingOnly=True),open('options.plist','wb'))
PY
xcodebuild -exportArchive -archivePath build/TGYou.xcarchive -exportPath build/export -exportOptionsPlist options.plist -allowProvisioningUpdates -authenticationKeyPath "$AUTH" -authenticationKeyID "$KID" -authenticationKeyIssuerID "$ISS"
