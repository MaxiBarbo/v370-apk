part of 'workshop_sample.dart';

class _OrderQrScanner extends StatefulWidget {
  const _OrderQrScanner();

  @override
  State<_OrderQrScanner> createState() => _OrderQrScannerState();
}

class _OrderQrScannerState extends State<_OrderQrScanner>
    with WidgetsBindingObserver {
  final _controller = MobileScannerController(
    autoStart: false,
    formats: const [BarcodeFormat.qrCode],
    detectionTimeoutMs: 500,
  );
  bool _busy = false;
  bool _finished = false;
  bool _disposed = false;
  bool _active = true;
  String? _message;
  String? _lastCode;
  DateTime? _lastLookup;
  Future<void> _cameraQueue = Future.value();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncCamera();
    });
  }

  // Serialize start/stop so lifecycle and gallery selection cannot race.
  Future<void> _syncCamera() {
    _cameraQueue = _cameraQueue.then((_) async {
      if (_disposed) return;
      try {
        if (_active && !_busy && !_finished) {
          if (!_controller.value.isRunning) await _controller.start();
        } else if (_controller.value.isRunning) {
          await _controller.stop();
        }
      } catch (_) {
        if (mounted && !_disposed && !_finished) {
          _show('No se pudo iniciar la cámara.');
        }
      }
    });
    return _cameraQueue;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    // Permission prompts can cause lifecycle transitions during startup.
    if (_controller.value.hasCameraPermission) _syncCamera();
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    // Let any pending native start/stop settle before releasing the controller.
    unawaited(_cameraQueue.whenComplete(_controller.dispose).catchError((Object _) {}));
    super.dispose();
  }

  void _show(String message) {
    if (mounted && !_disposed && _message != message) {
      setState(() => _message = message);
    }
  }

  Future<void> _resolve(BarcodeCapture? capture, {bool fromImage = false}) async {
    if (!mounted || _disposed || _finished || (!_active && !fromImage)) return;
    final codes = V370OrderQr.codes(
      capture?.barcodes.map((b) => b.rawValue) ?? const <String?>[],
    );
    if (codes.isEmpty) {
      _show(fromImage && (capture?.barcodes.isEmpty ?? true)
          ? 'No se encontró un QR en la imagen.'
          : 'El QR no corresponde a una orden de v370.');
      return;
    }
    if (codes.length != 1) {
      _show('Escaneá una sola etiqueta a la vez.');
      return;
    }
    final code = codes.single;
    final now = DateTime.now();
    if (!fromImage && _lastCode == code && _lastLookup != null &&
        now.difference(_lastLookup!) < const Duration(seconds: 2)) {
      return;
    }
    _lastCode = code;
    _lastLookup = now;
    try {
      final rows = await _readOrders(code: code);
      if (!mounted || _disposed || _finished) return;
      if (rows.length != 1 || rows.single['code'] != code) {
        _show('No se encontró la orden en este dispositivo.');
        return;
      }
      if (ModalRoute.of(context)?.isCurrent != true) return;
      _finished = true;
      await _syncCamera();
      if (!mounted || _disposed) return;
      if (ModalRoute.of(context)?.isCurrent != true) {
        _finished = false;
        return;
      }
      Navigator.of(context).pop<Map<String, Object?>>(rows.single);
    } catch (_) {
      _finished = false;
      _show('No se pudo consultar la orden. Reintentá.');
    }
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_busy || _finished || !_active || !mounted) return;
    _busy = true;
    try {
      await _resolve(capture);
    } finally {
      _busy = false;
      if (mounted && !_finished) _syncCamera();
    }
  }

  Future<void> _fromImage() async {
    if (_busy || _finished || !mounted) return;
    setState(() => _busy = true);
    try {
      await _syncCamera();
      if (!mounted) return;
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      final capture = await _controller.analyzeImage(file.path,
          formats: const [BarcodeFormat.qrCode]);
      await _resolve(capture, fromImage: true);
    } catch (_) {
      _show('No se pudo leer la imagen.');
    } finally {
      if (mounted && !_finished) {
        setState(() => _busy = false);
        await _syncCamera();
      }
    }
  }

  Future<void> _toggleTorch() async {
    try {
      await _controller.toggleTorch();
    } catch (_) {
      _show('Linterna no disponible.');
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final cyan = v370UiColor(context, const Color(0xFF20D8EF));
    final violet = v370UiColor(context, const Color(0xFFB8A0E8));
    return Scaffold(
      appBar: OrdenSocHeader(
        title: const V370Text('Escanear orden'),
        showSectionMenu: false,
        headerActions: const [],
        actions: [
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: _controller,
            builder: (context, state, _) => IconButton(
              tooltip: v370Tr(context, 'Linterna'),
              onPressed: state.isRunning && state.torchState != TorchState.unavailable
                  ? _toggleTorch : null,
              icon: Icon(state.torchState == TorchState.on
                  ? Icons.flashlight_on : Icons.flashlight_off, color: violet),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(child: LayoutBuilder(builder: (context, constraints) {
            final side = math.min(constraints.maxWidth, constraints.maxHeight) * .72;
            final window = Rect.fromCenter(
              center: Offset(constraints.maxWidth / 2, constraints.maxHeight / 2),
              width: side, height: side,
            );
            return MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              scanWindow: window,
              errorBuilder: (context, error) => Center(
                child: Padding(padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.no_photography_outlined, color: violet, size: 40),
                    const SizedBox(height: 12),
                    const V370Text('Cámara no disponible. Revisá el permiso en Ajustes de Android.',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton(onPressed: _busy ? null : () => _syncCamera(),
                        child: const V370Text('Reintentar')),
                  ]),
                ),
              ),
              overlayBuilder: (context, _) => IgnorePointer(
                child: Center(child: Container(width: side, height: side,
                  decoration: BoxDecoration(
                    border: Border.all(color: cyan, width: 2),
                    borderRadius: BorderRadius.circular(18),
                  ),
                )),
              ),
            );
          })),
          Padding(padding: const EdgeInsets.all(16), child: Column(children: [
            const V370Text('Colocá el código QR dentro del recuadro.', textAlign: TextAlign.center),
            const SizedBox(height: 6),
            const V370Text('La orden se abrirá automáticamente.', textAlign: TextAlign.center),
            if (_message != null) ...[
              const SizedBox(height: 8),
              V370Text(_message!, textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(onPressed: _busy ? null : _fromImage,
              icon: Icon(Icons.image_search, color: violet),
              label: const V370Text('Leer QR desde imagen')),
          ])),
        ]),
      ),
    );
  }
}
