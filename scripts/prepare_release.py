import pathlib, plistlib, subprocess, shutil, os
from pathlib import Path
def check(condition):
    if not condition:
        raise RuntimeError("扩展布局或架构不符合要求")
home = Path("App/Resources/pyhome/lib/python3.12")
device, sim = home/"lib-dynload", home/"lib-dynload-sim"
mods = sorted(device.glob("*.so"))
check(len(mods)==66 and all(p.name.endswith("-iphoneos.so") for p in mods))
check(any(device.glob("math.*.so")) and any(sim.glob("*-iphonesimulator.so")))
check(not list(sim.glob("*-iphoneos.so")))
shutil.rmtree(sim)
out = Path("Frameworks")
spec = Path("project.yml")
source = spec.read_text()
entries = []
for p in mods:
    mod = p.name.split(".")[0]
    name = "PyExt" + mod.replace("_","X")
    fw = out / (name+".framework")
    fw.mkdir()
    binary = fw/name
    check(subprocess.check_output(["lipo","-archs",p]).strip()==b"arm64")
    check(b"platform IOS\n" in subprocess.check_output(["xcrun","vtool","-show-build",p]))
    shutil.move(p,binary)
    subprocess.run(["install_name_tool","-id",f"@rpath/{fw.name}/{name}",binary],check=True)
    info=dict(CFBundleExecutable=name,CFBundleName=name,CFBundleIdentifier="org.python.tgyou."+name,
              CFBundlePackageType="FMWK",CFBundleVersion="1",CFBundleShortVersionString="1.0",
              CFBundleSupportedPlatforms=["iPhoneOS"],MinimumOSVersion="17.0",CFBundleInfoDictionaryVersion="6.0")
    (fw/"Info.plist").write_bytes(plistlib.dumps(info))
    privacy = dict(NSPrivacyTracking=False, NSPrivacyTrackingDomains=[], NSPrivacyCollectedDataTypes=[],
                   NSPrivacyAccessedAPITypes=[])
    (fw/"PrivacyInfo.xcprivacy").write_bytes(plistlib.dumps(privacy))
    entries.append(f"      - framework: {fw}\n        embed: true\n        codeSign: true\n        link: false\n")
marker="      - framework: Frameworks/Python.xcframework"
check(source.count(marker)==1)
spec.write_text(source.replace(marker,"".join(entries)+marker))
print("模块检查通过，66 个真机扩展已转为独立框架")
