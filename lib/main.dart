// ═══════════════════════════════════════════════════════════════════════════
// main.dart — Renk Körü Yardımcısı
// Renk körü kullanıcılar için renk tespiti + daltonizasyon (CVD) simülasyonu.
//
// HEDEF ÖNCELİĞİ:
//   1) RENK her zaman birincil çıktıdır — her durumda gösterilir.
//   2) Roboflow (Fruit detection) modeli güvenle bir nesne bulursa, onun
//      sınır kutusundan renk çıkarılır + Türkçe meyve adı gösterilir.
//   3) Model bulamazsa / güveni düşükse, ona güvenilmez; görüntü merkezinden
//      renk çıkarılır. Kullanıcı yine de rengini öğrenir.
//   4) Protanopi / Deuteranopi simülasyonu her zaman kullanılabilir.
//
// MİMARİ:
//   AppDurumu (ChangeNotifier)  ← tek kaynak
//   ├── Görüntü seçme & Daltonizasyon  (compute() isolate)
//   ├── Renk Motoru                    (CIE Lab ΔE, Türkçe renk haritası)
//   └── Roboflow API                   (http POST, Base64 JPEG)
//
// PAKETLER (pubspec.yaml):
//   image_picker: ^1.0.7
//   provider: ^6.1.1
//   image: ^4.2.0
//   http: ^1.2.1
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

// ═══════════════════════════════════════════════════════════════════════════
// BÖLÜM 1 — YAPILANDIRMA
// ═══════════════════════════════════════════════════════════════════════════

const String kRoboflowApiKey   = 'XvR2fJW3zfvXYgVNioMY';
const String kRoboflowModelUrl =
    'https://serverless.roboflow.com/fruit-detection-89up4-qtkwq/1';

// ── İki kademeli güven eşiği ───────────────────────────────────────────────
// kKabulEsik : Bu değerin altındaki tahminler tamamen yok sayılır (gürültü).
// kGuvenEsik : Tahmin bunun ÜSTÜndeyse AI kutusuna güveniriz (AI modu).
//              Arasındaysa kutu zayıftır → merkez yedeğe geçeriz ama
//              yine de rengi mutlaka veririz.
const double kKabulEsik = 0.20; // Roboflow'a gönderilen minimum
const double kGuvenEsik = 0.87; // "kutusuna güven" eşiği
// İsim (meyve adı) göstermek için ayrı, daha yüksek eşik.
// Bunun altındaysa kutuyu kullanırız ama TÜRÜ yazmayız (yanlış "Elma" önlenir).
const double kIsimEsik = 0.80;
// ─── Merkez yedek kutu: görüntünün ortasındaki %40'lık alan ────────────────
const ui.Rect kMerkezKutu = ui.Rect.fromLTRB(0.30, 0.30, 0.70, 0.70);

// ═══════════════════════════════════════════════════════════════════════════
// BÖLÜM 2 — TÜRKÇE RENK HARİTASI
// ═══════════════════════════════════════════════════════════════════════════

/// Her renk: Türkçe ad → [R, G, B]
const Map<String, List<int>> kTurkceRenkler = {
  'Kırmızı'        : [220,  20,  60],
  'Koyu Kırmızı'   : [139,   0,   0],
  'Turuncu'        : [255, 140,   0],
  'Sarı'           : [255, 215,   0],
  'Limon Sarısı'   : [255, 250, 100],
  'Açık Yeşil'     : [144, 238, 144],
  'Yeşil'          : [ 34, 139,  34],
  'Koyu Yeşil'     : [  0, 100,   0],
  'Turkuaz'        : [ 64, 224, 208],
  'Açık Mavi'      : [135, 206, 250],
  'Mavi'           : [ 30, 144, 255],
  'Lacivert'       : [  0,   0, 128],
  'Mor'            : [138,  43, 226],
  'Eflatun'        : [148,   0, 211],
  'Pembe'          : [255, 105, 180],
  'Açık Pembe'     : [255, 182, 193],
  'Bordo'          : [128,   0,  32],
  'Kahverengi'     : [139,  69,  19],
  'Açık Kahverengi': [205, 133,  63],
  'Bej'            : [245, 245, 220],
  'Ten Rengi'      : [255, 224, 189],
  'Krem'           : [255, 253, 208],
  'Altın'          : [255, 215,   0],
  'Gümüş'          : [192, 192, 192],
  'Gri'            : [128, 128, 128],
  'Açık Gri'       : [211, 211, 211],
  'Koyu Gri'       : [ 64,  64,  64],
  'Siyah'          : [  0,   0,   0],
  'Beyaz'          : [255, 255, 255],
  'Zeytin'         : [128, 128,   0],
  'Kiremit'        : [178,  34,  34],
  'Mercan'         : [255, 127,  80],
  'İndigo'         : [ 75,   0, 130],
  'Fuşya'          : [255,   0, 255],
};

/// Fruit detection modeli (afraas-workspace) sınıfları → Türkçe.
/// Bilinen sınıflar: Apple, Banana, Mango, Strawberry.
/// Sınıf adı .toLowerCase() ile eşleştiği için anahtarlar küçük harf.
/// Eşleşme yoksa "Meyve" gösterilir — asla İngilizce kelime sızmaz.
const Map<String, String> kMeyveTurkce = {
  'apple'      : 'Elma',
  'banana'     : 'Muz',
  'mango'      : 'Mango',
  'strawberry' : 'Çilek',
  // model ileride genişlerse yedek karşılıklar:
  'orange'     : 'Portakal',
  'grape'      : 'Üzüm',
  'grapes'     : 'Üzüm',
  'watermelon' : 'Karpuz',
  'pineapple'  : 'Ananas',
  'lemon'      : 'Limon',
  'peach'      : 'Şeftali',
  'pear'       : 'Armut',
  'cherry'     : 'Kiraz',
  'kiwi'       : 'Kivi',
};

// ═══════════════════════════════════════════════════════════════════════════
// BÖLÜM 3 — DALTONİZASYON MATRİSLERİ (Machado et al. 2009)
// ═══════════════════════════════════════════════════════════════════════════

const List<List<double>> kRgb2Lms = [
  [0.31399022, 0.63951294, 0.04649755],
  [0.15537241, 0.75789446, 0.08670142],
  [0.01775239, 0.10944209, 0.87256922],
];

const List<List<double>> kLms2Rgb = [
  [ 5.47221206, -4.64196010,  0.16963699],
  [-1.12524190,  2.29317823, -0.16793729],
  [ 0.02980165, -0.19318073,  1.16364789],
];

// Protanopi simülasyonu
const List<List<double>> kProtaMatrix = [
  [0.0, 0.90822864, 0.008192],
  [0.0, 1.0,        0.0     ],
  [0.0, 0.0,        1.0     ],
];

// Deuteranopi simülasyonu
const List<List<double>> kDeutMatrix = [
  [1.0,       0.0, 0.0       ],
  [0.9513092, 0.0, 0.04866992],
  [0.0,       0.0, 1.0       ],
];

// ═══════════════════════════════════════════════════════════════════════════
// BÖLÜM 4 — ENUMS & MODELLER
// ═══════════════════════════════════════════════════════════════════════════

enum CvdFiltre { yok, protanopi, deuteranopi }

extension CvdFiltreAdi on CvdFiltre {
  String get ad {
    switch (this) {
      case CvdFiltre.yok:         return 'Filtre Yok';
      case CvdFiltre.protanopi:   return 'Protanopi';
      case CvdFiltre.deuteranopi: return 'Deuteranopi';
    }
  }
}

enum TespitModu { ai, yedek }

class RenkSonucu {
  final String renkAdi;          // Türkçe renk adı (en büyük UI unsuru)
  final Color renkDegeri;        // gerçek RGB
  final int r, g, b;
  final String? nesneAdi;        // Türkçe nesne adı (Roboflow'dan)
  final double? nesneGuveni;
  final ui.Rect? sinirKutusu;    // normalize [0,1]
  final TespitModu mod;

  const RenkSonucu({
    required this.renkAdi,
    required this.renkDegeri,
    required this.r,
    required this.g,
    required this.b,
    this.nesneAdi,
    this.nesneGuveni,
    this.sinirKutusu,
    required this.mod,
  });

  /// İkincil bilgi satırı
  String get altMetni {
    if (mod == TespitModu.ai && nesneAdi != null) {
      return 'Tespit edilen: $nesneAdi';
    }
    return 'Merkez Odaklı Renk';
  }

  String get hexKod =>
      '#${r.toRadixString(16).padLeft(2, '0')}'
      '${g.toRadixString(16).padLeft(2, '0')}'
      '${b.toRadixString(16).padLeft(2, '0')}'.toUpperCase();
}

// ═══════════════════════════════════════════════════════════════════════════
// BÖLÜM 5 — TOP-LEVEL ISOLATE FONKSİYONLARI (compute() için zorunlu)
// ═══════════════════════════════════════════════════════════════════════════

// ── Yardımcı: 3×3 matris × 3-boyutlu vektör ────────────────────────────────
List<double> _mat3x3(List<List<double>> m, List<double> v) => [
  m[0][0] * v[0] + m[0][1] * v[1] + m[0][2] * v[2],
  m[1][0] * v[0] + m[1][1] * v[1] + m[1][2] * v[2],
  m[2][0] * v[0] + m[2][1] * v[1] + m[2][2] * v[2],
];

// ── Gamma: sRGB ↔ lineer ───────────────────────────────────────────────────
double _lineer(double v) =>
    v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();

double _sRgb(double v) {
  v = v.clamp(0.0, 1.0);
  return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055;
}

/// Daltonizasyon (CVD simülasyonu) isolate fonksiyonu.
/// params: { 'bytes': Uint8List, 'tip': 'protanopi' | 'deuteranopi' }
/// return: Uint8List (JPEG)
Uint8List _daltonizeIsolate(Map<String, dynamic> params) {
  final bytes = params['bytes'] as Uint8List;
  final tip   = params['tip']   as String;

  img.Image? goruntu = img.decodeImage(bytes);
  if (goruntu == null) return bytes;

  // Performans için yeniden boyutlandır (uzun kenar max 900px)
  const maxKenar = 900;
  if (goruntu.width > maxKenar || goruntu.height > maxKenar) {
    goruntu = img.copyResize(
      goruntu,
      width:  goruntu.width >= goruntu.height ? maxKenar : -1,
      height: goruntu.height > goruntu.width  ? maxKenar : -1,
    );
  }

  final simMat = tip == 'protanopi' ? kProtaMatrix : kDeutMatrix;

  final w = goruntu.width;
  final h = goruntu.height;
  final cikti = img.Image(width: w, height: h);

  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final px = goruntu.getPixel(x, y);
      final rl = _lineer(px.r / 255.0);
      final gl = _lineer(px.g / 255.0);
      final bl = _lineer(px.b / 255.0);

      // RGB → LMS → CVD simülasyonu → RGB
      final lms    = _mat3x3(kRgb2Lms, [rl, gl, bl]);
      final lmsSim = _mat3x3(simMat, lms);
      final rgbSim = _mat3x3(kLms2Rgb, lmsSim);

      cikti.setPixelRgb(
        x, y,
        (_sRgb(rgbSim[0]) * 255).round().clamp(0, 255),
        (_sRgb(rgbSim[1]) * 255).round().clamp(0, 255),
        (_sRgb(rgbSim[2]) * 255).round().clamp(0, 255),
      );
    }
  }

  return Uint8List.fromList(img.encodeJpg(cikti, quality: 92));
}

// ═══════════════════════════════════════════════════════════════════════════
// HSV yardımcıları (isolate içinden çağrılır, top-level)
// ═══════════════════════════════════════════════════════════════════════════

/// RGB [0–255] → HSV.  H: [0,360), S: [0,1], V: [0,1]
List<double> _rgbToHsv(int r, int g, int b) {
  final rf = r / 255.0;
  final gf = g / 255.0;
  final bf = b / 255.0;
  final cMax = [rf, gf, bf].reduce(max);
  final cMin = [rf, gf, bf].reduce(min);
  final delta = cMax - cMin;

  double h = 0;
  if (delta > 0) {
    if (cMax == rf) {
      h = 60 * (((gf - bf) / delta) % 6);
    } else if (cMax == gf) {
      h = 60 * (((bf - rf) / delta) + 2);
    } else {
      h = 60 * (((rf - gf) / delta) + 4);
    }
  }
  if (h < 0) h += 360;

  final s = cMax == 0 ? 0.0 : delta / cMax;
  final v = cMax;
  return [h, s, v];
}

/// HSV → RGB [0–255]
List<int> _hsvToRgb(double h, double s, double v) {
  final c = v * s;
  final x = c * (1 - ((h / 60) % 2 - 1).abs());
  final m = v - c;
  double r1, g1, b1;
  if      (h < 60)  { r1 = c; g1 = x; b1 = 0; }
  else if (h < 120) { r1 = x; g1 = c; b1 = 0; }
  else if (h < 180) { r1 = 0; g1 = c; b1 = x; }
  else if (h < 240) { r1 = 0; g1 = x; b1 = c; }
  else if (h < 300) { r1 = x; g1 = 0; b1 = c; }
  else              { r1 = c; g1 = 0; b1 = x; }
  return [
    ((r1 + m) * 255).round().clamp(0, 255),
    ((g1 + m) * 255).round().clamp(0, 255),
    ((b1 + m) * 255).round().clamp(0, 255),
  ];
}

// ═══════════════════════════════════════════════════════════════════════════
// BASKIN RENK ÇIKARMA ISOLATE'İ — Histogram tabanlı (ortalama DEĞİL)
//
// Yalnızca PİKSELLERE güvenir; YOLO etiketini asla kullanmaz.
//   AŞAMA 1 — Merkez Kırpma: kutunun kenar şeridini at (arka planı dışla)
//   AŞAMA 2 — Parlaklık Filtresi: gölge (çok koyu) ve flaş (çok parlak) at
//   AŞAMA 3 — Doygunluk Filtresi: gri/renksiz pikselleri at
//   AŞAMA 4 — Kantitasyonlu HSV histogramı: en kalabalık kova = dominant renk
// Bu, "çamurlu gri/kahverengi" sorununu ortalama almayarak çözer.
// ═══════════════════════════════════════════════════════════════════════════

/// params: { 'bytes': Uint8List (JPEG), 'l','t','r','b': double (normalize) }
/// return: [dominantR, dominantG, dominantB] as List<int>
List<int> _renkCikarIsolate(Map<String, dynamic> params) {
  final bytes = params['bytes'] as Uint8List;
  final l = params['l'] as double;
  final t = params['t'] as double;
  final r = params['r'] as double;
  final b = params['b'] as double;

  img.Image? goruntu = img.decodeImage(bytes);
  if (goruntu == null) return [128, 128, 128];

  // Hız için küçült (renk dağılımı korunur)
  if (goruntu.width > 320) {
    goruntu = img.copyResize(goruntu, width: 320);
  }
  final w = goruntu.width;
  final h = goruntu.height;

  // ── AŞAMA 1: Merkez Kırpma (iç %55 → her kenardan %22.5 at) ──────────────
  const kirpmaOran = 0.225;
  final kutGen = r - l;
  final kutYuk = b - t;
  final x1 = ((l + kutGen * kirpmaOran) * w).round().clamp(0, w - 1);
  final y1 = ((t + kutYuk * kirpmaOran) * h).round().clamp(0, h - 1);
  final x2 = ((r - kutGen * kirpmaOran) * w).round().clamp(x1 + 1, w);
  final y2 = ((b - kutYuk * kirpmaOran) * h).round().clamp(y1 + 1, h);

  // ── KANTİTASYONLU HSV HİSTOGRAMI ─────────────────────────────────────────
  // Kova anahtarı = (H kovası, S kovası, V kovası) tek int'e paketlenmiş.
  // Benzer tonlar aynı/komşu kovaya düşerek birbirini güçlendirir.
  const hKova = 18; // 360° / 18 = 20° adım
  const sKova = 4;  // doygunluk 4 dilim
  const vKova = 4;  // parlaklık 4 dilim

  // Her kova: [toplamH, toplamS, toplamV, adet]
  final histogram = <int, List<double>>{};
  int gecenPiksel = 0;

  for (int py = y1; py < y2; py++) {
    for (int px = x1; px < x2; px++) {
      final piksel = goruntu!.getPixel(px, py);
      final pr = piksel.r.toInt();
      final pg = piksel.g.toInt();
      final pb = piksel.b.toInt();

      final hsv = _rgbToHsv(pr, pg, pb);
      final hue = hsv[0];
      final sat = hsv[1];
      final val = hsv[2];

      // ── AŞAMA 2: Parlaklık Filtresi ───────────────────────────────────
      if (val < 0.18 || val > 0.92) continue;

      // ── AŞAMA 3: Doygunluk Filtresi ───────────────────────────────────
      if (sat < 0.15) continue;

      // ── AŞAMA 4: Kantitasyon — H/S/V'yi kovalara böl, anahtarı paketle ─
      final hi = (hue / 360 * hKova).floor().clamp(0, hKova - 1);
      final si = (sat * sKova).floor().clamp(0, sKova - 1);
      final vi = (val * vKova).floor().clamp(0, vKova - 1);
      final anahtar = (hi * sKova + si) * vKova + vi;

      final kova = histogram.putIfAbsent(anahtar, () => [0, 0, 0, 0]);
      kova[0] += hue;
      kova[1] += sat;
      kova[2] += val;
      kova[3] += 1;
      gecenPiksel++;
    }
  }

  // ── YEDEK: yeterli renkli piksel yoksa (gri/beyaz/siyah nesne) ───────────
  // Doygunluğu gevşet, sadece parlaklık filtresiyle ortalama al.
  if (gecenPiksel < 12) {
    int sR = 0, sG = 0, sB = 0, adet = 0;
    for (int py = y1; py < y2; py++) {
      for (int px = x1; px < x2; px++) {
        final p = goruntu!.getPixel(px, py);
        final pr = p.r.toInt(), pg = p.g.toInt(), pb = p.b.toInt();
        final v = _rgbToHsv(pr, pg, pb)[2];
        if (v < 0.12 || v > 0.96) continue;
        sR += pr; sG += pg; sB += pb; adet++;
      }
    }
    if (adet == 0) return [200, 200, 200];
    return [sR ~/ adet, sG ~/ adet, sB ~/ adet];
  }

  // ── En kalabalık kovayı bul (dominant renk) ──────────────────────────────
  List<double>? enKalabalik;
  double enFazla = 0;
  histogram.forEach((_, kova) {
    if (kova[3] > enFazla) {
      enFazla = kova[3];
      enKalabalik = kova;
    }
  });

  final k = enKalabalik!;
  final adet = k[3];
  final ortH = k[0] / adet;
  final ortS = (k[1] / adet).clamp(0.0, 1.0);
  final ortV = (k[2] / adet).clamp(0.0, 1.0);

  return _hsvToRgb(ortH, ortS, ortV);
}

// ═══════════════════════════════════════════════════════════════════════════
// BÖLÜM 6 — RENK MOTORU (CIE Lab ΔE — algısal olarak doğru)
// ═══════════════════════════════════════════════════════════════════════════

double _labF(double t) {
  const d = 6.0 / 29.0;
  return t > d * d * d ? pow(t, 1 / 3).toDouble() : t / (3 * d * d) + 4 / 29;
}

/// RGB [0–255] → CIE L*a*b* (D65)
List<double> _rgbToLab(int r, int g, int b) {
  double lin(int c) {
    final v = c / 255.0;
    return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();
  }
  final rl = lin(r), gl = lin(g), bl = lin(b);

  final x = rl * 0.4124564 + gl * 0.3575761 + bl * 0.1804375;
  final y = rl * 0.2126729 + gl * 0.7151522 + bl * 0.0721750;
  final z = rl * 0.0193339 + gl * 0.1191920 + bl * 0.9503041;

  final fx = _labF(x / 0.95047);
  final fy = _labF(y / 1.00000);
  final fz = _labF(z / 1.08883);
  return [116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)];
}

class RenkMotoru {
  RenkMotoru._();

  // Renk haritasını başlangıçta Lab uzayına çevir ve önbelleğe al
  static final Map<String, List<double>> _labOnbellek = {
    for (final e in kTurkceRenkler.entries)
      e.key: _rgbToLab(e.value[0], e.value[1], e.value[2])
  };

  /// Verilen RGB'ye algısal olarak en yakın Türkçe renk adı.
  /// RGB yerine Lab uzayında ΔE: eşit mesafe ≈ eşit algısal fark.
  static String renkBul(int r, int g, int b) {
    final hedef = _rgbToLab(r, g, b);
    String enYakin = 'Bilinmeyen';
    double enKucuk = double.infinity;

    for (final giris in _labOnbellek.entries) {
      final ref = giris.value;
      final dL = hedef[0] - ref[0];
      final da = hedef[1] - ref[1];
      final db = hedef[2] - ref[2];
      final delta = sqrt(dL * dL + da * da + db * db);
      if (delta < enKucuk) {
        enKucuk = delta;
        enYakin = giris.key;
      }
    }
    return enYakin;
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// BÖLÜM 7 — ROBOFLOW SERVİSİ (http POST, Base64)
// ═══════════════════════════════════════════════════════════════════════════

class RoboflowServisi {
  RoboflowServisi._();
  static final _client = http.Client();

  /// JPEG baytları → Roboflow → En güvenli tahmin (veya null).
  /// Döndürür: { 'sinif': String (Türkçe), 'guven': double, 'kutu': ui.Rect }
  static Future<Map<String, dynamic>?> tespit(Uint8List jpegBytes) async {
    try {
      final base64Goruntu = base64Encode(jpegBytes);

      final uri = Uri.parse(
        '$kRoboflowModelUrl'
        '?api_key=$kRoboflowApiKey'
        '&confidence=${(kKabulEsik * 100).round()}'
        '&overlap=50',
      );

      final yanit = await _client.post(
        uri,
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: base64Goruntu,
      ).timeout(const Duration(seconds: 12));

      if (yanit.statusCode != 200) {
        debugPrint('[Roboflow] Hata ${yanit.statusCode}: ${yanit.body}');
        return null;
      }

      final json = jsonDecode(yanit.body) as Map<String, dynamic>;

      final gorselBilgi = json['image'] as Map<String, dynamic>?;
      final imgW = (gorselBilgi?['width']  as num?)?.toDouble() ?? 640;
      final imgH = (gorselBilgi?['height'] as num?)?.toDouble() ?? 480;

      final tahminler = json['predictions'] as List<dynamic>? ?? [];
      if (tahminler.isEmpty) return null;

      // En yüksek güvenli tahmini al (kabul eşiğinin üstündekiler arasından)
      final enIyi = tahminler
          .cast<Map<String, dynamic>>()
          .where((p) => (p['confidence'] as num).toDouble() >= kKabulEsik)
          .fold<Map<String, dynamic>?>(null, (onceki, simdiki) {
        if (onceki == null) return simdiki;
        return (simdiki['confidence'] as num) > (onceki['confidence'] as num)
            ? simdiki : onceki;
      });

      if (enIyi == null) return null;

      final cx = (enIyi['x'] as num).toDouble();
      final cy = (enIyi['y'] as num).toDouble();
      final bw = (enIyi['width']  as num).toDouble();
      final bh = (enIyi['height'] as num).toDouble();

      final sinifAdi = (enIyi['class'] as String).toLowerCase();
      final guven    = (enIyi['confidence'] as num).toDouble();

      // Merkez x/y + boyut → normalize sol-üst/sağ-alt
      final kutu = ui.Rect.fromLTRB(
        ((cx - bw / 2) / imgW).clamp(0.0, 1.0),
        ((cy - bh / 2) / imgH).clamp(0.0, 1.0),
        ((cx + bw / 2) / imgW).clamp(0.0, 1.0),
        ((cy + bh / 2) / imgH).clamp(0.0, 1.0),
      );

      return {
        // Bilinen meyve → Türkçe ad; değilse "Meyve" (İngilizce sızmaz)
        'sinif': kMeyveTurkce[sinifAdi] ?? 'Meyve',
        'guven': guven,
        'kutu' : kutu,
      };
    } catch (e) {
      debugPrint('[Roboflow] İstisna: $e');
      return null;
    }
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// BÖLÜM 8 — UYGULAMA DURUMU (ChangeNotifier)
// ═══════════════════════════════════════════════════════════════════════════

class AppDurumu extends ChangeNotifier {
  Uint8List? _orijinalBytes;
  Uint8List? _gosterimBytes; // daltonize edilmiş veya orijinal
  CvdFiltre  _aktifFiltre = CvdFiltre.yok;
  bool       _isleniyor   = false;
  String?    _hata;
  RenkSonucu? _sonuc;

  Uint8List?  get gosterimBytes => _gosterimBytes;
  Uint8List?  get orijinalBytes => _orijinalBytes;
  CvdFiltre   get aktifFiltre   => _aktifFiltre;
  bool        get isleniyor     => _isleniyor;
  String?     get hata          => _hata;
  RenkSonucu? get sonuc         => _sonuc;
  bool        get gorselVar     => _orijinalBytes != null;

  // ── Görüntü seç (Galeriden) ──────────────────────────────────────────────
  Future<void> gorselSec() async {
    final secici = ImagePicker();
    final dosya  = await secici.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (dosya == null) return;

    _durum(isleniyor: true, hata: null, sonuc: null);

    _orijinalBytes = await dosya.readAsBytes();
    _gosterimBytes = _orijinalBytes;
    _aktifFiltre   = CvdFiltre.yok;

    notifyListeners();

    await _analize(_orijinalBytes!);
  }

  // ── CVD filtresi uygula ──────────────────────────────────────────────────
  Future<void> filtreUygula(CvdFiltre filtre) async {
    if (_orijinalBytes == null) return;
    if (_aktifFiltre == filtre) {
      // Aynı filtreye tekrar basıldıysa kaldır
      _aktifFiltre   = CvdFiltre.yok;
      _gosterimBytes = _orijinalBytes;
      notifyListeners();
      return;
    }

    _durum(isleniyor: true);
    _aktifFiltre = filtre;

    try {
      _gosterimBytes = await compute(_daltonizeIsolate, {
        'bytes': _orijinalBytes!,
        'tip'  : filtre == CvdFiltre.protanopi ? 'protanopi' : 'deuteranopi',
      });
    } catch (e) {
      _durum(hata: 'Filtre uygulanamadı: $e');
      return;
    }

    _durum(isleniyor: false);
  }

  // ────────────────────────────────────────────────────────────────────────
  // Ana analiz akışı
  //
  // ÖNCELİK: Renk her durumda verilir.
  //   • Model güvenle bulduysa (guven ≥ kGuvenEsik) ve kutu makulse →
  //     AI kutusundan renk + meyve adı.
  //   • Model zayıf bulduysa veya bulamadıysa → merkez yedekten renk.
  //     (Modele aşırı güvenmeyiz; hedef olan rengi yine de veririz.)
  // ────────────────────────────────────────────────────────────────────────
  Future<void> _analize(Uint8List bytes) async {
    _durum(isleniyor: true, hata: null);

    final aiSonuc = await RoboflowServisi.tespit(bytes);

    bool aiKullan = false;
    ui.Rect? kutu;

    if (aiSonuc != null) {
      kutu = aiSonuc['kutu'] as ui.Rect;
      final guven   = aiSonuc['guven'] as double;
      final kutAlan = (kutu.right - kutu.left) * (kutu.bottom - kutu.top);

      // Kutuya güven: güven yeterli VE kutu ne çok küçük ne tüm görüntü
      aiKullan = guven >= kGuvenEsik && kutAlan >= 0.02 && kutAlan <= 0.97;
    }

    if (aiKullan && aiSonuc != null && kutu != null) {
      // ── AI BAŞARILI: nesnenin kutusundan renk ───────────────────────────
      final rgb   = await _renkCikar(bytes, kutu);
      final ad    = RenkMotoru.renkBul(rgb[0], rgb[1], rgb[2]);
      final guven = aiSonuc['guven'] as double;

      // Tür adı (meyve) gösterimi kapalı: uzman model sınıf-dışı nesneleri
      // (ör. kırmızı tişört → "Elma") yüksek güvenle yanlış sınıflandırıyor.
      // Renk birincil ve güvenilir çıktıdır; tür adı gizlenir.
      const String? nesneAdiGoster = null;

      _durum(
        isleniyor: false,
        sonuc: RenkSonucu(
          renkAdi     : ad,
          renkDegeri  : Color.fromARGB(255, rgb[0], rgb[1], rgb[2]),
          r: rgb[0], g: rgb[1], b: rgb[2],
          nesneAdi    : nesneAdiGoster,
          nesneGuveni : nesneAdiGoster != null ? guven : null,
          sinirKutusu : kutu,
          mod         : TespitModu.ai,
        ),
      );
    } else {
      // ── AI yok / güven düşük → merkez yedek (renk yine de verilir) ───────
      final rgb = await _renkCikar(bytes, kMerkezKutu);
      final ad  = RenkMotoru.renkBul(rgb[0], rgb[1], rgb[2]);

      _durum(
        isleniyor: false,
        sonuc: RenkSonucu(
          renkAdi    : ad,
          renkDegeri : Color.fromARGB(255, rgb[0], rgb[1], rgb[2]),
          r: rgb[0], g: rgb[1], b: rgb[2],
          sinirKutusu: kMerkezKutu,
          mod        : TespitModu.yedek,
        ),
      );
    }
  }

  // ── Renk çıkar (isolate) ─────────────────────────────────────────────────
  Future<List<int>> _renkCikar(Uint8List bytes, ui.Rect kutu) async {
    return compute(_renkCikarIsolate, {
      'bytes': bytes,
      'l'    : kutu.left,
      't'    : kutu.top,
      'r'    : kutu.right,
      'b'    : kutu.bottom,
    });
  }

  // ── Durum güncelleme yardımcısı ──────────────────────────────────────────
  void _durum({bool? isleniyor, String? hata, RenkSonucu? sonuc}) {
    if (isleniyor != null) _isleniyor = isleniyor;
    if (hata != null)      _hata      = hata;
    if (sonuc != null)     _sonuc     = sonuc;
    notifyListeners();
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// BÖLÜM 9 — TASARIM SİSTEMİ
// ═══════════════════════════════════════════════════════════════════════════

const Color kArkaPlan    = Color(0xFF0D0E14);
const Color kYuzey       = Color(0xFF181923);
const Color kYuzeyYuksek = Color(0xFF232436);
const Color kVurgu       = Color(0xFF7B6FF0);
const Color kVurguParlak = Color(0xFFAFA6FF);
const Color kMetinAna    = Color(0xFFEEEDF8);
const Color kMetinOrta   = Color(0xFF9896B2);
const Color kMetinDusuk  = Color(0xFF5A5874);
const Color kCizgi       = Color(0xFF262738);
const Color kBasari      = Color(0xFF6BDDAA);
const Color kUyari       = Color(0xFFE0A060);

const TextStyle kAltBaslik = TextStyle(
  fontSize: 16, fontWeight: FontWeight.w500,
  color: kMetinOrta, letterSpacing: 0.1,
);
const TextStyle kEtiket = TextStyle(
  fontSize: 12, fontWeight: FontWeight.w600,
  color: kMetinDusuk, letterSpacing: 0.8,
);
const TextStyle kKucuk = TextStyle(
  fontSize: 11, fontWeight: FontWeight.w500,
  color: kMetinDusuk,
);

// ═══════════════════════════════════════════════════════════════════════════
// BÖLÜM 10 — GİRİŞ NOKTASI & UYGULAMA
// ═══════════════════════════════════════════════════════════════════════════

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor:          Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));

  runApp(const RenkYardimcisiApp());
}

class RenkYardimcisiApp extends StatelessWidget {
  const RenkYardimcisiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppDurumu(),
      child: MaterialApp(
        title: 'Renk Körü Yardımcısı',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: kArkaPlan,
          colorScheme: const ColorScheme.dark(
            surface: kYuzey,
            primary: kVurgu,
          ),
          useMaterial3: true,
        ),
        home: const AnaSayfa(),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// BÖLÜM 11 — ANA SAYFA
// ═══════════════════════════════════════════════════════════════════════════

class AnaSayfa extends StatelessWidget {
  const AnaSayfa({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0D0E14), Color(0xFF12101F)],
              ),
            ),
          ),
          Positioned(
            top: -80, right: -80,
            child: Container(
              width: 280, height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: kVurgu.withOpacity(0.06),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                const _UstBar(),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: const [
                        SizedBox(height: 12),
                        _GorselAlani(),
                        SizedBox(height: 16),
                        _AnaRenkKarti(),
                        SizedBox(height: 12),
                        _FiltreSatiri(),
                        SizedBox(height: 12),
                        _DetayKarti(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Positioned(
            bottom: 0, left: 0, right: 0,
            child: _AltGorselButonu(),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// BÖLÜM 12 — WIDGET'LAR
// ═══════════════════════════════════════════════════════════════════════════

class _UstBar extends StatelessWidget {
  const _UstBar();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Row(
        children: [
          Container(
            width: 32, height: 32,
            decoration: BoxDecoration(
              color: kVurgu.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.remove_red_eye_outlined,
                color: kVurguParlak, size: 17),
          ),
          const SizedBox(width: 10),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Renk Körü Yardımcısı', style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w700, color: kMetinAna,
              )),
              Text('Renk tespiti & daltonizasyon', style: kKucuk),
            ],
          ),
        ],
      ),
    );
  }
}

class _GorselAlani extends StatelessWidget {
  const _GorselAlani();

  @override
  Widget build(BuildContext context) {
    final durum = context.watch<AppDurumu>();

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: 300,
        decoration: BoxDecoration(
          color: kYuzeyYuksek,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: kCizgi),
        ),
        child: durum.gosterimBytes == null
            ? const _GorselYerTutucu()
            : Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    durum.gosterimBytes!,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  ),
                  if (durum.sonuc?.sinirKutusu != null)
                    CustomPaint(
                      painter: _SinirKutusuCizici(
                        kutu  : durum.sonuc!.sinirKutusu!,
                        renk  : durum.sonuc!.renkDegeri,
                        etiket: durum.sonuc!.mod == TespitModu.ai
                            ? 'Nesne'
                            : 'Merkez',
                      ),
                    ),
                  if (durum.isleniyor)
                    Container(
                      color: Colors.black45,
                      child: const Center(
                        child: CircularProgressIndicator(
                          color: kVurguParlak, strokeWidth: 2,
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _GorselYerTutucu extends StatelessWidget {
  const _GorselYerTutucu();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 64, height: 64,
          decoration: BoxDecoration(
            color: kVurgu.withOpacity(0.10),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(Icons.add_photo_alternate_outlined,
              color: kVurguParlak, size: 30),
        ),
        const SizedBox(height: 14),
        const Text('Galeriden görsel seçin', style: kAltBaslik),
        const SizedBox(height: 4),
        const Text('Renk analizi otomatik başlar', style: kKucuk),
      ],
    );
  }
}

class _SinirKutusuCizici extends CustomPainter {
  final ui.Rect kutu;
  final Color renk;
  final String etiket;

  const _SinirKutusuCizici({
    required this.kutu,
    required this.renk,
    required this.etiket,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final sol = kutu.left   * size.width;
    final ust = kutu.top    * size.height;
    final sag = kutu.right  * size.width;
    final alt = kutu.bottom * size.height;
    final rect = Rect.fromLTRB(sol, ust, sag, alt);

    final boya = Paint()
      ..color = renk.withOpacity(0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    const koseUzun = 18.0;
    final r = RRect.fromRectAndRadius(rect, const Radius.circular(6));
    canvas.drawRRect(r, boya..color = renk.withOpacity(0.35)..strokeWidth = 1);

    void kose(Offset a, Offset b, Offset c) {
      final yol = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy);
      canvas.drawPath(yol, boya..color = renk..strokeWidth = 2.5);
    }

    kose(Offset(sol, ust + koseUzun), Offset(sol, ust), Offset(sol + koseUzun, ust));
    kose(Offset(sag - koseUzun, ust), Offset(sag, ust), Offset(sag, ust + koseUzun));
    kose(Offset(sol, alt - koseUzun), Offset(sol, alt), Offset(sol + koseUzun, alt));
    kose(Offset(sag - koseUzun, alt), Offset(sag, alt), Offset(sag, alt - koseUzun));

    if (etiket.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: ' $etiket ',
          style: const TextStyle(
            color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final bgRect =
          Rect.fromLTWH(sol, ust - tp.height - 4, tp.width + 4, tp.height + 4);
      canvas.drawRRect(
        RRect.fromRectAndRadius(bgRect, const Radius.circular(5)),
        Paint()..color = renk.withOpacity(0.85),
      );
      tp.paint(canvas, Offset(sol + 2, ust - tp.height - 2));
    }
  }

  @override
  bool shouldRepaint(_SinirKutusuCizici old) =>
      old.kutu != kutu || old.renk != renk || old.etiket != etiket;
}

// ── Ana Renk Kartı — EN BÜYÜK UI UNSURU ─────────────────────────────────────

class _AnaRenkKarti extends StatelessWidget {
  const _AnaRenkKarti();

  @override
  Widget build(BuildContext context) {
    final durum = context.watch<AppDurumu>();
    final sonuc = durum.sonuc;
    final bosMu = durum.gosterimBytes == null || sonuc == null;

    final karti = sonuc?.renkDegeri ?? kVurgu.withOpacity(0.3);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: bosMu ? kYuzey : karti.withOpacity(0.15),
        border: Border.all(
          color: bosMu ? kCizgi : karti.withOpacity(0.45),
          width: 1.5,
        ),
        boxShadow: sonuc != null
            ? [BoxShadow(
                color: karti.withOpacity(0.25),
                blurRadius: 32,
                offset: const Offset(0, 8))]
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Mod etiketi
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: sonuc?.mod == TespitModu.ai
                        ? kBasari.withOpacity(0.15)
                        : kUyari.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6, height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color:
                              sonuc?.mod == TespitModu.ai ? kBasari : kUyari,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        sonuc?.mod == TespitModu.ai
                            ? 'AI Tespiti'
                            : 'Merkez Odaklı',
                        style: kKucuk.copyWith(
                          color:
                              sonuc?.mod == TespitModu.ai ? kBasari : kUyari,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (sonuc != null)
                  Container(
                    width: 32, height: 32,
                    decoration: BoxDecoration(
                      color: sonuc.renkDegeri,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white24),
                      boxShadow: [
                        BoxShadow(
                            color: sonuc.renkDegeri.withOpacity(0.4),
                            blurRadius: 10),
                      ],
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 16),

            // ── BİRİNCİL: RENK ADI (en büyük metin) ────────────────────────
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                sonuc?.renkAdi ?? '—',
                key: ValueKey(sonuc?.renkAdi),
                style: const TextStyle(
                  fontSize: 64,
                  fontWeight: FontWeight.w200,
                  color: kMetinAna,
                  letterSpacing: -2.5,
                  height: 1.0,
                ),
              ),
            ),

            const SizedBox(height: 8),

            if (sonuc != null)
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Text(
                  sonuc.altMetni,
                  key: ValueKey(sonuc.altMetni),
                  style: kAltBaslik,
                ),
              )
            else
              Text(
                durum.isleniyor
                    ? 'Analiz ediliyor…'
                    : 'Görsel seçmek için aşağıya dokunun',
                style: kAltBaslik,
              ),
          ],
        ),
      ),
    );
  }
}

class _FiltreSatiri extends StatelessWidget {
  const _FiltreSatiri();

  @override
  Widget build(BuildContext context) {
    final durum = context.watch<AppDurumu>();
    final etkin = durum.gorselVar;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text('DALTONİZASYON FİLTRELERİ', style: kEtiket),
        ),
        Row(
          children: [
            Expanded(child: _FiltreButonu(
              filtre: CvdFiltre.protanopi,
              etkin: etkin,
              aktif: durum.aktifFiltre == CvdFiltre.protanopi,
              renk: const Color(0xFFE08B7E),
            )),
            const SizedBox(width: 10),
            Expanded(child: _FiltreButonu(
              filtre: CvdFiltre.deuteranopi,
              etkin: etkin,
              aktif: durum.aktifFiltre == CvdFiltre.deuteranopi,
              renk: const Color(0xFF6FAE84),
            )),
          ],
        ),
      ],
    );
  }
}

class _FiltreButonu extends StatelessWidget {
  final CvdFiltre filtre;
  final bool etkin;
  final bool aktif;
  final Color renk;

  const _FiltreButonu({
    required this.filtre,
    required this.etkin,
    required this.aktif,
    required this.renk,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: aktif ? renk.withOpacity(0.15) : kYuzey,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: aktif ? renk.withOpacity(0.6) : kCizgi,
          width: aktif ? 1.5 : 1.0,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: etkin
              ? () => context.read<AppDurumu>().filtreUygula(filtre)
              : null,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Column(
              children: [
                Container(
                  width: 10, height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: aktif ? renk : kMetinDusuk,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  filtre.ad,
                  style: kEtiket.copyWith(
                    color: aktif ? renk : kMetinDusuk,
                    fontSize: 11,
                  ),
                ),
                if (aktif) ...[
                  const SizedBox(height: 2),
                  Text('Aktif', style: kKucuk.copyWith(color: renk)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DetayKarti extends StatelessWidget {
  const _DetayKarti();

  @override
  Widget build(BuildContext context) {
    final sonuc = context.watch<AppDurumu>().sonuc;
    if (sonuc == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: kYuzey,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kCizgi),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('DETAYLAR', style: kEtiket),
          const SizedBox(height: 14),

          Row(
            children: [
              _RgbKutucuk(kanal: 'R', deger: sonuc.r, renk: const Color(0xFFE08B7E)),
              const SizedBox(width: 8),
              _RgbKutucuk(kanal: 'G', deger: sonuc.g, renk: const Color(0xFF6FAE84)),
              const SizedBox(width: 8),
              _RgbKutucuk(kanal: 'B', deger: sonuc.b, renk: const Color(0xFF6899D0)),
            ],
          ),

          const SizedBox(height: 14),

          _DetaySatiri(
            simge: Icons.tag,
            etiket: 'HEX Kodu',
            deger: sonuc.hexKod,
          ),

          if (sonuc.nesneAdi != null) ...[
            const SizedBox(height: 6),
            _DetaySatiri(
              simge: Icons.category_outlined,
              etiket: 'Tespit Edilen Nesne',
              deger: sonuc.nesneAdi!,
              alt: '${(sonuc.nesneGuveni! * 100).round()}% güven',
            ),
          ],

          const SizedBox(height: 6),
          _DetaySatiri(
            simge: Icons.track_changes_outlined,
            etiket: 'Analiz Modu',
            deger: sonuc.mod == TespitModu.ai
                ? 'AI Sınır Kutusu'
                : 'Merkez %40 Alan',
          ),
        ],
      ),
    );
  }
}

class _RgbKutucuk extends StatelessWidget {
  final String kanal;
  final int deger;
  final Color renk;

  const _RgbKutucuk({
    required this.kanal,
    required this.deger,
    required this.renk,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: renk.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: renk.withOpacity(0.25)),
        ),
        child: Column(
          children: [
            Text(kanal,
                style: kKucuk.copyWith(
                    color: renk, fontWeight: FontWeight.w700)),
            const SizedBox(height: 3),
            Text(
              deger.toString(),
              style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: kMetinAna,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetaySatiri extends StatelessWidget {
  final IconData simge;
  final String etiket;
  final String deger;
  final String? alt;

  const _DetaySatiri({
    required this.simge,
    required this.etiket,
    required this.deger,
    this.alt,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(simge, size: 15, color: kMetinDusuk),
        const SizedBox(width: 8),
        Expanded(
          child: Row(
            children: [
              Text('$etiket: ', style: kKucuk),
              Flexible(
                child: Text(
                  deger,
                  style: kKucuk.copyWith(
                      color: kMetinOrta, fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (alt != null) ...[
                const SizedBox(width: 6),
                Text('($alt)', style: kKucuk),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _AltGorselButonu extends StatelessWidget {
  const _AltGorselButonu();

  @override
  Widget build(BuildContext context) {
    final durum = context.watch<AppDurumu>();

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [kArkaPlan.withOpacity(0), kArkaPlan],
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        20, 20, 20, MediaQuery.of(context).padding.bottom + 20,
      ),
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: ElevatedButton.icon(
          onPressed: durum.isleniyor
              ? null
              : () => context.read<AppDurumu>().gorselSec(),
          icon: durum.isleniyor
              ? const SizedBox(
                  width: 18, height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white,
                  ),
                )
              : const Icon(Icons.add_photo_alternate_outlined, size: 20),
          label: Text(
            durum.isleniyor ? 'Analiz ediliyor…' : 'Galeriden Görsel Seç',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: kVurgu,
            foregroundColor: Colors.white,
            disabledBackgroundColor: kVurgu.withOpacity(0.4),
            disabledForegroundColor: Colors.white54,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ),
    );
  }
}