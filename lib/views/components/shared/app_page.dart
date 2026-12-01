import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

/// Consistent screen chrome, also usable by isolated previews without a model.
class AppPage extends StatelessWidget {
  final Widget child;
  final String? title;
  final Widget? leading;
  final Widget? trailing;

  const AppPage({
    super.key,
    required this.child,
    this.title,
    this.leading,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final model = Provider.of<AppModel?>(context);
    final background = readablePageGradient(model?.theme.background ??
        const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.background, AppColors.surface],
        ));
    final inherited = CupertinoTheme.of(context);
    return CupertinoTheme(
      data: inherited.copyWith(
        brightness: Brightness.dark,
        primaryColor: AppColors.accent,
        primaryContrastingColor: AppColors.onAccent,
        textTheme: inherited.textTheme.copyWith(
          textStyle: inherited.textTheme.textStyle.copyWith(
            fontFamily: AppTypography.fontFamily,
            color: AppColors.textPrimary,
            fontSize: 15,
            height: 1.38,
          ),
          navTitleTextStyle: inherited.textTheme.navTitleTextStyle.copyWith(
            fontFamily: AppTypography.fontFamily,
            color: AppColors.textPrimary,
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.15,
          ),
          navActionTextStyle: inherited.textTheme.navActionTextStyle.copyWith(
            fontFamily: AppTypography.fontFamily,
            color: AppColors.accent,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: background),
        child: Stack(
          children: [
            // Subtle warm overhead ambient spotlight to give the dark chess
            // room depth without compromising text contrast.
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.92),
                      radius: 1.1,
                      colors: [
                        AppColors.accent.withValues(alpha: 0.08),
                        const Color(0x00000000),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            CupertinoPageScaffold(
              backgroundColor: CupertinoColors.transparent,
              navigationBar: title == null
                  ? null
                  : CupertinoNavigationBar(
                      backgroundColor:
                          AppColors.surfaceDeep.withValues(alpha: 0.86),
                      border: const Border(
                        bottom: BorderSide(
                          color: AppColors.dividerSoft,
                          width: 0.6,
                        ),
                      ),
                      middle: Text(
                        title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      leading: leading,
                      trailing: trailing,
                    ),
              child: PopScope<Object?>(
                onPopInvokedWithResult: title != null && leading == null
                    ? (didPop, _) {
                        if (didPop) model?.playUiSound();
                      }
                    : null,
                child: SafeArea(child: child),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps long text and controls comfortable to scan on larger windows.
class AppContent extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const AppContent({super.key, required this.child, this.maxWidth = 640});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: SizedBox(width: double.infinity, child: child),
        ),
      );
}
