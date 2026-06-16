// lib/core/daltonize.dart
// ─────────────────────────────────────────────────────────────────────────────
// Daltonization Engine — Two processing paths:
//
//   PATH A — Live Camera (GPU, ~60fps):
//     ColorFilter.matrix applied to CameraPreview widget.
//     Approximate sRGB-space matrices.  No pixel loops.
//
//   PATH B — Photo Upload (CPU isolate, accurate):
//     Full pipeline:  uint8 → linearise → LMS → simulate → error
//       → compensate → delinearise → uint8
//     Runs in compute() so the UI thread is never blocked.
//
// References:
//   Smith & Pokorny (1975)   — RGB→LMS cone fundamentals
//   Machado et al. (2009)    — severity-parameterised simulation
//   Fidaner & Çolak (2005)  — daltonization compensation heuristic
//   Coblis (coblis.org)      — sRGB-space approximation matrices
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'cvd_type.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// SECTION 1 — COLOUR SCIENCE CONSTANTS
// ═══════════════════════════════════════════════════════════════════════════════

// Smith & Pokorny (1975) — linearised sRGB → LMS
const _rgb2lms = [
  [0.31399022, 0.63951294, 0.04649755],
  [0.15537241, 0.75789446, 0.08670142],
  [0.01775239, 0.10944209, 0.87256922],
];

// LMS → linearised sRGB  (np.linalg.inv of the above)
const _lms2rgb = [
  [5.47221206, -4.64196010, 0.16963699],
  [-1.12524190, 2.29317823, -0.16793729],
  [0.02980165, -0.19318073, 1.16364789],
];

// Machado et al. (2009) — simulation matrices in LMS space (severity = 1.0)
const _simMatrices = {
  0: [
    // protanopia
    [0.0, 0.90822864, 0.008192],
    [0.0, 1.0, 0.0],
    [0.0, 0.0, 1.0],
  ],
  1: [
    // deuteranopia
    [1.0, 0.0, 0.0],
    [0.9513092, 0.0, 0.04866992],
    [0.0, 0.0, 1.0],
  ],
  2: [
    // tritanopia
    [1.0, 0.0, 0.0],
    [0.0, 1.0, 0.0],
    [-0.86744736, 1.86727089, 0.0],
  ],
};

// Fidaner & Çolak — error redistribution weights (applied in RGB space)
const _compWeights = {
  0: [
    // protanopia  — shift error into blue
    [0.0, 0.0, 0.0],
    [0.0, 0.0, 0.0],
    [0.0, 0.7, -0.7],
  ],
  1: [
    // deuteranopia — shift error into blue
    [0.0, 0.0, 0.0],
    [0.0, 0.0, 0.0],
    [0.0, 0.7, -0.7],
  ],
  2: [
    // tritanopia  — shift error into green
    [0.0, 0.0, 0.0],
    [0.7, 0.0, -0.7],
    [0.0, 0.0, 0.0],
  ],
};

// ═══════════════════════════════════════════════════════════════════════════════
// SECTION 2 — PATH A: GPU COLOR FILTER MATRICES (Live Camera)
// ═══════════════════════════════════════════════════════════════════════════════
// ColorFilter.matrix format: 4 rows × 5 cols, values in [0,1].
// [R'] = [r0 r1 r2 r3 bias_r] [R]
// [G'] = [g0 g1 g2 g3 bias_g] [G]
// [B'] = [b0 b1 b2 b3 bias_b] [B]
// [A'] = [a0 a1 a2 a3 bias_a] [A]
//                              [1]

// Identity — pass-through (original mode)
const List<double> kIdentityMatrix = [
  1,
  0,
  0,
  0,
  0,
  0,
  1,
  0,
  0,
  0,
  0,
  0,
  1,
  0,
  0,
  0,
  0,
  0,
  1,
  0,
];

// sRGB-space simulation approximations (Coblis / standard)
const _srgbSimMatrices = {
  0: [
    // protanopia
    0.56667, 0.43333, 0.00000,
    0.55833, 0.44167, 0.00000,
    0.00000, 0.24167, 0.75833,
  ],
  1: [
    // deuteranopia
    0.62500, 0.37500, 0.00000,
    0.70000, 0.30000, 0.00000,
    0.00000, 0.30000, 0.70000,
  ],
  2: [
    // tritanopia
    0.95000, 0.05000, 0.00000,
    0.00000, 0.43333, 0.56667,
    0.00000, 0.47500, 0.52500,
  ],
};

/// Returns a ColorFilter.matrix for simulating a CVD on a live camera frame.
/// Interpolates with the identity matrix using [severity] (0.0–1.0).
List<double> buildSimulationMatrix(CvdType cvdType, double severity) {
  final m = _srgbSimMatrices[cvdType.index]!;
  final s = severity.clamp(0.0, 1.0);
  final t = 1.0 - s;

  return [
    t + s * m[0], s * m[1], s * m[2], 0, 0, // R row
    s * m[3], t + s * m[4], s * m[5], 0, 0, // G row
    s * m[6], s * m[7], t + s * m[8], 0, 0, // B row
    0, 0, 0, 1, 0, // A row
  ];
}

/// Returns a ColorFilter.matrix for correcting (daltonizing) a live frame.
/// Uses a lightweight additive shift that compensates for the lost channel.
List<double> buildCorrectionMatrix(CvdType cvdType, double severity) {
  final s = (severity * 0.7).clamp(0.0, 0.7);
  switch (cvdType) {
    case CvdType.protanopia:
    case CvdType.deuteranopia:
      // Shift green/red error → blue channel
      return [
        1.0,
        0.0,
        0.0,
        0,
        0,
        0.0,
        1.0,
        0.0,
        0,
        0,
        0.0,
        s,
        1.0,
        0,
        0,
        0.0,
        0.0,
        0.0,
        1,
        0,
      ];
    case CvdType.tritanopia:
      // Shift blue error → green channel
      return [
        1.0,
        0.0,
        0.0,
        0,
        0,
        s,
        1.0,
        0.0,
        0,
        0,
        0.0,
        0.0,
        1.0,
        0,
        0,
        0.0,
        0.0,
        0.0,
        1,
        0,
      ];
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// SECTION 3 — PATH B: FULL PIPELINE (Photo processing in isolate)
// ═══════════════════════════════════════════════════════════════════════════════

// ── Gamma helpers ──────────────────────────────────────────────────────────────

double _lin(double v) =>
    v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();

double _delin(double v) {
  v = v.clamp(0.0, 1.0);
  return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1.0 / 2.4) - 0.055;
}

// ── 3×3 matrix multiply ───────────────────────────────────────────────────────

List<double> _mul3(List<List<double>> m, List<double> v) => [
      m[0][0] * v[0] + m[0][1] * v[1] + m[0][2] * v[2],
      m[1][0] * v[0] + m[1][1] * v[1] + m[1][2] * v[2],
      m[2][0] * v[0] + m[2][1] * v[1] + m[2][2] * v[2],
    ];

// ── Matrix severity blend  (identity × (1−s) + M × s) ───────────────────────

List<List<double>> _blend(List<List<double>> m, double s) => List.generate(
    3,
    (i) =>
        List.generate(3, (j) => (i == j ? 1.0 : 0.0) * (1 - s) + m[i][j] * s));

// ── Top-level isolate entry point ─────────────────────────────────────────────
// Must be top-level for compute() — not a class method or closure.
//
// params keys:
//   'bytes'        Uint8List  — encoded image (JPEG / PNG)
//   'cvdIndex'     int        — CvdType.index
//   'severity'     double     — 0.0–1.0
//   'isCorrection' bool       — false = simulate, true = daltonize

Uint8List processImageIsolate(Map<String, dynamic> params) {
  final bytes = params['bytes'] as Uint8List;
  final cvdIdx = params['cvdIndex'] as int;
  final severity = params['severity'] as double;
  final isCorrection = params['isCorrection'] as bool;

  // ── Decode ────────────────────────────────────────────────────────────────
  img.Image? image = img.decodeImage(bytes);
  if (image == null) return bytes;

  // ── Resize if too large (performance guard — max 1000px on long edge) ────
  const maxEdge = 1000;
  if (image.width > maxEdge || image.height > maxEdge) {
    image = img.copyResize(
      image,
      width: image.width > image.height ? maxEdge : -1,
      height: image.height >= image.width ? maxEdge : -1,
    );
  }

  final w = image.width;
  final h = image.height;
  final simMat = _blend(_simMatrices[cvdIdx]!, severity);
  final compMat = _compWeights[cvdIdx]!;

  final output = img.Image(width: w, height: h);

  // ── Per-pixel processing ──────────────────────────────────────────────────
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final px = image.getPixel(x, y);

      // Normalise
      final rn = px.r / 255.0;
      final gn = px.g / 255.0;
      final bn = px.b / 255.0;

      // Linearise sRGB
      final rl = _lin(rn);
      final gl = _lin(gn);
      final bl = _lin(bn);

      // RGB → LMS
      final lms = _mul3(_rgb2lms, [rl, gl, bl]);

      // Simulate CVD in LMS space
      final lmsSim = _mul3(simMat, lms);

      if (!isCorrection) {
        // ── Simulate mode: map simulated LMS → RGB ──────────────────────
        final rgbS = _mul3(_lms2rgb, lmsSim);
        output.setPixelRgb(
          x,
          y,
          (_delin(rgbS[0]) * 255).round().clamp(0, 255),
          (_delin(rgbS[1]) * 255).round().clamp(0, 255),
          (_delin(rgbS[2]) * 255).round().clamp(0, 255),
        );
      } else {
        // ── Correction mode: Daltonization ──────────────────────────────
        // 1. Error in LMS space
        final lmsErr = [
          lms[0] - lmsSim[0],
          lms[1] - lmsSim[1],
          lms[2] - lmsSim[2]
        ];
        // 2. Convert error to linear RGB space
        final rgbErr = _mul3(_lms2rgb, lmsErr);
        // 3. Redistribute error via compensation weights
        final delta = _mul3(compMat, rgbErr);
        // 4. Add compensation to original linear RGB
        output.setPixelRgb(
          x,
          y,
          (_delin(rl + delta[0]) * 255).round().clamp(0, 255),
          (_delin(gl + delta[1]) * 255).round().clamp(0, 255),
          (_delin(bl + delta[2]) * 255).round().clamp(0, 255),
        );
      }
    }
  }

  // ── Encode result ─────────────────────────────────────────────────────────
  return Uint8List.fromList(img.encodeJpg(output, quality: 92));
}

// ── Public helper: process a photo in a background isolate ───────────────────

Future<Uint8List?> processPhoto({
  required Uint8List bytes,
  required CvdType cvdType,
  required double severity,
  required bool isCorrection,
}) {
  return compute(processImageIsolate, {
    'bytes': bytes,
    'cvdIndex': cvdType.index,
    'severity': severity,
    'isCorrection': isCorrection,
  });
}
