# DYNext

独立开发的 iOS 越狱版抖音 Tweak，采用 Objective-C / Logos / Theos。仓库名为 Dy-dy-，项目暂定名 DYNext。

> **当前状态：0.1.0 开发脚手架。不是 DYIns / DYKiller / DYYY / Huami 的完整替代品，尚未完成真机验证。**

## 目标
- 将可合法复用的公开功能逐项迁移为可审查、可维护的独立实现。
- 模块化：界面、主页、评论、聊天显示、直播显示、媒体工具、隐私审计、兼容性。
- 所有功能明确开关；账号动作必须由用户主动触发。
- 不采集 Cookie、Token、密码、请求正文或设备标识，不做隐蔽遥测。
- 提供 Theos rootless / rootful 构建工作流。

## 参考来源与迁移边界
- DYIns：用户提供的编译二进制，仅用于功能盘点和安全审查；不复制二进制代码或声称恢复原始源码。
- DYKiller、DYYY、Huami DYYY：作为公开项目研究来源。迁移任何代码前必须核实具体 commit、许可证、版权声明和兼容义务，并记录在 [第三方声明](THIRD_PARTY_NOTICES.md)。
- 不绕过授权、不伪造会员状态、不窃取账号凭据；自动关注/点赞/批量操作不纳入默认功能。

## 当前实现
- 仅在 `com.ss.iphone.ugc.Aweme` 进程加载。
- 中央配置、模块注册器、被动网络审计占位模块。
- Preferences 设置页基础结构。
- GitHub Actions rootless / rootful 构建任务。

## 构建
安装 Theos 与可用 iOS SDK：
```sh
make package
THEOS_PACKAGE_SCHEME=rootless make package
THEOS_PACKAGE_SCHEME=rootful make package
```

## 开发路线
见 [功能迁移矩阵](docs/FEATURE-MIGRATION.md)、[DYIns 盘点](docs/DYINS-MIGRATION.md) 和 [发布检查表](tests/RELEASE_CHECKLIST.md)。

## 安全
漏洞报告请勿包含密码、Cookie、Token 或个人账号数据。详见 [SECURITY.md](SECURITY.md)。

## 许可证
本仓库原创代码采用 MIT。第三方代码仍受其各自许可证约束；本仓库许可证不会覆盖第三方作品。
