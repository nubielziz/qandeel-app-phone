import 'dart:typed_data';

import 'package:meta/meta.dart';

/// A file the person chose, ready to send. The UI phase makes it from its picker.
@immutable
final class UploadFile {
  const UploadFile({required this.name, required this.mimeType, required this.bytes});

  final String name;
  final String mimeType;
  final Uint8List bytes;

  int get size => bytes.length;
}

/// A file that came from the API. It is never opened inline: the UI saves or shares it.
@immutable
final class DownloadedFile {
  const DownloadedFile({required this.name, required this.bytes, this.mimeType});

  final String name;
  final String? mimeType;
  final Uint8List bytes;
}
