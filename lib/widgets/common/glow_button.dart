import 'package:material_ui/material_ui.dart';

/// Tombol aksi interaktif dengan efek glow neon halus saat pointer hover,
/// respons tekan (scale-down), serta animasi pendaran yang dioptimalkan
/// untuk web dan desktop tanpa menghilangkan nuansa sentuh mobile.
class GlowActionButton extends StatefulWidget {
  const GlowActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.backgroundColor,
    this.foregroundColor,
    this.glowColor,
    this.borderColor,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
    this.textStyle,
    this.iconSize = 18,
    this.expandWidth = false,
    this.elevationGlow = 1.0,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? glowColor;
  final Color? borderColor;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final TextStyle? textStyle;
  final double iconSize;
  final bool expandWidth;
  final double elevationGlow;

  @override
  State<GlowActionButton> createState() => _GlowActionButtonState();
}

class _GlowActionButtonState extends State<GlowActionButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = widget.onPressed != null;
    final baseBg = widget.backgroundColor ?? theme.colorScheme.primary;
    final fg = widget.foregroundColor ?? theme.colorScheme.onPrimary;
    final glow = widget.glowColor ?? baseBg;

    final double scale = !enabled
        ? 1.0
        : _isPressed
            ? 0.97
            : (_isHovered ? 1.02 : 1.0);

    final Color resolvedBg = !enabled
        ? baseBg.withValues(alpha: 0.45)
        : _isHovered
            ? Color.lerp(baseBg, Colors.white, 0.08) ?? baseBg
            : baseBg;

    final List<BoxShadow> shadows = !enabled
        ? const <BoxShadow>[]
        : _isHovered
            ? <BoxShadow>[
                BoxShadow(
                  color: glow.withValues(alpha: 0.48 * widget.elevationGlow),
                  blurRadius: 22,
                  spreadRadius: 1,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: glow.withValues(alpha: 0.24 * widget.elevationGlow),
                  blurRadius: 36,
                  spreadRadius: 3,
                  offset: const Offset(0, 2),
                ),
              ]
            : <BoxShadow>[
                BoxShadow(
                  color: glow.withValues(alpha: 0.24 * widget.elevationGlow),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ];

    final Color? resolvedBorder = widget.borderColor ??
        (_isHovered && enabled
            ? Colors.white.withValues(alpha: 0.36)
            : null);

    final Widget content = Row(
      mainAxisSize: widget.expandWidth ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, size: widget.iconSize, color: fg),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (widget.textStyle ??
                    theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.1,
                    ))
                ?.copyWith(color: fg),
          ),
        ),
      ],
    );

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
      }),
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _isPressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _isPressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _isPressed = false) : null,
        child: AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 210),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: resolvedBg,
              borderRadius: widget.borderRadius,
              border: resolvedBorder != null
                  ? Border.all(
                      color: resolvedBorder,
                      width: _isHovered && enabled ? 1.3 : 1.0,
                    )
                  : null,
              boxShadow: shadows,
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: widget.borderRadius,
              child: InkWell(
                onTap: widget.onPressed,
                borderRadius: widget.borderRadius,
                splashColor: Colors.white.withValues(alpha: 0.18),
                highlightColor: Colors.white.withValues(alpha: 0.08),
                child: Padding(
                  padding: widget.padding,
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pembungkus kartu/chip interaktif dengan animasi elevasi hover dan pendaran glow.
class HoverGlowContainer extends StatefulWidget {
  const HoverGlowContainer({
    super.key,
    required this.child,
    required this.glowColor,
    this.backgroundColor,
    this.borderColor,
    this.hoverBorderColor,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.padding,
    this.onTap,
    this.baseShadows,
    this.hoverScale = 1.015,
    this.hoverGlowOpacity = 0.28,
  });

  final Widget child;
  final Color glowColor;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? hoverBorderColor;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final List<BoxShadow>? baseShadows;
  final double hoverScale;
  final double hoverGlowOpacity;

  @override
  State<HoverGlowContainer> createState() => _HoverGlowContainerState();
}

class _HoverGlowContainerState extends State<HoverGlowContainer> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null;
    final double scale = !interactive
        ? 1.0
        : _pressed
            ? 0.985
            : (_hovered ? widget.hoverScale : 1.0);

    final shadows = _hovered && interactive
        ? <BoxShadow>[
            BoxShadow(
              color: widget.glowColor.withValues(alpha: widget.hoverGlowOpacity),
              blurRadius: 20,
              spreadRadius: 1,
              offset: const Offset(0, 6),
            ),
            ...?widget.baseShadows,
          ]
        : (widget.baseShadows ?? const <BoxShadow>[]);

    final Color? resolvedBorder = _hovered && interactive
        ? (widget.hoverBorderColor ??
            widget.glowColor.withValues(alpha: 0.35))
        : widget.borderColor;

    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTapDown: interactive ? (_) => setState(() => _pressed = true) : null,
        onTapUp: interactive ? (_) => setState(() => _pressed = false) : null,
        onTapCancel:
            interactive ? () => setState(() => _pressed = false) : null,
        child: AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: widget.backgroundColor,
              borderRadius: widget.borderRadius,
              border: resolvedBorder != null
                  ? Border.all(
                      color: resolvedBorder,
                      width: _hovered && interactive ? 1.3 : 1.0,
                    )
                  : null,
              boxShadow: shadows,
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: widget.borderRadius,
              child: InkWell(
                onTap: widget.onTap,
                borderRadius: widget.borderRadius,
                splashColor: widget.glowColor.withValues(alpha: 0.14),
                highlightColor: widget.glowColor.withValues(alpha: 0.06),
                child: widget.padding != null
                    ? Padding(padding: widget.padding!, child: widget.child)
                    : widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tombol ikon kompak dengan border & pendaran glow saat di-hover.
class GlowIconButton extends StatefulWidget {
  const GlowIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderColor,
    this.glowColor,
    this.size = 38,
    this.iconSize = 19,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;
  final Color? glowColor;
  final double size;
  final double iconSize;

  @override
  State<GlowIconButton> createState() => _GlowIconButtonState();
}

class _GlowIconButtonState extends State<GlowIconButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final glow = widget.glowColor ?? Theme.of(context).colorScheme.primary;
    final enabled = widget.onPressed != null;

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
          child: AnimatedScale(
            scale: !enabled
                ? 1.0
                : _pressed
                    ? 0.92
                    : (_hovered ? 1.07 : 1.0),
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 190),
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: _hovered
                    ? Color.lerp(widget.backgroundColor, glow, 0.14)
                    : widget.backgroundColor,
                borderRadius: BorderRadius.circular(11),
                border: _hovered
                    ? Border.all(
                        color: glow.withValues(alpha: 0.45),
                        width: 1.2,
                      )
                    : null,
                boxShadow: _hovered
                    ? <BoxShadow>[
                        BoxShadow(
                          color: glow.withValues(alpha: 0.36),
                          blurRadius: 14,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : <BoxShadow>[
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(11),
                child: InkWell(
                  onTap: widget.onPressed,
                  borderRadius: BorderRadius.circular(11),
                  child: Icon(
                    widget.icon,
                    size: widget.iconSize,
                    color: _hovered ? glow : widget.foregroundColor,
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
