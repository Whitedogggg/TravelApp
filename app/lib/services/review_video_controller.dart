import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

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
  bool get isDisposed;

  Future<void> initialize();
  Future<void> play();
  Future<void> pause();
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
    return VideoPlayerSurfaceController(sourceUrl);
  }
}

class VideoPlayerSurfaceController extends ReviewVideoSurfaceController {
  VideoPlayerSurfaceController(this.sourceUrl);

  @override
  final String sourceUrl;

  VideoPlayerController? _player;
  ReviewVideoPlaybackState _state = ReviewVideoPlaybackState.idle;
  String? _errorMessage;
  bool _isDisposed = false;

  @override
  ReviewVideoPlaybackState get state => _state;

  @override
  String? get errorMessage => _errorMessage;

  @override
  bool get isPlaying => _player?.value.isPlaying ?? false;

  @override
  bool get isDisposed => _isDisposed;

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
  Widget buildVideoSurface(BuildContext context) {
    final player = _player;
    if (player == null || !player.value.isInitialized) {
      return const SizedBox.shrink();
    }

    final ratio = player.value.aspectRatio > 0 ? player.value.aspectRatio : 9 / 16;
    return GestureDetector(
      onTap: () {
        if (player.value.isPlaying) {
          pause();
        } else {
          play();
        }
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          Center(
            child: AspectRatio(
              aspectRatio: ratio,
              child: VideoPlayer(player),
            ),
          ),
          if (!player.value.isPlaying)
            const Icon(
              Icons.play_arrow_rounded,
              size: 56,
              color: Colors.white70,
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    final player = _player;
    _player = null;
    player?.dispose();
    super.dispose();
  }
}
