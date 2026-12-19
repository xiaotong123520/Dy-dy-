# UI 真机回归清单

测试前记录 iOS 版本、抖音版本、设备型号、越狱环境（Rootless/Rootful/Roothide）和 DYNext commit。

## 基础
- [ ] DYNext 仅注入 com.ss.iphone.ugc.Aweme
- [ ] 总开关关闭后所有 DYNext UI 修改停止
- [ ] 连续进入/退出页面不重复叠加模糊视图
- [ ] 横竖屏、深浅色切换无崩溃
- [ ] 页面关闭/复用后恢复原有 alpha、hidden、frame、transform、tintColor

## 导航栏与底栏材质
- [ ] 强调色 HEX 正确、非法值回退系统蓝
- [ ] 系统材质开关开启后导航栏和底栏显示系统模糊
- [ ] 关闭材质后恢复系统背景和分隔线
- [ ] 滚动边缘、紧凑导航栏、弹出页面显示一致
- [ ] iOS 14、当前支持的最新 iOS 分别验证

## 兼容性与安全
- [ ] 目标类/方法不存在时不安装对应 Hook
- [ ] 过滤仅命中显式 accessibilityIdentifier 测试标记
- [ ] 不读取或上传账号凭据、Cookie、Token、设备标识
- [ ] 导入非法/超大/未知字段 JSON 时安全拒绝或忽略
- [ ] 资源导入失败不破坏当前配置

## 发布门槛
- [ ] Rootless deb 构建成功
- [ ] Rootful deb 构建成功
- [ ] 安装、卸载、升级和恢复原生 UI 全流程通过
- [ ] 至少一台真机完成 30 分钟连续使用
