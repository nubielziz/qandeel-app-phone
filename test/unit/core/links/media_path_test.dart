import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/links/media_path.dart';

void main() {
  test('trusts only a name below the media route', () {
    expect(mediaPath('/store/v1/media/9f86d0.webp'), '/store/v1/media/9f86d0.webp');
    for (final path in [
      null,
      '',
      'https://evil.example/a.png',
      '//evil.example/store/v1/media/a.png',
      '/store/v1/media/',
      '/store/v1/media/../me',
      '/store/v1/media/a/b.png',
      '/store/v1/media/a.png?x=1',
      '/store/v1/media/a.png\n',
      '/client/files/1',
    ]) {
      expect(mediaPath(path), isNull, reason: path);
    }
  });

  test('gives the address at the API', () {
    expect(
      mediaAddress(Uri.parse('https://api.example'), '/store/v1/media/a.png').toString(),
      'https://api.example/store/v1/media/a.png',
    );
  });
}
