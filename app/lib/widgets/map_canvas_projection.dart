/// Named PostGIS radius preset shared between `Trang chủ` and `Bản đồ`.
class PostgisRadiusOption {
  const PostgisRadiusOption({
    required this.radiusKm,
    required this.label,
    required this.keySuffix,
  });

  final double? radiusKm;
  final String label;
  final String keySuffix;
}

const List<PostgisRadiusOption> kPostgisRadiusOptions = [
  PostgisRadiusOption(radiusKm: null, label: 'Toàn bộ', keySuffix: 'all'),
  PostgisRadiusOption(radiusKm: 3.0, label: '3 km', keySuffix: '3'),
  PostgisRadiusOption(radiusKm: 5.0, label: '5 km', keySuffix: '5'),
  PostgisRadiusOption(radiusKm: 10.0, label: '10 km', keySuffix: '10'),
  PostgisRadiusOption(radiusKm: 20.0, label: '20 km', keySuffix: '20'),
];
