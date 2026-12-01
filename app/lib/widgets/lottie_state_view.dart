import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelapp/theme/app_motion.dart';

enum LottieVisualState {
  loading,
  savedOffline,
  empty,
}

/// Self-contained Lottie visual state with reduced-motion fallback.
class LottieStateView extends StatelessWidget {
  const LottieStateView({
    super.key,
    required this.state,
    this.title,
    this.subtitle,
    this.size = 96,
    this.action,
  });

  final LottieVisualState state;
  final String? title;
  final String? subtitle;
  final double size;
  final Widget? action;

  String get _assetPath {
    switch (state) {
      case LottieVisualState.loading:
        return 'assets/lottie/loading.json';
      case LottieVisualState.savedOffline:
        return 'assets/lottie/saved_offline.json';
      case LottieVisualState.empty:
        return 'assets/lottie/empty.json';
    }
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = AppMotion.isReducedMotion(context);
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: Lottie.asset(
            _assetPath,
            animate: !reducedMotion,
            repeat: state == LottieVisualState.loading,
            fit: BoxFit.contain,
          ),
        ),
        if (title != null) ...[
          const SizedBox(height: 10),
          Text(
            title!,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
        ],
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (action != null) ...[
          const SizedBox(height: 12),
          action!,
        ],
      ],
    );
  }
}
