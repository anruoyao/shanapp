# 小说阅读·融合版

> **山海书盟后续接入**：下文描述最初融合底座，非当前线上功能清单。站内阅读统计的同意设置、接口和真机验收步骤见[原生阅读统计](READING_ACTIVITY.md)。

本工程保留「爱看书」的书架、搜索、发现、书籍详情及书源管理页面，现有 `/read` 路由统一进入 `flutter_book_reader`。这是供后续接入自有小说平台的开发底座，不包含你平台的账号、支付、内容授权或远程书架接口。

## 源码来源与许可证

- App：`https://github.com/leetomlee123/book`，基础提交 `e6788786db9f2ce8a890d9dda87403bdaadd3ce9`，根目录 `LICENSE` 保留 Apache-2.0。
- 阅读器：`https://github.com/chenkaiHere/flutter_book_reader`，基础提交 `efd048d4c1057955ae730558493913f84e4da9f9`，版本 1.5.13。
- 阅读器以本地 path package 放在 `packages/flutter_book_reader/`，保留源码、测试、原 README 和 MIT `LICENSE`。复制整个本工程即可构建，不依赖工程旁边另一个阅读器仓库。
- 未修改阅读器组件的渲染内核；应用适配代码集中在 `lib/reader/` 和 `lib/view/book/read_book.dart`。

## 已打通的流程

- 原书架、搜索结果和详情页继续使用原路由及 Book JSON 参数。
- 目录、章节正文通过 `NovelContentRepository` 接入新阅读器。
- 默认数据层复用原书源引擎和 SQLite 章节缓存；加载错误通过异常交给阅读器展示重试，不把错误提示当作正文缓存。
- 仿真、覆盖、平移、滚动和无动画阅读模式由新组件提供。
- 精确进度保存为章节 ID + 章内字符锚点，并同步原书架上的当前章节。旧版页码不会被误当成字符偏移。
- 阅读设置、书签、划线和本地想法持久化；复制和查询已有处理，分享摘录通过复制文本完成。
- 新安装且空书架时放入一本原创「山海来信 · 本地示例」，供离线体验三章内容。删除后不会每次启动重新添加。
- 独立安装包名：`com.example.novel_platform`，显示名称「小说阅读·融合版」。不会覆盖上游「爱看书」的安装。

## 接入你的小说平台

实现 `lib/reader/novel_content_repository.dart` 中的接口：

```dart
abstract class NovelContentRepository {
  Future<List<ChapterTocEntry>> loadCatalog(Book book);
  Future<String> loadChapter(Book book, ChapterTocEntry chapter);
}
```

在 App 根 `ProviderScope.overrides` 替换 `novelContentRepositoryProvider`，让实现调用你已有的 HTTP API。正文按章懒加载，用换行区分段落；章节 ID 应保持稳定，以便目录更新后恢复位置。

以上接口覆盖阅读内容；书城、搜索、登录和云书架还需要接入各自的平台接口，当前保留上游实现。需提供平台 API 文档后再映射字段、鉴权和错误码，不能仅改一个 URL 就视为平台接入完成。

阅读器本身还提供 `isChapterLocked`、`chapterLockBuilder` 和 `lockRefresh`，后续可接付费章节 UI。实际正文访问权限必须由服务端校验；本融合版没有伪造支付或会员状态。

默认目录采用原 SQLite 缓存。平台适配应定义目录刷新、章节删除及云端同步策略；本地笔记当前仅保存在设备上。

## 本地构建

本机：Ubuntu，Flutter 3.47.5 / Dart 3.13.4，JDK 17，Android SDK 34 / 35 / 36。

```bash
flutter pub get
flutter analyze --no-pub
flutter test --no-pub test
```

阅读器组件测试请从其自身目录运行（其中有相对路径源码检查）：

```bash
cd packages/flutter_book_reader
flutter test
```

常规 APK 构建：

```bash
flutter build apk --debug
flutter build apk --release
```

本机用户级 Gradle 配置有一个未运行的 localhost 代理。若需要绕过它，可从 `android/` 目录运行：

```bash
./gradlew -Dhttp.proxyHost= -Dhttps.proxyHost= --max-workers=2 \
  -Ptarget-platform=android-arm64,android-x64 assembleDebug
```

测试包沿用本机生成的 Android Debug 签名。上游仓库附带的签名文件已从融合工作副本移除。正式发布需使用你自己的 keystore，并通过 `-PuseReleaseSigning=true` 明确启用。

默认关闭上游 Firebase 统计/崩溃上报和上游 APK 更新源。配置自己的 Firebase 后再显式启用 `ENABLE_FIREBASE` 及 Gradle `enableFirebase`；更新检查需提供 `APP_UPDATE_API_URL`。不会将融合版替换成上游发布包。

## 验证记录

- `flutter analyze --no-pub`：无问题。
- `flutter test --no-pub test`：89 项通过，包含融合阅读页跨章、退出、重进、设置与书签恢复测试。
- 阅读器组件自身目录 `flutter test`：293 项通过。
- Android 调试 APK 已成功构建：`build/app/outputs/flutter-apk/app-debug.apk`。
- 2026-11-24 已通过 ADB 安装到用户手机（2510DRK44C），返回 `Success`。
- 按用户要求关闭模拟器、停止后台 release 构建及 Gradle daemon，由用户进行真机功能测试；本轮交付的是调试验证包，不是正式发布包。
- 模拟器仅验证到启动和书架；不将其视为完整真机功能验证。
- 检查与构建日志保存在 `build/verification/`。
