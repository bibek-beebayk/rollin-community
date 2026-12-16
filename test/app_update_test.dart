import 'package:flutter_test/flutter_test.dart';
import 'package:staff_chat/models/app_version.dart';
import 'package:staff_chat/utils/app_update.dart';

void main() {
  group('isNewerVersion', () {
    bool newer(String remote) =>
        isNewerVersion(remote, localVersion: '1.0.5', localBuild: '2');

    test('higher version', () {
      expect(newer('1.0.6'), isTrue);
      expect(newer('1.0.10'), isTrue);
      expect(newer('2.0.0+1'), isTrue);
    });

    test('same or lower version', () {
      expect(newer('1.0.5'), isFalse);
      expect(newer('1.0.5+2'), isFalse);
      expect(newer('1.0.4'), isFalse);
      expect(newer('1.0.4+99'), isFalse);
    });

    test('build number', () {
      expect(newer('1.0.5+3'), isTrue);
      expect(newer('1.0.5+1'), isFalse);
    });

    test('unparseable input', () {
      expect(newer(''), isFalse);
      expect(newer('latest'), isFalse);
      expect(newer('1.0.5+abc'), isFalse);
      expect(newer('1.0.6+1+2'), isFalse);
    });
  });

  group('shouldPromptForUpdate', () {
    bool prompt({
      bool mandatory = false,
      String? url = 'https://example.test/app.apk',
      String? skipped,
    }) =>
        shouldPromptForUpdate(
          AppVersion(
            versionCode: '1.0.6+3',
            isMandatory: mandatory,
            releaseNotes: '',
            apkUrl: url,
          ),
          localVersion: '1.0.5',
          localBuild: '2',
          skippedVersion: skipped,
        );

    test('no APK means no prompt', () {
      expect(prompt(mandatory: true, url: null), isFalse);
      expect(prompt(mandatory: true, url: ''), isFalse);
    });

    test('skip applies only to that version', () {
      expect(prompt(), isTrue);
      expect(prompt(skipped: '1.0.6+3'), isFalse);
      expect(prompt(skipped: '1.0.5+9'), isTrue);
    });

    test('mandatory overrides a previous skip', () {
      expect(prompt(mandatory: true, skipped: '1.0.6+3'), isTrue);
    });
  });
}
