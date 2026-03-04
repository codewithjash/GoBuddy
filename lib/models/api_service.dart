import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:dio/dio.dart';
import 'itinerary_model.dart';

class GeminiApi {
  final String apiKey;
  final String endpoint = "https://generativelanguage.googleapis.com/v1beta/models/gemini-pro:generateText";


  GeminiApi(this.apiKey);


  Future<String> generateTripOverview(String destination, int days, String costLevel) async {
    String prompt = "Generate an overview for a trip to $destination for $days days with a $costLevel budget.";

    try {
      final response = await http.post(
        Uri.parse("$endpoint?key=$apiKey"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "prompt": {"text": prompt}
        }),
      );

      print("Response Status: ${response.statusCode}");
      print("Response Body: ${response.body}");

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        // Check if response has expected structure
        if (data.containsKey('candidates') && data['candidates'].isNotEmpty) {
          return data['candidates'][0]['output'];
        } else {
          throw Exception("Unexpected API response structure");
        }
      } else {
        throw Exception("API Error: ${response.statusCode} - ${response.body}");
      }
    } catch (error) {
      print("Error generating trip overview: $error");
      return "Trip overview could not be generated. Please try again later.";
    }
  }

  Future<int> calculateApproxRate(int days, String costLevel) async {
    String prompt = "Estimate the approximate cost for a $days-day trip with a $costLevel budget.";

    try {
      final response = await http.post(
        Uri.parse("$endpoint?key=$apiKey"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "prompt": {"text": prompt}
        }),
      );

      print("Response Status: ${response.statusCode}");
      print("Response Body: ${response.body}");

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        // Check if response has the expected structure
        if (data.containsKey('candidates') && data['candidates'].isNotEmpty) {
          return data['candidates'][0]['output'];
        } else {
          throw Exception("Unexpected API response structure: $data");
        }
      } else {
        throw Exception("API Error: ${response.statusCode} - ${response.body}");
      }
    } catch (error) {
      print("Error estimating cost: $error");
      return 1000;
    }
  }

  Future<Itinerary?> generateItinerary(String userPrompt) async {
    final dio = Dio();
    final url =
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash-exp:generateContent?key=AIzaSyC_Fdxg404-NJbwkj5BPECWmuMmPDLKLZQ';

    final data = {
      "contents": [
        {
          "role": "user",
          "parts": [
            {"text": userPrompt}
          ]
        }
      ],
      "generationConfig": {
        "temperature": 1,
        "topK": 40,
        "topP": 0.95,
        "maxOutputTokens": 8192,
        "responseMimeType": "text/plain"
      }
    };

    try {
      final response = await dio.post(
        url,
        data: data,
        options: Options(headers: {'Content-Type': 'application/json'}),
      );

      if (response.statusCode == 200) {
        try {
          final itinerary = Itinerary.fromJson(response.data);
          return itinerary;
        } catch (e) {
          print('Error parsing JSON: $e');
          return null; // or throw an exception
        }
      } else {
        print('Error: ${response.statusCode} - ${response.data}');
        return null; // or throw an exception
      }
    } on DioException catch (e) {
      print('Dio Error: ${e.message}');
      return null; // or throw an exception
    } catch (e) {
      print('General Error: $e');
      return null; // or throw an exception
    }
  }


}

class aiImage{

  final String apiKey;
  final Dio _dio;
  static const String _logKeyImage = '[GeminiImage]';
  static const String _logKeyItinerary = '[GeminiItinerary]';
  static const String _logKeyError = '[GeminiError]';
  static const String _logKeySuccess = '[GeminiSuccess]';
  static const String _logKeyWarning = '[GeminiWarning]';

  aiImage({required this.apiKey})
      : _dio = Dio(
    BaseOptions(
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
      headers: {'Content-Type': 'application/json'},
    ),
  );

  Future<Uint8List?> generateImage(
      String prompt, {
        int maxRetries = 3,
        Duration initialDelay = const Duration(seconds: 1),
      }) async {
    int retryCount = 0;
    Duration delay = initialDelay;

    while (retryCount < maxRetries) {
      try {
        print('$_logKeyImage Generating image - Attempt ${retryCount + 1}');

        final response = await _dio.post(
          'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash-exp-image-generation:generateContent',
          queryParameters: {
            'key': apiKey, // Using apiKey from constructor
          },
          options: Options(
            headers: {'Content-Type': 'application/json'},
          ),
          data: {
            'contents': [
              {
                'parts': [
                  {'text': prompt}
                ]
              }
            ],
            'generationConfig': {
              'responseModalities': ['Text', 'Image'], // Corrected value
              // Removed 'returnMimeTypeInResponse': true,
            }
          },
        );

        print('$_logKeyImage API Response Status Code: ${response.statusCode}');
        print('$_logKeyImage API Response Data: ${response.data}');

        if (response.statusCode == 200 && response.data != null) {
          final List<dynamic> candidates = response.data['candidates'];
          if (candidates.isNotEmpty) {
            final List<dynamic> parts = candidates[0]['content']['parts'];

            for (final part in parts) {
              if (part.containsKey('inlineData') &&
                  part['inlineData'].containsKey('data')) {
                final String base64Image = part['inlineData']['data'];
                print('$_logKeySuccess Base64 Image Data Found (inlineData, length: ${base64Image.length})');
                return base64Decode(base64Image);
              }
            }

            print('$_logKeyWarning No "inlineData" with "data" found in parts.');
          } else {
            print('$_logKeyWarning No valid candidates found.');
          }
        } else {
          print(
            '$_logKeyError Error (attempt ${retryCount + 1}): ${response.statusCode} - ${response.statusMessage}',
          );
        }

        return null;
      } on DioException catch (e) {
        print('$_logKeyError Dio Error: ${e.message}');
        if (e.response?.statusCode == 503) {
          retryCount++;
          await Future.delayed(delay);
          delay *= 2;
        } else {
          rethrow;
        }
      } catch (e) {
        print('$_logKeyError General Error: $e');
        rethrow;
      }
    }

    print('$_logKeyError Max retries reached. Failed to generate image.');
    return null;
  }


}