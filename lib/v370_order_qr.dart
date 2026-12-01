import 'v370_order_label.dart';

/// Only a single unambiguous v370 order may be opened from a capture.
class V370OrderQr {
  const V370OrderQr._();

  static Set<String> codes(Iterable<String?> payloads) => {
    for (final payload in payloads)
      if (payload != null)
        if (V370OrderLabel.codeFromQr(payload) case final String code) code,
  };
}
