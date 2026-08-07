import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class TerritoryService {
    Future<List<dynamic>> fetchAvailableCities() async {
      final url = Uri.parse('https://asia-south1-zudex-76d12.cloudfunctions.net/api/public/cities');
      final response = await http.get(url);
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception('Failed to fetch cities');
      }
    }
  Future<Map<String, dynamic>> validateTerritory({required double lat, required double lng, String? cityId}) async {
    final url = Uri.parse('https://asia-south1-zudex-76d12.cloudfunctions.net/api/public/territories/validate');
    final response = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        if (cityId != null) 'cityId': cityId,
        'lat': lat,
        'lng': lng,
      }),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Territory validation failed');
    }
  }
}
