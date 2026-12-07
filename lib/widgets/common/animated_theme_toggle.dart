import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Tombol toggle mode gelap/terang dengan transisi ikon bulan & matahari
/// yang berputar saat ditekan, fokus keyboard terlihat, dan target sentuh >= 44px.
class AnimatedThemeToggleButton extends StatefulWidget {
  const AnimatedThemeToggleButton({
    super.key,
    required this.isDarkMode,
    required this.onToggle,
    this.onGradientHeader = false,
    this.size = 44,
    this.iconSize = 20,
  });

  final bool isDarkMode;
  final VoidCallback onToggle;
  final bool onGradientHeader;
  final double size;
  final double iconSize;

  @override
  State<AnimatedThemeToggleButton> createState() =>
      _AnimatedThemeToggleButtonState();
}

class _AnimatedThemeToggleButtonState
    extends State<AnimatedThemeToggleButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = widget.isDarkMode;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final hitSize = widget.size < 44 ? 44.0 : widget.size;

    final Color bgColor = widget.onGradientHeader
        ? Colors.white.withValues(alpha: _hovered ? 0.24 : 0.14)
        : (_hovered ? palette.cardBorder : palette.cardAltBg);

    final Color iconColor = widget.onGradientHeader
        ? (isDark ? palette.iceBlue : Colors.white)
        : (isDark ? palette.iceBlue : palette.textPrimary);

    final Color focusColor = widget.onGradientHeader
        ? palette.iceBlue
        : palette.brandPrimary;

    final double scale = reduceMotion
        ? 1.0
        : _pressed
            ? 0.92
            : (_hovered ? 1.05 : 1.0);

    final animDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 180);
    final switchDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 360);

    final shape = widget.onGradientHeader
        ? const CircleBorder()
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RidingRadius.control),
          );

    return Semantics(
      button: true,
      toggled: isDark,
      label: isDark ? 'Aktifkan Tema Terang' : 'Aktifkan Tema Gelap',
      child: Tooltip(
        message: isDark ? 'Aktifkan Tema Terang' : 'Aktifkan Tema Gelap',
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
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: animDuration,
              curve: Curves.easeOutCubic,
              width: hitSize,
              height: hitSize,
              decoration: BoxDecoration(
                color: bgColor,
                shape: widget.onGradientHeader
                    ? BoxShape.circle
                    : BoxShape.rectangle,
                borderRadius: widget.onGradientHeader
                    ? null
                    : BorderRadius.circular(RidingRadius.control),
                border: _focused
                    ? Border.all(color: focusColor, width: 2.0)
                    : null,
              ),
              child: Material(
                color: Colors.transparent,
                shape: shape,
                child: InkWell(
                  onTap: widget.onToggle,
                  onFocusChange: (focused) =>
                      setState(() => _focused = focused),
                  onHighlightChanged: (pressed) =>
                      setState(() => _pressed = pressed),
                  customBorder: shape,
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: switchDuration,
                      switchInCurve: Curves.easeOutBack,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) {
                        if (reduceMotion) return child;
                        final rotate = Tween<double>(
                          begin: isDark ? -0.4 : 0.4,
                          end: 0.0,
                        ).animate(animation);
                        return FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.55, end: 1.0)
                                .animate(animation),
                            child: RotationTransition(
                              turns: rotate,
                              child: child,
                            ),
                          ),
                        );
                      },
                      child: Icon(
                        isDark
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                        key: ValueKey<bool>(isDark),
                        size: widget.iconSize,
                        color: iconColor,
                      ),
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
