import 'package:imei_hub/core/format/numbers.dart';

/// The size of a file: "512 B", "340 KB", "1.5 MB" (1 KB is 1024 bytes).
String formatFileSize(int bytes) {
  const kib = 1024;
  const mib = kib * kib;
  if (bytes < kib) return '${formatNumber(bytes)} B';
  if (bytes < mib) return '${formatNumber((bytes / kib).round())} KB';
  final tenths = BigInt.from((bytes * 10 / mib).round());
  final megabytes = groupedDecimal(tenths, scale: 1, places: 1).replaceFirst(RegExp(r'\.0$'), '');
  return '$megabytes MB';
}
