import 'package:chess_room/util/app_design.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

/// Adds subtle spring-like press scale without ever shifting layout bounds.
/// Respects reduced motion preferences automatically.
class TactilePress extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final double pressedScale;
  final bool haptic;

  const TactilePress({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.975,
    this.haptic = false,
  });

  @override
  State<TactilePress> createState() => _TactilePressState();
}

class _TactilePressState extends State<TactilePress> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled || _pressed == value) return;
    if (value && widget.haptic) {
      HapticFeedback.selectionClick();
    }
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed && widget.enabled && !reduceMotion
            ? widget.pressedScale
            : 1.0,
        duration: reduceMotion ? Duration.zero : AppDurations.press,
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Layered surface container with subtle walnut-obsidian depth and hairline rim.
class GameCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool highlighted;
  final bool elevated;
  final double radius;

  const GameCard({
    super.key,
    required this.child,
    this.padding,
    this.highlighted = false,
    this.elevated = false,
    this.radius = AppRadius.md,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: highlighted
              ? const [Color(0xff332D22), Color(0xff26221C)]
              : elevated
                  ? const [AppColors.surfaceRaised, AppColors.surface]
                  : const [AppColors.surfaceElevated, AppColors.surface],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: highlighted ? AppColors.accent : AppColors.dividerSoft,
          width: highlighted ? 1.2 : 0.8,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x38000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );
  }
}

/// Compact uppercase section header for clear visual grouping.
class GameSectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const GameSectionLabel(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: AppTypography.sectionLabel,
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.sm),
          trailing!,
        ],
      ],
    );
  }
}

/// Framed icon badge giving feature icons deliberate weight and polish.
class IconMedallion extends StatelessWidget {
  final IconData icon;
  final double size;
  final double iconSize;
  final Color? color;
  final Color? background;
  final Color? borderColor;

  const IconMedallion({
    super.key,
    required this.icon,
    this.size = 38,
    this.iconSize = 19,
    this.color,
    this.background,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final fg = color ?? AppColors.accent;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background ?? AppColors.accentSoft,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(
          color: borderColor ?? AppColors.accentBorder.withValues(alpha: 0.35),
          width: 0.8,
        ),
      ),
      child: Icon(icon, color: fg, size: iconSize),
    );
  }
}

/// Compact pill badge for streaks, status indicators, and metadata tags.
class StatusPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final Color? background;
  final Color? borderColor;
  final bool dense;

  const StatusPill({
    super.key,
    required this.label,
    this.icon,
    this.color = AppColors.accent,
    this.background,
    this.borderColor,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 10,
        vertical: dense ? 3.5 : 5,
      ),
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(
          color: borderColor ?? color.withValues(alpha: 0.38),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 12.5 : 14, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                color: color,
                fontSize: dense ? 11.5 : 12.5,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Smooth gold progress bar for training mastery and session progress.
class GameProgressBar extends StatelessWidget {
  final double progress;
  final Color color;
  final double height;

  const GameProgressBar({
    super.key,
    required this.progress,
    this.color = AppColors.accent,
    this.height = 6,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        height: height,
        width: double.infinity,
        color: AppColors.surfaceDeep.withValues(alpha: 0.85),
        alignment: AlignmentDirectional.centerStart,
        child: AnimatedFractionallySizedBox(
          duration: reduceMotion ? Duration.zero : AppDurations.slow,
          curve: Curves.easeOutCubic,
          widthFactor: clamped,
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  color,
                  Color.lerp(color, CupertinoColors.white, 0.22)!,
                ],
              ),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hairline horizontal divider inside grouped cards.
class GameDivider extends StatelessWidget {
  final double indent;

  const GameDivider({super.key, this.indent = AppSpacing.lg});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.7,
      margin: EdgeInsets.symmetric(horizontal: indent),
      color: AppColors.dividerSoft,
    );
  }
}
