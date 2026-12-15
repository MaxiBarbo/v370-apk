import 'v370_user_guide.dart';
import 'v370_notification_preferences.dart';
import 'v370_web_connection_page.dart';
import 'v370_web_sync.dart';
import 'v370_public_tracking_sync.dart';
import 'v370_notifications.dart';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'v370_localization.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'v370_icon_colors.dart';

import 'velo_azul.dart';
import 'orden_soc.dart';

import 'workshop_sample.dart';
import 'v370_informacion_frp.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const V370App());
}

class V370App extends StatefulWidget {
  const V370App({super.key});

  @override
  State<V370App> createState() => _V370AppState();
}

class _V370AppState extends State<V370App> {
  final _shellKey = GlobalKey<_WorkshopShellState>();
  static const _storage = FlutterSecureStorage();
  static const _themeKey = 'v370_ui_theme_v1';
  ThemeMode _themeMode = ThemeMode.dark;
  bool _savingTheme = false;
  bool _themeSelected = false;
  static const _languageKey = 'v370_ui_language_v1';
  Locale _locale = const Locale('es', 'AR');
  bool _savingLanguage = false;
  bool _languageSelected = false;

  Future<void> _initializeNotificationNavigation() async {
    final notifications = V370Notifications.instance;

    notifications.setNotificationTapHandler(_handleNotificationPayload);

    try {
      await notifications.initialize();

      final payload = await notifications.getLaunchPayload();

      if (payload != null) {
        _handleNotificationPayload(payload);
      }
    } catch (error, stack) {
      debugPrint(
        'v370: error al inicializar la navegacion '
        'de notificaciones: $error',
      );
      debugPrintStack(stackTrace: stack);
    }
  }

  void _handleNotificationPayload(String? payload) {
    final code = V370Notifications.instance.orderCodeFromPayload(payload);

    if (code == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _shellKey.currentState?._openOrderFromNotification(code);
    });
  }

  Future<void> _restoreLanguage() async {
    try {
      final value = await _storage.read(key: _languageKey);
      if (!mounted || _languageSelected) return;
      if (value == 'en' || value == 'es') {
        setState(
          () => _locale = value == 'en'
              ? const Locale('en')
              : const Locale('es', 'AR'),
        );
      }
    } catch (error) {
      debugPrint('v370: language read failed: $error');
    }
  }

  Future<bool> _selectLanguage(String value) async {
    if (_savingLanguage || (value != 'en' && value != 'es')) return false;
    _savingLanguage = true;
    _languageSelected = true;
    try {
      await _storage.write(key: _languageKey, value: value);
      v370SyncWorkshopReminders();
      if (mounted) {
        setState(
          () => _locale = value == 'en'
              ? const Locale('en')
              : const Locale('es', 'AR'),
        );
      }
      return true;
    } catch (error) {
      debugPrint('v370: language save failed: $error');
      return false;
    } finally {
      _savingLanguage = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _restoreTheme();
    _restoreLanguage();
    _initializeNotificationNavigation();
    v370SyncWorkshopReminders();
    V370WebSync.instance.start();
    V370PublicTrackingSync.instance.start();
  }

  @override
  void dispose() {
    V370PublicTrackingSync.instance.stop();
    V370WebSync.instance.stop();
    super.dispose();
  }

  Future<void> _restoreTheme() async {
    try {
      final value = await _storage.read(key: _themeKey);
      if (!mounted || _themeSelected) return;
      if (value == 'light' || value == 'dark') {
        setState(
          () =>
              _themeMode = value == 'light' ? ThemeMode.light : ThemeMode.dark,
        );
      }
    } catch (error) {
      debugPrint('v370: no se pudo leer el tema: $error');
    }
  }

  Future<bool> _selectTheme(ThemeMode value) async {
    if (_savingTheme) return false;
    _savingTheme = true;
    _themeSelected = true;
    try {
      await _storage.write(
        key: _themeKey,
        value: value == ThemeMode.light ? 'light' : 'dark',
      );
      if (mounted) setState(() => _themeMode = value);
      return true;
    } catch (error) {
      debugPrint('v370: no se pudo guardar el tema: $error');
      return false;
    } finally {
      _savingTheme = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    v370SetLanguage(_locale.languageCode);
    return MaterialApp(
      title: 'v370',
      debugShowCheckedModeBanner: false,
      theme: v370LightTheme(),
      darkTheme: veloAzulTheme(),
      themeMode: _themeMode,
      locale: _locale,
      supportedLocales: const [Locale('es', 'AR'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      themeAnimationDuration: Duration.zero,
      builder: (context, child) => SocHomeScope(
        onHome: () => _shellKey.currentState?._goHome(),
        child: child ?? const SizedBox.shrink(),
      ),
      home: WorkshopShell(key: _shellKey),
    );
  }
}

class WorkshopShell extends StatefulWidget {
  const WorkshopShell({super.key});

  @override
  State<WorkshopShell> createState() => _WorkshopShellState();
}

class _WorkshopShellState extends State<WorkshopShell> {
  Widget _sectionNavigation(int selectedIndex, ValueChanged<int> onSelected) =>
      NavigationBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        selectedIndex: selectedIndex,
        onDestinationSelected: onSelected,
        destinations: [
          for (final item in _sections)
            NavigationDestination(
              icon: V370Icon(item.icon),
              label: v370Tr(context, item.label),
            ),
        ],
      );

  void _leaveSuppliersFor(int index) {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => _selectedIndex = index);
  }

  int _selectedIndex = 0;
  bool _openingNotificationOrder = false;

  void _goHome() {
    if (_selectedIndex != 0) {
      setState(() => _selectedIndex = 0);
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _openOrderFromNotification(String code) async {
    if (!mounted || _openingNotificationOrder) return;

    _openingNotificationOrder = true;

    try {
      Navigator.of(context).popUntil((route) => route.isFirst);

      if (!mounted) return;

      if (_selectedIndex != 0) {
        setState(() => _selectedIndex = 0);
      }

      final opened = await openWorkshopOrderDetails(context, code);

      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: V370Text(
              'No se encontro la orden asociada a esta notificacion.',
            ),
          ),
        );
      }
    } catch (error, stack) {
      debugPrint('v370: error abriendo orden desde aviso: $error');
      debugPrintStack(stackTrace: stack);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('No se pudo abrir la orden.')),
        );
      }
    } finally {
      _openingNotificationOrder = false;
    }
  }

  static const _sections = [
    (label: 'Inicio', icon: Icons.home_outlined, links: <String>[]),
    (label: 'Órdenes', icon: Icons.receipt_long_outlined, links: <String>[]),
    (label: 'Clientes', icon: Icons.people_outline, links: <String>[]),
    (
      label: 'Gestión',
      icon: Icons.grid_view_outlined,
      links: [
        'Presupuestos',
        'Ingresos',
        'Inventario',
        'Proveedores',
        'Información FRP',
        'Indicadores',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final section = _sections[_selectedIndex];
    final isHome = _selectedIndex == 0;

    return OrdenSocBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: OrdenSocHeader(
          title: V370Text(section.label),
          actions: [if (section.label == 'Gestión') const _V370AnimatedGear()],
          showBackButton: false,
          showSectionMenu: !isHome && section.label != 'Gestión',
          headerActions: isHome
              ? [
                  IconButton(
                    tooltip: v370Tr(context, 'Cuenta'),
                    icon: const V370Icon(Icons.person_outline),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const V370Text('Cuenta'),
                        content: const V370Text(
                          'El inicio de sesión está pendiente de conectar.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const V370Text('Cerrar'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ]
              : null,
        ),
        body: isHome
            ? const WorkshopInicio()
            : section.label == 'Gestión'
            ? _V370ManagementMenu(
                selectedIndex: _selectedIndex,
                sectionNavigation: _sectionNavigation,
                leaveSuppliersFor: _leaveSuppliersFor,
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (section.label != "Gestión")
                    WorkshopSampleLink(section: section.label),
                  // Accesos previstos para el MVP 2.
                  for (final (label, icon) in switch (section.label) {
                    'Órdenes' => const [
                      (
                        'Reingresos y garantías',
                        Icons.assignment_return_outlined,
                      ),
                      ('Órdenes demoradas', Icons.schedule_outlined),
                    ],
                    'Clientes' => const [
                      ('Historial por equipo', Icons.history),
                      ('Consultas recibidas', Icons.mail_outline),
                    ],
                    _ => const <(String, IconData)>[],
                  })
                    Card(
                      child: ListTile(
                        leading: CustomPaint(
                          size: const Size.square(24),
                          painter: _Mvp2IconPainter(
                            icon,
                            Theme.of(context).brightness == Brightness.light,
                          ),
                        ),

                        title: V370Text(label),
                        trailing: const V370Icon(Icons.chevron_right),
                        onTap: label == 'Consultas recibidas'
                            ? () => openV370WebInbox(context)
                            : () => ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  const SnackBar(
                                    content: V370Text('Previsto en el próximo MVP'),
                                  ),
                                ),
                      ),
                    ),

                  for (final label in section.links)
                    if (label == 'Presupuestos')
                      const WorkshopBudgetsLink()
                    else if (label == 'Ingresos')
                      const WorkshopIncomeLink()
                    else if (label == 'Información FRP')
                      const Card(child: InformacionFrpExtra())
                    else if (label == 'Indicadores')
                      Card(
                        child: ListTile(
                          leading: const V370Icon(Icons.insights_outlined),
                          title: const V370Text('Indicadores'),
                          trailing: const V370Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const WorkshopIndicatorsPage(),
                            ),
                          ),
                        ),
                      )
                    else if (label == 'Inventario' || label == 'Proveedores')
                      WorkshopCatalogLink(
                        suppliers: label == 'Proveedores',
                        supplierNavigation: _sectionNavigation(
                          _selectedIndex,
                          _leaveSuppliersFor,
                        ),
                      )
                    else
                      Card(
                        child: ListTile(
                          title: V370Text(label),
                          trailing: const V370Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (context) => Scaffold(
                                appBar: AppBar(title: V370Text(label)),
                                body: const Center(
                                  child: V370Text('Pantalla inicial'),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                ],
              ),
        bottomNavigationBar: _sectionNavigation(_selectedIndex, (index) {
          setState(() => _selectedIndex = index);
        }),
      ),
    );
  }
}

/// Menú de Gestión: presentación de alta fidelidad, accesos originales intactos.
class _V370ManagementMenu extends StatelessWidget {
  const _V370ManagementMenu({
    required this.selectedIndex,
    required this.sectionNavigation,
    required this.leaveSuppliersFor,
  });

  final int selectedIndex;
  final Widget Function(int, ValueChanged<int>) sectionNavigation;
  final ValueChanged<int> leaveSuppliersFor;

  static const _cyan = Color(0xFF4DC6E8);

  Widget _tile(BuildContext context, Widget child) => IconTheme(
    data: IconThemeData(color: v370UiColor(context, _cyan), size: 22),
    child: DefaultTextStyle.merge(
      style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
      child: child,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: V370Text(
                'Administración y configuración',
                style: TextStyle(
                  color: v370UiColor(context, const Color(0xFFAAB6C3)),
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 15),
        _tile(context, const WorkshopBudgetsLink()),
        _tile(context, const WorkshopIncomeLink()),
        _tile(
          context,
          WorkshopCatalogLink(
            suppliers: false,
            supplierNavigation: sectionNavigation(
              selectedIndex,
              leaveSuppliersFor,
            ),
          ),
        ),
        _tile(
          context,
          WorkshopCatalogLink(
            suppliers: true,
            supplierNavigation: sectionNavigation(
              selectedIndex,
              leaveSuppliersFor,
            ),
          ),
        ),
        _tile(context, const Card(child: InformacionFrpExtra())),
        _tile(
          context,
          Card(
            child: ListTile(
              leading: const V370Icon(Icons.bar_chart_outlined),
              title: const V370Text('Indicadores'),
              trailing: const V370Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const WorkshopIndicatorsPage(),
                ),
              ),
            ),
          ),
        ),
        _tile(context, Card(child: ListTile(
          leading: const V370Icon(Icons.menu_book_outlined),
          title: Text(Localizations.localeOf(context).languageCode == 'en' ? 'User guide' : 'Guía de uso'),
          trailing: const V370Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const V370UserGuidePage(),
          )),
        ))),
      ],
    );
  }
}

class _Mvp2IconPainter extends CustomPainter {
  const _Mvp2IconPainter(this.icon, this.light);

  final bool light;

  final IconData icon;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    switch (icon) {
      case Icons.assignment_return_outlined:
        stroke.color = light
            ? const Color(0xff7650a6)
            : const Color(0xffad73e0);
        canvas.drawPath(
          Path()
            ..moveTo(6.5, 5)
            ..lineTo(2, 9.5)
            ..lineTo(6.5, 14)
            ..moveTo(2, 9.5)
            ..lineTo(16, 9.5)
            ..arcToPoint(
              const Offset(16, 20),
              radius: const Radius.circular(5.25),
            )
            ..lineTo(8, 20),
          stroke,
        );
        break;
      case Icons.schedule_outlined:
        stroke.color = light
            ? const Color(0xff885900)
            : const Color(0xffffaa00);
        canvas.drawCircle(const Offset(12, 12), 10, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(12, 6)
            ..lineTo(12, 12)
            ..lineTo(16.5, 14),
          stroke,
        );
        break;
      case Icons.history:
        stroke.color = light
            ? const Color(0xff7650a6)
            : const Color(0xffba6bea);
        canvas.drawPath(
          Path()
            ..moveTo(8.5, 22)
            ..lineTo(3.5, 22)
            ..quadraticBezierTo(2, 22, 2, 20.5)
            ..lineTo(2, 3.5)
            ..quadraticBezierTo(2, 2, 3.5, 2)
            ..lineTo(14.5, 2)
            ..quadraticBezierTo(16, 2, 16, 3.5)
            ..lineTo(16, 7.5),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(9, 15.5)
            ..arcToPoint(
              const Offset(10.5, 20.5),
              radius: const Radius.circular(6.5),
              largeArc: true,
            )
            ..moveTo(7, 14.5)
            ..lineTo(9, 16.5)
            ..lineTo(11, 14.5)
            ..moveTo(15.5, 12)
            ..lineTo(15.5, 16)
            ..lineTo(18.5, 17.5),
          stroke,
        );
        break;
      case Icons.mail_outline:
        stroke.color = light
            ? const Color(0xff006d85)
            : const Color(0xff00e4f6);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(2, 5, 22, 19),
            const Radius.circular(1),
          ),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(2.5, 6)
            ..lineTo(12, 13.5)
            ..lineTo(21.5, 6),
          stroke,
        );
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _Mvp2IconPainter oldDelegate) =>
      oldDelegate.icon != icon || oldDelegate.light != light;
}

class _V370AnimatedGear extends StatefulWidget {
  const _V370AnimatedGear();

  @override
  State<_V370AnimatedGear> createState() => _V370AnimatedGearState();
}

class _V370AnimatedGearState extends State<_V370AnimatedGear>
    with SingleTickerProviderStateMixin {
  late final _rotation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    upperBound: 0.125,
  );
  bool _opening = false;

  Future<void> _openSettings() async {
    if (_opening) return;
    _opening = true;
    try {
      if (!MediaQuery.disableAnimationsOf(context)) {
        await _rotation.forward().orCancel;
      }
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const _V370Ajustes()),
      );
    } on TickerCanceled {
      // Gestión se cerró durante el giro.
    } finally {
      if (mounted) _rotation.reset();
      _opening = false;
    }
  }

  @override
  void dispose() {
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: v370Tr(context, 'Ajustes'),
      onPressed: _openSettings,
      icon: RotationTransition(
        turns: _rotation,
        child: const V370Icon(Icons.settings_outlined, color: Colors.white),
      ),
    );
  }
}

class _V370Ajustes extends StatelessWidget {
  const _V370Ajustes();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: v370UiColor(context, const Color(0xff11151d)),
      appBar: OrdenSocHeader(
        title: const V370Text('Ajustes'),
        headerActions: const [],
        showSectionMenu: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const V370Icon(Icons.animation_outlined),
              title: const V370Text('Prueba de animación SoC C3'),
              trailing: const V370Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(builder: (_) => const _V370SocLab()),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const V370Icon(Icons.palette_outlined),
              title: const V370Text('Tema'),
              subtitle: const V370Text('Claro y oscuro'),
              trailing: const V370Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(builder: (_) => const _V370Tema()),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const V370Icon(Icons.language_outlined),
              title: const V370Text('Idioma'),
              subtitle: Text(
                Localizations.localeOf(context).languageCode == 'en'
                    ? 'English'
                    : 'Español',
              ),
              trailing: const V370Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(builder: (_) => const _V370Idioma()),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const V370Icon(Icons.notifications_active_outlined),
              title: Text(
                Localizations.localeOf(context).languageCode == 'en'
                    ? 'Notifications and reminders'
                    : 'Notificaciones y recordatorios',
              ),
              trailing: const V370Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const _V370NotificationSettings(),
                ),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const V370Icon(Icons.language),
              title: Text(Localizations.localeOf(context).languageCode == 'en'
                  ? 'Web connection' : 'Conexión web'),
              trailing: const V370Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(builder: (_) => const V370WebConnectionPage()),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const V370Icon(Icons.cloud_upload_outlined),
              title: const V370Text('Copias de seguridad'),
              trailing: const V370Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const WorkshopBackupPage(),
                ),
              ),
            ),
          ),
          const WorkshopTrackingLink(),
        ],
      ),
    );
  }
}

class _V370SocLab extends StatelessWidget {
  const _V370SocLab();

  @override
  Widget build(BuildContext context) {
    return OrdenSocBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: OrdenSocHeader(
          title: const V370Text('Prueba SoC C3'),
          headerActions: const [],
          showSectionMenu: false,
        ),
      ),
    );
  }
}

class _V370Tema extends StatefulWidget {
  const _V370Tema();

  @override
  State<_V370Tema> createState() => _V370TemaState();
}

class _V370TemaState extends State<_V370Tema> {
  bool _busy = false;

  Future<void> _change(ThemeMode mode) async {
    final app = context.findAncestorStateOfType<_V370AppState>();
    if (app == null || _busy) return;
    setState(() => _busy = true);
    final saved = await app._selectTheme(mode);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: V370Text('No se pudo guardar el tema. Reintentá.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: v370UiColor(context, const Color(0xff11151d)),
      appBar: OrdenSocHeader(
        title: const V370Text('Tema'),
        headerActions: const [],
        showSectionMenu: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final (mode, label, icon, selected) in [
            (ThemeMode.dark, 'Oscuro', Icons.dark_mode_outlined, isDark),
            (ThemeMode.light, 'Claro', Icons.light_mode_outlined, !isDark),
          ])
            Card(
              child: ListTile(
                leading: V370Icon(icon),
                title: V370Text(label),
                selected: selected,
                enabled: !_busy,
                trailing: Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: selected
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                onTap: selected || _busy ? null : () => _change(mode),
              ),
            ),
          const Padding(
            padding: EdgeInsets.all(12),
            child: V370Text(
              'La selección se conserva al cerrar la aplicación.',
            ),
          ),
        ],
      ),
    );
  }
}

class _V370Idioma extends StatefulWidget {
  const _V370Idioma();
  @override
  State<_V370Idioma> createState() => _V370IdiomaState();
}

class _V370IdiomaState extends State<_V370Idioma> {
  bool _busy = false;
  Future<void> _change(String language) async {
    final app = context.findAncestorStateOfType<_V370AppState>();
    if (app == null || _busy) return;
    setState(() => _busy = true);
    final saved = await app._selectLanguage(language);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: V370Text('No se pudo guardar el idioma. Reintentá.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    return Scaffold(
      backgroundColor: v370UiColor(context, const Color(0xff11151d)),
      appBar: OrdenSocHeader(
        title: const V370Text('Idioma'),
        headerActions: const [],
        showSectionMenu: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final (code, label) in [('es', 'Español'), ('en', 'English')])
            Card(
              child: ListTile(
                leading: const V370Icon(Icons.language_outlined),
                title: V370Text(label),
                selected: language == code,
                enabled: !_busy,
                trailing: Icon(
                  language == code
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: language == code
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                onTap: language == code || _busy ? null : () => _change(code),
              ),
            ),
          const Padding(
            padding: EdgeInsets.all(12),
            child: V370Text(
              'La selección se conserva al cerrar la aplicación.',
            ),
          ),
        ],
      ),
    );
  }
}

class _V370NotificationSettings extends StatefulWidget {
  const _V370NotificationSettings();

  @override
  State<_V370NotificationSettings> createState() =>
      _V370NotificationSettingsState();
}

class _V370NotificationSettingsState extends State<_V370NotificationSettings> {
  bool _busy = false;
  bool _loading = true;
  bool _saving = false;

  Map<String, dynamic> _prefs = Map<String, dynamic>.from(
    V370NotificationPreferences.defaults,
  );

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    try {
      final values = await V370NotificationPreferences.instance.load();

      if (!mounted) return;

      setState(() {
        _prefs = values;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() => _loading = false);
      _message(error.toString());
    }
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  bool _active(String key) => _prefs[key] == true;

  Future<void> _update(String key, dynamic value) async {
    if (_saving || _loading) return;

    final previous = Map<String, dynamic>.from(_prefs);
    final next = Map<String, dynamic>.from(_prefs);
    next[key] = value;

    setState(() {
      _prefs = next;
      _saving = true;
    });

    try {
      await V370NotificationPreferences.instance.save(next);
      v370SyncWorkshopReminders();
    } catch (error) {
      if (!mounted) return;

      setState(() => _prefs = previous);
      _message(
        tr('No se pudo guardar la configuración', 'Could not save settings'),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _selectTime(String key) async {
    final minutes = _prefs[key] as int;

    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );

    if (selected == null || !mounted) return;

    await _update(key, selected.hour * 60 + selected.minute);
  }

  String _timeLabel(String key) {
    final minutes = _prefs[key] as int;
    final hour = (minutes ~/ 60).toString().padLeft(2, '0');
    final minute = (minutes % 60).toString().padLeft(2, '0');

    return '$hour:$minute';
  }

  Widget _sectionTitle(String es, String en) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
      child: Text(
        tr(es, en),
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _switchTile({
    required String keyName,
    required IconData icon,
    required String title,
    String? subtitle,
    bool master = false,
  }) {
    final enabled = !_saving && !_loading && (master || _active('enabled'));

    return SwitchListTile(
      secondary: V370Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      value: _active(keyName),
      onChanged: enabled ? (value) => _update(keyName, value) : null,
    );
  }

  Widget _reminderCard({
    required String keyName,
    required IconData icon,
    required String title,
    required String subtitle,
    String? durationKey,
    Map<int, String>? options,
    String? note,
  }) {
    final enabled = !_saving && _active('enabled') && _active(keyName);

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _switchTile(
            keyName: keyName,
            icon: icon,
            title: title,
            subtitle: subtitle,
          ),
          if (durationKey != null && options != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: DropdownButtonFormField<int>(
                initialValue: _prefs[durationKey] as int,
                isExpanded: true,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: options.entries.map((entry) {
                  return DropdownMenuItem<int>(
                    value: entry.key,
                    child: Text(entry.value),
                  );
                }).toList(),
                onChanged: enabled
                    ? (value) {
                        if (value != null) {
                          _update(durationKey, value);
                        }
                      }
                    : null,
              ),
            ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(note, style: Theme.of(context).textTheme.bodySmall),
            ),
        ],
      ),
    );
  }

  String tr(String es, String en) =>
      Localizations.localeOf(context).languageCode == 'en' ? en : es;

  Future<void> _test(int action) async {
    if (_busy) return;

    final english = Localizations.localeOf(context).languageCode == 'en';
    final service = V370Notifications.instance;

    setState(() => _busy = true);

    try {
      String message;

      if (action == 2) {
        await service.cancel(870001);
        await service.cancel(870002);
        message = tr('Avisos cancelados', 'Notifications cancelled');
      } else {
        final allowed = await service.requestPermission();

        if (!mounted) return;

        if (!allowed) {
          throw StateError(
            tr(
              'Permiso de notificaciones denegado',
              'Notification permission denied',
            ),
          );
        }

        if (action == 0) {
          await service.show(
            id: 870001,
            title: 'v370',
            body: tr(
              'Notificacion de prueba correcta',
              'Notification test successful',
            ),
            english: english,
          );

          message = tr('Aviso enviado', 'Notification sent');
        } else {
          await service.schedule(
            id: 870002,
            title: 'v370',
            body: tr(
              'Recordatorio programado de prueba',
              'Scheduled test reminder',
            ),
            date: DateTime.now().add(const Duration(minutes: 1)),
            english: english,
          );

          message = tr(
            'Aviso programado para dentro de un minuto',
            'Notification scheduled for one minute from now',
          );
        }
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hours = {
      12: tr('12 horas antes', '12 hours before'),
      24: tr('24 horas antes', '24 hours before'),
      48: tr('48 horas antes', '48 hours before'),
    };

    final expiryNote = tr(
      'También al producirse el vencimiento.',
      'Also when the deadline is reached.',
    );

    return Scaffold(
      backgroundColor: v370UiColor(context, const Color(0xff11151d)),
      appBar: OrdenSocHeader(
        title: Text(
          tr('Notificaciones y recordatorios', 'Notifications and reminders'),
        ),
        headerActions: const [],
        showSectionMenu: false,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  tr(
                    'Avisos automáticos del taller y recordatorios vinculados a tus órdenes.',
                    'Automatic workshop alerts and reminders linked to your orders.',
                  ),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),

                Card(
                  child: _switchTile(
                    keyName: 'enabled',
                    icon: Icons.notifications_active_outlined,
                    title: tr('Activar notificaciones', 'Enable notifications'),
                    subtitle: tr(
                      'Avisos locales del taller',
                      'Local workshop alerts',
                    ),
                    master: true,
                  ),
                ),

                _sectionTitle(
                  'RECORDATORIOS AUTOMÁTICOS',
                  'AUTOMATIC REMINDERS',
                ),

                _reminderCard(
                  keyName: 'pickupEnabled',
                  icon: Icons.event_available_outlined,
                  title: tr('Retiros programados', 'Scheduled pickups'),
                  subtitle: tr(
                    'Antes del horario pactado',
                    'Before the agreed time',
                  ),
                  durationKey: 'pickupMinutes',
                  options: {
                    30: tr('30 minutos antes', '30 minutes before'),
                    60: tr('1 hora antes', '1 hour before'),
                    120: tr('2 horas antes', '2 hours before'),
                  },
                ),

                _reminderCard(
                  keyName: 'repairEnabled',
                  icon: Icons.build_outlined,
                  title: tr('Vencimientos de reparación', 'Repair deadlines'),
                  subtitle: tr(
                    'Antes de la fecha límite',
                    'Before the deadline',
                  ),
                  durationKey: 'repairHours',
                  options: hours,
                  note: expiryNote,
                ),

                _reminderCard(
                  keyName: 'impedimentEnabled',
                  icon: Icons.warning_amber_outlined,
                  title: tr('Impedimentos pendientes', 'Pending blockers'),
                  subtitle: tr('Antes del vencimiento', 'Before expiration'),
                  durationKey: 'impedimentHours',
                  options: hours,
                  note: expiryNote,
                ),

                _reminderCard(
                  keyName: 'budgetEnabled',
                  icon: Icons.receipt_long_outlined,
                  title: tr(
                    'Presupuestos sin respuesta',
                    'Unanswered estimates',
                  ),
                  subtitle: tr('Seguimiento de clientes', 'Customer follow-up'),
                  durationKey: 'budgetHours',
                  options: {
                    24: tr('Después de 24 horas', 'After 24 hours'),
                    48: tr('Después de 48 horas', 'After 48 hours'),
                    72: tr('Después de 72 horas', 'After 72 hours'),
                  },
                ),

                _reminderCard(
                  keyName: 'personalEnabled',
                  icon: Icons.event_note_outlined,
                  title: tr(
                    'Recordatorios personalizados',
                    'Personal reminders',
                  ),
                  subtitle: tr(
                    'Creados desde cada orden',
                    'Created from each order',
                  ),
                ),

                _sectionTitle('PREFERENCIAS GENERALES', 'GENERAL PREFERENCES'),

                Card(
                  child: Column(
                    children: [
                      _switchTile(
                        keyName: 'soundEnabled',
                        icon: Icons.volume_up_outlined,
                        title: tr('Sonido', 'Sound'),
                      ),
                      const Divider(height: 1),
                      _switchTile(
                        keyName: 'vibrationEnabled',
                        icon: Icons.vibration,
                        title: tr('Vibración', 'Vibration'),
                      ),
                    ],
                  ),
                ),

                Card(
                  child: Column(
                    children: [
                      _switchTile(
                        keyName: 'quietEnabled',
                        icon: Icons.dark_mode_outlined,
                        title: tr('Horario silencioso', 'Quiet hours'),
                      ),
                      if (_active('quietEnabled'))
                        Row(
                          children: [
                            Expanded(
                              child: ListTile(
                                title: Text(tr('Desde', 'From')),
                                subtitle: Text(_timeLabel('quietStartMinutes')),
                                enabled: !_saving && _active('enabled'),
                                onTap: () => _selectTime('quietStartMinutes'),
                              ),
                            ),
                            Expanded(
                              child: ListTile(
                                title: Text(tr('Hasta', 'Until')),
                                subtitle: Text(_timeLabel('quietEndMinutes')),
                                enabled: !_saving && _active('enabled'),
                                onTap: () => _selectTime('quietEndMinutes'),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                Card(
                  child: ExpansionTile(
                    leading: const V370Icon(Icons.science_outlined),
                    title: Text(tr('Herramientas de prueba', 'Testing tools')),
                    subtitle: Text(tr('Provisional', 'Temporary')),
                    children: [
                      ListTile(
                        leading: const V370Icon(
                          Icons.notifications_active_outlined,
                        ),
                        title: Text(
                          tr(
                            'Notificación inmediata',
                            'Immediate notification',
                          ),
                        ),
                        enabled: !_busy,
                        onTap: () => _test(0),
                      ),
                      ListTile(
                        leading: const V370Icon(Icons.timer_outlined),
                        title: Text(
                          tr(
                            'Notificación programada',
                            'Scheduled notification',
                          ),
                        ),
                        subtitle: Text(
                          tr('Dentro de un minuto', 'One minute from now'),
                        ),
                        enabled: !_busy,
                        onTap: () => _test(1),
                      ),
                      ListTile(
                        leading: const V370Icon(
                          Icons.notifications_off_outlined,
                        ),
                        title: Text(
                          tr(
                            'Cancelar avisos de prueba',
                            'Cancel test notifications',
                          ),
                        ),
                        enabled: !_busy,
                        onTap: () => _test(2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
    );
  }
}
