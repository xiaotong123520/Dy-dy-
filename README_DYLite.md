# DYLite

基于 [DY778](https://github.com/jijiang2333/DY778)（MIT）改造的 iOS 抖音增强插件，适配抖音 39.9.0，rootless，iOS 14+。

## 相对 DY778 的改动
- 设置首页改为「顶部头像区（头像、昵称、抖音号，跟随当前登录账号，换账号自动刷新）+ 搜索 + 分组入口」，分组：视觉与美化 / 消息 / 直播 / 视频与互动 / 工具，另有「服务」。
- 新增 5 个分组二级页（`group.visual` `group.messages` `group.live` `group.video` `group.tools`），复用 DY778 原有功能页，功能代码未改。
- 直播分为「信息与入口」「自动助手」；耗钻石的选项保持默认关闭并加说明。
- 界面可见名称改为 DYLite；内部类名、偏好键、数据目录仍沿用 DY778，保证兼容。

## 构建
配置好 Theos 与 iOS SDK 后运行 `make package`；或在 GitHub 的 Actions 里运行 Build DY778 工作流。

## 未验证
改动是在无 iOS SDK 的环境里写的，没有编译、没有真机测试。第一次构建如有报错，以编译输出为准修正。

## 许可
沿用 MIT，见 LICENSE 与 NOTICE。
