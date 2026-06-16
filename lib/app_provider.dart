// lib/providers/app_provider.dart
// ─────────────────────────────────────────────────────────────────────────────
// AppProvider — single source of truth for the entire app.
//
// React mental model:
//   AppProvider         ≈  one big useReducer + Context.Provider
//   notifyListeners()   ≈  dispatch() — triggers re-render in all consumers
//   context.watch<T>()  ≈  useContext() in a component — subscribes
//   context.read<T>()   ≈  useContext() without subscription (event handlers)
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'cvd_type.dart';
import 'daltonize.dart';

class AppProvider extends ChangeNotifier {
  // ── Camera state ───────────────────────────────────────────────────────────
  CameraController? _cameraCtrl;
  bool _camInitialised = false;
  bool _camLoading = false;
  String? _camError;

  CameraController? get cameraController => _cameraCtrl;
  bool get camInitialised => _camInitialised;
  bool get camLoading => _camLoading;
  String? get camError => _camError;

  // ── CVD settings ───────────────────────────────────────────────────────────
  CvdType _cvdType = CvdType.deuteranopia;
  ViewMode _viewMode = ViewMode.original;
  double _severity = 1.0;

  CvdType get cvdType => _cvdType;
  ViewMode get viewMode => _viewMode;
  double get severity => _severity;

  // ── Photo state ────────────────────────────────────────────────────────────
  Uint8List? _originalBytes;
  Uint8List? _processedBytes;
  bool _photoProcessing = false;

  Uint8List? get originalBytes => _originalBytes;
  Uint8List? get processedBytes => _processedBytes;
  bool get photoProcessing => _photoProcessing;
  bool get hasPhoto => _originalBytes != null;

  /// Which bytes to display in the photo screen (depends on active view mode)
  Uint8List? get displayBytes =>
      _viewMode == ViewMode.original ? _originalBytes : _processedBytes;

  // ── Live camera color matrix (PATH A — GPU) ───────────────────────────────
  List<double> get liveColorMatrix {
    switch (_viewMode) {
      case ViewMode.original:
        return kIdentityMatrix;
      case ViewMode.simulated:
        return buildSimulationMatrix(_cvdType, _severity);
      case ViewMode.corrected:
        return buildCorrectionMatrix(_cvdType, _severity);
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CAMERA
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> initCamera() async {
    if (_camInitialised || _camLoading) return;
    _camLoading = true;
    _camError = null;
    notifyListeners();

    try {
      final cameras = await availableCameras();

      if (cameras.isEmpty) {
        _camError = 'No cameras found on this device.';
        return;
      }

      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      _cameraCtrl = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );

      await _cameraCtrl!.initialize();
      _camInitialised = true;
    } on CameraException catch (e) {
      _camError = e.description ?? 'Camera permission denied.';
    } catch (e) {
      _camError = e.toString();
    } finally {
      _camLoading = false;
      notifyListeners();
    }
  }

  Future<void> disposeCamera() async {
    await _cameraCtrl?.dispose();
    _cameraCtrl = null;
    _camInitialised = false;
    notifyListeners();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CVD SETTINGS
  // ═══════════════════════════════════════════════════════════════════════════

  void setCvdType(CvdType type) {
    if (_cvdType == type) return;
    _cvdType = type;
    notifyListeners();
    _maybeReprocess();
  }

  void setViewMode(ViewMode mode) {
    if (_viewMode == mode) return;
    _viewMode = mode;
    notifyListeners();
    _maybeReprocess();
  }

  /// Called on every slider tick — only updates the GPU matrix immediately.
  /// Full photo reprocess fires on drag end via [commitSeverity].
  void setSeverityLive(double value) {
    _severity = value.clamp(0.0, 1.0);
    notifyListeners(); // repaints ColorFilter instantly
  }

  /// Called when the user releases the slider — triggers photo reprocess.
  void commitSeverity(double value) {
    _severity = value.clamp(0.0, 1.0);
    notifyListeners();
    _maybeReprocess();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // PHOTO
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> loadPhoto(Uint8List bytes) async {
    _originalBytes = bytes;
    _processedBytes = null;
    notifyListeners();
    await _reprocess();
  }

  void clearPhoto() {
    _originalBytes = null;
    _processedBytes = null;
    notifyListeners();
  }

  void _maybeReprocess() {
    if (_originalBytes != null && _viewMode != ViewMode.original) {
      _reprocess();
    }
  }

  Future<void> _reprocess() async {
    if (_originalBytes == null) return;
    if (_viewMode == ViewMode.original) {
      _processedBytes = null;
      notifyListeners();
      return;
    }

    _photoProcessing = true;
    notifyListeners();

    try {
      _processedBytes = await processPhoto(
        bytes: _originalBytes!,
        cvdType: _cvdType,
        severity: _severity,
        isCorrection: _viewMode == ViewMode.corrected,
      );
    } catch (_) {
      _processedBytes = null;
    } finally {
      _photoProcessing = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _cameraCtrl?.dispose();
    super.dispose();
  }
}
