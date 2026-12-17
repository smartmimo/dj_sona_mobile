import 'package:material_ui/material_ui.dart';

extension TextThemeExtension on TextTheme {
  static const String family = "DiGrotesk";
  TextStyle get heading1 => const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: 0.4, fontFamily: family);
  TextStyle get heading2 => const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: 0.4, fontFamily: family);
  TextStyle get heading3 => const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 0.4, fontFamily: family);
  TextStyle get heading4 => const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 0.4, fontFamily: family);
  TextStyle get heading5 => const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 0.4, fontFamily: family);
  TextStyle get heading6 => const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.4, fontFamily: family);
  TextStyle get heading7 => const TextStyle(fontSize: 8, fontWeight: FontWeight.w800, letterSpacing: 0.4, fontFamily: family);
  TextStyle get subtitle3 => const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.4, fontFamily: family);
  TextStyle get bodyXL => const TextStyle(fontSize: 16, fontWeight: FontWeight.w400, fontFamily: family);
  TextStyle get bodyXLBold => const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.4, fontFamily: family);
  TextStyle get bodyL => const TextStyle(fontSize: 14, fontWeight: FontWeight.w400, fontFamily: family);
  TextStyle get bodyLBold => const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.4, fontFamily: family);
  TextStyle get bodyM => const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, fontFamily: family);
  TextStyle get bodyMBold => const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4, fontFamily: family);
  TextStyle get bodyS => const TextStyle(fontSize: 10, fontWeight: FontWeight.w400, fontFamily: family);
  TextStyle get bodySBold => const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.4, fontFamily: family);
  TextStyle get buttonL => const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 0.4, fontFamily: family);
  TextStyle get buttonS => const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 0.4, fontFamily: family);
  TextStyle get label1 => const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, fontFamily: family);
}
