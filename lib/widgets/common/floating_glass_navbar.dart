import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/ride_state.dart';

/// Bilah navigasi kapsul mengambang 5 menu (Beranda, Cari, tombol lingkaran Peta A*
/// yang terangkat di tengah, Riwayat, dan Settings) dengan indikator kapsul geser
/// animatif saat beralih menu.
class FloatingGlassNavbar extends StatelessWidget {
  const FloatingGlassNavbar({
    super.key,
    required this.controller,
  });

  final NavigationController controller;

  /// Tinggi ruang aman yang harus disediakan konten scroll di atas bilah navigasi.
  static double reservedBottomSpace(BuildContext context) {
    return 108.0 + MediaQuery.paddingOf(context).bottom;
  }

  /// Memetakan tab samping aktif ke slot indeks 0..3 (null bila di Peta tengah).
  int? _sideSlotIndex(AppViewTab tab) {
    return switch (tab) {
      AppViewTab.home => 0,
      AppViewTab.search => 1,
      AppViewTab.history => 2,
      AppViewTab.settings => 3,
      AppViewTab.mapDashboard => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final width = MediaQuery.sizeOf(context).width;
    final isCompact = width < 520;
    final mapSelected = controller.currentTab == AppViewTab.mapDashboard;
    final sideSlot = _sideSlotIndex(controller.currentTab);
    final double centerGap = isCompact ? 62.0 : 76.0;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          isCompact ? 10 : 24,
          0,
          isCompact ? 10 : 24,
          14,
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isCompact ? 420 : 500),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.bottomCenter,
              children: [
                AdaptiveGlassBar(
                  borderRadius: RidingRadius.pill,
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 6 : 14,
                    vertical: 6,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final totalW = constraints.maxWidth;
                      final slotW = ((totalW - centerGap) / 4.0).clamp(
                        36.0,
                        160.0,
                      );
                      final double pillLeft = switch (sideSlot) {
                        0 => 0.0,
                        1 => slotW,
                        2 => slotW * 2 + centerGap,
                        3 => slotW * 3 + centerGap,
                        _ => (totalW - slotW) / 2,
                      };

                      return Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          // Indikator kapsul aktif yang bergeser mulus antar menu bar
                          AnimatedPositioned(
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 300),
                            curve: Curves.easeOutCubic,
                            left: pillLeft,
                            top: 0,
                            bottom: 0,
                            width: slotW,
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                duration: reduceMotion
                                    ? Duration.zero
                                    : const Duration(milliseconds: 220),
                                opacity: sideSlot != null ? 1.0 : 0.0,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: palette.brandPrimary.withValues(
                                      alpha: palette.isDark ? 0.22 : 0.12,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      RidingRadius.pill,
                                    ),
                                    border: Border.all(
                                      color: palette.brandPrimary.withValues(
                                        alpha: palette.isDark ? 0.36 : 0.22,
                                      ),
                                      width: 1.0,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: _NavTabButton(
                                  icon: Icons.home_outlined,
                                  activeIcon: Icons.home_rounded,
                                  label: 'Beranda',
                                  compact: isCompact,
                                  selected:
                                      controller.currentTab == AppViewTab.home,
                                  onTap: () =>
                                      controller.setTab(AppViewTab.home),
                                ),
                              ),
                              Expanded(
                                child: _NavTabButton(
                                  icon: Icons.search_rounded,
                                  activeIcon: Icons.search_rounded,
                                  label: 'Cari',
                                  compact: isCompact,
                                  selected:
                                      controller.currentTab == AppViewTab.search,
                                  onTap: () =>
                                      controller.setTab(AppViewTab.search),
                                ),
                              ),
                              SizedBox(width: centerGap),
                              Expanded(
                                child: _NavTabButton(
                                  icon: Icons.bookmark_border_rounded,
                                  activeIcon: Icons.bookmark_rounded,
                                  label: 'Riwayat',
                                  compact: isCompact,
                                  selected:
                                      controller.currentTab ==
                                      AppViewTab.history,
                                  onTap: () =>
                                      controller.setTab(AppViewTab.history),
                                ),
                              ),
                              Expanded(
                                child: _NavTabButton(
                                  icon: Icons.settings_outlined,
                                  activeIcon: Icons.settings_rounded,
                                  label: 'Settings',
                                  compact: isCompact,
                                  selected:
                                      controller.currentTab ==
                                      AppViewTab.settings,
                                  onTap: () =>
                                      controller.setTab(AppViewTab.settings),
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
                Positioned(
                  bottom: 13,
                  child: _FloatingCenterMapButton(
                    selected: mapSelected,
                    compact: isCompact,
                    onTap: () => controller.setTab(AppViewTab.mapDashboard),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTabButton extends StatefulWidget {
  const _NavTabButton({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.compact,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool compact;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavTabButton> createState() => _NavTabButtonState();
}

class _NavTabButtonState extends State<_NavTabButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final selected = widget.selected;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final Color contentColor = selected
        ? palette.brandPrimary
        : (_hovered ? palette.textPrimary : palette.textMuted);

    final Color hoverFill = (!selected && _hovered)
        ? palette.textPrimary.withValues(alpha: palette.isDark ? 0.08 : 0.05)
        : Colors.transparent;

    final animDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 180);

    return Semantics(
      button: true,
      selected: selected,
      label: widget.label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 44),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() {
            _hovered = false;
            _pressed = false;
          }),
          child: AnimatedScale(
            scale: reduceMotion
                ? 1.0
                : _pressed
                    ? 0.94
                    : (selected ? 1.04 : (_hovered ? 1.02 : 1.0)),
            duration: animDuration,
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: animDuration,
              decoration: BoxDecoration(
                color: hoverFill,
                borderRadius: BorderRadius.circular(RidingRadius.pill),
                border: _focused
                    ? Border.all(color: palette.brandPrimary, width: 2.0)
                    : null,
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(RidingRadius.pill),
                child: InkWell(
                  onTap: widget.onTap,
                  onFocusChange: (focused) =>
                      setState(() => _focused = focused),
                  onHighlightChanged: (pressed) =>
                      setState(() => _pressed = pressed),
                  borderRadius: BorderRadius.circular(RidingRadius.pill),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.compact ? 4 : 8,
                      vertical: 6,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          selected ? widget.activeIcon : widget.icon,
                          size: widget.compact ? 20 : 21,
                          color: contentColor,
                        ),
                        const SizedBox(height: 2.5),
                        Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: widget.compact ? 10.5 : 11.2,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: contentColor,
                            height: 1.1,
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
      ),
    );
  }
}

class _FloatingCenterMapButton extends StatefulWidget {
  const _FloatingCenterMapButton({
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  State<_FloatingCenterMapButton> createState() =>
      _FloatingCenterMapButtonState();
}

class _FloatingCenterMapButtonState extends State<_FloatingCenterMapButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final animDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 180);

    final double scale = reduceMotion
        ? 1.0
        : _pressed
            ? 0.92
            : (_hovered ? 1.07 : 1.0);

    final double size = widget.compact ? 56 : 60;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: 'Buka Peta A*',
      child: Tooltip(
        message: 'Buka Peta Navigasi A*',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() {
            _hovered = false;
            _pressed = false;
          }),
          child: AnimatedScale(
            scale: scale,
            duration: animDuration,
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: animDuration,
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFF014BAA),
                    Color(0xFF052659),
                    Color(0xFF021024),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(
                  color: _focused
                      ? palette.iceBlue
                      : (palette.isDark
                            ? palette.iceBlue.withValues(alpha: 0.72)
                            : Colors.white.withValues(alpha: 0.92)),
                  width: _focused ? 2.6 : 2.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF014BAA).withValues(
                      alpha: _hovered ? 0.54 : 0.38,
                    ),
                    blurRadius: _hovered ? 24 : 18,
                    spreadRadius: _hovered ? 1.5 : 0,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: widget.onTap,
                  onFocusChange: (focused) =>
                      setState(() => _focused = focused),
                  onHighlightChanged: (pressed) =>
                      setState(() => _pressed = pressed),
                  customBorder: const CircleBorder(),
                  splashColor: palette.iceBlue.withValues(alpha: 0.24),
                  child: Center(
                    child: Icon(
                      widget.selected
                          ? Icons.explore_rounded
                          : Icons.explore_outlined,
                      size: widget.compact ? 25 : 27,
                      color: Colors.white,
                    ),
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
