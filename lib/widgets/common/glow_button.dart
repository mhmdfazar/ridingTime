import 'package:material_ui/material_ui.dart';

/// Tombol aksi interaktif dengan respons hover, tekan, dan fokus keyboard.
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
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
    this.textStyle,
    this.iconSize = 18,
    this.expandWidth = false,
    this.elevationGlow = 1.0,
    this.enableGlow = true,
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
  final bool enableGlow;

  @override
  State<GlowActionButton> createState() => _GlowActionButtonState();
}

class _GlowActionButtonState extends State<GlowActionButton> {
  bool _isHovered = false;
  bool _isPressed = false;
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = widget.onPressed != null;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final baseBg = widget.backgroundColor ?? theme.colorScheme.primary;
    final fg = widget.foregroundColor ?? theme.colorScheme.onPrimary;
    final glow = widget.glowColor ?? baseBg;

    final double scale = (!enabled || reduceMotion)
        ? 1.0
        : _isPressed
            ? 0.97
            : (_isHovered ? 1.015 : 1.0);

    final Color resolvedBg = !enabled
        ? baseBg.withValues(alpha: 0.45)
        : _isHovered
            ? Color.lerp(baseBg, fg, 0.08) ?? baseBg
            : baseBg;

    final List<BoxShadow> shadows = !enabled
        ? const <BoxShadow>[]
        : !widget.enableGlow
            ? <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: _isHovered ? 0.14 : 0.07),
                  blurRadius: _isHovered ? 16 : 10,
                  offset: const Offset(0, 4),
                ),
              ]
            : _isHovered
                ? <BoxShadow>[
                    BoxShadow(
                      color: glow.withValues(alpha: 0.34 * widget.elevationGlow),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : <BoxShadow>[
                    BoxShadow(
                      color: glow.withValues(alpha: 0.20 * widget.elevationGlow),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ];

    final Color? resolvedBorder = _isFocused && enabled
        ? theme.colorScheme.primary
        : (widget.borderColor ??
              (_isHovered && enabled
                  ? fg.withValues(alpha: 0.28)
                  : null));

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
                      letterSpacing: 0.05,
                    ))
                ?.copyWith(color: fg),
          ),
        ),
      ],
    );

    final animDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 170);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
      child: MouseRegion(
        cursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.forbidden,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() {
          _isHovered = false;
          _isPressed = false;
        }),
        child: AnimatedScale(
          scale: scale,
          duration: animDuration,
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: animDuration,
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: resolvedBg,
              borderRadius: widget.borderRadius,
              border: resolvedBorder != null
                  ? Border.all(
                      color: resolvedBorder,
                      width: _isFocused ? 2.2 : 1.1,
                    )
                  : null,
              boxShadow: shadows,
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: widget.borderRadius,
              child: InkWell(
                onTap: widget.onPressed,
                onFocusChange: (focused) => setState(() => _isFocused = focused),
                onHighlightChanged: (pressed) {
                  if (enabled) setState(() => _isPressed = pressed);
                },
                borderRadius: widget.borderRadius,
                splashColor: fg.withValues(alpha: 0.14),
                highlightColor: fg.withValues(alpha: 0.08),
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

/// Pembungkus kartu/chip interaktif dengan elevasi terkendali & indikator fokus keyboard.
class HoverGlowContainer extends StatefulWidget {
  const HoverGlowContainer({
    super.key,
    required this.child,
    required this.glowColor,
    this.backgroundColor,
    this.borderColor,
    this.hoverBorderColor,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.padding,
    this.onTap,
    this.baseShadows,
    this.hoverScale = 1.01,
    this.hoverGlowOpacity = 0.20,
    this.enableGlow = false,
    this.semanticLabel,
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
  final bool enableGlow;
  final String? semanticLabel;

  @override
  State<HoverGlowContainer> createState() => _HoverGlowContainerState();
}

class _HoverGlowContainerState extends State<HoverGlowContainer> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final interactive = widget.onTap != null;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final double scale = (!interactive || reduceMotion)
        ? 1.0
        : _pressed
            ? 0.985
            : (_hovered ? widget.hoverScale : 1.0);

    final shadows = _hovered && interactive
        ? <BoxShadow>[
            BoxShadow(
              color: widget.enableGlow
                  ? widget.glowColor.withValues(alpha: widget.hoverGlowOpacity)
                  : Colors.black.withValues(alpha: 0.09),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
            ...?widget.baseShadows,
          ]
        : (widget.baseShadows ?? const <BoxShadow>[]);

    final Color? resolvedBorder = _focused && interactive
        ? theme.colorScheme.primary
        : (_hovered && interactive
              ? (widget.hoverBorderColor ??
                    theme.colorScheme.onSurface.withValues(alpha: 0.14))
              : widget.borderColor);

    final animDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 170);

    Widget result = MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : SystemMouseCursors.basic,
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
          decoration: BoxDecoration(
            color: widget.backgroundColor,
            borderRadius: widget.borderRadius,
            border: resolvedBorder != null
                ? Border.all(
                    color: resolvedBorder,
                    width: _focused ? 2.0 : 1.0,
                  )
                : null,
            boxShadow: shadows,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: widget.borderRadius,
            child: InkWell(
              onTap: widget.onTap,
              onFocusChange: (focused) => setState(() => _focused = focused),
              onHighlightChanged: (pressed) {
                if (interactive) setState(() => _pressed = pressed);
              },
              borderRadius: widget.borderRadius,
              splashColor: widget.glowColor.withValues(alpha: 0.10),
              highlightColor: widget.glowColor.withValues(alpha: 0.05),
              child: widget.padding != null
                  ? Padding(padding: widget.padding!, child: widget.child)
                  : widget.child,
            ),
          ),
        ),
      ),
    );

    if (interactive && widget.semanticLabel != null) {
      result = Semantics(
        button: true,
        label: widget.semanticLabel,
        child: result,
      );
    }

    return result;
  }
}

/// Tombol ikon kompak dengan target sentuh minimum 44px dan indikator fokus keyboard.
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
    this.size = 44,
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
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final accent = widget.glowColor ?? Theme.of(context).colorScheme.primary;
    final enabled = widget.onPressed != null;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final hitSize = widget.size < 44 ? 44.0 : widget.size;

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.tooltip,
      child: Tooltip(
        message: widget.tooltip,
        child: MouseRegion(
          cursor: enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.forbidden,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() {
            _hovered = false;
            _pressed = false;
          }),
          child: AnimatedScale(
            scale: (!enabled || reduceMotion)
                ? 1.0
                : _pressed
                    ? 0.93
                    : (_hovered ? 1.04 : 1.0),
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 150),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              width: hitSize,
              height: hitSize,
              decoration: BoxDecoration(
                color: _hovered
                    ? Color.lerp(widget.backgroundColor, accent, 0.10)
                    : widget.backgroundColor,
                borderRadius: BorderRadius.circular(12),
                border: _focused
                    ? Border.all(color: accent, width: 2.0)
                    : null,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: _hovered ? 0.10 : 0.05),
                    blurRadius: _hovered ? 12 : 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: widget.onPressed,
                  onFocusChange: (focused) =>
                      setState(() => _focused = focused),
                  onHighlightChanged: (pressed) {
                    if (enabled) setState(() => _pressed = pressed);
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Icon(
                    widget.icon,
                    size: widget.iconSize,
                    color: widget.foregroundColor,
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
