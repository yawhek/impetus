import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:impetus/core/ui_constants.dart';
import 'package:impetus/features/training/engine/pose_smoother.dart';
import 'package:impetus/features/training/providers/training_controller.dart';
import 'package:impetus/features/training/screens/session_report_page.dart';
import 'package:impetus/features/training/widgets/camera_view.dart';
import 'package:impetus/features/training/widgets/pose_overlay.dart';
import 'package:impetus/features/training/widgets/pose_painter.dart';
import 'package:impetus/features/training/widgets/training_dashboard.dart';
import 'package:permission_handler/permission_handler.dart';

// Converte 3 piani YUV_420_888 in buffer NV21 continuo (Y + interleaved V,U) rispettando stride
Uint8List convertPlanesToNv21({
  required int width,
  required int height,
  required Uint8List yBytes,
  required int yRowStride,
  required int yPixelStride,
  required Uint8List uBytes,
  required int uRowStride,
  required int uPixelStride,
  required Uint8List vBytes,
  required int vRowStride,
  required int vPixelStride,
}) {
  final ySize = width * height;
  final uvWidth = (width + 1) ~/ 2;
  final uvHeight = (height + 1) ~/ 2;
  final out = Uint8List(ySize + 2 * uvWidth * uvHeight);

  if (yRowStride == width && yPixelStride == 1 && yBytes.length >= ySize) {
    out.setRange(0, ySize, yBytes);
  } else {
    var outIndex = 0;
    for (var row = 0; row < height; row++) {
      final rowStart = row * yRowStride;
      for (var col = 0; col < width; col++) {
        final idx = rowStart + col * yPixelStride;
        out[outIndex++] = idx < yBytes.length ? yBytes[idx] : 0;
      }
    }
  }

  var uvOutIndex = ySize;
  for (var row = 0; row < uvHeight; row++) {
    final vRowStart = row * vRowStride;
    final uRowStart = row * uRowStride;
    for (var col = 0; col < uvWidth; col++) {
      final vIdx = vRowStart + col * vPixelStride;
      final uIdx = uRowStart + col * uPixelStride;
      out[uvOutIndex++] = vIdx < vBytes.length ? vBytes[vIdx] : 128;
      out[uvOutIndex++] = uIdx < uBytes.length ? uBytes[uIdx] : 128;
    }
  }

  return out;
}

class TrainingPage extends ConsumerStatefulWidget {
  const TrainingPage({super.key});

  @override
  ConsumerState<TrainingPage> createState() => _TrainingPageState();
}

class _TrainingPageState extends ConsumerState<TrainingPage>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = [];
  int _camIndex = 0;
  CameraController? _controller;
  PoseDetector? _poseDetector;
  bool _isBusy = false;
  bool _isKilled = false;
  bool _isDisposed = false;
  bool _isInitializingCamera = false;
  bool _isCameraSwitching = false;
  bool _isHandlingSessionEnd = false;
  DateTime _lastFrameTime = DateTime.fromMillisecondsSinceEpoch(0);
  final PoseSmoother _smoother = PoseSmoother();
  final ValueNotifier<Pose?> _poseNotifier = ValueNotifier(null);
  PermissionStatus? _cameraPermissionStatus;
  String? _initErrorMessage;
  int _profileFrameCount = 0;
  int _profileTotalMicros = 0;
  Future<void>? _cameraReleaseFuture;

  Size _streamFrameSize = const Size(480, 640);
  InputImageRotation _streamRotation = InputImageRotation.rotation90deg;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _startTrainingSession();
      }
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    _isCameraSwitching = false;
    _isInitializingCamera = false;
    WidgetsBinding.instance.removeObserver(this);
    _killTrainerSync();
    _poseNotifier.dispose();
    super.dispose();
  }

  void _safeSetPose(Pose? pose) {
    if (_isDisposed || !mounted) return;
    try {
      _poseNotifier.value = pose;
    } catch (e) {
      debugPrint('Accesso PoseNotifier interrotto: $e');
    }
  }

  Future<void> _releaseCameraAndDetector() {
    final inFlight = _cameraReleaseFuture;
    if (inFlight != null) return inFlight;
    final future = _doReleaseCameraAndDetector();
    _cameraReleaseFuture = future.whenComplete(() {
      if (identical(_cameraReleaseFuture, future)) {
        _cameraReleaseFuture = null;
      }
    });
    return _cameraReleaseFuture!;
  }

  Future<void> _disposeCameraController(String contextLabel) async {
    final old = _controller;
    _controller = null;
    if (old == null) return;
    try {
      if (old.value.isStreamingImages) {
        await old.stopImageStream();
      }
    } catch (e) {
      debugPrint('Errore stopImageStream ($contextLabel): $e');
    }
    // Breve attesa per liberare i buffer Camera2 prima del dispose
    await Future<void>.delayed(const Duration(milliseconds: 100));
    try {
      await old.dispose();
    } catch (e) {
      debugPrint('Errore dispose fotocamera ($contextLabel): $e');
    }
  }

  Future<void> _doReleaseCameraAndDetector() async {
    _isKilled = true;
    _isBusy = true;

    await _disposeCameraController('release');

    final detector = _poseDetector;
    _poseDetector = null;
    if (detector != null) {
      try {
        await detector.close();
      } catch (e) {
        debugPrint('Errore chiusura PoseDetector: $e');
      }
    }

    _safeSetPose(null);
    _smoother.reset();
    _isBusy = false;

    if (!_isDisposed && mounted) {
      setState(() {});
    }
  }

  void _killTrainerSync() {
    _isKilled = true;
    _isBusy = true;

    final controller = _controller;
    _controller = null;
    if (controller != null) {
      if (controller.value.isStreamingImages) {
        controller.stopImageStream().catchError((Object e) {
          debugPrint('Errore stopImageStream in dispose: $e');
        }).whenComplete(controller.dispose);
      } else {
        controller.dispose();
      }
    }

    final detector = _poseDetector;
    _poseDetector = null;
    detector?.close();

    _smoother.reset();
  }

  Future<void> _startTrainingSession({bool resetSession = true}) async {
    if (_isDisposed || _isInitializingCamera) return;
    _isKilled = false;
    _initErrorMessage = null;
    if (resetSession) {
      try {
        ref.read(trainingControllerProvider.notifier).initSession();
      } catch (e) {
        debugPrint('Errore initSession: $e');
      }
    }
    _poseDetector ??= PoseDetector(options: PoseDetectorOptions());
    await _initializeCamera();
  }

  Future<void> _toggleCamera() async {
    if (_isCameraSwitching ||
        _isInitializingCamera ||
        _cameras.isEmpty ||
        _isKilled ||
        _isDisposed) {
      return;
    }
    _isCameraSwitching = true;
    if (mounted) setState(() {});

    try {
      _isBusy = true;
      _safeSetPose(null);

      final currentDirection = _cameras[_camIndex].lensDirection;
      final targetDirection = (currentDirection == CameraLensDirection.front)
          ? CameraLensDirection.back
          : CameraLensDirection.front;

      final targetIndex =
          _cameras.indexWhere((c) => c.lensDirection == targetDirection);
      if (targetIndex != -1) {
        _camIndex = targetIndex;
      } else {
        _camIndex = (_camIndex + 1) % _cameras.length;
      }

      await _disposeCameraController('flip');

      if (_isDisposed || !mounted || _isKilled) return;

      await _initializeControllerWithFallback(_cameras[_camIndex]);
    } catch (e) {
      debugPrint('Errore durante lo switch fotocamera: $e');
      if (mounted && !_isDisposed) {
        setState(() {
          _initErrorMessage = 'Errore nel cambio fotocamera. Riprova.';
        });
      }
    } finally {
      _isCameraSwitching = false;
      _isBusy = false;
      if (mounted && !_isDisposed) {
        setState(() {});
      }
    }
  }

  Future<CameraController> _createAndInitController(
    CameraDescription camera,
    ImageFormatGroup format,
  ) async {
    final controller = CameraController(
      camera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: format,
    );
    try {
      await controller.initialize();
      return controller;
    } catch (_) {
      try {
        await controller.dispose();
      } catch (disposeErr) {
        debugPrint('Errore dispose fotocamera non inizializzata: $disposeErr');
      }
      rethrow;
    }
  }

  Future<void> _initializeControllerWithFallback(
      CameraDescription camera) async {
    // Provo prima NV21 e in fallback YUV420 per compatibilità tra sensori Android diversi
    final primaryFormat =
        Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888;
    final fallbackFormat = Platform.isAndroid
        ? ImageFormatGroup.yuv420
        : ImageFormatGroup.bgra8888;

    Future<CameraController> tryOpen() async {
      try {
        return await _createAndInitController(camera, primaryFormat);
      } catch (e) {
        if (fallbackFormat == primaryFormat) rethrow;
        debugPrint(
          'Tentativo fotocamera ${primaryFormat.name} fallito ($e), '
          'fallback su ${fallbackFormat.name}...',
        );
        return _createAndInitController(camera, fallbackFormat);
      }
    }

    final newController = await tryOpen();

    if (_isDisposed || !mounted || _isKilled) {
      try {
        await newController.dispose();
      } catch (disposeErr) {
        debugPrint('Errore rilascio fotocamera annullata: $disposeErr');
      }
      return;
    }

    try {
      await newController.lockCaptureOrientation(DeviceOrientation.portraitUp);
    } catch (e) {
      debugPrint(
          'lockCaptureOrientation non supportato dal dispositivo (proseguo): $e');
    }

    if (_isDisposed || !mounted || _isKilled) {
      try {
        await newController.dispose();
      } catch (disposeErr) {
        debugPrint('Errore rilascio fotocamera annullata: $disposeErr');
      }
      return;
    }

    _controller = newController;
    await _startCameraStream();
  }

  Future<void> _initializeCamera() async {
    if (_cameraReleaseFuture != null) {
      await _cameraReleaseFuture;
    }
    if (_isCameraSwitching || _isInitializingCamera) return;
    _isInitializingCamera = true;
    _isKilled = false;
    _initErrorMessage = null;

    try {
      var status = PermissionStatus.denied;
      try {
        status = await Permission.camera.request();
      } catch (e) {
        debugPrint('Errore richiesta permessi fotocamera: $e');
      }
      _cameraPermissionStatus = status;

      final hasAccess = status.isGranted || status.isLimited;
      if (!hasAccess || !mounted || _isKilled) {
        if (mounted) setState(() {});
        return;
      }

      if (_cameras.isEmpty) {
        try {
          _cameras = await availableCameras();
          final frontIndex = _cameras
              .indexWhere((c) => c.lensDirection == CameraLensDirection.front);
          _camIndex = (frontIndex != -1) ? frontIndex : 0;
        } catch (e) {
          debugPrint('Errore availableCameras: $e');
          if (mounted) {
            setState(() {
              _initErrorMessage =
                  'Impossibile rilevare le fotocamere del dispositivo.';
            });
          }
          return;
        }
      }

      if (_cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _initErrorMessage =
                'Nessuna fotocamera rilevata sul dispositivo o permessi hardware non concessi.';
          });
        }
        return;
      }

      if (!mounted || _isKilled) return;

      await _disposeCameraController('reinit');

      await _initializeControllerWithFallback(_cameras[_camIndex]);
      if (mounted && !_isKilled) {
        setState(() {});
      }
    } catch (e) {
      debugPrint('Errore inizializzazione fotocamera: $e');
      if (mounted && !_isKilled) {
        setState(() {
          _initErrorMessage =
              'Impossibile avviare la fotocamera. Verifica che non sia in uso da altre app.';
        });
      }
    } finally {
      _isInitializingCamera = false;
    }
  }

  Future<void> _startCameraStream() async {
    try {
      final controller = _controller;
      if (controller != null &&
          controller.value.isInitialized &&
          !controller.value.isStreamingImages &&
          !_isKilled) {
        await controller.startImageStream(_processImage);
      }
    } catch (e) {
      debugPrint('Errore avvio stream: $e');
      if (mounted && !_isKilled) {
        setState(() {
          _initErrorMessage = 'Errore nello streaming video. Riprova.';
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Su background sospendo il timer e rilascio solo la camera, senza perdere i dati del round in corso
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      ref.read(trainingControllerProvider.notifier).pauseForBackground();
      _releaseCameraAndDetector();
    } else if (state == AppLifecycleState.resumed) {
      if (mounted && !_isHandlingSessionEnd) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              !_isHandlingSessionEnd &&
              (_isKilled || _controller == null)) {
            _poseDetector ??= PoseDetector(options: PoseDetectorOptions());
            _initializeCamera().then((_) {
              if (mounted) {
                ref
                    .read(trainingControllerProvider.notifier)
                    .resumeFromBackground();
              }
            });
          }
        });
      }
    }
  }

  Future<void> _processImage(CameraImage image) async {
    if (_isBusy || _isKilled || !mounted) return;

    final targetDelay =
        ref.read(trainingControllerProvider.notifier).minFrameDelayMs;
    final now = DateTime.now();
    if (now.difference(_lastFrameTime).inMilliseconds < targetDelay) return;

    _lastFrameTime = now;
    _isBusy = true;
    final Stopwatch? frameStopwatch =
        kDebugMode ? (Stopwatch()..start()) : null;

    try {
      final prepared = _inputImageFromCameraImage(image);
      if (prepared == null || _isKilled || !mounted) {
        return;
      }

      if (_streamFrameSize != prepared.frameSize ||
          _streamRotation != prepared.rotation) {
        _streamFrameSize = prepared.frameSize;
        _streamRotation = prepared.rotation;
        if (mounted && !_isDisposed) {
          setState(() {});
        }
      }

      final detector = _poseDetector;
      if (detector == null || _isKilled) {
        return;
      }

      final poses = await detector.processImage(prepared.inputImage);
      if (_isKilled || !mounted) {
        return;
      }

      final frameTime = DateTime.now();
      if (poses.isNotEmpty) {
        final smoothPose = _smoother.smooth(poses.first, frameTime);
        _safeSetPose(smoothPose);

        final swapsAxes = Platform.isAndroid &&
            (prepared.rotation == InputImageRotation.rotation90deg ||
                prepared.rotation == InputImageRotation.rotation270deg);
        final effectiveWidth = swapsAxes
            ? prepared.frameSize.height
            : prepared.frameSize.width;

        if (!_isDisposed && mounted && !_isKilled) {
          ref
              .read(trainingControllerProvider.notifier)
              .updatePose(smoothPose, effectiveWidth, frameTime);
        }
      } else {
        final heldPose = _smoother.smooth(Pose(landmarks: const {}), frameTime);
        _safeSetPose(heldPose.landmarks.isEmpty ? null : heldPose);
      }
    } catch (e) {
      debugPrint('Errore elaborazione frame: $e');
    } finally {
      if (frameStopwatch != null) {
        frameStopwatch.stop();
        _profileFrameCount++;
        _profileTotalMicros += frameStopwatch.elapsedMicroseconds;
        if (_profileFrameCount >= 60) {
          final avgMs = (_profileTotalMicros / _profileFrameCount) / 1000.0;
          debugPrint(
            'Latenza pipeline (media $_profileFrameCount frame): ${avgMs.toStringAsFixed(2)} ms',
          );
          _profileFrameCount = 0;
          _profileTotalMicros = 0;
        }
      }
      _isBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<TrainingSessionState>(
      trainingControllerProvider.select((s) => s.sessionState),
      (previous, next) {
        if (next == TrainingSessionState.finished &&
            previous != TrainingSessionState.finished) {
          final state = ref.read(trainingControllerProvider);
          _handleSessionEnd(state);
        }
      },
    );

    final sessionState =
        ref.watch(trainingControllerProvider.select((s) => s.sessionState));

    if (sessionState == TrainingSessionState.finished) {
      return _buildLoadingScaffold('ELABORAZIONE REPORT...');
    }

    final permissionStatus = _cameraPermissionStatus;
    if (permissionStatus != null &&
        (permissionStatus.isDenied ||
            permissionStatus.isPermanentlyDenied ||
            permissionStatus.isRestricted)) {
      if (!_isInitializingCamera && _cameras.isEmpty) {
        return _buildPermissionError();
      }
    }

    if (_initErrorMessage != null) {
      return _buildInitError(_initErrorMessage!);
    }

    if (_isKilled || _controller == null || !_controller!.value.isInitialized) {
      return _buildLoadingScaffold('INIZIALIZZAZIONE FOTOCAMERA...');
    }

    final controller = _controller!;
    final isLandscapeOrientation = controller.value.deviceOrientation ==
            DeviceOrientation.landscapeLeft ||
        controller.value.deviceOrientation == DeviceOrientation.landscapeRight;
    final previewAspectRatio = controller.value.aspectRatio > 0
        ? (isLandscapeOrientation
            ? controller.value.aspectRatio
            : (1.0 / controller.value.aspectRatio))
        : 0.75;

    return Scaffold(
      backgroundColor: UIConstants.deepBlack,
      body: Stack(
        fit: StackFit.expand,
        children: [
          CameraView(controller: controller),
          _LivePoseOverlay(
            aspectRatio: previewAspectRatio,
            imageSize: _streamFrameSize,
            poseNotifier: _poseNotifier,
            cameraLensDirection: _cameras.isNotEmpty
                ? _cameras[_camIndex].lensDirection
                : CameraLensDirection.front,
            inputImageRotation: _streamRotation,
          ),
          TrainingDashboard(
            onStop: () =>
                ref.read(trainingControllerProvider.notifier).stopSession(),
            onStart: () =>
                ref.read(trainingControllerProvider.notifier).startTraining(),
            onFlip: _toggleCamera,
          ),
          const _HitFlashOverlay(),
        ],
      ),
    );
  }

  Widget _buildLoadingScaffold(String label) {
    return Scaffold(
      backgroundColor: UIConstants.deepBlack,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: UIConstants.primaryCyan),
            const SizedBox(height: 16),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white70,
                letterSpacing: 1.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorScaffold({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String message,
    required Color messageColor,
    required double spacingBeforeAction,
    required Widget primaryAction,
    Widget? secondaryAction,
  }) {
    return Scaffold(
      backgroundColor: UIConstants.deepBlack,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: iconColor, size: 80),
              const SizedBox(height: 24),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(color: messageColor, fontSize: 14),
              ),
              SizedBox(height: spacingBeforeAction),
              primaryAction,
              if (secondaryAction != null) secondaryAction,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInitError(String message) => _buildErrorScaffold(
        icon: Icons.videocam_off_rounded,
        iconColor: Colors.orangeAccent,
        title: 'ERRORE AVVIO FOTOCAMERA',
        message: message,
        messageColor: Colors.white70,
        spacingBeforeAction: 32,
        primaryAction: ElevatedButton.icon(
          onPressed: () {
            setState(() {
              _initErrorMessage = null;
            });
            _startTrainingSession();
          },
          icon: const Icon(Icons.refresh, color: Colors.black),
          label: const Text(
            'RIPROVA AVVIO',
            style: TextStyle(
              color: Colors.black,
              fontWeight: FontWeight.bold,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: UIConstants.primaryCyan,
            padding: const EdgeInsets.symmetric(
              horizontal: 28,
              vertical: 14,
            ),
          ),
        ),
      );

  Widget _buildPermissionError() => _buildErrorScaffold(
        icon: Icons.no_photography,
        iconColor: UIConstants.errorRed,
        title: 'ACCESSO FOTOCAMERA NEGATO',
        message:
            "Per avviare la sessione è necessario l'accesso alla fotocamera per analizzare i tuoi movimenti.",
        messageColor: Colors.white54,
        spacingBeforeAction: 40,
        primaryAction: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: UIConstants.primaryCyan,
            foregroundColor: Colors.black,
            padding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 12,
            ),
          ),
          onPressed: openAppSettings,
          icon: const Icon(Icons.settings),
          label: const Text(
            'APRI IMPOSTAZIONI',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        secondaryAction: TextButton(
          onPressed: _initializeCamera,
          child: const Text(
            'RIPROVA',
            style: TextStyle(color: UIConstants.primaryCyan),
          ),
        ),
      );

  Future<void> _handleSessionEnd(TrainingState state) async {
    if (_isHandlingSessionEnd) return;
    _isHandlingSessionEnd = true;

    try {
      // Calcolo e salvataggio vanno eseguiti prima di resettare il controller
      final notifier = ref.read(trainingControllerProvider.notifier);
      final stats = notifier.calculateFighterStats();
      try {
        await notifier.saveSession();
      } catch (e) {
        debugPrint('Errore salvataggio sessione locale: $e');
      }

      await _releaseCameraAndDetector();

      if (!mounted) return;

      final reportData = SessionReportData(
        counters: state.counters,
        avgSpeed: state.averageVelocity,
        impactScore: state.averageImpact,
        fighterStats: stats,
      );

      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => SessionReportPage(data: reportData),
        ),
      );

      if (!mounted) return;
      ref.read(trainingControllerProvider.notifier).resetToMenu();
      await _startTrainingSession(resetSession: false);
    } finally {
      _isHandlingSessionEnd = false;
    }
  }

  static const Map<DeviceOrientation, int> _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  ({InputImage inputImage, Size frameSize, InputImageRotation rotation})?
      _inputImageFromCameraImage(CameraImage image) {
    if (_controller == null ||
        _isKilled ||
        image.planes.isEmpty ||
        _cameras.isEmpty) {
      return null;
    }
    final camera = _cameras[_camIndex];
    final sensorOrientation = camera.sensorOrientation;

    InputImageRotation? rotation;
    if (Platform.isIOS) {
      rotation = InputImageRotation.rotation0deg;
    } else if (Platform.isAndroid) {
      final deviceOrientation =
          _controller?.value.deviceOrientation ?? DeviceOrientation.portraitUp;
      var rotationCompensation = _orientations[deviceOrientation] ?? 0;
      if (camera.lensDirection == CameraLensDirection.front) {
        rotationCompensation = (sensorOrientation + rotationCompensation) % 360;
      } else {
        rotationCompensation =
            (sensorOrientation - rotationCompensation + 360) % 360;
      }
      rotation = InputImageRotationValue.fromRawValue(rotationCompensation);
    }
    rotation ??= InputImageRotation.rotation0deg;

    final frameSize = Size(image.width.toDouble(), image.height.toDouble());

    if (Platform.isAndroid) {
      Uint8List bytes;
      var bytesPerRow = image.width;

      if (image.planes.length == 1) {
        bytes = image.planes[0].bytes;
        bytesPerRow = image.planes[0].bytesPerRow;
      } else if (image.planes.length >= 3) {
        bytes = convertPlanesToNv21(
          width: image.width,
          height: image.height,
          yBytes: image.planes[0].bytes,
          yRowStride: image.planes[0].bytesPerRow,
          yPixelStride: image.planes[0].bytesPerPixel ?? 1,
          uBytes: image.planes[1].bytes,
          uRowStride: image.planes[1].bytesPerRow,
          uPixelStride: image.planes[1].bytesPerPixel ?? 1,
          vBytes: image.planes[2].bytes,
          vRowStride: image.planes[2].bytesPerRow,
          vPixelStride: image.planes[2].bytesPerPixel ?? 1,
        );
      } else {
        return null;
      }

      return (
        inputImage: InputImage.fromBytes(
          bytes: bytes,
          metadata: InputImageMetadata(
            size: frameSize,
            rotation: rotation,
            format: InputImageFormat.nv21,
            bytesPerRow: bytesPerRow,
          ),
        ),
        frameSize: frameSize,
        rotation: rotation,
      );
    }

    final rawFormat = image.format.raw;
    final format = (rawFormat is int
            ? InputImageFormatValue.fromRawValue(rawFormat)
            : null) ??
        InputImageFormat.bgra8888;

    final Uint8List bytes;
    if (image.planes.length == 1) {
      bytes = image.planes[0].bytes;
    } else {
      final allBytes = WriteBuffer();
      for (final plane in image.planes) {
        allBytes.putUint8List(plane.bytes);
      }
      bytes = allBytes.done().buffer.asUint8List();
    }

    return (
      inputImage: InputImage.fromBytes(
        bytes: bytes,
        metadata: InputImageMetadata(
          size: frameSize,
          rotation: rotation,
          format: format,
          bytesPerRow: image.planes[0].bytesPerRow,
        ),
      ),
      frameSize: frameSize,
      rotation: rotation,
    );
  }
}

class _LivePoseOverlay extends ConsumerWidget {
  const _LivePoseOverlay({
    required this.aspectRatio,
    required this.imageSize,
    required this.poseNotifier,
    required this.cameraLensDirection,
    required this.inputImageRotation,
  });

  final double aspectRatio;
  final Size imageSize;
  final ValueNotifier<Pose?> poseNotifier;
  final CameraLensDirection cameraLensDirection;
  final InputImageRotation inputImageRotation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skeletonColorValue = ref.watch(
      trainingControllerProvider.select((s) => s.skeletonColorValue),
    );
    final lastStrikeEnergyJ = ref.watch(
      trainingControllerProvider.select((s) => s.lastStrikeEnergyJ),
    );
    return PoseOverlay(
      aspectRatio: aspectRatio,
      painter: PosePainter(
        imageSize: imageSize,
        poseNotifier: poseNotifier,
        skeletonColor: Color(skeletonColorValue),
        cameraLensDirection: cameraLensDirection,
        inputImageRotation: inputImageRotation,
        lastEnergyJ: lastStrikeEnergyJ,
      ),
    );
  }
}

class _HitFlashOverlay extends ConsumerWidget {
  const _HitFlashOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hitFlash =
        ref.watch(trainingControllerProvider.select((s) => s.hitFlash));
    if (!hitFlash) return const SizedBox.shrink();
    return IgnorePointer(
      child: ColoredBox(
        color: Colors.white.withValues(alpha: 0.1),
      ),
    );
  }
}
