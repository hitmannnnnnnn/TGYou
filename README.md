<p align="center">
  <img src="App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="112" alt="TGYou 应用图标">
</p>

<h1 align="center">TGYou</h1>

<p align="center">
  天津工业大学非官方 iPhone 校园助手<br>
  查课表、找空教室、约座位、看电费，常用服务从同一个首页打开。
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-17%2B-27272A?logo=apple" alt="iOS 17 及以上">
  <a href="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/ios.yml"><img src="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/ios.yml/badge.svg?branch=main" alt="iOS 构建与测试"></a>
  <a href="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/ipa.yml"><img src="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/ipa.yml/badge.svg?branch=main" alt="未签名 IPA 构建"></a>
  <a href="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/security.yml"><img src="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/security.yml/badge.svg?branch=main" alt="敏感信息扫描"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-7655C9" alt="MIT License"></a>
</p>
<p align="center">
  <a href="#主要功能">主要功能</a>　·　<a href="#安装与使用">安装说明</a>　·　<a href="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/ipa.yml?query=branch%3Amain+is%3Asuccess"><strong>下载未签名 IPA</strong></a>　·　<a href="https://github.com/hitmannnnnnnn/TGYou/issues">反馈问题</a>
</p>

## 主要功能

**打开首页，先看下一节课在哪上。**「校园信息」会列出今天剩余的课程、时间和教室。绑定宿舍后，还能看到剩余电量和最近一次读表日期。

长按九宫格中的图标，拖动到常用位置，点「完成」保存。想换配色，可以在「我的 → 外观 → 主题」选择天工紫、浅色或深色。

### 课表与教务

| 功能 | 使用方法 |
| --- | --- |
| 日程表 | 按教学周查看课程、教师和教室，手动加课、记录调停课或添加笔记 |
| 上课提醒 | 设置课前提醒时间，用桌面小组件查看今日日程，在锁屏或灵动岛查看上课状态 |
| 好友课表 | 获得好友授权后，选择好友查看对方的课表 |
| 我的待办 | 登录学习通后，查看未完成作业和剩余时间 |
| 考试与成绩 | 查看考试安排，查询成绩和绩点 |

### 空闲教室

选择东区或西区，再选日期和教学楼。可以按教室查看全天空闲时段，也可以按节次筛选。例如，想连续自习两节课，勾选这两节就能找出两个时段都空闲的教室。

### 图书馆座位预约

选择日期和阅览区，设置起止时间，再打开座位图选择空位。提交后，到「我的预约」查看座位号、预约时段和签到入口。

### 校园生活

| 服务 | 可以做什么 |
| --- | --- |
| 宿舍电费 | 查看近 14 天用电趋势和近 7 天日均用电量。点「缴费」查看指引，前往企业微信完成缴费 |
| U 净 | 查询余额、充值、扫码取水、激活洗浴、洗衣下单和查看订单 |
| 快递取件 | 切换拼多多、淘宝、京东和顺丰，查看包裹信息。轻点身份码可横屏放大 |
| 发现 | 查看本周课程统计，使用专注计时、考研院校库和「今天吃什么」 |

## 安装与使用

需要 **iOS 17 或更高版本**。GitHub 提供的 IPA 需要自行签名。

1. 登录 GitHub，打开 [主分支成功构建列表](https://github.com/hitmannnnnnnn/TGYou/actions/workflows/ipa.yml?query=branch%3Amain+is%3Asuccess)，选择最近一次成功的构建。
2. 在页面底部的 **Artifacts** 下载 `TGYou-unsigned-ipa`，解压后按下表选择安装包。每次构建的下载文件保留 14 天。
3. 签名安装后，使用教务账号登录，按提示输入验证码并同步课表。

| 安装包 | 适用情况 |
| --- | --- |
| `TGYou-unsigned-nowidget.ipa` | 普通侧载，包含主应用，不含小组件 |
| `TGYou-unsigned.ipa` | 包含小组件和实时活动，签名需支持扩展与 App Groups |

> [!TIP]
> 安装完整版后，先打开 TGYou 同步一次课表，再长按主屏幕添加「今日日程」小组件。

## 数据与隐私

TGYou 采用纯客户端架构，手机直接访问学校和第三方平台。课表、设置和缓存保存在本机，教务密码经加密保存，密钥由 iOS 钥匙串管理。U净 和快递平台等服务需要单独登录。

在「我的 → 关于此应用 → 备份与恢复」可以备份本机数据，或导入兼容的 Android 端备份。

提交 [Issue](https://github.com/hitmannnnnnnn/TGYou/issues) 时，请注明设备型号、系统版本和复现步骤。公开截图前，请遮住姓名、学号、取件码等个人信息。

## 致谢

特别感谢以下项目及其作者对 TGYou 的支持。

- **[SchedR](https://github.com/Alansmaolt/SchedR/)** · [@Alansmaolt](https://github.com/Alansmaolt)<br>
  TGYou 从 [SchedR Android](https://gitee.com/A3238267611/SchedR) 移植而来。感谢作者开源校园服务的实现，为 iOS 版打下基础。
- **[XDYou](https://github.com/BenderBlog/traintime_pda)** · [@BenderBlog](https://github.com/BenderBlog)<br>
  感谢 XDYou 项目创始人对 TGYou 开发的帮助与支持。

也感谢 [MaShangQu-APP](https://github.com/njpemo/MaShangQu-APP) 提供快递聚合实现参考（[原项目许可](App/Resources/express/LICENSE-MaShangQu.txt)），以及 [Python-Apple-support](https://github.com/beeware/Python-Apple-support) 提供 Apple 平台的 Python 运行时。

---

**开发者入口**　[构建与测试](docs/BUILD.md) · [教室查询](docs/CLASSROOM-NETWORK.md) · [快递模块](docs/EXPRESS.md) · [MIT 许可证](LICENSE)
