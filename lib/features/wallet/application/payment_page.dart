import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';

/// Opens a payment [page]; false when there is none or the device cannot open it. The launcher's plugin then mostly throws
/// instead of answering false, and what was just created must still be named to the person.
Future<bool> openPaymentPage(Ref ref, Uri? page) async {
  if (page == null) return false;
  try {
    return await ref.read(externalLauncherProvider).openInBrowserTab(page);
  } on Exception {
    return false;
  }
}
