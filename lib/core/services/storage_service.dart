// Handles upload behavior and returns storage-style URLs for stored assets.
import 'dart:async';
import 'dart:convert';

class StorageService {
  StorageService();

  Future<String> uploadProfileImage(List<int> bytes) async {
    await Future<void>.delayed(const Duration(milliseconds: 800));
    final encoded = base64Encode(bytes);
    return 'data:image/jpeg;base64,$encoded';
  }
}
