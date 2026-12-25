import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

// On iOS the active window can resize independently of the device. Let
// UIKit honor the app's supported orientations on every route.
List<DeviceOrientation> get menuOrientations =>
    defaultTargetPlatform == TargetPlatform.android
    ? const [DeviceOrientation.portraitDown, DeviceOrientation.portraitUp]
    : const [];

/// Shared design tokens so spacing, radii, motion and color usage stay
/// consistent across every screen instead of being re-invented per widget.
class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 30;
  static const double xxxl = 40;
}

class AppRadius {
  static const double xs = 8;
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double pill = 250;
}

class AppDurations {
  static const Duration press = Duration(milliseconds: 110);
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 220);
  static const Duration slow = Duration(milliseconds: 320);
}

class AppColors {
  static const Color background = Color(0xff181714);
  static const Color surfaceDeep = Color(0xff141310);
  static const Color surface = Color(0xff24221E);
  static const Color surfaceElevated = Color(0xff2A2722);
  static const Color surfaceRaised = Color(0xff302D27);
  static const Color textPrimary = Color(0xffF4F0E8);
  static const Color textSecondary = Color(0xffC3BDB2);
  static const Color divider = Color(0xff514B40);
  static const Color dividerSoft = Color(0x88514B40);
  static const Color borderSubtle = Color(0x22F4F0E8);
  static const Color accent = Color(0xffD0AD7A);
  static const Color accentBright = Color(0xffE5C896);
  static const Color accentDeep = Color(0xffB38D59);
  static const Color accentSoft = Color(0x24D0AD7A);
  static const Color accentBorder = Color(0x66D0AD7A);
  static const Color onAccent = Color(0xff211D17);
  static const Color onAccentDetail = Color(0xff332C22);
  static const Color success = Color(0xffA6CB9C);
  static const Color successSoft = Color(0x24A6CB9C);
  static const Color warning = Color(0xffE6AA54);
  static const Color warningSoft = Color(0x24E6AA54);
  static const Color error = Color(0xffE0654F);
  static const Color errorSoft = Color(0x24E0654F);
  static const Color disabled = Color(0x66FFFFFF);
  static const Color boardFrame = Color(0xff1C1915);
  static const Color shadow = Color(0x55000000);
}

class AppTypography {
  static const String fontFamily = 'Poppins';

  static const TextStyle title = TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textPrimary,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    height: 1.2,
  );

  static const TextStyle heading = TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textPrimary,
    fontSize: 17,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.15,
    height: 1.25,
  );

  static const TextStyle cardTitle = TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textPrimary,
    fontSize: 15.5,
    fontWeight: FontWeight.w600,
    height: 1.25,
  );

  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textPrimary,
    fontSize: 14.5,
    height: 1.4,
  );

  static const TextStyle bodyMuted = TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textSecondary,
    fontSize: 13.5,
    height: 1.38,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textSecondary,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.3,
  );

  static const TextStyle sectionLabel = TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textSecondary,
    fontSize: 11.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.9,
    height: 1.2,
  );
}

/// Keeps page text readable while retaining each selected theme's hues.
/// Board colors and theme previews use the original, unmodified palette.
LinearGradient readablePageGradient(LinearGradient gradient) {
  final foregrounds = [
    AppColors.textPrimary,
    AppColors.textSecondary,
    AppColors.accent,
  ];
  final needsScrim = gradient.colors.any(
    (background) => foregrounds.any(
      (foreground) =>
          (foreground.computeLuminance() + .05) /
              (background.computeLuminance() + .05) <
          4.5,
    ),
  );
  if (!needsScrim) return gradient;
  // Even white under this scrim supports 4.5:1 for our darkest page text.
  return LinearGradient(
    begin: gradient.begin,
    end: gradient.end,
    stops: gradient.stops,
    tileMode: gradient.tileMode,
    transform: gradient.transform,
    colors: gradient.colors
        .map((color) => Color.alphaBlend(const Color(0xBF000000), color))
        .toList(),
  );
}

/// Minimum touch target per HIG (44pt) / Material (48dp); use 48 as the
/// single cross-platform floor so interactive controls never fall below it.
const double kMinTouchTarget = 48;

/// iOS reports Reduce Motion separately from Android’s animation flag.
bool reduceMotionOf(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion;
