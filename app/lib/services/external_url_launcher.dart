import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Injectable seam for opening origin `Review` URLs in an external browser/app.
abstract interface class ExternalUrlLauncher {
  Future<bool> launchExternalUrl(Uri url);
}

/// Production [ExternalUrlLauncher] backed by `package:url_launcher`.
class UrlLauncherExternalUrlLauncher implements ExternalUrlLauncher {
  const UrlLauncherExternalUrlLauncher();

  @override
  Future<bool> launchExternalUrl(Uri url) async {
    try {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
