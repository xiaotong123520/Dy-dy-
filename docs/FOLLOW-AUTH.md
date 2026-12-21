# DYNext 作者关注授权（实施规格）

## 固定授权目标

- 作者昵称：不吃香菜
- 抖音号：SwoonLT
- sec_uid：`MS4wLjABAAAAu4mAOPGtMNTNlRQvu9KTJMMHE733ICLoLw9kzuaRv0fhgyXgmdkg7wPYosxwo7Os`
- 分享主页（已清理跟踪参数）：https://www.iesdouyin.com/share/user/MS4wLjABAAAAu4mAOPGtMNTNlRQvu9KTJMMHE733ICLoLw9kzuaRv0fhgyXgmdkg7wPYosxwo7Os

## 授权判定规则

1. 授权主体必须是当前抖音进程实际登录的账号，不能接受用户手动输入 UID 或偏好设置中的布尔值作为证明。
2. 只在完整、成功且属于当前登录账号的关注关系列表中，匹配上述作者 `sec_uid`（同时可用作者数字 UID 做交叉核对）。
3. 关注列表分页未完成、当前账号未登录、接口报错、签名/权限失败、字段缺失或响应结构未知时，结果必须是 `unknown`，不得视为已关注。
4. 明确匹配到作者时为 `authorized`；完整列表确认不存在时为 `not_following`。
5. 取消关注后，下一次成功验证立即撤销授权。离线期间不得声称已实时撤销；可按短缓存 TTL 限制离线授权窗口。
6. 不读取、导出或上传 Cookie、Session、Token、私信、设备标识。验证应留在抖音本地登录进程内。
7. 不自动关注作者；用户必须自行在抖音中完成关注动作。

## DYins 静态分析线索（尚未形成完整调用链）

用户提供的 DYins.dylib 中存在以下字符串/符号线索：

- `/aweme/v1/user/following/list/`
- `AWEUserFollowingManager`
- `initWithUserID:`
- `fetchUserFollowingWithCompletion:`
- `followingList`
- `AWEUserFollowingResponse`
- `AWEConcernRelation`
- `AWEUserRelationContext`

这些线索支持“插件包含关注列表读取/关注关系管理能力”，但目前没有证据证明它们就是 DYins 的授权判定调用链。不得把字符串存在等同于调用成功。

## 接入前必须完成的逆向验证

- 在目标抖音版本确认当前登录用户模型/UID 的真实类名与字段。
- 确认 `AWEUserFollowingManager` 初始化参数含义。
- 确认 `fetchUserFollowingWithCompletion:` completion 的真实签名、线程和错误语义。
- 确认 `followingList` 元素类型及作者标识字段（`sec_uid` / `uid` / 其他）。
- 确认分页游标、has-more 标记和空列表语义。
- 在测试账号上分别验证已关注、未关注、取消关注、未登录、网络失败、分页失败。
- 在完成上述验证前，授权 UI 必须显示“尚未验证”，功能门禁保持 fail-closed。

## 旧授权迁移要求

新方案取代 RSA 离线许可证、手动许可证输入和自定义 mobileconfig 载荷导入。迁移时删除设备绑定、描述文件授权、设备密钥和旧许可证签发工具/文档；不得保留第二套可绕过关注检查的授权入口。

## 隐私与用户体验

- 设置页提供“打开作者主页”和“重新验证”入口。
- 状态只显示：已关注并授权、尚未关注、验证中、暂时无法验证。
- 不在日志中记录登录 UID、Cookie、Token 或关注列表内容。
- 不将抖音账号数据发往第三方服务器。
