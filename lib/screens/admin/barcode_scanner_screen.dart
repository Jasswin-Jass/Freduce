import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/error_handler.dart';
import '../../models/attendance_models.dart';
import '../../providers/api_provider.dart';
import '../../providers/dashboard_provider.dart';
import '../../providers/meal_provider.dart';
import '../../widgets/loading_view.dart';

class BarcodeScannerScreen extends ConsumerStatefulWidget {
  final int mealId;

  const BarcodeScannerScreen({super.key, required this.mealId});

  @override
  ConsumerState<BarcodeScannerScreen> createState() =>
      _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends ConsumerState<BarcodeScannerScreen>
    with WidgetsBindingObserver {
  final _barcodeController = TextEditingController();
  final _focusNode = FocusNode();
  late final MobileScannerController _scannerController;

  bool _useCamera = false;
  bool _isSubmitting = false;
  bool _cameraStarting = false;
  String? _cameraError;
  String? _lastError;
  BarcodeScanResponse? _lastResult;
  DateTime _lastCameraScan = DateTime.fromMillisecondsSinceEpoch(0);
  String? _lastCameraCode;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scannerController = MobileScannerController(
      autoStart: false,
      detectionSpeed: DetectionSpeed.normal,
      detectionTimeoutMs: 800,
      facing: CameraFacing.back,
      cameraResolution: const Size(1280, 720),
      formats: const [
        BarcodeFormat.code128,
        BarcodeFormat.code39,
        BarcodeFormat.code93,
        BarcodeFormat.ean13,
        BarcodeFormat.ean8,
        BarcodeFormat.upcA,
        BarcodeFormat.upcE,
        BarcodeFormat.codabar,
        BarcodeFormat.itf,
        BarcodeFormat.qrCode,
      ],
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_useCamera) return;
    if (state == AppLifecycleState.resumed) {
      _startCamera();
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _scannerController.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scannerController.dispose();
    _barcodeController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String _friendlyCameraError(MobileScannerException e) {
    switch (e.errorCode) {
      case MobileScannerErrorCode.permissionDenied:
        return 'Camera permission was denied. Allow Camera access for FReduce in your phone Settings, then tap Retry.';
      case MobileScannerErrorCode.unsupported:
        return 'Camera barcode scanning is not supported on this device. Use HID Scanner / Manual mode instead.';
      case MobileScannerErrorCode.controllerUninitialized:
      case MobileScannerErrorCode.controllerDisposed:
        return 'Scanner could not start yet. Tap Retry to open the camera again.';
      case MobileScannerErrorCode.controllerAlreadyInitialized:
        return 'Camera is already active. Please wait a moment.';
      case MobileScannerErrorCode.genericError:
        final details = e.errorDetails?.message;
        return details != null && details.isNotEmpty
            ? 'Camera error: $details'
            : 'Unable to open camera. Close any other app using the camera and tap Retry.';
    }
  }

  Future<void> _startCamera() async {
    if (_cameraStarting || !mounted) return;
    setState(() {
      _cameraStarting = true;
      _cameraError = null;
    });
    try {
      await _scannerController.start();
    } on MobileScannerException catch (e) {
      if (mounted) {
        setState(() {
          _cameraError = _friendlyCameraError(e);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _cameraError = 'Could not start camera: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _cameraStarting = false;
        });
      }
    }
  }

  Future<void> _setCameraMode(bool useCamera) async {
    if (_useCamera == useCamera) return;
    setState(() {
      _useCamera = useCamera;
      _cameraError = null;
    });
    if (useCamera) {
      _focusNode.unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _useCamera) {
          _startCamera();
        }
      });
    } else {
      try {
        await _scannerController.stop();
      } catch (_) {}
      if (mounted) {
        _focusNode.requestFocus();
      }
    }
  }

  Future<void> _submitBarcode(String rawCode, String source) async {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _lastError = null;
    });

    try {
      final result = await ref.read(attendanceServiceProvider).scanBarcode(
            mealId: widget.mealId,
            barcodeValue: code,
            scanSource: source,
          );
      setState(() {
        _lastResult = result;
      });
      _barcodeController.clear();
      ref.invalidate(mealAttendanceSummaryProvider(widget.mealId));
    } catch (e) {
      if (source == 'camera') {
        _lastCameraCode = null;
      }
      setState(() {
        _lastError = ErrorHandler.getFriendlyErrorMessage(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
        if (!_useCamera) {
          _focusNode.requestFocus();
        }
      }
    }
  }

  void _onCameraDetect(BarcodeCapture capture) {
    if (_isSubmitting) return;
    final val = capture.barcodes
        .map((b) => b.rawValue?.trim())
        .firstWhere((v) => v != null && v.isNotEmpty, orElse: () => null);
    if (val == null) return;

    final now = DateTime.now();
    // Prevent rapid repeat scans of the same ID card
    if (val == _lastCameraCode &&
        now.difference(_lastCameraScan).inSeconds < 3) {
      return;
    }
    _lastCameraCode = val;
    _lastCameraScan = now;
    _submitBarcode(val, 'camera');
  }

  Widget _buildCameraPreview() {
    if (_cameraError != null) {
      return Container(
        height: 300,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF1A2421),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.videocam_off_outlined,
              color: Colors.white70,
              size: 40,
            ),
            const SizedBox(height: 12),
            Text(
              _cameraError!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _startCamera,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry Camera'),
            ),
          ],
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: 300,
        child: Stack(
          fit: StackFit.expand,
          children: [
            MobileScanner(
              controller: _scannerController,
              onDetect: _onCameraDetect,
              onDetectError: (error, _) {
                if (mounted) {
                  setState(() {
                    _lastError = 'Barcode scan error: $error';
                  });
                }
              },
              placeholderBuilder: (context, child) => const ColoredBox(
                color: Color(0xFF1A2421),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: Colors.white),
                      SizedBox(height: 10),
                      Text(
                        'Starting camera...',
                        style: TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ),
              errorBuilder: (context, error, child) => ColoredBox(
                color: const Color(0xFF1A2421),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: Colors.white70,
                        size: 36,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _friendlyCameraError(error),
                        textAlign: TextAlign.center,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 14),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _startCamera,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Retry Camera'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Horizontal guide box tailored for 1D college ID barcodes
            IgnorePointer(
              child: Center(
                child: Container(
                  width: 260,
                  height: 120,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppTheme.amberGold,
                      width: 2.5,
                    ),
                  ),
                ),
              ),
            ),
            // Camera controls (torch & camera switch)
            Positioned(
              top: 10,
              right: 10,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ValueListenableBuilder<MobileScannerState>(
                    valueListenable: _scannerController,
                    builder: (context, state, _) {
                      final torchOn = state.torchState == TorchState.on;
                      return IconButton.filledTonal(
                        tooltip: torchOn ? 'Turn Flash Off' : 'Turn Flash On',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black54,
                          foregroundColor:
                              torchOn ? AppTheme.amberGold : Colors.white,
                        ),
                        icon: Icon(
                          torchOn
                              ? Icons.flash_on_rounded
                              : Icons.flash_off_rounded,
                        ),
                        onPressed: state.isRunning
                            ? () => _scannerController.toggleTorch()
                            : null,
                      );
                    },
                  ),
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    tooltip: 'Switch Camera',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.cameraswitch_outlined),
                    onPressed: () => _scannerController.switchCamera(),
                  ),
                ],
              ),
            ),
            if (_isSubmitting)
              Positioned(
                top: 12,
                left: 12,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Checking ID...',
                        style: TextStyle(color: Colors.white, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                width: double.infinity,
                color: Colors.black54,
                padding: const EdgeInsets.all(8),
                child: const Text(
                  'Hold the ID barcode flat inside the yellow box',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 13.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mealAsync = ref.watch(mealDetailProvider(widget.mealId));
    final summaryAsync = ref.watch(mealAttendanceSummaryProvider(widget.mealId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('ID Barcode Check-In'),
        actions: [
          IconButton(
            tooltip: _useCamera ? 'Switch to Scanner/Keyboard' : 'Use Camera',
            icon: Icon(
              _useCamera ? Icons.keyboard_alt_outlined : Icons.camera_alt_outlined,
            ),
            onPressed: () => _setCameraMode(!_useCamera),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Meal banner
            mealAsync.when(
              data: (meal) => meal == null
                  ? const SizedBox.shrink()
                  : Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.forestGreen,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              meal.iconData,
                              color: Colors.white,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${meal.displayName} • ${meal.mealDate}',
                                  style: const TextStyle(
                                    color: AppTheme.amberGold,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                                Text(
                                  meal.menuName,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
            ),
            const SizedBox(height: 16),

            // Mode toggle
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.barcode_reader),
                  label: Text('HID Scanner / Manual'),
                ),
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.camera_alt_outlined),
                  label: Text('Camera Scanner'),
                ),
              ],
              selected: {_useCamera},
              onSelectionChanged: (s) => _setCameraMode(s.first),
            ),
            const SizedBox(height: 14),

            if (_useCamera)
              _buildCameraPreview()
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Scan College ID Card Barcode',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Works with USB/Bluetooth barcode scanners (auto-submits on Enter) or by typing a roll number like 25BCM539.',
                        style: TextStyle(
                            fontSize: 13.5, color: AppTheme.inkSecondary),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _barcodeController,
                              focusNode: _focusNode,
                              autofocus: true,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(
                                labelText: 'Barcode / Roll Number',
                                hintText: '25BCM539',
                                prefixIcon: Icon(Icons.badge_outlined),
                              ),
                              onSubmitted: (val) =>
                                  _submitBarcode(val, 'hid_scanner'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilledButton(
                            onPressed: _isSubmitting
                                ? null
                                : () => _submitBarcode(
                                    _barcodeController.text, 'manual'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(96, 52),
                            ),
                            child: _isSubmitting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Verify'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 12),

            // Last Scan Result Feedback Banner
            if (_lastError != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.terracottaSoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.terracotta),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: AppTheme.terracotta),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _lastError!,
                        style: const TextStyle(
                          color: AppTheme.terracotta,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (_lastResult != null)
              _buildScanBanner(_lastResult!),

            const SizedBox(height: 18),

            // Live Attendance Breakdown
            summaryAsync.when(
              data: _buildSummarySection,
              loading: () => const LoadingView(message: 'Loading live counts...'),
              error: (e, _) => Text(
                'Unable to load summary: ${ErrorHandler.getFriendlyErrorMessage(e)}',
                style: const TextStyle(color: AppTheme.terracotta),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScanBanner(BarcodeScanResponse res) {
    final isDup = res.alreadyScanned;
    final isBooked = res.scanStatus == 'declared_yes_attended';
    final bg = isDup
        ? AppTheme.amberSoft
        : (isBooked ? AppTheme.softSage : AppTheme.amberSoft);
    final fg = isDup
        ? const Color(0xFF92400E)
        : (isBooked ? AppTheme.forestGreen : const Color(0xFF92400E));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: fg.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isDup ? Icons.warning_amber_rounded : Icons.check_circle_rounded,
                color: fg,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${res.student.fullName} (${res.student.rollNumber ?? ""})',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: fg,
                    fontSize: 15,
                  ),
                ),
              ),
              Text(
                '#${res.liveAttendanceCount}',
                style: TextStyle(fontWeight: FontWeight.w900, color: fg),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(res.message, style: TextStyle(color: fg, fontSize: 13)),
          if (res.declaredItems.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Pre-booked dishes: ${res.declaredItems.join(", ")}',
              style: TextStyle(
                color: fg,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummarySection(MealAttendanceSummary s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'LIVE ATTENDANCE & ACCURACY',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
            color: AppTheme.inkSecondary,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _metricTile('Checked In', '${s.totalScanned}', AppTheme.forestGreen),
            const SizedBox(width: 8),
            _metricTile(
                'Booked & Came', '${s.declaredYesAttended}', AppTheme.sageGreen),
            const SizedBox(width: 8),
            _metricTile('Walk-ins',
                '${s.declaredNoWalkin + s.unannouncedWalkin}', AppTheme.amberGold),
            const SizedBox(width: 8),
            _metricTile('No-Shows', '${s.noShowCount}', AppTheme.terracotta),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Declared vs. Actual Accuracy',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: AppTheme.inkPrimary),
                ),
                Text(
                  '${s.preferenceAccuracyPct.toStringAsFixed(1)}%',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.forestGreen,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Recent Barcode Scans',
          style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppTheme.inkPrimary),
        ),
        const SizedBox(height: 6),
        if (s.recentScans.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: Text('No ID cards scanned for this meal yet.'),
              ),
            ),
          )
        else
          ...s.recentScans.map((entry) => Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: entry.scanStatus == 'declared_yes_attended'
                        ? AppTheme.softSage
                        : AppTheme.amberSoft,
                    child: Icon(
                      Icons.badge_outlined,
                      color: entry.scanStatus == 'declared_yes_attended'
                          ? AppTheme.forestGreen
                          : const Color(0xFF92400E),
                    ),
                  ),
                  title: Text(
                    '${entry.fullName} (${entry.rollNumber ?? entry.barcodeValue})',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    entry.scanStatus.replaceAll('_', ' ').toUpperCase(),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  trailing: Text(
                    entry.scanSource,
                    style: const TextStyle(
                        fontSize: 12.5, color: AppTheme.inkSecondary),
                  ),
                ),
              )),
      ],
    );
  }

  Widget _metricTile(String label, String value, Color accent) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE4E0D5)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                color: accent,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
