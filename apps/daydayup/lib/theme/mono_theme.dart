import 'package:kit/kit_ui.dart'
    show
        CornerStyle,
        ExtendedColors,
        KitShapes,
        KitSpacing,
        ThemeTokens,
        monoTextTheme,
        themeTokens;
import 'package:material_ui/material_ui.dart' show Brightness, ColorScheme, Color;

/// DayDayUp 的黑白灰 Mono 主题。
///
/// 底座 kit 的 Mono 预设已随 ADR-0003 移除（`ThemeStyle` 只剩 swiss / eInk / ios26），
/// 所以这里按 kit 文档推荐的方式：在 app 层用 `themeTokens(...)` 配一套品牌 tokens，
/// 不新造主题系统、不改 kit。全灰阶、无彩色强调色、全直角。
ThemeTokens dayDayUpMonoTokens(bool isDark, {bool highContrast = false}) =>
    themeTokens(
      colorScheme: isDark ? _monoDarkScheme : _monoLightScheme,
      isDark: isDark,
      extendedColors: isDark ? _monoDarkExtended : _monoLightExtended,
      textTheme: monoTextTheme,
      shapes: KitShapes.square,
      cornerStyle: CornerStyle.square,
      spacing: KitSpacing.m3,
      tagColors: isDark ? _monoDarkTags : _monoLightTags,
      highContrast: highContrast,
    );

const ColorScheme _monoLightScheme = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF111111),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFECECEC),
  onPrimaryContainer: Color(0xFF111111),
  secondary: Color(0xFF555555),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFF0F0F0),
  onSecondaryContainer: Color(0xFF222222),
  tertiary: Color(0xFF777777),
  onTertiary: Color(0xFFFFFFFF),
  tertiaryContainer: Color(0xFFF5F5F5),
  onTertiaryContainer: Color(0xFF111111),
  error: Color(0xFF333333),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFE8E8E8),
  onErrorContainer: Color(0xFF111111),
  surface: Color(0xFFFFFFFF),
  onSurface: Color(0xFF111111),
  onSurfaceVariant: Color(0xFF555555),
  surfaceDim: Color(0xFFD9D9D9),
  surfaceBright: Color(0xFFFFFFFF),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFFAFAFA),
  surfaceContainer: Color(0xFFF5F5F5),
  surfaceContainerHigh: Color(0xFFEFEFEF),
  surfaceContainerHighest: Color(0xFFE6E6E6),
  outline: Color(0xFF111111),
  outlineVariant: Color(0xFFD4D4D4),
  scrim: Color(0xFF000000),
  inverseSurface: Color(0xFF111111),
  onInverseSurface: Color(0xFFFAFAFA),
  inversePrimary: Color(0xFFFAFAFA),
  surfaceTint: Color(0xFFFFFFFF),
);

const ColorScheme _monoDarkScheme = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFFF5F5F5),
  onPrimary: Color(0xFF111111),
  primaryContainer: Color(0xFF2A2A2A),
  onPrimaryContainer: Color(0xFFF5F5F5),
  secondary: Color(0xFFB0B0B0),
  onSecondary: Color(0xFF111111),
  secondaryContainer: Color(0xFF1F1F1F),
  onSecondaryContainer: Color(0xFFEDEDED),
  tertiary: Color(0xFF8E8E8E),
  onTertiary: Color(0xFF111111),
  tertiaryContainer: Color(0xFF242424),
  onTertiaryContainer: Color(0xFFEDEDED),
  error: Color(0xFFE0E0E0),
  onError: Color(0xFF111111),
  errorContainer: Color(0xFF2A2A2A),
  onErrorContainer: Color(0xFFEDEDED),
  surface: Color(0xFF000000),
  onSurface: Color(0xFFF5F5F5),
  onSurfaceVariant: Color(0xFFA6A6A6),
  surfaceDim: Color(0xFF000000),
  surfaceBright: Color(0xFF1F1F1F),
  surfaceContainerLowest: Color(0xFF000000),
  surfaceContainerLow: Color(0xFF0D0D0D),
  surfaceContainer: Color(0xFF141414),
  surfaceContainerHigh: Color(0xFF1F1F1F),
  surfaceContainerHighest: Color(0xFF2A2A2A),
  outline: Color(0xFFF5F5F5),
  outlineVariant: Color(0xFF3D3D3D),
  scrim: Color(0xFF000000),
  inverseSurface: Color(0xFFF5F5F5),
  onInverseSurface: Color(0xFF111111),
  inversePrimary: Color(0xFF111111),
  surfaceTint: Color(0xFF000000),
);

const ExtendedColors _monoLightExtended = ExtendedColors(
  success: Color(0xFF1F1F1F),
  onSuccess: Color(0xFFFFFFFF),
  successContainer: Color(0xFFECECEC),
  onSuccessContainer: Color(0xFF1A1A1A),
  warning: Color(0xFF3D3D3D),
  onWarning: Color(0xFFFFFFFF),
  warningContainer: Color(0xFFEDEDED),
  onWarningContainer: Color(0xFF1A1A1A),
  aiAccent: Color(0xFF222222),
  aiContainer: Color(0xFFF0F0F0),
  onAiContainer: Color(0xFF1A1A1A),
  star: Color(0xFF666666),
);

const ExtendedColors _monoDarkExtended = ExtendedColors(
  success: Color(0xFFE0E0E0),
  onSuccess: Color(0xFF111111),
  successContainer: Color(0xFF2A2A2A),
  onSuccessContainer: Color(0xFFEDEDED),
  warning: Color(0xFFC8C8C8),
  onWarning: Color(0xFF111111),
  warningContainer: Color(0xFF2E2E2E),
  onWarningContainer: Color(0xFFEDEDED),
  aiAccent: Color(0xFFE8E8E8),
  aiContainer: Color(0xFF262626),
  onAiContainer: Color(0xFFEDEDED),
  star: Color(0xFFB0B0B0),
);

const Map<String, Color> _monoLightTags = <String, Color>{
  'neutral': Color(0xFF555555),
  'rose': Color(0xFF777777),
  'sage': Color(0xFF6B6B6B),
  'mauve': Color(0xFF808080),
  'clay': Color(0xFF707070),
  'slate': Color(0xFF5E5E5E),
};

const Map<String, Color> _monoDarkTags = <String, Color>{
  'neutral': Color(0xFFA6A6A6),
  'rose': Color(0xFFBDBDBD),
  'sage': Color(0xFF9E9E9E),
  'mauve': Color(0xFFB5B5B5),
  'clay': Color(0xFFA8A8A8),
  'slate': Color(0xFF9A9A9A),
};
