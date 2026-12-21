#!/usr/bin/env bash
# AlipaySDK-iOS 15.8.30, 支付宝官方发布包
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl --fail --silent --show-error --location --retry 3 --proto '=https' \
  'https://mdn.alipayobjects.com/mobilecashier_res/afts/file/lEoLQ64WOGAAAAAAAAAAAAAADnW6AQBr' -o "$tmp/sdk.zip"
echo "9391ce3555c86321d19a67eaf6b8a04702582476a90e19e3b75e141a33d98e70  $tmp/sdk.zip" | shasum -a 256 -c -
mkdir -p Frameworks
unzip -qo "$tmp/sdk.zip" 'AlipaySDK.xcframework/*' 'AlipaySDK.bundle/*' -d Frameworks
