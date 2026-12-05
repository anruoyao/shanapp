import 'package:book/platform/platform_models.dart';
import 'package:book/service/app_update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlatformAppVersion', () {
    test('fromJson parses backend version payload', () {
      final version = PlatformAppVersion.fromJson(const {
        'id': 8,
        'version_name': '1.0.3',
        'version_code': 3,
        'download_url': 'https://sh.mariawk.cn/app/book.apk',
        'changelog': '1. 新增版本更新功能\n2. 修复已知问题',
        'force_update': true,
        'publish_time': '2026-12-04 10:00:00',
      });

      expect(version.id, 8);
      expect(version.versionName, '1.0.3');
      expect(version.versionCode, 3);
      expect(version.downloadUrl, 'https://sh.mariawk.cn/app/book.apk');
      expect(version.changelog, contains('新增版本更新功能'));
      expect(version.forceUpdate, isTrue);
      expect(version.publishTime, '2026-12-04 10:00:00');
    });
  });

  group('AppUpdateService.hasNewVersion', () {
    PlatformAppVersion version(int code) =>
        PlatformAppVersion(versionName: '1.0.3', versionCode: code);

    test('remote version code greater than local build number', () {
      expect(
        AppUpdateService.hasNewVersion(localBuildNumber: 2, latest: version(3)),
        isTrue,
      );
    });

    test('equal or older remote version code means no update', () {
      expect(
        AppUpdateService.hasNewVersion(localBuildNumber: 3, latest: version(3)),
        isFalse,
      );
      expect(
        AppUpdateService.hasNewVersion(localBuildNumber: 4, latest: version(3)),
        isFalse,
      );
    });
  });
}
