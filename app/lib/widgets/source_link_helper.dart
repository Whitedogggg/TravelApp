import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

void copySourceUrlWithFeedback(BuildContext context, String sourceUrl) {
  Clipboard.setData(ClipboardData(text: sourceUrl));
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('Đã sao chép link nguồn: $sourceUrl')),
  );
}
