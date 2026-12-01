import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelapp/services/external_url_launcher.dart';

void copySourceUrlWithFeedback(
  BuildContext context,
  String sourceUrl, {
  ScaffoldMessengerState? messenger,
}) {
  Clipboard.setData(ClipboardData(text: sourceUrl));
  (messenger ?? ScaffoldMessenger.maybeOf(context))?.showSnackBar(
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
  (messenger ?? ScaffoldMessenger.maybeOf(context))?.showSnackBar(
    SnackBar(content: Text('Đã sao chép nguồn & link: $payload')),
  );
}

/// Opens [sourceUrl] externally via [externalUrlLauncher], falling back to
/// copying the link to clipboard with a clear notice if launching fails.
Future<void> openSourceUrlWithFallback(
  BuildContext context,
  String sourceUrl, {
  ExternalUrlLauncher? externalUrlLauncher,
  ScaffoldMessengerState? messenger,
}) async {
  final resolvedMessenger = messenger ?? ScaffoldMessenger.maybeOf(context);
  final trimmed = sourceUrl.trim();
  final uri = Uri.tryParse(trimmed);
  final canTryLaunch = uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;

  var launched = false;
  if (canTryLaunch) {
    final launcher =
        externalUrlLauncher ?? const UrlLauncherExternalUrlLauncher();
    try {
      launched = await launcher.launchExternalUrl(uri);
    } on MissingPluginException {
      launched = false;
    } catch (_) {
      launched = false;
    }
  }

  if (launched) {
    return;
  }

  Clipboard.setData(ClipboardData(text: trimmed));
  resolvedMessenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          'Không thể mở link ngoài — đã sao chép link nguồn: $trimmed',
        ),
      ),
    );
}
