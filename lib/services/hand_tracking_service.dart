import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

class HandTrackingFrame {
  const HandTrackingFrame({
    required this.hands,
    required this.rotationDegrees,
    required this.mirrorHorizontally,
  });

  final List<List<NormalizedLandmark>> hands;
  final int rotationDegrees;
  final bool mirrorHorizontally;
}

class HandTrackingService {
  CameraController? _controller;
  HandLandmarker? _landmarker;
  StreamSubscription<HandLandmarkerResult>? _resultSub;
  List<CameraDescription>? _cameras;

  final Stopwatch _clock = Stopwatch();
  int _lastTimestampMs = -1;
  final Map<int, int> _frameRotations = {};
  bool _isFrontCamera = true;

  static const Map<DeviceOrientation, int> _deviceOrientationDegrees = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  CameraController? get cameraController => _controller;

  Future<void> initialize() async {
    _cameras = await availableCameras();
    if (_cameras == null || _cameras!.isEmpty) {
      throw StateError('No cameras found on this device.');
    }

    final camera = _cameras!.firstWhere(
      (cam) => cam.lensDirection == CameraLensDirection.front,
      orElse: () => _cameras!.first,
    );
    _isFrontCamera = camera.lensDirection == CameraLensDirection.front;

    _landmarker = await _createLandmarkerWithFallback();

    _controller = CameraController(
      camera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isIOS
          ? ImageFormatGroup.bgra8888
          : ImageFormatGroup.yuv420,
    );
    await _controller!.initialize();
    await _controller!.lockCaptureOrientation(DeviceOrientation.landscapeLeft);
    _clock.start();
  }

  Future<HandLandmarker> _createLandmarkerWithFallback() async {
    Future<HandLandmarker> create(Delegate delegate) => HandLandmarker.create(
      HandLandmarkerOptions(
        model: VisionModels.handLandmarker,
        runningMode: RunningMode.liveStream,
        numHands: 1,
        minHandDetectionConfidence: 0.5,
        delegate: delegate,
      ),
    );

    try {
      return await create(Delegate.gpu);
    } catch (error) {
      debugPrint('GPU delegate failed ($error); falling back to CPU.');
      return create(Delegate.cpu);
    }
  }

  /// Starts the camera stream and emits detected hand frames asynchronously.
  Future<void> startImageStream(
    void Function(HandTrackingFrame frame) onFrame, {
    void Function(Object error)? onError,
  }) async {
    final controller = _controller;
    final landmarker = _landmarker;
    if (controller == null || landmarker == null) return;

    // Attach listener before sending the first frame.
    await _resultSub?.cancel();
    _resultSub = landmarker.results.listen(
      (result) {
        final ts = result.timestampMilliseconds;
        final rotationDegrees = ts != null ? _frameRotations.remove(ts) : null;
        if (ts != null) {
          _frameRotations.removeWhere((key, _) => key < ts);
        }

        onFrame(
          HandTrackingFrame(
            hands: result.handLandmarks,
            rotationDegrees: rotationDegrees ?? 0,
            mirrorHorizontally: _isFrontCamera,
          ),
        );
      },
      onError: (Object err) {
        debugPrint('HandTrackingService Error: $err');
        onError?.call(err);
      },
    );

    await controller.startImageStream((image) {
      _onCameraFrame(image, controller);
    });
  }

  void _onCameraFrame(CameraImage image, CameraController controller) {
    final landmarker = _landmarker;
    if (landmarker == null) return;

    final now = _clock.elapsedMilliseconds;
    _lastTimestampMs = now > _lastTimestampMs ? now : _lastTimestampMs + 1;

    final orientation =
        controller.value.lockedCaptureOrientation ??
        DeviceOrientation.landscapeLeft;
    final rotationDegrees = _computeRotationDegrees(
      controller.description,
      orientation,
    );

    _frameRotations[_lastTimestampMs] = rotationDegrees;
    if (_frameRotations.length > 120) {
      _frameRotations.remove(_frameRotations.keys.first);
    }

    final visionImage = _wrapCameraImage(image);
    if (visionImage == null) {
      _frameRotations.remove(_lastTimestampMs);
      return;
    }

    landmarker.detectAsync(
      visionImage,
      timestampMilliseconds: _lastTimestampMs,
      rotationDegrees: rotationDegrees,
    );
  }

  int _computeRotationDegrees(
    CameraDescription camera,
    DeviceOrientation deviceOrientation,
  ) {
    if (Platform.isIOS) return 0;

    final deviceDegrees = _deviceOrientationDegrees[deviceOrientation] ?? 0;
    final sensorOrientation = camera.sensorOrientation;

    if (camera.lensDirection == CameraLensDirection.front) {
      return (sensorOrientation + deviceDegrees) % 360;
    }
    return (sensorOrientation - deviceDegrees + 360) % 360;
  }

  VisionImage? _wrapCameraImage(CameraImage image) {
    final width = image.width;
    final height = image.height;

    if (image.format.group == ImageFormatGroup.bgra8888) {
      final plane = image.planes.first;
      final bytes = Uint8List.fromList(plane.bytes);
      final bytesPerRow = plane.bytesPerRow;
      return VisionImage.deferred(
        () => VisionImage.fromPixels(
          pixels: bytes,
          width: width,
          height: height,
          bytesPerRow: bytesPerRow,
          format: VisionPixelFormat.bgra,
        ),
      );
    }

    if (image.format.group == ImageFormatGroup.yuv420 &&
        image.planes.length >= 3) {
      final yPlane = Uint8List.fromList(image.planes[0].bytes);
      final uPlane = Uint8List.fromList(image.planes[1].bytes);
      final vPlane = Uint8List.fromList(image.planes[2].bytes);
      final yRowStride = image.planes[0].bytesPerRow;
      final uvRowStride = image.planes[1].bytesPerRow;
      final uvPixelStride = image.planes[1].bytesPerPixel ?? 1;

      return VisionImage.deferred(() {
        final rgba = _yuv420ToRgba(
          yPlane: yPlane,
          uPlane: uPlane,
          vPlane: vPlane,
          width: width,
          height: height,
          yRowStride: yRowStride,
          uvRowStride: uvRowStride,
          uvPixelStride: uvPixelStride,
        );
        return VisionImage.fromPixels(
          pixels: rgba,
          width: width,
          height: height,
          format: VisionPixelFormat.rgba,
        );
      });
    }

    return null;
  }

  static Uint8List _yuv420ToRgba({
    required Uint8List yPlane,
    required Uint8List uPlane,
    required Uint8List vPlane,
    required int width,
    required int height,
    required int yRowStride,
    required int uvRowStride,
    required int uvPixelStride,
  }) {
    final rgba = Uint8List(width * height * 4);
    var outIndex = 0;

    for (var y = 0; y < height; y++) {
      final yRowOffset = y * yRowStride;
      final uvRowOffset = (y >> 1) * uvRowStride;

      for (var x = 0; x < width; x++) {
        final yVal = yPlane[yRowOffset + x];
        final uvOffset = uvRowOffset + (x >> 1) * uvPixelStride;
        final uVal = uPlane[uvOffset] - 128;
        final vVal = vPlane[uvOffset] - 128;

        final r = (yVal + ((1436 * vVal) >> 10)).clamp(0, 255);
        final g = (yVal - ((352 * uVal + 731 * vVal) >> 10)).clamp(0, 255);
        final b = (yVal + ((1815 * uVal) >> 10)).clamp(0, 255);

        rgba[outIndex++] = r;
        rgba[outIndex++] = g;
        rgba[outIndex++] = b;
        rgba[outIndex++] = 255;
      }
    }
    return rgba;
  }

  Future<void> stopImageStream() async {
    if (_controller?.value.isStreamingImages ?? false) {
      await _controller?.stopImageStream();
    }
  }

  /// Disposes in strict order: camera stream -> landmarker -> result subscription.
  Future<void> dispose() async {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
      await controller.dispose();
    }

    final landmarker = _landmarker;
    _landmarker = null;
    if (landmarker != null) {
      await landmarker.dispose();
    }

    await _resultSub?.cancel();
    _resultSub = null;
    _frameRotations.clear();
  }
}
