import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

void copySourceUrlWithFeedback(
  BuildContext context,
  String sourceUrl, {
  ScaffoldMessengerState? messenger,
}) {
  Clipboard.setData(ClipboardData(text: sourceUrl));
  (messenger ?? ScaffoldMessenger.of(context)).showSnackBar(
    SnackBar(content: Text('Đã sao chép link nguồn: $sourceUrl')),
  );
}

void copyAttributionAndSourceWithFeedback(
  BuildContext context,
  String attribution,
  String sourceUrl, {
  ScaffoldMessengerState? messenger,
}) {
  final payload = '$attribution — $sourceUrl';
  Clipboard.setData(ClipboardData(text: payload));
  (messenger ?? ScaffoldMessenger.of(context)).showSnackBar(
    SnackBar(content: Text('Đã sao chép nguồn & link: $payload')),
  );
}
