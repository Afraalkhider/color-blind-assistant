import 'dart:typed_data';
import 'dart:math';
import 'package:image/image.dart' as img;

class ColorHelper {
  // دالة استخراج اللون الغالب (لو الأبعاد صفر، هتاخد منتصف الصورة)
  static String getDominantColor(
      List<int> imageBytes, double x, double y, double w, double h) {
    Uint8List uint8Bytes = Uint8List.fromList(imageBytes);
    img.Image? decodedImage = img.decodeImage(uint8Bytes);

    if (decodedImage == null) return "Bilinmeyen Renk";

    // الخطة ب: التركيز على بؤرة صغيرة جداً في منتصف الصورة (10% فقط)
    if (w == 0 || h == 0) {
      w = decodedImage.width * 0.1;
      h = decodedImage.height * 0.1;
      x = decodedImage.width / 2;
      y = decodedImage.height / 2;
    }

    int startX = (x - (w / 2)).toInt().clamp(0, decodedImage.width - 1);
    int startY = (y - (h / 2)).toInt().clamp(0, decodedImage.height - 1);
    int cropW = w.toInt().clamp(1, decodedImage.width - startX);
    int cropH = h.toInt().clamp(1, decodedImage.height - startY);

    int r = 0, g = 0, b = 0, count = 0;

    // المرور على البيكسلات لجمع الألوان
    for (int i = startX; i < startX + cropW; i += 2) {
      for (int j = startY; j < startY + cropH; j += 2) {
        img.Pixel pixel = decodedImage.getPixelSafe(i, j);
        r += pixel.r.toInt();
        g += pixel.g.toInt();
        b += pixel.b.toInt();
        count++;
      }
    }

    if (count == 0) return "Bilinmeyen Renk";

    // استخراج متوسط الـ RGB للمنطقة الغالبة
    r = r ~/ count;
    g = g ~/ count;
    b = b ~/ count;

    return _getAccurateTurkishColor(r, g, b);
  }

  // خوارزمية دقيقة لمعرفة أقرب لون باللغة التركية
  static String _getAccurateTurkishColor(int r, int g, int b) {
    // قاموس الألوان مع درجات الـ RGB القياسية الخاصة بها
    Map<String, List<int>> colors = {
      "Kırmızı": [255, 0, 0], // أحمر
      "Yeşil": [0, 255, 0], // أخضر
      "Mavi": [0, 0, 255], // أزرق
      "Sarı": [255, 255, 0], // أصفر
      "Turuncu": [255, 165, 0], // برتقالي
      "Mor": [128, 0, 128], // بنفسجي (للعنب وغيره)
      "Siyah": [0, 0, 0], // أسود
      "Beyaz": [255, 255, 255], // أبيض
      "Gri": [128, 128, 128], // رمادي
      "Kahverengi": [165, 42, 42], // بني
      "Pembe": [255, 192, 203], // وردي
    };

    String closestColor = "Karışık Renk";
    double minDistance = double.infinity;

    // حساب أقرب مسافة لونية
    colors.forEach((name, rgb) {
      double distance =
          sqrt(pow(r - rgb[0], 2) + pow(g - rgb[1], 2) + pow(b - rgb[2], 2));
      if (distance < minDistance) {
        minDistance = distance;
        closestColor = name;
      }
    });

    return closestColor;
  }
}
