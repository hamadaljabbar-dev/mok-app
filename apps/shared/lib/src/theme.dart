import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';

const kAccent = Color(0xFF7C5CFF);
const kAccent2 = Color(0xFF2FD4FF);
const kOk = Color(0xFF2ECC8F);
const kBad = Color(0xFFFF5D73);
const kWarn = Color(0xFFFFB84D);

ThemeData mokTheme() {
  final base = ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: kAccent), scaffoldBackgroundColor: const Color(0xFFF6F7FB));
  return base.copyWith(
    textTheme: GoogleFonts.alexandriaTextTheme(base.textTheme),
    appBarTheme: const AppBarTheme(centerTitle: true, backgroundColor: Colors.white, surfaceTintColor: Colors.white),
    cardTheme: CardThemeData(elevation: 0, color: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
  );
}

/// إعدادات اللغة العربية واتجاه اليمين لليسار لـ MaterialApp.
const mokLocale = Locale('ar');
const mokLocalizations = <LocalizationsDelegate<dynamic>>[
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];
