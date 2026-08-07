// Declares the authenticated user model used across auth and profile flows.
class AppUser {
  const AppUser({
    required this.id,
    required this.phoneNumber,
    required this.displayName,
    this.email,
    this.photoUrl,
    this.addresses = const [],
  });

  final String id;
  final String phoneNumber;
  final String displayName;
  final String? email;
  final String? photoUrl;
  final List<String> addresses;

  AppUser copyWith({
    String? displayName,
    String? photoUrl,
    List<String>? addresses,
  }) {
    return AppUser(
      id: id,
      phoneNumber: phoneNumber,
      displayName: displayName ?? this.displayName,
      email: email,
      photoUrl: photoUrl ?? this.photoUrl,
      addresses: addresses ?? this.addresses,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'phoneNumber': phoneNumber,
        'displayName': displayName,
        'email': email,
        'photoUrl': photoUrl,
        'addresses': addresses,
      };

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as String,
        phoneNumber: json['phoneNumber'] as String,
        displayName: json['displayName'] as String,
        email: json['email'] as String?,
        photoUrl: json['photoUrl'] as String?,
        addresses: List<String>.from(json['addresses'] as List<dynamic>? ?? []),
      );
}
