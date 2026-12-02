import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

enum ReviewVideoPlaybackState {
  idle,
  loading,
  ready,
  networkError,
}

abstract class ReviewVideoSurfaceController extends ChangeNotifier {
  String get sourceUrl;
  ReviewVideoPlaybackState get state;
  String? get errorMessage;
  bool get isPlaying;
  bool get isMuted;
  double get progress;
  bool get isDisposed;

  Future<void> initialize();
  Future<void> play();
  Future<void> pause();
  Future<void> setMuted(bool muted);
  Future<void> toggleMute() => setMuted(!isMuted);
  Widget buildVideoSurface(BuildContext context);
}

abstract interface class ReviewVideoControllerFactory {
  ReviewVideoSurfaceController create(String sourceUrl);
}

class DefaultReviewVideoControllerFactory
    implements ReviewVideoControllerFactory {
  const DefaultReviewVideoControllerFactory();

  @override
  ReviewVideoSurfaceController create(String sourceUrl) {
    if (sourceUrl.startsWith(_tiktokPlayerPrefix)) {
      return TikTokEmbedSurfaceController(sourceUrl);
    }
    return VideoPlayerSurfaceController(sourceUrl);
  }
}

const String _tiktokPlayerPrefix = 'https://www.tiktok.com/player/v1/';

/// Official TikTok Embed Player URL (ADR-0006): autoplay, looping, no TikTok
/// controls (the feed owns tap/mute) and related videos off. Returns `null`
/// unless [embedId] is a plain numeric TikTok video id.
String? tiktokEmbedPlayerUrl(String embedId) {
  if (!RegExp(r'^\d{1,32}$').hasMatch(embedId)) return null;
  return Uri.https('www.tiktok.com', '/player/v1/$embedId', const {
    'autoplay': '1',
    'loop': '1',
    'controls': '0',
    'rel': '0',
    'music_info': '0',
    'description': '0',
    'native_context_menu': '0',
  }).toString();
}

/// Plays one TikTok Review through the official Embed Player inside a WebView,
/// driven over the player's `postMessage` API (`x-tiktok-player` messages).
class TikTokEmbedSurfaceController extends ReviewVideoSurfaceController {
  TikTokEmbedSurfaceController(this.sourceUrl);

  // No onPlayerReady by then (offline iframe, blocked player) means fallback.
  static const Duration _readyTimeout = Duration(seconds: 10);

  @override
  final String sourceUrl;

  WebViewController? _web;
  Timer? _readyTimer;
  ReviewVideoPlaybackState _state = ReviewVideoPlaybackState.idle;
  String? _errorMessage;
  bool _isPlaying = false;
  bool _isMuted = true;
  double _progress = 0.0;
  bool _isDisposed = false;

  @override
  ReviewVideoPlaybackState get state => _state;

  @override
  String? get errorMessage => _errorMessage;

  @override
  bool get isPlaying => _isPlaying;

  @override
  bool get isMuted => _isMuted;

  @override
  double get progress => _progress;

  @override
  bool get isDisposed => _isDisposed;

  @override
  Future<void> initialize() async {
    if (_isDisposed) return;
    _state = ReviewVideoPlaybackState.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      final web = WebViewController.fromPlatformCreationParams(
        defaultTargetPlatform == TargetPlatform.iOS
            ? WebKitWebViewControllerCreationParams(
                allowsInlineMediaPlayback: true,
                mediaTypesRequiringUserAction: const {},
              )
            : const PlatformWebViewControllerCreationParams(),
      );
      _web = web;
      final platform = web.platform;
      if (platform is AndroidWebViewController) {
        await platform.setMediaPlaybackRequiresUserGesture(false);
      }
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.setBackgroundColor(Colors.black);
      await web.addJavaScriptChannel(
        'TravelAppPlayer',
        onMessageReceived: (message) => _onPlayerMessage(message.message),
      );
      await web.setNavigationDelegate(
        NavigationDelegate(
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? true) _setError();
          },
        ),
      );
      _readyTimer = Timer(_readyTimeout, () {
        if (_state == ReviewVideoPlaybackState.loading) _setError();
      });
      if (_isDisposed) return;
      await web.loadHtmlString(_playerHtml(sourceUrl));
    } catch (_) {
      _setError();
    }
  }

  void _onPlayerMessage(String raw) {
    if (_isDisposed) return;
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return;
    }
    if (decoded is! Map) return;
    final value = decoded['value'];
    switch (decoded['type']) {
      case 'onPlayerReady':
        _readyTimer?.cancel();
        _state = ReviewVideoPlaybackState.ready;
        _isPlaying = true;
        _send(_isMuted ? 'mute' : 'unMute');
        _send('play');
      case 'onStateChange':
        // 1 = playing, 3 = buffering (still meant to play); others are stopped.
        _isPlaying = value == 1 || value == 3;
      case 'onMute':
        if (value is bool) _isMuted = value;
      case 'onCurrentTime':
        if (value is Map) {
          final current = value['currentTime'];
          final duration = value['duration'];
          if (current is num && duration is num && duration > 0) {
            _progress = (current / duration).clamp(0.0, 1.0).toDouble();
          }
        }
      case 'onPlayerError':
        _setError();
        return;
      default:
        return;
    }
    notifyListeners();
  }

  void _setError() {
    if (_isDisposed) return;
    _readyTimer?.cancel();
    _state = ReviewVideoPlaybackState.networkError;
    _errorMessage = 'Không phát được video TikTok — cần kết nối mạng.';
    _isPlaying = false;
    notifyListeners();
  }

  Future<void> _send(String type) async {
    try {
      await _web?.runJavaScript("travelAppSend('$type')");
    } catch (_) {
      // The player may already be gone; state is reconciled by player events.
    }
  }

  @override
  Future<void> play() async {
    if (_isDisposed || _state != ReviewVideoPlaybackState.ready) return;
    _isPlaying = true;
    notifyListeners();
    await _send('play');
  }

  @override
  Future<void> pause() async {
    if (_isDisposed || _state != ReviewVideoPlaybackState.ready) return;
    _isPlaying = false;
    notifyListeners();
    await _send('pause');
  }

  @override
  Future<void> setMuted(bool muted) async {
    if (_isDisposed) return;
    _isMuted = muted;
    notifyListeners();
    if (_state == ReviewVideoPlaybackState.ready) {
      await _send(muted ? 'mute' : 'unMute');
    }
  }

  @override
  Widget buildVideoSurface(BuildContext context) {
    final web = _web;
    if (web == null) return const SizedBox.shrink();
    // The feed owns tap/double-tap; the player is driven only via postMessage.
    return IgnorePointer(child: WebViewWidget(controller: web));
  }

  @override
  void dispose() {
    _isDisposed = true;
    _readyTimer?.cancel();
    final web = _web;
    _web = null;
    // Stop audio right away even if the platform view outlives this frame.
    web?.loadRequest(Uri.parse('about:blank')).catchError((_) {});
    super.dispose();
  }
}

String _playerHtml(String playerUrl) {
  final src = const HtmlEscape(HtmlEscapeMode.attribute).convert(playerUrl);
  return '''
<!doctype html>
<html><head>
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body{margin:0;height:100%;background:#000;overflow:hidden}iframe{border:0;width:100%;height:100%}</style>
</head><body>
<iframe id="player" src="$src" allow="autoplay; encrypted-media; fullscreen"></iframe>
<script>
window.addEventListener('message', function (event) {
  var data = event.data;
  if (typeof data === 'string') { try { data = JSON.parse(data); } catch (e) { return; } }
  if (data && data['x-tiktok-player']) {
    TravelAppPlayer.postMessage(JSON.stringify({type: data.type, value: data.value}));
  }
});
function travelAppSend(type) {
  document.getElementById('player').contentWindow.postMessage(
    {type: type, 'x-tiktok-player': true}, '*');
}
</script>
</body></html>
''';
}

class VideoPlayerSurfaceController extends ReviewVideoSurfaceController {
  VideoPlayerSurfaceController(this.sourceUrl);

  @override
  final String sourceUrl;

  VideoPlayerController? _player;
  ReviewVideoPlaybackState _state = ReviewVideoPlaybackState.idle;
  String? _errorMessage;
  bool _isMuted = false;
  bool _isDisposed = false;

  @override
  ReviewVideoPlaybackState get state => _state;

  @override
  String? get errorMessage => _errorMessage;

  @override
  bool get isPlaying => _player?.value.isPlaying ?? false;

  @override
  bool get isMuted => _isMuted;

  @override
  double get progress {
    final player = _player;
    if (player == null || !player.value.isInitialized) return 0.0;
    final durationMs = player.value.duration.inMilliseconds;
    if (durationMs <= 0) return 0.0;
    return (player.value.position.inMilliseconds / durationMs).clamp(0.0, 1.0);
  }

  @override
  bool get isDisposed => _isDisposed;

  void _onPlayerValueChanged() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  bool get _isPlatformSupported {
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  @override
  Future<void> initialize() async {
    if (_isDisposed) return;

    _state = ReviewVideoPlaybackState.loading;
    _errorMessage = null;
    notifyListeners();

    final uri = Uri.tryParse(sourceUrl);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      _setNetworkError('URL nguồn video không hợp lệ.');
      return;
    }

    if (!_isPlatformSupported) {
      _setNetworkError(
        'Thiết bị hiện tại chưa hỗ trợ phát video trực tiếp; hãy mở link nguồn bên dưới.',
      );
      return;
    }

    try {
      final controller = VideoPlayerController.networkUrl(uri);
      _player = controller;
      await controller.initialize();
      if (_isDisposed) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(_isMuted ? 0.0 : 1.0);
      controller.addListener(_onPlayerValueChanged);
      await controller.play();
      _state = ReviewVideoPlaybackState.ready;
      notifyListeners();
    } on MissingPluginException {
      _setNetworkError(
        'Cần kết nối mạng trên iOS/Android để phát video Review; có thể mở link nguồn bên dưới.',
      );
    } on PlatformException catch (err) {
      _setNetworkError(
        err.message ??
            'Không thể phát video Review (cần kết nối mạng hoặc mở link nguồn bên dưới).',
      );
    } catch (_) {
      _setNetworkError(
        'Không thể tải luồng video Review — cần kết nối mạng hoặc mở link nguồn.',
      );
    }
  }

  void _setNetworkError(String message) {
    if (_isDisposed) return;
    _state = ReviewVideoPlaybackState.networkError;
    _errorMessage = message;
    notifyListeners();
  }

  @override
  Future<void> play() async {
    final player = _player;
    if (_isDisposed || player == null || !player.value.isInitialized) return;
    await player.play();
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    final player = _player;
    if (_isDisposed || player == null || !player.value.isInitialized) return;
    await player.pause();
    notifyListeners();
  }

  @override
  Future<void> setMuted(bool muted) async {
    _isMuted = muted;
    final player = _player;
    if (!_isDisposed && player != null && player.value.isInitialized) {
      await player.setVolume(muted ? 0.0 : 1.0);
    }
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  Widget buildVideoSurface(BuildContext context) {
    final player = _player;
    if (player == null || !player.value.isInitialized) {
      return const SizedBox.shrink();
    }

    final ratio = player.value.aspectRatio > 0 ? player.value.aspectRatio : 9 / 16;
    return Center(
      child: AspectRatio(
        aspectRatio: ratio,
        child: VideoPlayer(player),
      ),
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    final player = _player;
    _player = null;
    player?.removeListener(_onPlayerValueChanged);
    player?.dispose();
    super.dispose();
  }
}
