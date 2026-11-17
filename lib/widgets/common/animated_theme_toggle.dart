import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Tombol toggle mode gelap/terang dengan animasi logo bulan & matahari yang berputar,
/// memantul (elastic scale), serta memancarkan pendaran aura hover.
class AnimatedThemeToggleButton extends StatefulWidget {
  const AnimatedThemeToggleButton({
    super.key,
    required this.isDarkMode,
    required this.onToggle,
    this.onGradientHeader = false,
    this.size = 38,
    this.iconSize = 19,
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

class _AnimatedThemeToggleButtonState extends State<AnimatedThemeToggleButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  bool _hovered = false;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = widget.isDarkMode;

    // Warna pendaran menyesuaikan mode: indigo/cyan bulan saat malam, emas hangat saat siang.
    final Color glowColor = isDark
        ? const Color(0xFFFBBF24)
        : (widget.onGradientHeader
              ? const Color(0xFF38BDF8)
              : const Color(0xFF6366F1));

    final Color bgColor = widget.onGradientHeader
        ? Colors.white.withValues(alpha: _hovered ? 0.28 : 0.18)
        : (_hovered
              ? Color.lerp(palette.cardAltBg, glowColor, 0.14)!
              : palette.cardAltBg);

    final Color? borderColor = widget.onGradientHeader
        ? (_hovered ? Colors.white.withValues(alpha: 0.72) : null)
        : (_hovered ? glowColor.withValues(alpha: 0.55) : null);

    final Color iconColor = isDark
        ? const Color(0xFFFDE047)
        : (widget.onGradientHeader ? Colors.white : palette.textPrimary);

    final double scale = _pressed
        ? 0.90
        : _hovered
        ? 1.09
        : 1.0;

    return Tooltip(
      message: isDark ? 'Aktifkan Tema Terang' : 'Aktifkan Tema Gelap',
      child: MouseRegion(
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
            scale: scale,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutBack,
            child: AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                final ambient = 0.20 + _pulseController.value * 0.16;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    color: bgColor,
                    shape: widget.onGradientHeader
                        ? BoxShape.circle
                        : BoxShape.rectangle,
                    borderRadius: widget.onGradientHeader
                        ? null
                        : BorderRadius.circular(11),
                    border: borderColor != null
                        ? Border.all(
                            color: borderColor,
                            width: 1.4,
                          )
                        : null,
                    boxShadow: [
                      BoxShadow(
                        color: glowColor.withValues(
                          alpha: _hovered ? 0.46 : (isDark ? ambient : 0.10),
                        ),
                        blurRadius: _hovered ? 16 : (isDark ? 12 : 6),
                        spreadRadius: _hovered ? 1.5 : 0,
                      ),
                    ],
                  ),
                  child: child,
                );
              },
              child: Material(
                color: Colors.transparent,
                shape: widget.onGradientHeader
                    ? const CircleBorder()
                    : RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                child: InkWell(
                  onTap: widget.onToggle,
                  customBorder: widget.onGradientHeader
                      ? const CircleBorder()
                      : RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Bintang aksen kecil berkedip saat logo bulan/mode gelap aktif.
                      if (!isDark)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: FadeTransition(
                            opacity: Tween<double>(begin: 0.35, end: 1.0)
                                .animate(_pulseController),
                            child: Container(
                              width: 4,
                              height: 4,
                              decoration: BoxDecoration(
                                color: widget.onGradientHeader
                                    ? const Color(0xFFBAE6FD)
                                    : palette.brandPrimary,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 460),
                        switchInCurve: Curves.easeOutBack,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) {
                          final rotate = Tween<double>(
                            begin: isDark ? -0.45 : 0.45,
                            end: 0.0,
                          ).animate(animation);
                          return FadeTransition(
                            opacity: animation,
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.42, end: 1.0)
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
