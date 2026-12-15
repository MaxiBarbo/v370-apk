import 'package:flutter/material.dart';

import 'v370_user_guide_content.dart';

bool _english(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'en';
String _tr(BuildContext context, String es, String en) =>
    _english(context) ? en : es;
String _normalize(String s) {
  var value = s.toLowerCase();
  const from = 'áéíóúüñ';
  const to = 'aeiouun';
  for (var i = 0; i < from.length; i++) {
    value = value.replaceAll(from[i], to[i]);
  }
  return value;
}

IconData _icon(String key) => switch (key) {
  'home' => Icons.rocket_launch_outlined,
  'people' => Icons.people_outline,
  'orders' => Icons.assignment_outlined,
  'status' => Icons.checklist,
  'time' => Icons.schedule,
  'money' => Icons.calculate_outlined,
  'finance' => Icons.account_balance_wallet_outlined,
  'metrics' => Icons.bar_chart_outlined,
  'stock' => Icons.inventory_2_outlined,
  'qr' => Icons.qr_code,
  'tools' => Icons.build_outlined,
  'settings' => Icons.settings_outlined,
  'web' => Icons.language,
  _ => Icons.verified_user_outlined,
};

class V370UserGuidePage extends StatefulWidget {
  const V370UserGuidePage({super.key});
  @override
  State<V370UserGuidePage> createState() => _V370UserGuidePageState();
}

class _V370UserGuidePageState extends State<V370UserGuidePage> {
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final en = _english(context);
    final words = _normalize(_search.text.trim())
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final results = <(GuideCategory, GuideTopic)>[];
    if (words.isNotEmpty) {
      for (final category in guideCategories) {
        for (final topic in category.topics) {
          final haystack = _normalize(
            '${category.title(en)} ${topic.title(en)} ${topic.summary(en)} ${topic.detail(en)}',
          );
          if (words.every(haystack.contains)) results.add((category, topic));
        }
      }
    }
    return Scaffold(
      appBar: AppBar(title: Text(_tr(context, 'Guía de uso', 'User guide'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            _tr(
              context,
              '¿En qué necesitás ayuda?',
              'What do you need help with?',
            ),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: _tr(
                context,
                'Buscar tiempos, stock, pagos…',
                'Search timing, stock, payments…',
              ),
              border: const OutlineInputBorder(),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: _tr(context, 'Limpiar búsqueda', 'Clear search'),
                      onPressed: () => setState(_search.clear),
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          if (words.isEmpty) ...[
            for (final category in guideCategories)
              Card(
                child: ListTile(
                  leading: Icon(_icon(category.icon)),
                  title: Text(category.title(en)),
                  subtitle: Text(
                    '${category.topics.length} ${_tr(context, 'temas', 'topics')}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _CategoryPage(category),
                    ),
                  ),
                ),
              ),
          ] else ...[
            Text('${results.length} ${_tr(context, 'resultados', 'results')}'),
            if (results.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  _tr(context, 'No se encontraron temas.', 'No topics found.'),
                ),
              ),
            for (final result in results)
              Card(
                child: ListTile(
                  title: Text(result.$2.title(en)),
                  subtitle: Text(result.$1.title(en)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openTopic(context, result.$1, result.$2),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

void _openTopic(
  BuildContext context,
  GuideCategory category,
  GuideTopic topic,
) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => _TopicPage(category, topic)));
}

class _CategoryPage extends StatelessWidget {
  const _CategoryPage(this.category);
  final GuideCategory category;
  @override
  Widget build(BuildContext context) {
    final en = _english(context);
    return Scaffold(
      appBar: AppBar(title: Text(category.title(en))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final topic in category.topics)
            Card(
              child: ExpansionTile(
                key: PageStorageKey(topic.es),
                title: Text(topic.title(en)),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                children: [
                  Text(topic.summary(en)),
                  if (topic.hasDetail)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: () => _openTopic(context, category, topic),
                        icon: const Icon(Icons.arrow_forward),
                        label: Text(
                          _tr(
                            context,
                            'Ver explicación completa',
                            'Read full explanation',
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TopicPage extends StatelessWidget {
  const _TopicPage(this.category, this.topic);
  final GuideCategory category;
  final GuideTopic topic;
  @override
  Widget build(BuildContext context) {
    final en = _english(context);
    final theme = Theme.of(context);
    final related = switch (category.icon) {
      'time' => ['status', 'metrics'],
      'finance' || 'money' => ['money', 'finance', 'stock', 'metrics'],
      'stock' => ['money', 'finance', 'metrics'],
      'metrics' => ['time', 'finance', 'stock'],
      'web' || 'tracking' => ['web', 'tracking', 'settings'],
      _ => ['orders', 'status', 'time'],
    };
    return Scaffold(
      appBar: AppBar(title: Text(_tr(context, 'Guía de uso', 'User guide'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(category.title(en), style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          Text(topic.title(en), style: theme.textTheme.headlineSmall),
          const SizedBox(height: 12),
          Text(topic.summary(en), style: theme.textTheme.titleMedium),
          if (topic.hasDetail) ...[
            const Divider(height: 32),
            Text(
              _tr(context, 'Cómo funciona', 'How it works'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final sentence
                in topic.detail(en).split(RegExp(r'(?<=\.)\s+(?=[A-ZÁÉÍÓÚ])')))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(sentence, style: theme.textTheme.bodyLarge),
              ),
          ],
          if (topic.visual.isNotEmpty) ...[
            const SizedBox(height: 12),
            _GuideVisual(topic.visual),
          ],
          const Divider(height: 32),
          Text(
            _tr(context, 'Temas relacionados', 'Related topics'),
            style: theme.textTheme.titleMedium,
          ),
          for (final c in guideCategories.where(
            (c) => c.icon != category.icon && related.contains(c.icon),
          ))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(_icon(c.icon)),
              title: Text(c.title(en)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => _CategoryPage(c))),
            ),
        ],
      ),
    );
  }
}

class _GuideVisual extends StatelessWidget {
  const _GuideVisual(this.kind);
  final String kind;
  @override
  Widget build(BuildContext context) {
    final en = _english(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final widgets = <Widget>[];
    void row(String label, String value) => widgets.add(
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            Text(value, style: theme.textTheme.titleSmall),
          ],
        ),
      ),
    );
    void bars(List<String> labels, List<double> values, {bool line = false}) {
      widgets.add(
        SizedBox(
          height: 128,
          child: CustomPaint(
            painter: _ExamplePainter(
              values,
              colors.primary,
              colors.outline,
              line,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      );
      widgets.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Text(
                  '${labels[i]}\n${values[i].toStringAsFixed(0)}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall,
                ),
              ),
          ],
        ),
      );
    }

    if (kind == 'timeline') {
      widgets.add(
        Row(
          children: [
            for (final d
                in (en
                    ? ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
                    : ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom']))
              Expanded(
                child: Text(
                  d,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall,
                ),
              ),
          ],
        ),
      );
      widgets.add(const SizedBox(height: 8));
      Widget lane(int start, int duration, Color color, String label) => Row(
        children: [
          if (start > 0) Spacer(flex: start),
          Expanded(
            flex: duration,
            child: Container(
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: Colors.black,
                ),
              ),
            ),
          ),
          if (start + duration < 7) Spacer(flex: 7 - start - duration),
        ],
      );
      widgets.add(lane(0, 3, const Color(0xffffd166), en ? 'Wait' : 'Espera'));
      widgets.add(const SizedBox(height: 5));
      widgets.add(
        lane(3, 2, const Color(0xff57d7f5), en ? 'Repair' : 'Reparación'),
      );
      widgets.add(const SizedBox(height: 5));
      widgets.add(lane(5, 1, const Color(0xff6be6a0), en ? 'Ready' : 'Listo'));
      widgets.add(const SizedBox(height: 5));
      widgets.add(
        lane(6, 1, const Color(0xffc69aff), en ? 'Pickup' : 'Retiro'),
      );
      row(
        en ? 'Forecast from Monday' : 'Previsión desde lunes',
        en ? '5 days' : '5 días',
      );
      widgets.add(
        Text(
          en
              ? 'Illustration: pickup is separate from completion. This is not the average repair time calculation.'
              : 'Ejemplo: el retiro es independiente de la finalización. No representa el cálculo del tiempo medio de reparación.',
        ),
      );
    } else if (kind == 'finance') {
      row(en ? 'Agreed price' : 'Total acordado', r'$80.000');
      row(en ? 'Part cost' : 'Costo repuesto', r'$35.000');
      row(en ? 'Deposit received' : 'Seña recibida', r'$20.000');
      row(en ? 'Outstanding' : 'Saldo pendiente', r'$60.000');
      row(en ? 'Price less part cost' : 'Precio menos repuesto', r'$45.000');
      widgets.add(
        Row(
          children: [
            Expanded(
              flex: 35,
              child: Container(height: 24, color: const Color(0xffffd166)),
            ),
            Expanded(
              flex: 45,
              child: Container(height: 24, color: colors.primary),
            ),
          ],
        ),
      );
      widgets.add(
        Text(
          en ? 'Cost / difference before other expenses; not net profit.' : 'Costo / diferencia antes de otros gastos; no es ganancia neta.',
        ),
      );
    } else if (kind == 'stock') {
      bars(
        en
            ? ['Start', 'In', 'Use', 'Return']
            : ['Inicial', 'Entrada', 'Consumo', 'Devolución'],
        [5, 8, 6, 7],
        line: true,
      );
      widgets.add(
        Text(en ? '5 + 3 − 2 + 1 = 7 units.' : '5 + 3 − 2 + 1 = 7 unidades.'),
      );
    } else if (kind == 'receipts') {
      bars(en ? ['Mon', 'Tue', 'Wed', 'Thu'] : ['Lun', 'Mar', 'Mié', 'Jue'], [
        20,
        0,
        40,
        30,
      ]);
      widgets.add(
        Text(
          en
              ? 'Daily receipts in thousands; total 90.'
              : 'Cobros diarios en miles; total 90.',
        ),
      );
    } else if (kind == 'metrics') {
      bars(
        en
            ? ['Pending', 'Diagnosis', 'Quoted', 'Repair']
            : ['Pendiente', 'Diagnóstico', 'Presup.', 'Reparación'],
        [2, 3, 2, 5],
      );
      widgets.add(
        Text(
          en
              ? '12 active orders in this example.'
              : '12 órdenes activas en este ejemplo.',
        ),
      );
    } else if (kind == 'states' || kind == 'web') {
      final labels = kind == 'states'
          ? (en
                ? [
                    'Pending',
                    'Diagnosis',
                    'Quoted',
                    'Repair',
                    'Ready',
                    'Delivered',
                  ]
                : [
                    'Pendiente',
                    'Diagnóstico',
                    'Presupuestado',
                    'Reparación',
                    'Listo para entregar',
                    'Entregado',
                  ])
          : (en
                ? ['Web form', 'API', 'App sync', 'Inbox']
                : ['Formulario web', 'API', 'Sincronización APK', 'Bandeja']);
      for (var i = 0; i < labels.length; i++) {
        widgets.add(Center(child: Chip(label: Text(labels[i]))));
        if (i < labels.length - 1) {
          widgets.add(const Icon(Icons.arrow_downward));
        }
      }
      if (kind == 'states') {
        widgets.add(
          Text(
            en
                ? 'Illustrative sequence; cancellation is separate.'
                : 'Secuencia ilustrativa; la cancelación es independiente.',
          ),
        );
      }
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              en ? 'Illustrative example' : 'Ejemplo ilustrativo',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            ...widgets,
          ],
        ),
      ),
    );
  }
}

class _ExamplePainter extends CustomPainter {
  const _ExamplePainter(this.values, this.color, this.axis, this.line);
  final List<double> values;
  final Color color, axis;
  final bool line;
  @override
  void paint(Canvas canvas, Size size) {
    final max = values.reduce((a, b) => a > b ? a : b);
    final baseline = size.height - 8;
    final paint = Paint()
      ..color = axis
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, baseline), Offset(size.width, baseline), paint);
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = (i + .5) * size.width / values.length;
      final y = baseline - (max == 0 ? 0.0 : values[i] / max) * (baseline - 8);
      points.add(Offset(x, y));
      if (!line) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(
              x - size.width / values.length * .22,
              y,
              x + size.width / values.length * .22,
              baseline,
            ),
            const Radius.circular(3),
          ),
          Paint()..color = color,
        );
      }
    }
    if (line) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final p in points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      for (final p in points) {
        canvas.drawCircle(p, 4, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ExamplePainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.color != color ||
      oldDelegate.axis != axis ||
      oldDelegate.line != line;
}
