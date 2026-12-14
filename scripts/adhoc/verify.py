"""归档前及导出后逐个核对应用、签名、设备和运行时。"""
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import plistlib
import subprocess
import sys


def check(ok, reason):
    if not ok:
        raise SystemExit("校验失败 " + reason)


def run(*args):
    result = subprocess.run(args, capture_output=True)
    check(result.returncode == 0, args[0] + " " + str(args[1]))
    return result.stdout


def load(path):
    return plistlib.loads(path.read_bytes())


def normalize(value):
    return value.upper().replace("-", "")


team = os.environ["TEAM"]
device = normalize(os.environ["UDID"])
targets = json.loads(Path("build/targets.json").read_text())
cert = Path("build/distribution.der").read_bytes()
check(bool(device) and bool(team), "设备与团队")
run("openssl", "x509", "-inform", "der", "-in", "build/distribution.der", "-checkend", "0", "-noout")


def verify_profile(path, ident, signed=None):
    target = targets[ident]
    profile = plistlib.loads(run("security", "cms", "-D", "-i", path))
    check(profile["TeamIdentifier"] == [team] and not profile.get("ProvisionsAllDevices")
          and profile["Name"] == target["profile"], "团队或描述文件不匹配")
    check([normalize(v) for v in profile["ProvisionedDevices"]] == [device], "授权设备不匹配")
    check(profile["DeveloperCertificates"] == [cert], "证书绑定")
    expiration = profile["ExpirationDate"].replace(tzinfo=timezone.utc)
    check(expiration > datetime.now(timezone.utc), "描述文件已过期")
    source = load(Path(target["ent"])) if target["ent"] else {}
    for ent in [profile["Entitlements"]] + ([signed] if signed is not None else []):
        check(ent["application-identifier"] == team+"."+ident and
              ent["com.apple.developer.team-identifier"] == team and
              not ent.get("get-task-allow"), "应用标识或调试权限")
        for key, value in source.items():
            check(ent.get(key) == value, "权限不符 " + key)
    print("验证通过", ident, "设备、证书、权限及有效期", expiration.isoformat())


if sys.argv[1] == "prepare":
    for ident, target in targets.items():
        verify_profile(Path(target["path"]), ident)
    options = dict(method="release-testing", teamID=team, signingStyle="manual",
                   signingCertificate="Apple Distribution", destination="export",
                   provisioningProfiles={k: v["profile"] for k, v in targets.items()})
    Path("build/export.plist").write_bytes(plistlib.dumps(options))
    sys.exit(0)

app = Path("audit/Payload/TGYou.app")
check(app.is_dir(), "主应用")
run("codesign", "--verify", "--deep", "--strict", app)
found = set()
for obj in [app, *app.rglob("*.appex"), *app.rglob("*.app")]:
    info = load(obj/"Info.plist")
    ident = info["CFBundleIdentifier"]
    check(ident in targets and ident not in found, "未知或重复目标")
    found.add(ident)
    check(info["CFBundleVersion"] == os.environ["BUILD"] and
          info["CFBundleShortVersionString"] == targets[ident]["version"], "版本号")
    signed = plistlib.loads(run("codesign", "-d", "--entitlements", ":-", obj))
    verify_profile(obj/"embedded.mobileprovision", ident, signed)
check(found == set(targets), "扩展丢失")
binaries = set()
for obj in [app, *app.rglob("*.framework"), *app.rglob("*.appex"), *app.rglob("*.app")]:
    binary = obj/load(obj/"Info.plist")["CFBundleExecutable"]
    check(binary.is_file(), "缺失可执行文件")
    binaries.add(binary)
for file in app.rglob("*"):
    if not file.is_file():
        continue
    with file.open("rb") as f:
        magic = f.read(4)
    if magic in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xce\xfa\xed\xfe", b"\xca\xfe\xba\xbf"):
        binaries.add(file)
for file in binaries:
    check(run("lipo", "-archs", file).strip()==b"arm64" and
          b"platform IOS\n" in run("xcrun", "vtool", "-show-build", file), "非真机 Mach-O")
    run("codesign", "--verify", "--strict", file)
    Path("codesign0").unlink(missing_ok=True)
    run("codesign", "-d", "--extract-certificates", file)
    check(Path("codesign0").read_bytes() == cert, "动态库签名证书不匹配")
mods = sorted(Path("Frameworks/Python.xcframework/ios-arm64/lib-arm64/python3.12/lib-dynload").glob("*.so"))
check(len(mods)==66 and len(list((app/"Frameworks").glob("PyExt*.framework")))==66, "扩展数量")
for mod in mods:
    name = mod.name.split(".")[0]
    fw = "PyExt"+name.replace("_", "X")
    binary = app/"Frameworks"/(fw+".framework")/fw
    check(binary in binaries and b"_PyInit_"+name.encode() in binary.read_bytes(), "模块入口 "+name)
check(not list(app.rglob("*.so")) and not list(app.rglob("lib-dynload-sim")), "残留模拟器或裸扩展")
check(app/"Frameworks/Python.framework/Python" in binaries and
      (app/"pyhome/lib/python3.12/encodings/__init__.py").is_file(), "Python 运行时")
for src in Path("App/Resources/python").iterdir():
    if src.suffix in (".py", ".json"):
        check((app/"python"/src.name).read_bytes()==src.read_bytes(), "Python 资源")
ipa, = Path("build/export").glob("*.ipa")
print("验证通过", len(binaries), "个真机二进制，66 个 Python 模块，主应用及全部扩展")
print("IPA SHA256", hashlib.sha256(ipa.read_bytes()).hexdigest())
