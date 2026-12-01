import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _graphite = Color(0xFF141519);
const _card = Color(0xFF202126);
const _blue = Color(0xFF4DC6E8);
const _violet = Color(0xFFC0A1DC);

ThemeData veloAzulTheme() {
  final colors = ColorScheme.fromSeed(
    seedColor: _blue,
    brightness: Brightness.dark,
  ).copyWith(
    primary: _blue,
    onPrimary: const Color(0xFF071419),
    secondary: _violet,
    surface: _graphite,
    onSurface: const Color(0xFFEAF0F5),
    surfaceContainer: _card,
    surfaceContainerLow: const Color(0xFF1B2028),
    outline: const Color(0xFF3A424E),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: Colors.transparent,
    dividerColor: const Color(0xFF303843),
    appBarTheme: const AppBarTheme(
      systemOverlayStyle: SystemUiOverlayStyle.light,
      backgroundColor: _graphite,
      foregroundColor: Color(0xFFEAF0F5),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: const Color(0xFF1D232C),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: const BorderSide(color: Color(0xFF343C47), width: .8),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: const Color(0xFF11161D),
      indicatorColor: const Color(0xFF16313C),
      height: 70,
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
        fontSize: 11,
        fontWeight: states.contains(WidgetState.selected)
            ? FontWeight.w600 : FontWeight.w400,
        color: states.contains(WidgetState.selected)
            ? _blue : const Color(0xFFAAB6C3),
      )),
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
        size: 22,
        color: states.contains(WidgetState.selected)
            ? _blue : const Color(0xFFAAB6C3),
      )),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF202730),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: const TextStyle(color: Color(0xFF97A4B2)),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: Color(0xFF37414D)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: Color(0xFF37414D)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: _blue, width: 1.3),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: _blue,
        foregroundColor: const Color(0xFF09161B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: _blue,
      foregroundColor: Color(0xFF09161B),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: Color(0xFF39D2E7),
      textColor: Color(0xFFEAF0F5),
      contentPadding: EdgeInsets.symmetric(horizontal: 13, vertical: 1),
      dense: true,
    ),
  );
}

/// Modo claro de v370. Los datos del taller no intervienen en el tema.
ThemeData v370LightTheme() {
  final colors = ColorScheme.fromSeed(
    seedColor: const Color(0xff007c96),
    brightness: Brightness.light,
  ).copyWith(
    primary: const Color(0xff006d85),
    onPrimary: Colors.white,
    secondary: const Color(0xff7650a6),
    surface: const Color(0xfff4f6f9),
    onSurface: const Color(0xff202833),
    surfaceContainerLow: Colors.white,
    surfaceContainer: const Color(0xffe9edf3),
    onSurfaceVariant: const Color(0xff566477),
    outlineVariant: const Color(0xffdce2e9),
    error: const Color(0xffb52639),
    outline: const Color(0xffaab5c3),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: colors.surface,
    dividerColor: const Color(0xffdce2e9),
    appBarTheme: AppBarTheme(
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: const BorderSide(color: Color(0xffdce2e9), width: .8),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: const Color(0xffe0eff4),
      height: 70,
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
        fontSize: 11,
        fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
        color: states.contains(WidgetState.selected) ? colors.primary : const Color(0xff566477),
      )),
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
        size: 22,
        color: states.contains(WidgetState.selected) ? colors.primary : const Color(0xff566477),
      )),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: const PopupMenuThemeData(color: Colors.white),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.white),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      hintStyle: const TextStyle(color: Color(0xff566477)),
      labelStyle: const TextStyle(color: Color(0xff566477)),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: Color(0xffaab5c3)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide(color: colors.primary, width: 1.3),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: colors.primary, foregroundColor: colors.onPrimary,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: colors.primary,
      textColor: colors.onSurface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 1),
      dense: true,
    ),
  );
}

/// Paleta de compatibilidad de los componentes existentes. El modo oscuro
/// devuelve siempre el valor original. Los identificadores de estado y los
/// colores de los documentos PDF no se modifican.
const _v370LightColors = <int, int>{
  0xff00cbe7: 0xff006d85,
  0xff00cfe6: 0xff006d85,
  0xff00d7e9: 0xff006d85,
  0xff00e2f0: 0xff006d85,
  0xff09ccea: 0xff006d85,
  0xff10d9ef: 0xff006d85,
  0xff11151d: 0xfff4f6f9,
  0xff141922: 0xffe9eef4,
  0xff153642: 0xffe3f1f5,
  0xff16404a: 0xffe3f1f5,
  0xff191e27: 0xffffffff,
  0xff1a202a: 0xffffffff,
  0xff1b222a: 0xffffffff,
  0xff1b222c: 0xffffffff,
  0xff1c2028: 0xffffffff,
  0xff1c232d: 0xffffffff,
  0xff1e2229: 0xffffffff,
  0xff1e242e: 0xffffffff,
  0xff20242b: 0xffffffff,
  0xff20272f: 0xffffffff,
  0xff202733: 0xffffffff,
  0xff202932: 0xffe9eef4,
  0xff20d8ef: 0xff006d85,
  0xff22272f: 0xffffffff,
  0xff232934: 0xffffffff,
  0xff242831: 0xffffffff,
  0xff242d36: 0xffe9eef4,
  0xff263943: 0xffe3f1f5,
  0xff28313c: 0xffdce2e9,
  0xff292635: 0xfff1e9f8,
  0xff292825: 0xfff2ece3,
  0xff29323c: 0xffe9eef4,
  0xff303641: 0xffdce2e9,
  0xff303b49: 0xffdce2e9,
  0xff326f85: 0xffddf0f5,
  0xff34404b: 0xffdce2e9,
  0xff34414f: 0xffdce2e9,
  0xff35424d: 0xffdce2e9,
  0xff387b53: 0xffddf2e6,
  0xff3b4854: 0xffdce2e9,
  0xff3d4652: 0xffdce2e9,
  0xff454b55: 0xffdce2e9,
  0xff4acbe4: 0xff006d85,
  0xff4dc6e8: 0xff006d85,
  0xff555d68: 0xffdce2e9,
  0xff57d7f5: 0xff006d85,
  0xff59616f: 0xffdce2e9,
  0xff66bd88: 0xff257847,
  0xff6be6a0: 0xff257847,
  0xff704e94: 0xffeadff5,
  0xff707b8b: 0xff566477,
  0xff729bff: 0xff315c99,
  0xff72a6ff: 0xff315c99,
  0xff786194: 0xffc3b1d5,
  0xff81dba6: 0xff257847,
  0xff85414d: 0xfff8dde1,
  0xff88703d: 0xfff8eccf,
  0xff8d9ba9: 0xff566477,
  0xff9ac4ff: 0xff315c99,
  0xff9eaab8: 0xff566477,
  0xffa5b2c3: 0xff566477,
  0xffa7b2c0: 0xff566477,
  0xffaab2be: 0xff566477,
  0xffaab6c3: 0xff566477,
  0xffaeb8c5: 0xff566477,
  0xffaf83f2: 0xff7650a6,
  0xffb8a0e8: 0xff7650a6,
  0xffb99aff: 0xff7650a6,
  0xffb9c5d2: 0xff566477,
  0xffbac6d1: 0xff566477,
  0xffc1cbd8: 0xff566477,
  0xffc2ccd4: 0xff566477,
  0xffc5cbd4: 0xff566477,
  0xffc69aff: 0xff7650a6,
  0xffc778e9: 0xff7650a6,
  0xffc8a68d: 0xff885900,
  0xffc9a6f2: 0xff7650a6,
  0xffcfd8e1: 0xff202833,
  0xffd5dde6: 0xff202833,
  0xffd6b8ff: 0xff7650a6,
  0xffdba8ed: 0xff7650a6,
  0xffdd99f7: 0xff7650a6,
  0xffe6edf3: 0xff202833,
  0xffe7c6a5: 0xff885900,
  0xffe7edf2: 0xff202833,
  0xffe8c76d: 0xff885900,
  0xffe8dfcd: 0xff885900,
  0xffeaf0f5: 0xff202833,
  0xffedaafb: 0xff7650a6,
  0xffedf1f6: 0xff202833,
  0xffeeb85d: 0xff885900,
  0xffff6675: 0xffb52639,
  0xffff676f: 0xffb52639,
  0xffffad62: 0xff885900,
  0xffffb86b: 0xff885900,
  0xffffd166: 0xff885900,
  0xffffffff: 0xff202833,
};

Color v370UiColor(BuildContext context, Color dark) {
  if (Theme.of(context).brightness == Brightness.dark) return dark;
  return v370LightColor(dark);
}

Color v370LightColor(Color dark) {
  if (dark == Colors.white24) return const Color(0xffdce2e9);
  final value = _v370LightColors[dark.toARGB32()];
  if (value != null) return Color(value);
  return dark;
}

class VeloAzul extends StatefulWidget {
  const VeloAzul({super.key, required this.child});

  final Widget child;

  @override
  State<VeloAzul> createState() => _VeloAzulState();
}

class _VeloAzulState extends State<VeloAzul>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _pass;
  Timer? _nextPass;
  bool _reduceMotion = false;
  bool _foreground = true;

  bool get _canAnimate => _foreground && !_reduceMotion;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    _foreground =
        binding.lifecycleState == null ||
        binding.lifecycleState == AppLifecycleState.resumed;
    _pass = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..addStatusListener(_onPassStatus);
    binding.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncMotion();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncMotion();
  }

  void _syncMotion() {
    if (!_canAnimate) {
      _nextPass?.cancel();
      _nextPass = null;
      _pass.reset();
      return;
    }
    _schedulePass();
  }

  void _onPassStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _schedulePass();
  }

  void _schedulePass() {
    if (!_canAnimate || _nextPass != null || _pass.isAnimating) return;
    _nextPass = Timer(const Duration(seconds: 2), () {
      _nextPass = null;
      if (mounted && _canAnimate) _pass.forward(from: 0);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nextPass?.cancel();
    _pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: Theme.of(context).colorScheme.surface),
        IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(painter: _VeloPainter(_pass, Theme.of(context).brightness == Brightness.light)),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _VeloPainter extends CustomPainter {
  _VeloPainter(this.progress, this.light) : super(repaint: progress);
  final bool light;

  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0 || t >= 1 || size.isEmpty) return;

    // Move one broad, flattened reflection through the graphite background.
    final band = Rect.fromLTWH(
      0,
      size.height * .08,
      size.width,
      size.height * .75,
    );

    // Match the easing and keyframes of the approved preview.
    final phase = const Cubic(.42, 0, .58, 1).transform(t);
    final (start, end, fromY, toY, fromAlpha, toAlpha) = switch (phase) {
      < .27 => (0.0, .27, .45, .24, 0.0, .17325),
      < .64 => (.27, .64, .24, -.16, .17325, .2205),
      _ => (.64, 1.0, -.16, -.45, .2205, 0.0),
    };
    final fraction = (phase - start) / (end - start);
    final y = size.height * (.50 + fromY + (toY - fromY) * fraction);
    final opacity = fromAlpha + (toAlpha - fromAlpha) * fraction;

    const unit = Rect.fromLTRB(-1, -1, 1, 1);
    final paint = Paint()
      ..shader = RadialGradient(
        radius: .5,
        colors: [
          (light ? const Color(0xff498bb3) : const Color(0xFFADCCE3)).withValues(alpha: opacity),
          (light ? const Color(0xff7d65b1) : const Color(0xFF8DA2C8)).withValues(alpha: opacity * 85 / 255),
          const Color(0x008DA2C8),
        ],
        stops: const [0, .53, .94],
      ).createShader(unit);

    canvas.save();
    canvas.clipRect(band);
    canvas.translate(size.width * .71, y);
    canvas.scale(size.width * .92, size.height * .11);
    canvas.drawOval(unit, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _VeloPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.light != light;
}
