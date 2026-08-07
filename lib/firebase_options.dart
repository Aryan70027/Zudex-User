// Provides Firebase configuration access and demo-mode detection.
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

const FirebaseOptions _web = FirebaseOptions(
  apiKey: 'AIzaSyCA5DpPHhVr6Wjo_gzc-uEZZm8-l1leK9k',
  appId: '1:944139132672:web:3e85422378f961b634dde5',
  messagingSenderId: '944139132672',
  projectId: 'zudex-76d12',
  authDomain: 'zudex-76d12.firebaseapp.com',
  databaseURL: 'https://zudex-76d12-default-rtdb.firebaseio.com',
  storageBucket: 'zudex-76d12.firebasestorage.app',
  measurementId: 'G-98EVK51QVW',
);

const FirebaseOptions _android = FirebaseOptions(
  apiKey: 'AIzaSyBNbD78Xisvypsi7Yzi1eAYQuDs3VTq964',
  appId: '1:944139132672:android:702f7daa9fca7a6534dde5',
  messagingSenderId: '944139132672',
  projectId: 'zudex-76d12',
  databaseURL: 'https://zudex-76d12-default-rtdb.firebaseio.com',
  storageBucket: 'zudex-76d12.firebasestorage.app',
);

const FirebaseOptions _ios = FirebaseOptions(
  apiKey: 'TODO-SET-API-KEY',
  appId: 'TODO-SET-IOS-APP-ID',
  messagingSenderId: '000000000000',
  projectId: 'your-project-id',
  databaseURL: 'https://zudex-76d12-default-rtdb.firebaseio.com',
  storageBucket: 'your-project-bucket',
  iosBundleId: 'com.zudex.app.user',
);

final bool firebaseConfigured =
    _hasValidWebOptions || _hasValidAndroidOptions || _hasValidIosOptions;

bool get _hasValidWebOptions => _isPopulated(_web.apiKey) && _isPopulated(_web.appId);

bool get _hasValidAndroidOptions => _isPopulated(_android.apiKey) && _isPopulated(_android.appId);

bool get _hasValidIosOptions => _isPopulated(_ios.apiKey) && _isPopulated(_ios.appId);

bool _isPopulated(String value) {
  return value.isNotEmpty &&
      value != 'TODO-SET-API-KEY' &&
      value != 'TODO-SET-ANDROID-APP-ID' &&
      value != 'TODO-SET-IOS-APP-ID' &&
      value != '000000000000' &&
      value != 'your-project-id' &&
      value != 'your-project-bucket';
}

/// Loads platform-specific Firebase options or returns null when unsupported.
Future<FirebaseOptions?> loadFirebaseOptions() async {
  if (!firebaseConfigured) {
    return null;
  }
  if (kIsWeb) {
    return _web;
  }
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return _android;
    case TargetPlatform.iOS:
      return _ios;
    default:
      return null;
  }
}
