import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/links/media_path.dart';
import 'package:path_provider/path_provider.dart';

/// Makes the picture of a media path. A test puts a picture of its own here.
typedef MediaPictures = ImageProvider Function(String path);

final mediaPicturesProvider = Provider<MediaPictures>((ref) {
  final apiBase = ref.watch(environmentProvider).apiBaseUrl;
  return (path) => MediaImage(mediaAddress(apiBase, path));
});

/// A picture of the shop. It never changes, so it is kept in the cache folder, which Android empties when it needs the room.
@immutable
final class MediaImage extends ImageProvider<MediaImage> {
  const MediaImage(this.address);

  /// Not longer than this for a connection or for one part of a picture: the placeholder is better than a wait.
  static const _patience = Duration(seconds: 20);
  static final HttpClient _client = HttpClient()
    ..connectionTimeout = _patience
    ..userAgent = 'IMEI-HUB';
  static final Future<Directory> _folder = getApplicationCacheDirectory().then(
    (cache) => Directory('${cache.path}/media').create(recursive: true),
  );

  /// Its last part names the picture: the shop puts a hash there.
  final Uri address;

  @override
  Future<MediaImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(MediaImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1, debugLabel: 'picture of the shop');

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    try {
      final file = File('${(await _folder).path}/${address.pathSegments.last}');
      if (!file.existsSync()) return await _decode(await _download(file), decode);
      try {
        return await _decode(await file.readAsBytes(), decode);
      } on Object {
        // A damaged copy would hide the picture for good.
        return await _decode(await _download(file), decode);
      }
    } on Object {
      // A failed picture is not remembered: the next look at it tries again.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  static Future<ui.Codec> _decode(Uint8List bytes, ImageDecoderCallback decode) async =>
      decode(await ui.ImmutableBuffer.fromUint8List(bytes));

  Future<Uint8List> _download(File file) async {
    final request = await _client.getUrl(address);
    final response = await request.close().timeout(_patience);
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw HttpException('Status ${response.statusCode}');
    }
    final parts = await response.timeout(_patience).fold(BytesBuilder(copy: false), (whole, part) => whole..add(part));
    final bytes = parts.takeBytes();
    unawaited(_keep(file, bytes));
    return bytes;
  }

  /// Written beside its place first, so that a picture is there whole or not at all.
  static Future<void> _keep(File file, Uint8List bytes) async {
    try {
      final draft = File('${file.path}.${identityHashCode(bytes)}');
      await draft.writeAsBytes(bytes, flush: true);
      await draft.rename(file.path);
    } on FileSystemException {
      // A full disk only costs the cache.
    }
  }

  @override
  bool operator ==(Object other) => other is MediaImage && other.address == address;

  @override
  int get hashCode => address.hashCode;
}
