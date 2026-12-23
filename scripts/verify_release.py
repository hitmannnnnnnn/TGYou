import os, subprocess, plistlib, hashlib
from pathlib import Path


def run(*cmd):
    return subprocess.check_output(cmd, stderr=subprocess.PIPE)


def check(ok, reason):
    if not ok:
        raise SystemExit("验证失败 " + reason)


def load(path):
    return plistlib.loads(path.read_bytes())


app = Path("audit/Payload/TGYou.app")
team = os.environ["TEAM"]
version = os.environ["BUILD"]
group = ["group.com.hitman.tgyou"]
base = "com.hitman.tgyou"
run("codesign", "--verify", "--deep", "--strict", app)
for obj, ident in [(app, base), (app/"PlugIns/TGYouWidget.appex", base+".widget")]:
    info = load(obj/"Info.plist")
    check(info["CFBundleIdentifier"] == ident and info["CFBundleVersion"] == version, "版本或标识")
    profile = plistlib.loads(run("security", "cms", "-D", "-i", obj/"embedded.mobileprovision"))
    check(profile["TeamIdentifier"] == [team] and "ProvisionedDevices" not in profile
          and not profile.get("ProvisionsAllDevices"), "分发描述文件")
    ent = plistlib.loads(run("codesign", "-d", "--entitlements", ":-", obj))
    for e in (ent, profile["Entitlements"]):
        check(e["application-identifier"] == team+"."+ident and not e.get("get-task-allow")
              and e["com.apple.developer.team-identifier"] == team
              and e["com.apple.security.application-groups"] == group, "签名权限 "+ident)
    run("codesign", "-d", "--extract-certificates", obj)
    check(Path("codesign0").read_bytes() in profile["DeveloperCertificates"], "证书绑定")
    print("验证通过", ident, info["CFBundleShortVersionString"], version)
frameworks = list((app/"Frameworks").glob("PyExt*.framework"))
check(len(frameworks)==66 and (app/"Frameworks/PyExtmath.framework/PyExtmath").is_file(), "扩展")
for fw in frameworks:
    manifest = fw/"PrivacyInfo.xcprivacy"
    check(manifest.is_file() and plistlib.loads(manifest.read_bytes()).get("NSPrivacyTracking") is False,
          "隐私清单 "+fw.name)
check(not list(app.rglob("*.so")) and not list(app.rglob("*-sim")), "残留扩展")
for obj in [app, app/"PlugIns/TGYouWidget.appex", app/"Frameworks/Python.framework", *frameworks]:
    binary = obj/load(obj/"Info.plist")["CFBundleExecutable"]
    check(run("lipo", "-archs", binary).strip()==b"arm64" and
          b"platform IOS\n" in run("xcrun","vtool","-show-build",binary), "真机架构")
    signature = subprocess.check_output(["codesign","-dvv",obj],stderr=subprocess.STDOUT)
    check(b"Authority=Apple Distribution:" in signature and
          ("TeamIdentifier="+team).encode() in signature, "分发签名")
for f in Path("App/Resources/python").iterdir():
    if f.suffix in (".py",".json"):
        check((app/"python"/f.name).read_bytes()==f.read_bytes(), "资源一致性")
print("验证通过 Apple Distribution、共享组、66 个扩展和 Python 资源", (app/"python/urp_bridge.py").stat().st_size)
