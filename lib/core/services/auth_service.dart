// Handles Firebase phone authentication and user profile bootstrap.
import 'dart:async';
import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/user.dart';

class AuthService {
  AuthService({
    required FirebaseAuth firebaseAuth,
    FirebaseFirestore? firestore,
  })  : _firebaseAuth = firebaseAuth,
        _firestore = firestore {
    _authController = StreamController<AppUser?>.broadcast();
    _firebaseSubscription = firebaseAuth.authStateChanges().listen((user) {
      if (user == null) {
        _authController?.add(null);
        _cachedUser = null;
      } else {
        unawaited(_emitHydratedUser(user));
      }
    });
  }

  final FirebaseAuth _firebaseAuth;
  final FirebaseFirestore? _firestore;
  StreamController<AppUser?>? _authController;
  StreamSubscription<User?>? _firebaseSubscription;
  final Map<String, List<String>> _addressBook = {};
  final Map<String, String?> _photoOverrides = {};
  AppUser? _cachedUser;
  DateTime _lastOtpRequestAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const Duration _otpRequestMinGap = Duration(seconds: 90);

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  AppUser? get currentUser {
    final firebaseUser = _firebaseAuth.currentUser;
    if (firebaseUser == null) {
      return null;
    }
    // Always return cached user if available (it contains Firestore data)
    if (_cachedUser != null && _cachedUser!.id == firebaseUser.uid) {
      return _cachedUser;
    }
    // Fallback to basic mapping (will be replaced by stream hydration)
    return _mapFirebaseUser(firebaseUser);
  }

  Stream<AppUser?> get authStateChanges {
    return _authController?.stream ?? const Stream.empty();
  }

  Future<String> sendOtp(String phoneNumber) async {
    final now = DateTime.now();
    if (now.difference(_lastOtpRequestAt) < _otpRequestMinGap) {
      throw FirebaseAuthException(
        code: 'too-many-requests',
        message: 'Please wait a few seconds before requesting another OTP.',
      );
    }

    final completer = Completer<String>();
    await _firebaseAuth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (credential) async {
        await _firebaseAuth.signInWithCredential(credential);
        _lastOtpRequestAt = DateTime.now();
        completer.complete('auto-sign-in');
      },
      verificationFailed: (exception) {
        if (!completer.isCompleted) {
          final userMessage = _getUserFriendlyAuthError(exception);
          completer.completeError(
            FirebaseAuthException(
              code: exception.code,
              message: userMessage,
            ),
          );
        }
      },
      codeSent: (verificationId, _) {
        if (!completer.isCompleted) {
          _lastOtpRequestAt = DateTime.now();
          completer.complete(verificationId);
        }
      },
      codeAutoRetrievalTimeout: (verificationId) {
        if (!completer.isCompleted) {
          completer.complete(verificationId);
        }
      },
    );
    return completer.future;
  }

  Future<AppUser> verifyOtp(String verificationId, String smsCode) async {
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: smsCode,
      );
      final result = await _firebaseAuth.signInWithCredential(credential);
      final user = result.user;
      if (user == null) {
        throw FirebaseAuthException(
          code: 'user-null',
          message: 'OTP verification failed. Please try again.',
        );
      }
      await _emitHydratedUser(user);
      return _cachedUser ?? _mapFirebaseUser(user);
    } on FirebaseAuthException catch (e) {
      throw FirebaseAuthException(
        code: e.code,
        message: _getUserFriendlyAuthError(e),
      );
    }
  }

  /// Converts Firebase auth exceptions to user-friendly messages
  String _getUserFriendlyAuthError(FirebaseAuthException exception) {
    switch (exception.code) {
      case 'invalid-phone-number':
        return 'Invalid phone number. Please check and try again.';
      case 'invalid-verification-code':
        return 'Invalid OTP code. Please check and try again.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again in a few minutes.';
      case 'user-disabled':
        return 'This account has been disabled. Please contact support.';
      case 'operation-not-allowed':
        return 'Phone authentication is not enabled. Please try again later.';
      case 'network-request-failed':
        return 'Network error. Please check your internet connection and try again.';
      case 'session-expired':
      case 'code-expired':
        return 'OTP has expired. Please request a new one.';
      case 'provider-already-linked':
        return 'This phone number is already linked to another account.';
      case 'credential-already-in-use':
        return 'This phone number is already in use. Please try again.';
      default:
        return 'Verification failed. Please try again.';
    }
  }

  Future<void> signOut() async {
    await _firebaseAuth.signOut();
  }

  Future<AppUser> updateProfile({
    String? displayName,
    List<String>? addresses,
    String? photoUrl,
  }) async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      throw FirebaseAuthException(code: 'no-user', message: 'User not signed in');
    }
    if (displayName != null) {
      await user.updateDisplayName(displayName);
    }
    if (photoUrl != null) {
      final isDataUrl = photoUrl.startsWith('data:image/');
      if (!isDataUrl) {
        await user.updatePhotoURL(photoUrl);
      }
      _photoOverrides[user.uid] = photoUrl;
    }
    if (addresses != null) {
      _addressBook[user.uid] = addresses;
    }

    final persistedAddresses = addresses ?? _addressBook[user.uid] ?? _cachedUser?.addresses ?? const <String>[];
    final persistedPhoto = photoUrl ?? _photoOverrides[user.uid] ?? user.photoURL;
    final persistedName = (displayName ?? user.displayName ?? _cachedUser?.displayName ?? 'Zudex Member').trim();

    await _db.collection('users').doc(user.uid).set({
      'uid': user.uid,
      'displayName': persistedName,
      'photoUrl': persistedPhoto,
      'addresses': persistedAddresses,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await user.reload();
    final refreshedUser = _firebaseAuth.currentUser ?? user;
    final refreshed = _mapFirebaseUser(
      refreshedUser,
      persistedDisplayName: persistedName,
      persistedPhotoUrl: persistedPhoto,
      persistedAddresses: persistedAddresses,
    );
    _authController?.add(refreshed);
    return refreshed;
  }

  void dispose() {
    _authController?.close();
    _firebaseSubscription?.cancel();
  }

  AppUser _mapFirebaseUser(
    User user, {
    String? persistedDisplayName,
    String? persistedPhotoUrl,
    List<String>? persistedAddresses,
  }) {
    final uid = user.uid;
    // Firestore data takes priority over in-memory cache
    final resolvedPhoto = persistedPhotoUrl ?? _photoOverrides[uid] ?? user.photoURL;
    final resolvedAddresses = (persistedAddresses != null && persistedAddresses.isNotEmpty) 
        ? persistedAddresses 
        : (_addressBook[uid] ?? const <String>[]);
    final resolvedDisplayName =
        (persistedDisplayName != null && persistedDisplayName.trim().isNotEmpty) ? persistedDisplayName.trim() : (user.displayName ?? 'Zudex Member');

    // Only cache on update (not on initial hydration)
    // This prevents stale cache from overwriting Firestore data
    if (resolvedPhoto != null && resolvedPhoto.isNotEmpty && !resolvedPhoto.startsWith('https://firebasestorage')) {
      _photoOverrides[uid] = resolvedPhoto;
    }
    _addressBook[uid] = resolvedAddresses;

    final mapped = AppUser(
      id: uid,
      phoneNumber: user.phoneNumber ?? '',
      displayName: resolvedDisplayName,
      email: user.email,
      photoUrl: resolvedPhoto,
      addresses: resolvedAddresses,
    );
    _cachedUser = mapped;
    return mapped;
  }

  Future<void> _emitHydratedUser(User user) async {
    String? persistedDisplayName;
    String? persistedPhotoUrl;
    List<String>? persistedAddresses;

    try {
      // First, try to read existing user data
      final userDoc = await _db.collection('users').doc(user.uid).get();
      final data = userDoc.data();
      
      if (data != null) {
        final docName = (data['displayName'] as String?)?.trim();
        if (docName != null && docName.isNotEmpty) {
          persistedDisplayName = docName;
        }
        final docPhoto = (data['photoUrl'] as String?)?.trim();
        if (docPhoto != null && docPhoto.isNotEmpty) {
          persistedPhotoUrl = docPhoto;
        }
        final rawAddresses = data['addresses'];
        if (rawAddresses != null && rawAddresses is List) {
          persistedAddresses = rawAddresses
              .whereType<String>()
              .map((value) => value.trim())
              .where((value) => value.isNotEmpty)
              .toList();
          print('✅ Loaded from Firestore: name=$persistedDisplayName, photo=${persistedPhotoUrl?.substring(0, 50)}, addresses=$persistedAddresses');
        }
      }
      
      // Only bootstrap if user doc doesn't exist
      if (!userDoc.exists) {
        await _bootstrapCustomerProfile(user);
      }
    } catch (e) {
      // Ignore read failures and continue with auth user fields.
    }

    final mapped = _mapFirebaseUser(
      user,
      persistedDisplayName: persistedDisplayName,
      persistedPhotoUrl: persistedPhotoUrl,
      persistedAddresses: persistedAddresses,
    );
    print('📤 Emitting to stream: name=${mapped.displayName}, photo=${mapped.photoUrl?.substring(0, min(50, mapped.photoUrl?.length ?? 0))}, addresses=${mapped.addresses}');
    _authController?.add(mapped);
  }

  Future<void> _bootstrapCustomerProfile(User user) async {
    final firestore = _db;
    final uid = user.uid;

    await firestore.collection('profiles').doc(uid).set({
      'phone': user.phoneNumber,
      'roles': {
        'customer': true,
      },
      'defaultRole': 'customer',
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await firestore.collection('users').doc(uid).set({
      'uid': uid,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
