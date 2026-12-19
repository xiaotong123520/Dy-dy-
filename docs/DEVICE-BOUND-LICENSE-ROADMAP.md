# DYNext 一机一授权：设备绑定描述文件方案

## 当前状态
这是实施方案与第一阶段设备密钥组件，不代表完整授权链路已经上线。现有 DYLicenseManager 的 RSA mobileconfig 导入仍是旧版不绑定设备流程；在完成服务端签发、SCEP/证书读取及客户端验签集成前，不应把旧描述文件称为设备专属授权。

## 目标体验
1. 用户在 DYNext 设置中发起“申请本机授权”。
2. 插件在本机创建 P-256 密钥对。优先使用 Secure Enclave；不支持时退回 ThisDeviceOnly Keychain 私钥。
3. 插件只提交公钥及必要的申请元数据，不读取 UDID、序列号、Apple ID、抖音 Cookie/Token 或私信。
4. 授权服务发出一次性随机挑战，客户端使用本机私钥签名；服务端验证持钥证明。
5. 服务端按该公钥签发设备专属证书/授权凭证，并生成 iOS 可识别的 mobileconfig。
6. 用户在 iPhone 上打开文件，由 iOS 展示系统描述文件安装确认。
7. 安装后插件读取受信任的设备身份凭证，验证证书链、授权签名、产品、有效期及公钥指纹。
8. 更换设备需要重新申请；服务端可撤销旧设备授权。

## iOS 描述文件机制说明
普通自定义 PayloadType 只是 plist 数据，不会因安装描述文件而自动交给 Tweak，也不会自动证明设备身份。要让系统安装过程参与设备身份配置，应评估 Apple 支持的 SCEP payload（com.apple.security.scep）与证书身份载荷，并部署对应 SCEP/CA 服务。

SCEP payload 中的 URL、挑战、Subject、Keysize、KeyUsage、CA 能力等字段必须符合目标 iOS 版本的 Apple Configuration Profile 规范。配置文件安装提示由 iOS 系统控制，不能由插件仿造。仅生成一个带自定义载荷的 plist 并不等于安装了设备身份凭证。

证书安装后，越狱 Tweak 对系统 Keychain identity 的可见性受 iOS Keychain access group、进程权限及配置文件证书用途影响。必须在目标 iOS 版本和越狱环境真机验证；不能假定安装后一定能被插件读取。

### 进程隔离与 Keychain 共享阻塞项（必须先解决）
DYNext Preferences 运行在设置进程，Tweak 运行在抖音进程。两个宿主进程通常具有不同的 Keychain access group。不能在 Preferences 中生成一把密钥，再假设注入到抖音的 Tweak 能读取同一把私钥；反过来也一样。当前 DYDeviceIdentity 仅在目标进程内提供密钥操作基础接口，尚未实现跨进程身份代理。
在确定可验证的共享 access group、受限本机授权守护进程或明确的 IPC 设计并完成越狱真机测试之前，不得把 Preferences 侧的指纹当作 Tweak 侧设备指纹，也不得在两个进程中各自生成密钥后声称它们是同一设备身份。私钥仍不得经由偏好设置、文件或 IPC 导出；若采用 IPC，只允许转发一次性 challenge 并在持钥进程内签名。

## 第一阶段已提交组件
Sources/Core/DYDeviceIdentity.h/.m 提供：
- 本机 P-256 私钥生成与读取；
- 优先尝试 Secure Enclave；
- 不支持时回退到 kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly Keychain；
- 公钥导出、SHA-256 公钥指纹；
- 对服务端一次性挑战进行 ECDSA P-256 / SHA-256 签名；
- 不提供私钥导出接口。

注意：当前组件尚未接入 DYModuleRegistry 或 DYLicenseManager。已补充从 SecKeyCopyAttributes 恢复读取 token ID 的 Secure Enclave 状态识别逻辑，但该字段在目标越狱环境是否稳定可读仍需真机验证；已存在的密钥不会被静默替换。

## 服务端 API 合约（待实现）

### POST /v1/device-enrollments
请求字段：public_key（Base64 ANSI X9.63 P-256 公钥）、client_version、nonce（客户端随机数）。
响应字段：enrollment_id、challenge（高熵一次性随机挑战）、expires_at、algorithm=ECDSA_P256_SHA256。

### POST /v1/device-enrollments/{id}/prove
请求字段：challenge_signature、public_key_fingerprint。
服务端验证挑战未过期、未使用、与 enrollment 绑定，且签名确由登记公钥产生。挑战成功后才允许签发。

### POST /v1/device-enrollments/{id}/profile
仅在 proof 成功且 enrollment 未撤销时可调用。服务端生成目标 iOS 版本兼容的 SCEP/证书描述文件，返回短时下载地址或 profile bytes。

### POST /v1/device-revocations
需要管理员身份验证及二次确认。撤销后服务端停止续签/重新签发；纯离线验证无法即时获知撤销状态。

## 安全要求
- 不把硬件序列号、UDID、广告标识符或账号凭据当作设备绑定材料。
- 设备身份是“持有本机私钥”，不是不可伪造的物理设备证明；普通软件 Keychain fallback 的防提取强度低于 Secure Enclave。
- Secure Enclave 证明能力及可用性必须按目标设备/系统验证；不要宣称已实现硬件级远程证明。
- 证书和授权载荷必须包含 product=DYNext、唯一 license_id、公钥指纹、签发/到期时间、用途和版本。
- 签名私钥不得提交 Git。
- 重新申请不能自动覆盖其他设备授权，除非授权端明确执行旧设备撤销。
- mobileconfig 安装确认只说明用户同意安装配置，不代表 Apple 为 DYNext 背书。
- 清除 Keychain 或抹除设备可能导致本机密钥丢失；恢复方式是重新申请，而不是恢复可导出的私钥。

## 验收标准
- 两台不同 iPhone 生成不同公钥指纹。
- A 设备的授权文件在 B 设备上不能通过设备公钥匹配。
- 修改 profile 任一受签名字段后验签失败。
- 过期、撤销、重复使用挑战均被拒绝。
- 用户取消系统安装不会显示已授权。
- 未安装/不可读取身份凭证时插件保持未授权。
- 在目标 iOS + 越狱环境完成真机验证后，才可发布可用 IPA/DEB。
