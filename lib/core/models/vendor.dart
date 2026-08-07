// Represents grocery vendors showcased in the marketplace experience.
class Vendor {
  const Vendor({
    required this.id,
    required this.name,
    required this.description,
    required this.imageUrl,
    required this.latitude,
    required this.longitude,
    required this.rating,
    required this.deliveryTime,
    required this.isOpen,
    required this.address,
    required this.cityId,
    this.tags = const [],
  });

  final String id;
  final String name;
  final String description;
  final String imageUrl;
  final double latitude;
  final double longitude;
  final double rating;
  final String deliveryTime;
  final bool isOpen;
  final String address;
  final String cityId;
  final List<String> tags;
}
