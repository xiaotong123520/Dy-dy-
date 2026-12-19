# DYNext 设备授权 API 草案

本文件定义授权服务的接口边界，不是已部署服务。所有接口必须使用 HTTPS。

## Enrollment
POST /v1/device-enrollments

请求 JSON 字段：
- public_key：Base64 ANSI X9.63 P-256 公钥
- client_version：DYNext 版本
- nonce：Base64 32-byte 客户端随机数

成功响应字段：
- enrollment_id：不可预测的随机 ID
- challenge：Base64 32-byte 单次挑战
- algorithm：ECDSA_P256_SHA256
- expires_at：RFC3339 时间

服务端应将 enrollment、公钥、challenge 哈希、创建时间和过期时间关联保存。不得把原始 challenge 写入普通日志。

## Proof of possession
POST /v1/device-enrollments/{enrollment_id}/prove

请求 JSON 字段：
- challenge_signature：Base64 DER ECDSA 签名
- public_key_fingerprint：小写 SHA-256 hex

服务端必须以登记公钥验证签名，校验指纹，并原子地消费 challenge。失败次数应限流。挑战只能成功使用一次。

## Profile issuance
POST /v1/device-enrollments/{enrollment_id}/profile

仅在 proof 成功且 enrollment 未撤销时可调用。服务端生成目标 iOS 版本兼容的 SCEP/证书描述文件。返回短时下载地址或直接返回 profile bytes。不可在响应或日志中暴露 CA 私钥。

## Revocation
POST /v1/device-revocations

需要管理员身份验证及二次确认。撤销记录至少包含 enrollment ID、时间、原因代码。不得提供匿名撤销接口。

## 错误响应
统一 JSON 格式：error.code 与 error.message。
建议错误码：INVALID_PUBLIC_KEY、CHALLENGE_EXPIRED、CHALLENGE_USED、PROOF_INVALID、ENROLLMENT_REVOKED、RATE_LIMITED。

## 隐私
API 不收集 Apple UDID、硬件序列号、Apple ID、抖音 Cookie/Token、私信或通讯录。IP 地址仅用于短期防滥用，不作为授权绑定标识。
