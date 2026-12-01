import 'package:material_ui/material_ui.dart';
import 'package:travelapp/theme/app_motion.dart';
import 'package:travelapp/theme/app_theme.dart';
import 'package:travelapp/widgets/liquid_glass.dart';

enum TravelTab {
  home('Trang chủ', Icons.home_outlined, Icons.home_rounded),
  map('Bản đồ', Icons.map_outlined, Icons.map_rounded),
  video('Video', Icons.play_circle_outline, Icons.play_circle_rounded),
  explore('Khám phá', Icons.explore_outlined, Icons.explore_rounded),
  saved('Đã lưu', Icons.bookmarks_outlined, Icons.bookmarks_rounded);

  const TravelTab(this.label, this.icon, this.activeIcon);

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// Floating 5-tab Liquid Glass bottom bar with a morphing active capsule indicator.
class LiquidGlassBottomBar extends StatelessWidget {
  const LiquidGlassBottomBar({
    super.key,
    required this.selectedTab,
    required this.onSelectTab,
    this.savedCount = 0,
  });

  final TravelTab selectedTab;
  final ValueChanged<TravelTab> onSelectTab;
  final int savedCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final glass = AppTheme.glassOf(context);
    final tabs = TravelTab.values;
    final glideDuration = AppMotion.resolveDuration(
      context,
      AppMotion.capsuleGlideDuration,
    );

    return LiquidGlassCapsule(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      borderRadius: 28,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slotWidth = constraints.maxWidth / tabs.length;
          return SizedBox(
            height: 54,
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: glideDuration,
                  curve: AppMotion.decelerateCurve,
                  left: selectedTab.index * slotWidth + 2,
                  top: 3,
                  bottom: 3,
                  width: (slotWidth - 4).clamp(44, double.infinity),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: glass.liquidActivePillFill,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: theme.colorScheme.primary.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: tabs.map((tab) {
                    final isSelected = tab == selectedTab;
                    final selectedForeground =
                        theme.brightness == Brightness.light
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.primary;
                    final color = isSelected
                        ? selectedForeground
                        : theme.colorScheme.onSurfaceVariant;
                    return Expanded(
                      child: Semantics(
                        selected: isSelected,
                        button: true,
                        label: tab.label,
                        child: InkWell(
                          key: ValueKey('shell-tab-${tab.label}'),
                          borderRadius: BorderRadius.circular(22),
                          onTap: () => onSelectTab(tab),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: 48,
                              minWidth: 48,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Icon(
                                      isSelected ? tab.activeIcon : tab.icon,
                                      size: 21,
                                      color: color,
                                    ),
                                    if (tab == TravelTab.saved && savedCount > 0)
                                      Positioned(
                                        right: -18,
                                        top: -5,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.secondary,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            '($savedCount)',
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w700,
                                              color:
                                                  theme.colorScheme.onSecondary,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  tab.label,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: color,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
