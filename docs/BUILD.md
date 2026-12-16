# TGYou 开发与验证

## 技术栈

| 部分 | 实现 |
| --- | --- |
| 界面 | SwiftUI，iOS 17+，Swift 5.10 |
| 教务协议与解析 | 内嵌 CPython 3.12，通过 C / Swift 桥调用 |
| 工程生成 | XcodeGen，`project.yml` 是工程配置来源，生成的 `.xcodeproj` 不入库 |
| 存储 | JSON 原子写入、Keychain、App Group |
| 系统能力 | WidgetKit、UserNotifications、VisionKit、WebKit |
| 验证与交付 | GitHub Actions 负责模拟器编译与测试、Python 协议自检、真机 IPA 构建 |

不使用 SPM 或 CocoaPods，不引入第三方 Swift 依赖。Python 运行时通过 [Python-Apple-support](https://github.com/beeware/Python-Apple-support) 准备。

## 本地构建

需要 macOS、Xcode 16+ 和 XcodeGen。

```bash
brew install xcodegen
bash scripts/fetch-python.sh
xcodegen generate
open TGYou.xcodeproj
```

公开源码不包含教室目录明文。完整构建和私有目录回归测试需要维护者授权的目录资源，可信 CI 使用 `CLASSROOM_CATALOG_KEY` Secret 运行 `scripts/classroom-catalog.ps1` 恢复。Fork 不会继承该 Secret，不能直接复现完整空闲教室功能。请勿将密钥或目录明文提交到仓库。

### Swift 编译与测试

```bash
xcodebuild build -project TGYou.xcodeproj -scheme TGYou \
  -destination 'platform=iOS Simulator,name=iPhone 16' CODE_SIGNING_ALLOWED=NO
xcodebuild test -project TGYou.xcodeproj -scheme TGYou \
  -destination 'platform=iOS Simulator,name=iPhone 16' CODE_SIGNING_ALLOWED=NO
```

Python 协议自检可在 Windows、macOS 或 Linux 运行，完整自检需要先恢复私有测试资源。

```bash
# macOS / Linux
PYTHONPATH="$PWD/App/Resources/python" python Tests/python/test_urp_bridge.py
```

```powershell
# Windows PowerShell
$env:PYTHONPATH = Join-Path $PWD 'App/Resources/python'
python Tests/python/test_urp_bridge.py
```

成功末行是 `ALL PYTHON CHECKS PASSED`。外部 PR 无私有资源时，CI 会显式跳过对应私有目录检查，不将其计作完整验证。

纯文档修改不会触发 macOS 构建。详细开发约束见 [AGENTS.md](../AGENTS.md)，历史决策与后续工作见 [HANDOVER.md](../HANDOVER.md)。

## 目录结构

```text
App/
  Sources/
    Data/              模型、协议、存储、缓存与仓库
      Classroom/       空闲教室、本地分类与日期缓存
      Seat/            起止时间、占用、预约与签到
      Express/         快递平台登录、身份码与包裹
      UJing/           U净设备、余额与订单
    Features/          各业务 SwiftUI 页面
    PyBridge/          CPython 调用桥
  Resources/
    python/            教务 Python 实现
    express/           快递签名资源与许可证
Shared/                App 与小组件共享类型
Widget/                今日课程小组件
Tests/                 Swift / Python 测试及脱敏样本
private/               教室目录密文
scripts/               运行时准备、私有资源恢复等
.github/workflows/     编译、测试与 IPA 交付
project.yml            XcodeGen 工程配置
```
