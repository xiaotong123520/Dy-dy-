# DYNext mobileconfig 本地授权

## 导入行为

设置页的“导入 / 重新导入授权描述文件”使用 iOS 文件选择器读取 `.mobileconfig`。DYNext **不会调用系统配置描述文件安装接口**，不会安装 MDM、VPN、证书或其他设备配置。只解析 plist 中 `PayloadType=com.luotong.dynext.license` 的载荷。

授权载荷使用 RSA-2048 / SHA-256 签名。签名覆盖 `DYNextLicense` 字典的规范 JSON 字节（UTF-8、键排序、无多余空白）。导入时先验签，再检查 product、license_id 和可选 expires_at；任何一步失败都不会覆盖当前有效授权。

## 生成描述文件

1. 离线保管 RSA 私钥，绝不提交到 Git 仓库。
2. 准备 license.json，例如：

       {"product":"DYNext","license_id":"DY-2026-0001"}

3. 在有 Python 3 和 OpenSSL 的电脑上运行：

       python3 scripts/create-mobileconfig.py dynext-private.pem license.json DYNext.mobileconfig

4. 将生成的 DYNext.mobileconfig 通过 AirDrop、文件或其他安全方式传到 iPhone。
5. 打开 DYNext 设置，选择“导入 / 重新导入授权描述文件”。导入后可查看授权状态。

## 状态与重新导入

- 查看当前授权状态：显示授权来源、授权编号及有效性。
- 重新导入：新文件只有在验签和有效期检查通过后才替换旧授权。
- 清除本地授权：删除本机保存的许可证；重新打开抖音后功能模块停止启动。

## 签名边界

这是 DYNext 自定义载荷签名，不等于 Apple 对整个 `.mobileconfig` 做的 CMS 签名，也不证明文件来自 Apple。可信性来自插件内置的 DYNext 公钥。描述文件可被普通 plist 工具查看；不要在其中放密码、Cookie、Token 或个人敏感信息。

如果更换签名密钥，必须将新公钥编入插件并发布新版本；旧密钥的私钥不应进入应用或仓库。
