# DYNext 本地离线授权

DYNext 使用离线 RSA-2048 / SHA-256 数字签名许可证。运行时只在本机验证签名、产品名和可选到期时间；不请求授权服务器、不上传设备标识，不读取抖音账号凭据。

## 许可证载荷

UTF-8 JSON 示例：

    {"product":"DYNext","license_id":"DY-2026-0001"}

可选 expires_at 为 Unix 秒时间戳；不提供则长期有效。签名封装由脚本输出为单行 Base64 文本，用户在设置页粘贴并点击验证。

## 签发流程

1. 授权维护者自行生成 RSA-2048 密钥对：openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out dynext-private.pem。
2. 导出公钥 DER Base64：openssl pkey -in dynext-private.pem -pubout -out dynext-public.pem；openssl rsa -pubin -in dynext-public.pem -RSAPublicKey_out -outform DER | base64 -w0。
3. 将 DER Base64 替换 Sources/Core/DYLicenseManager.m 的 DYLicensePublicKey，重新编译发布。私钥只离线保管，绝不提交仓库或放进插件。
4. 创建上述 JSON，然后运行 scripts/sign-license.sh dynext-private.pem license.json license.txt。
5. 将 license.txt 内容交给授权用户；用户粘贴到 DYNext 设置页完成激活。

## 安全边界

- 仅用于 DYNext 自身，不是抖音、DYIns、DYKiller、DYYY 或其他第三方服务的授权绕过。
- 不绑定设备，避免采集 UDID、序列号或其他设备标识；许可证可在用户自己的设备间迁移。
- 纯离线软件无法可靠防止越狱用户篡改二进制或回拨系统时间；到期校验不应宣传为不可破解 DRM。
- 私钥泄露后必须生成新密钥并更新插件内公钥；已签发许可证需要重新签发。
