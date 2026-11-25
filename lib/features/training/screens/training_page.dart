import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:impetus/core/ui_constants.dart';
import 'package:impetus/features/training/widgets/camera_view.dart';
import 'package:permission_handler/permission_handler.dart';

class TrainingPage extends StatefulWidget {
  const TrainingPage({super.key});

  @override
  State<TrainingPage> createState() => _TrainingPageState();
}

class _TrainingPageState extends State<TrainingPage> {
  CameraController? _controller;
  PermissionStatus _cameraStatus = PermissionStatus.denied;
  bool _checkingPermission = true;
  bool _isDisposed = false;

  @override
  void initState() {
    super.initState();
    _initPreview();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _initPreview() async {
    final status = await Permission.camera.request();
    if (!mounted || _isDisposed) return;
    if (!status.isGranted) {
      setState(() {
        _cameraStatus = status;
        _checkingPermission = false;
      });
      return;
    }

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty || _isDisposed || !mounted) {
        if (mounted) {
          setState(() {
            _cameraStatus = status;
            _checkingPermission = false;
          });
        }
        return;
      }
      final preferred = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        preferred,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      if (_isDisposed || !mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _cameraStatus = status;
        _checkingPermission = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _cameraStatus = status;
          _checkingPermission = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingPermission) {
      return const Scaffold(
        backgroundColor: UIConstants.deepBlack,
        body: Center(
          child: CircularProgressIndicator(color: UIConstants.primaryCyan),
        ),
      );
    }
    if (!_cameraStatus.isGranted) {
      return const Scaffold(
        backgroundColor: UIConstants.deepBlack,
        body: Center(
          child: Text(
            'Permesso fotocamera necessario per il modulo allenamento',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70),
          ),
        ),
      );
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const Scaffold(
        backgroundColor: UIConstants.deepBlack,
        body: Center(
          child: Text(
            'Fotocamera pronta',
            style: TextStyle(color: Colors.white70),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: UIConstants.deepBlack,
      body: CameraView(controller: controller),
    );
  }
}
