import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/ride_state.dart';

/// Bilah navigasi mengambang (floating dock) tidak flat yang otomatis menyesuaikan
/// tampilan antar platform:
/// - **iOS / macOS**: Apple Liquid Glass dengan kilau spekular & blur dalam.
/// - **Android / Web**: Transparan Blur lembut agar kartu di belakang bar tetap membaur.
class FloatingGlassNavbar extends StatelessWidget {
  const FloatingGlassNavbar({
    super.key,
    required this.controller,
  });

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final width = MediaQuery.sizeOf(context).width;
    final isCompact = width < 520;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          isCompact ? 14 : 24,
          0,
          isCompact ? 14 : 24,
          14,
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: AdaptiveGlassBar(
              borderRadius: 28,
              padding: const EdgeInsets.all(6),
              child: Row(
                children: [
                  Expanded(
                    child: _NavDockItem(
                      icon: Icons.home_outlined,
                      activeIcon: Icons.home_rounded,
                      label: 'Beranda',
                      selected: controller.currentTab == AppViewTab.home,
                      accent: const Color(0xFF4D7C0F),
                      compact: isCompact,
                      onTap: () => controller.setTab(AppViewTab.home),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _NavDockItem(
                      icon: Icons.map_outlined,
                      activeIcon: Icons.map_rounded,
                      label: 'Peta A*',
                      selected:
                          controller.currentTab == AppViewTab.mapDashboard,
                      accent: palette.brandPrimary,
                      compact: isCompact,
                      onTap: () => controller.setTab(AppViewTab.mapDashboard),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _NavDockItem(
                      icon: Icons.settings_outlined,
                      activeIcon: Icons.settings_rounded,
                      label: 'Settings',
                      selected: controller.currentTab == AppViewTab.settings,
                      accent: palette.brandSecondary,
                      compact: isCompact,
                      onTap: () => controller.setTab(AppViewTab.settings),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavDockItem extends StatefulWidget {
  const _NavDockItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.compact,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final Color accent;
  final bool compact;
  final VoidCallback onTap;

  @override
  State<_NavDockItem> createState() => _NavDockItemState();
}

class _NavDockItemState extends State<_NavDockItem> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final selected = widget.selected;
    final activeBg = selected
        ? widget.accent
        : (_hovered
              ? widget.accent.withValues(alpha: 0.12)
              : Colors.transparent);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.95 : (_hovered ? 1.03 : 1.0),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: activeBg,
              borderRadius: BorderRadius.circular(22),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: widget.accent.withValues(alpha: 0.36),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : const [],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                onTap: widget.onTap,
                borderRadius: BorderRadius.circular(22),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.compact ? 8 : 12,
                    vertical: 11,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedScale(
                        scale: selected ? 1.08 : 1.0,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutBack,
                        child: Icon(
                          selected ? widget.activeIcon : widget.icon,
                          size: 19,
                          color: selected
                              ? Colors.white
                              : (_hovered
                                    ? widget.accent
                                    : palette.textSecondary),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: widget.compact ? 11.5 : 12.5,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: selected
                                ? Colors.white
                                : (_hovered
                                      ? palette.textPrimary
                                      : palette.textSecondary),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
