import 'product_model.dart';

enum SuggestionUrgency { low, medium, high }

class RunOutSuggestion {
  RunOutSuggestion({
    required this.product,
    required this.reason,
    required this.urgency,
  });

  factory RunOutSuggestion.fromJson(Map<String, dynamic> json) {
    final u = json['urgency'] as String? ?? 'low';
    return RunOutSuggestion(
      product: Product.fromJson(json['product'] as Map<String, dynamic>),
      reason: json['reason'] as String? ?? '',
      urgency: switch (u) {
        'high' => SuggestionUrgency.high,
        'medium' => SuggestionUrgency.medium,
        _ => SuggestionUrgency.low,
      },
    );
  }

  final Product product;
  final String reason;
  final SuggestionUrgency urgency;
}
