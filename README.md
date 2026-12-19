# DYNext

独立开发的 iOS 越狱版抖音 Tweak，采用 Objective-C / Logos / Theos。GitHub 仓库：`xiaotong123520/Dy-dy-`。

> **当前状态：0.2.0 开发版。** 已加入全局强调色模块、实验性评论复制清理模块、基础设置与隐私边界。尚未完成真机兼容性验证，不是 DYIns / DYKiller / DYYY / Huami 的完整替代品。

## 已实现
- 仅在抖音 bundle ID `com.ss.iphone.ugc.Aweme` 加载。
- Preferences 设置页：总开关、全局强调色、评论复制清理实验开关、被动网络审计开关。
- 全局强调色：仅在开关开启且 HEX 值有效时修改当前控制器 view 的 tintColor。
- 评论复制清理：动态检测已知评论复制类；仅在用户主动触发原生复制、且开关开启时尝试移除剪贴板中的作者前缀。目标类或方法不存在时自动停用。
- 被动网络审计当前仅写入本地状态日志，不读取网络请求。
- rootless / rootful CI 构建矩阵。

## 迁移原则
- DYIns 是用户提供的 arm64/arm64e 编译二进制，仅用于功能盘点；不嵌入二进制、不声称恢复原始源码。
- DYKiller、DYYY、Huami DYYY 作为功能研究参考。当前不直接复制其实现文件；迁移前核对具体 commit、许可证、版权声明和额外使用限制。
- 不收集 Cookie、Token、密码、请求正文或设备标识；不做隐蔽遥测。
- 不包含绕过授权、伪造会员状态、自动关注/点赞/批量账号操作。

## 构建
安装 Theos 与可用 iOS SDK：
```sh
make clean package
THEOS_PACKAGE_SCHEME=rootless make package
```
rootful 使用 Theos 默认 scheme：
```sh
make clean package
```

## 状态与路线
- 已实现：基础注入、设置页、强调色、实验性评论复制清理。
- 进行中：不同抖音版本的私有类/方法适配与真机回归。
- 待迁移：主页/视频 UI、广告与推荐卡片显示过滤、聊天外观、直播显示、媒体工具、备份与配置管理。
- 排除：未授权自动账号行为、凭据提取、授权绕过。

详见 [功能迁移矩阵](docs/FEATURE-MIGRATION.md)、[DYIns 盘点](docs/DYINS-MIGRATION.md)、[来源审查](docs/SOURCE-REVIEW.md) 和 [发布检查表](tests/RELEASE_CHECKLIST.md)。

## 许可证
本仓库原创代码采用 MIT。第三方代码仍受其各自许可证及额外限制约束；本仓库许可证不会覆盖第三方作品。
