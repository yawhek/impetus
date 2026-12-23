import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

class CameraView extends StatelessWidget {
  const CameraView({required this.controller, super.key});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: CameraPreview(controller),
    );
  }
}
