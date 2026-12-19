class ProductReview {
  const ProductReview({
    required this.rating,
    required this.comment,
    required this.createdAt,
    required this.username,
    required this.isMine,
  });

  final int rating;
  final String comment;
  final DateTime createdAt;
  final String username;
  final bool isMine;

  factory ProductReview.fromMap(Map<String, dynamic> map) => ProductReview(
        rating: (map['rating'] as num).toInt(),
        comment: map['comment'] as String? ?? '',
        createdAt: DateTime.parse(map['created_at'] as String),
        username: map['username'] as String? ?? 'Customer',
        isMine: map['is_mine'] as bool? ?? false,
      );
}
