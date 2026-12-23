import 'package:flutter/material.dart';

class PoseOverlay extends StatelessWidget {
  const PoseOverlay({
    required this.aspectRatio,
    required this.painter,
    super.key,
  });

  final double aspectRatio;
  final CustomPainter painter;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: painter,
          ),
        ),
      ),
    );
  }
}
