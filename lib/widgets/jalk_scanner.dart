import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'package:jalk_app/models/scan_result.dart';
import 'package:jalk_app/services/age_scanner.dart';
import 'package:jalk_app/services/age_scanner_mrz.dart';
import 'package:jalk_app/services/age_scanner_passport.dart';
import 'package:jalk_app/services/age_scanner_swiss_drivers_license.dart';
import 'package:jalk_app/services/age_scanner_swiss_id.dart';
import 'package:jalk_app/services/jalk_qr_age_scanner.dart';
import 'package:jalk_app/shared/constants.dart';

class JalkScanner extends StatefulWidget {
  final Function setScanResult;

  const JalkScanner({super.key, required this.setScanResult});

  @override
  State<JalkScanner> createState() => _JalkScannerState();
}

class _JalkScannerState extends State<JalkScanner> {
  late List<CameraDescription> _cameras;
  CameraController? _controller;
  final _textRecognizer = TextRecognizer();
  final _barcodeScanner = BarcodeScanner(formats: const [BarcodeFormat.qrCode]);
  IconData _fabIcon = Icons.flashlight_on;
  bool _torch = false;
  bool _isBusy = false;

  Future _processCameraImage(CameraImage image) async {
    if (_isBusy) return;

    _isBusy = true;

    // Prepare image data once, to be reused in all processing attempts.
    final WriteBuffer allBytes = WriteBuffer();
    for (final Plane plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final bytes = allBytes.done().buffer.asUint8List();

    final imageSize = Size(image.width.toDouble(), image.height.toDouble());
    final camera = _cameras[0];
    final imageRotation =
        InputImageRotationValue.fromRawValue(camera.sensorOrientation) ??
            InputImageRotation.rotation0deg;
    final inputImageFormat =
        InputImageFormatValue.fromRawValue(image.format.raw as int) ??
            InputImageFormat.nv21;
    final planeData = image.planes.map(
      (Plane plane) {
        return InputImageMetadata(
          bytesPerRow: plane.bytesPerRow,
          size: Size(
            plane.width?.toDouble() ?? 0,
            plane.height?.toDouble() ?? 0,
          ),
          rotation: imageRotation,
          format: inputImageFormat,
        );
      },
    ).toList();

    // 1. Always check for a QR code first, as it's the most efficient.
    final qrMetadata = InputImageMetadata(
        size: imageSize,
        format: inputImageFormat,
        bytesPerRow: planeData.first.bytesPerRow,
        rotation: imageRotation);
    final qrInputImage =
        InputImage.fromBytes(bytes: bytes, metadata: qrMetadata);
    final List<Barcode> barcodes =
        await _barcodeScanner.processImage(qrInputImage);
    ScanResult? scanResult = JalkQRAgeScanner().scan(barcodes);

    if (scanResult != null) {
      _foundResult(scanResult);
      return;
    }

    // 2. If no QR code, try OCR at the four cardinal rotations.
    final rotations = [
      InputImageRotation.rotation0deg,
      InputImageRotation.rotation90deg,
      InputImageRotation.rotation180deg,
      InputImageRotation.rotation270deg,
    ];

    for (final rotation in rotations) {
      final rotatedMetadata = InputImageMetadata(
          size: imageSize,
          format: inputImageFormat,
          bytesPerRow: planeData.first.bytesPerRow,
          rotation: rotation);
      final rotatedImage =
          InputImage.fromBytes(bytes: bytes, metadata: rotatedMetadata);
      final RecognizedText recognizedText =
          await _textRecognizer.processImage(rotatedImage);

      List<AgeScanner> scanners = [
        AgeScannerSwissID(),
        AgeScannerSwissDriversLicense(),
        AgeScannerPassport(),
        AgeScannerMRZ()
      ];

      for (final scanner in scanners) {
        scanResult = scanner.scan(recognizedText);
        if (scanResult != null) {
          _foundResult(scanResult);
          return; // Exit as soon as a valid result is found.
        }
      }
    }

    // 3. If nothing is found, reset the busy flag.
    _isBusy = false;
    if (mounted) {
      setState(() {});
    }
  }

  // Helper function to handle a successful scan and reset state.
  void _foundResult(ScanResult scanResult) {
    if (mounted) {
      _controller?.setFlashMode(FlashMode.off);
      _fabIcon = Icons.flashlight_on;
      _torch = false;
      widget.setScanResult(scanResult);
    }
    _isBusy = false;
  }

  Future _startCamera() async {
    _cameras = await availableCameras();

    // Exit the function to prevent the crash if cameras dont exist (e.g in emulators)
    if (_cameras.isEmpty) {
      return;
    }

    final camera = _cameras[0];
    _controller = CameraController(
      camera,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.nv21,
    );

    try {
      await _controller?.initialize();
      await _controller?.lockCaptureOrientation();

      if (!mounted) {
        return;
      }

      _controller?.startImageStream(_processCameraImage);
      setState(() {});
    } on CameraException catch (e) {
      switch (e.code) {
        case 'CameraAccessDenied':
          break;
        default:
          break;
      }
    }
  }

  Future _stopCamera() async {
    await _controller?.stopImageStream();
    await _controller?.dispose();
    await _barcodeScanner.close();
    _controller = null;
  }

  @override
  void initState() {
    super.initState();
    _startCamera();
  }

  @override
  void dispose() {
    _textRecognizer.close();
    _stopCamera();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null || !_controller!.value.isInitialized) {
      return Container();
    }

    final mediaSize = MediaQuery.of(context).size;
    final scale = 1 / (_controller!.value.aspectRatio * mediaSize.aspectRatio);

    if (_torch) {
      _controller?.setFlashMode(FlashMode.torch);
    }

    return Scaffold(
      backgroundColor: jalkColorBlack,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRect(
              clipper: _MediaSizeClipper(mediaSize),
              child: Transform.scale(
                scale: scale,
                alignment: Alignment.topCenter,
                child: CameraPreview(_controller!),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        shape: const CircleBorder(),
        onPressed: () {
          if (mounted) {
            setState(() {
              if (!_torch) {
                _controller?.setFlashMode(FlashMode.torch);
                _fabIcon = Icons.flashlight_off;
                _torch = true;
              } else {
                _controller?.setFlashMode(FlashMode.off);
                _fabIcon = Icons.flashlight_on;
                _torch = false;
              }
            });
          }
        },
        child: Icon(_fabIcon),
      ),
    );
  }
}

class _MediaSizeClipper extends CustomClipper<Rect> {
  final Size mediaSize;
  const _MediaSizeClipper(this.mediaSize);
  @override
  Rect getClip(Size size) {
    return Rect.fromLTWH(0, 0, mediaSize.width, mediaSize.height);
  }

  @override
  bool shouldReclip(CustomClipper<Rect> oldClipper) {
    return true;
  }
}