# 山海书盟 · 站内阅读统计

**交付范围：** 客户端和配套 PHP 的本机联调，不是已安装 App 的发布记录。无需新增第三方 SDK。站内统计与阅读进度分开，关闭统计不改变登录、书架、付费校验或同步。

## 用户入口

- 默认不参加。原生 App 启动页结束后读取本机选择，首页提示可点「了解与选择」，关闭提示即选择不参加；退出对话框不视为同意。
- 「个人中心 → 设置 → 站内阅读统计」可随时修改。停用后取消统计请求、定时器并丢弃本机游客标记与页面凭条，不删除既有汇总。登录、退出或换账号时切断旧身份；选择本身按设备保存。

## 接口和口径

1. 由 [PlatformApi](lib/platform/platform_api.dart) 在允许的本站请求中附加 `X-Shan-Activity: 1`。登录沿用原鉴权头，游客在首次响应取得 `X-Shan-Visitor` 后回传，有效期最长 30 天。不要记录这些头、凭条或令牌。浏览页可用 `ping` 取得零时长凭条；作品使用 `book`。仅 GET 成功或缓存命中**不算阅读**。
2. [阅读页](lib/view/book/read_book.dart)显示正文时复用原有 `chapter/paragraph-comments` 概要 GET。服务端使用本次核验过的章节签发 `X-Shan-View`，有效期最多 4 小时，不额外下载正文。没有有效凭条时不计；验证失败、锁章、离线缓存、示例书、预取、扉页均不凭本地内容推测。早期接口只在 `chapter` 响应给凭条，不能覆盖本版读缓存路径。
3. [ActivitySurface](lib/view/system/activity_surface.dart) 在当前路由完成绘制后通知 [PlatformActivity](lib/platform/platform_activity.dart)。向本站 `/api/v1/index.php?r=activity` 发 JSON，字段只有 `view`、`seq`、`seconds`。首次为零，约 30 秒一次；离开正文时仅提交符合条件的尾段。统计不上传账号编号、作品编号、正文、搜索词或设备号。服务端从凭条核对身份、书章和可计时区间。
4. 菜单、覆盖路由和切后台暂停，约 120 秒没有交互暂停，自动换章不视作触摸。间隔超过 45 秒不补报；网络失败不排队、不阻断阅读。服务端同主体同章短时重复打开合并，单次阅读段累计满 30 秒计一次有效阅读。收到成功响应不等于已入账。

## 验收与分发

```sh
flutter analyze --no-pub
flutter test --no-pub test/platform/platform_activity_test.dart
flutter test --no-pub -j 3
```

- [自动化用例](test/platform/platform_activity_test.dart)使用本机模拟偏好、模拟时钟、拦截的 Dio 和真实阅读器组件，不向线上发送测试事件。
- 对应网站工程需先更新 `api/v1/app/` 下的 `activity.php`、`bootstrap.php`、`content.php`、`paragraph_comments.php`，启用 `SH_PULSE_ENABLED`、`SH_PULSE_APP_ENABLED` 和现有统计库。依照网站工程 `admin-v2-api/RUNBOOK.md` 验证，不将服务端配置或密钥放进 App。
- 在隔离环境分别试游客和登录账号：未同意时无统计头或 POST；同意后打开一本书，预取两章但仅阅读一章约 35 秒，核对后台「管理总览 → App」和单书数据。切后台、锁屏、打开阅读菜单、换账号、拒绝统计后不续计旧章节；再验付费墙、无网络、回前台、撤回后重启。
- 按项目既有签名策略构建测试包，真机验收后再发新版；旧包不会因服务器开关自动参与，也不补历史时长。紧急停用只需关闭原生端采集开关，Web 和阅读业务独立运行。
