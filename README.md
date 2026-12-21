<p align="center">
  <img src="App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="112" alt="TGYou 应用图标">
</p>

<h1 align="center">TGYou</h1>

<p align="center">
  天津工业大学非官方 iPhone 校园助手<br>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-17%2B-27272A?logo=apple" alt="iOS 17 及以上">
  <a href="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/ios.yml"><img src="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/ios.yml/badge.svg?branch=main" alt="iOS 构建与测试"></a>
  <a href="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/ipa.yml"><img src="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/ipa.yml/badge.svg?branch=main" alt="未签名 IPA 构建"></a>
  <a href="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/security.yml"><img src="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/security.yml/badge.svg?branch=main" alt="敏感信息扫描"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-7655C9" alt="MIT License"></a>
</p>
<p align="center">
  <a href="https://github.com/hitmannnnnnnn/TGYou/actions/runs/50631194704"><strong>下载 2.1.101 未签名 IPA</strong></a>　·　<a href="#安装与使用">安装说明</a>　·　<a href="https://github.com/hitmannnnnnnn/TGYou/actions/workflows/ipa.yml">全部构建</a>
</p>

## 主要功能

在「我的 → 外观 → 主题」中可选 **天工紫、深色、浅色**。天工紫跟随系统明暗变化，首页和各服务页面使用统一的单色图标。

### 📅 课表与学习

- **每周课表**　切换教学周，查看课程、教师和教室。支持手动加课、记录调停课、添加笔记和作业提醒。
- **今日日程**　桌面小组件只显示正在进行和接下来的课程。锁屏实时活动和灵动岛可显示上课状态。
- **我的待办**　登录学习通后查看未完成作业、剩余时间，点开进入作业页。
- **教务查询**　查看成绩、绩点和考试安排，也可以在好友授权后查看对方的课表。

### 📚 找个地方自习

**空闲教室**支持东区和西区，可查今天、明天、后天或自选日期。想在同一间教室连上两节自习，切到「按节次」并勾选两节，就能找到两个时段都空闲的教室。

**图书馆座位**支持按时段查看座位图、选择空位、预约和管理已有预约。

### 🏠 校园生活

| 服务 | 可以做什么 |
| --- | --- |
| 宿舍电费 | 查看剩余电量、近 14 天用电趋势和近 7 天日均用电量 |
| U净 | 查看余额、扫码取水、激活洗浴、洗衣下单、接收洗衣结束提醒和连接吹风机 |
| 快递取件 | 切换拼多多、淘宝、京东和顺丰的取件码，查看包裹信息 |
| 数据管理 | 在本机备份和恢复数据，导入兼容的 Android 端备份 |

## 安装与使用

需要 **iOS 17 或更高版本**。GitHub 提供未签名 IPA，安装前需要自行签名。

1. 登录 GitHub，打开 [本次构建](https://github.com/hitmannnnnnnn/TGYou/actions/runs/50631194704)，在页面底部的 **Artifacts** 下载 `TGYou-unsigned-ipa`。
2. 解压后按下表选择安装包。构建产物保留 **14 天**，过期后可在 [构建列表](https://github.com/hitmannnnnnnn/TGYou/actions/workflows/ipa.yml) 查找更新的成功构建。
3. 签名安装后，使用教务账号登录并输入图形验证码，即可同步课表。

| 安装包 | 适用情况 |
| --- | --- |
| `TGYou-unsigned-nowidget.ipa` | 普通侧载，包含主应用，不含小组件 |
| `TGYou-unsigned.ipa` | 包含小组件和实时活动，签名需支持扩展与 App Groups |

> [!TIP]
> 安装完整版后，先打开 TGYou 同步一次课表，再长按主屏幕添加「今日日程」小组件。

## 数据与隐私

TGYou 采用纯客户端架构，手机直接访问学校和第三方平台。课表、设置和缓存保存在本机，教务密码经加密保存，密钥由 iOS 钥匙串管理。U净 和快递平台等服务需要单独登录。

提交 [Issue](https://github.com/hitmannnnnnnn/TGYou/issues) 时，请注明设备型号、系统版本和复现步骤。

## 致谢

特别感谢以下项目及其作者对 TGYou 的支持。

- **[SchedR](https://github.com/Alansmaolt/SchedR/)** · [@Alansmaolt](https://github.com/Alansmaolt)<br>
  TGYou 从 [SchedR Android](https://gitee.com/A3238267611/SchedR) 移植而来。感谢作者开源校园服务的实现，为 iOS 版打下基础。
- **[XDYou](https://github.com/BenderBlog/traintime_pda)** · [@BenderBlog](https://github.com/BenderBlog)<br>
  感谢 XDYou 项目创始人对 TGYou 开发的帮助与支持。

也感谢 [MaShangQu-APP](https://github.com/njpemo/MaShangQu-APP) 提供快递聚合实现参考（[原项目许可](App/Resources/express/LICENSE-MaShangQu.txt)），以及 [Python-Apple-support](https://github.com/beeware/Python-Apple-support) 提供 Apple 平台的 Python 运行时。

---

**开发者入口**　[构建与测试](docs/BUILD.md) · [教室查询](docs/CLASSROOM-NETWORK.md) · [快递模块](docs/EXPRESS.md) · [MIT 许可证](LICENSE)
