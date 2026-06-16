import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

class AIService {
  // دالة إرسال الصورة لموديل YOLO واستقبال الإحداثيات
  static Future<List<dynamic>> detectObjects(XFile imageFile) async {
    const String apiKey = "XvR2fJW3zfvXYgVNioMY"; // المفتاح الخاص بك
    const String modelEndpoint = "coco-home-objects-4r5n4/1";
    final String url =
        "https://detect.roboflow.com/$modelEndpoint?api_key=$apiKey";

    try {
      List<int> imageBytes = await imageFile.readAsBytes();
      String base64Image = base64Encode(imageBytes);

      final response = await http.post(
        Uri.parse(url),
        headers: {"Content-Type": "application/x-www-form-urlencoded"},
        body: base64Image,
      );

      if (response.statusCode == 200) {
        final jsonResponse = jsonDecode(response.body);
        return jsonResponse['predictions'] ?? [];
      } else {
        // رسالة الخطأ باللغة التركية
        print("Modelle bağlantı hatası (Hata Kodu): ${response.statusCode}");
        return [];
      }
    } catch (e) {
      // رسالة الاستثناء باللغة التركية
      print("Bir istisna oluştu: $e");
      return [];
    }
  }

  // دالة تحويل نتائج الموديل من الإنجليزية إلى التركية
  static String translateToTurkish(String englishWord) {
    // يمكنك إضافة المزيد من الكلمات إلى هذا القاموس حسب الحاجة
    Map<String, String> dictionary = {
      "apple": "Elma",
      "traffic light": "Trafik Lambası",
      "car": "Araba",
      "person": "Kişi",
      "banana": "Muz",
      "orange": "Portakal",
      "stop sign": "Dur Tabelası",
      "chair": "Sandalye"
    };

    // تحويل الكلمة لحروف صغيرة للبحث، وإذا لم يجدها يعرض الكلمة الأصلية
    String lowerCaseWord = englishWord.toLowerCase();
    return dictionary[lowerCaseWord] ?? englishWord;
  }
}
