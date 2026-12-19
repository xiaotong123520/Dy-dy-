# DYNext

独立开发的 iOS 越狱版抖音 Tweak，采用 Objective-C / Logos / Theos。GitHub 仓库：`xiaotong123520/Dy-dy-`。

> **当前状态：0.4.1 开发版。** 已加入全局强调色、导航栏/底栏系统材质外观、实验性评论复制清理、本地卡片显示过滤、设置 JSON 备份/恢复，以及基础隐私边界。尚未完成真机兼容性验证，不是 DYIns / DYKiller / DYYY / Huami 的完整替代品。

## 当前实现
- 仅在抖音 bundle ID `com.ss.iphone.ugc.Aweme` 加载。
- Preferences 设置页：本地离线授权激活、总开关、全局强调色、广告卡片过滤、商品卡片过滤、评论复制清理、被动网络审计、配置导入/导出。
- 现有本地授权：RSA-2048 / SHA-256 离线验签；无授权服务器请求、无设备绑定；无有效 DYNext 许可证时不启动功能模块。该机制是旧版通用授权，不满足一机一授权。
- 新增设备身份基础组件：P-256 本机密钥生成、Secure Enclave 优先、ThisDeviceOnly Keychain 回退、公钥指纹与挑战签名。当前仅完成密钥组件，尚未接入授权 UI、服务端签发、SCEP 描述文件安装后读取或完整验签流程。
- 设备绑定方案与 API 草案见 `docs/DEVICE-BOUND-LICENSE-ROADMAP.md`、`docs/DEVICE-LICENSE-API.md`。
- 全局强调色：开关开启且 HEX 有效时修改当前控制器 view 的 tintColor。
- 评论复制清理：仅在用户主动触发原生复制、且开关开启时尝试移除剪贴板作者前缀；目标类/方法不存在时不安装。
- 本地卡片过滤：只检查视图自身的 `accessibilityIdentifier` 是否包含预设标记；不扫描文本、不修改网络请求、不改变服务端推荐/广告统计。默认关闭；关闭开关后会恢复插件此前隐藏的视图状态。
- 配置备份/恢复：用户主动导入/导出 JSON，只包含 DYNext 的本地开关和主题配置；采用字段白名单，不导出账号、Cookie、Token 或设备数据。
- 被动网络审计当前仅写入本地状态日志，不读取请求内容。
- rootless / rootful CI 构建矩阵。

## 迁移原则
- DYIns 是用户提供的 arm64/arm64e 编译二进制，仅用于功能盘点；不嵌入二进制、不声称恢复原始源码。
- DYKiller、DYYY、Huami DYYY 作为功能研究参考。迁移前核对具体 commit、许可证、版权声明和额外使用限制。
- 不收集 Cookie、Token、密码、请求正文或设备标识；不做隐蔽遥测。
- 不包含绕过授权、伪造会员状态、未经用户确认的自动关注/点赞/批量账号操作。

## 构建
```sh
make clean package
THEOS_PACKAGE_SCHEME=rootless make package
```

rootful 使用 Theos 默认 scheme：`make clean package`。

## 尚未迁移 / 待验证
主页与视频布局、个人主页显示、聊天外观、直播展示、弹幕样式、倍速/清屏浮动按钮、媒体导出与下载解析仍需按抖音版本逐项实现。当前内容过滤依赖 accessibilityIdentifier，若目标版本未暴露匹配标识，功能不会生效。不能据此宣称已过滤所有广告或商品内容。

## 明确排除
授权绕过、凭据提取/外传、隐藏式遥测、未经用户确认的账号自动化、伪造会员状态。

详见 `docs/FEATURE-MIGRATION.md`、`docs/DYINS-MIGRATION.md`、`docs/SOURCE-REVIEW.md` 和 `tests/RELEASE_CHECKLIST.md`。

## 许可证
本仓库原创代码采用 MIT。第三方代码仍受其各自许可证及额外限制约束；本仓库许可证不会覆盖第三方作品。

## 旧版本地描述文件授权
旧版 `.mobileconfig` 导入只读取自定义 plist 载荷并做 RSA 验签，不会触发 iOS 系统安装流程，也不绑定设备。它不能作为一机一授权方案。设备绑定实现进度以 DEVICE-BOUND-LICENSE-ROADMAP.md 为准。
