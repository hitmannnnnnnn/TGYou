<p align="center">
  <img src="App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="112" alt="TGYou 应用图标">
</p>

<h1 align="center">TGYou</h1>

<p align="center">天津工业大学的非官方 iPhone 校园助手 · iOS 17 及以上</p>

## 主要功能

| 场景 | 功能 |
| --- | --- |
| 课程与日程 | 同步课表、查询成绩、查看好友课表，通过桌面小组件和实时活动查看课程 |
| 自习与预约 | 按教学楼或节次查空闲教室，查看并预约图书馆座位 |
| 宿舍生活 | 查询剩余电量和用电趋势，使用 U净 取水、洗澡、洗衣和吹风机 |
| 快递取件 | 集中查看多个平台的取件码 |

## 安装

在 [GitHub Actions](https://github.com/hitmannnnnnnn/TGYou/actions/workflows/ipa.yml) 打开最近一次成功的构建，从 **Artifacts** 下载并解压 `TGYou-unsigned-ipa`。两个安装包均需自行签名。

- **普通侧载**优先选 `TGYou-unsigned-nowidget.ipa`。
- **需要小组件**请选 `TGYou-unsigned.ipa`，签名需支持扩展和 App Groups。

## 数据与隐私

TGYou 没有自建业务服务器。手机直接连接学校或第三方平台，部分功能需要单独登录。教务密码在本机加密保存，密钥由系统钥匙串管理。

[反馈问题](https://github.com/hitmannnnnnnn/TGYou/issues)时，请遮挡学号、手机号、取件码等个人信息，切勿上传密码、登录凭证或原始抓包文件。

## 致谢

特别感谢 [XDYou](https://github.com/BenderBlog/traintime_pda) 项目创始人 [@BenderBlog](https://github.com/BenderBlog) 对 TGYou 的支持！

TGYou 基于 [SchedR Android](https://gitee.com/A3238267611/SchedR) 移植，快递功能参考了 [MaShangQu-APP](https://github.com/njpemo/MaShangQu-APP)（[原项目许可](App/Resources/express/LICENSE-MaShangQu.txt)），内嵌 Python 运行时由 [Python-Apple-support](https://github.com/beeware/Python-Apple-support) 提供。

---

[开发与构建](docs/BUILD.md) · [MIT 许可证](LICENSE)
