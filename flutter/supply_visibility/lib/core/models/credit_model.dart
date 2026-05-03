class CreditComponents {
  CreditComponents({
    required this.paymentTimeliness,
    required this.orderConsistency,
    required this.orderGrowth,
    required this.distributorTrust,
    required this.engagement,
  });

  factory CreditComponents.fromJson(Map<String, dynamic> json) {
    return CreditComponents(
      paymentTimeliness: _d(json['paymentTimeliness']) ?? 0,
      orderConsistency: _d(json['orderConsistency']) ?? 0,
      orderGrowth: _d(json['orderGrowth']) ?? 0,
      distributorTrust: _d(json['distributorTrust']) ?? 0,
      engagement: _d(json['engagement']) ?? 0,
    );
  }

  final double paymentTimeliness;
  final double orderConsistency;
  final double orderGrowth;
  final double distributorTrust;
  final double engagement;
}

double? _d(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

enum CreditBand {
  green,
  yellow,
  red,
}

CreditBand creditBandFromApi(String s) {
  switch (s) {
    case 'GREEN':
      return CreditBand.green;
    case 'YELLOW':
      return CreditBand.yellow;
    case 'RED':
      return CreditBand.red;
    default:
      return CreditBand.yellow;
  }
}

class CreditProfile {
  CreditProfile({
    required this.score,
    required this.band,
    required this.creditLimitInr,
    required this.utilizationInr,
    this.monthlyOrderValueInr,
    required this.components,
    required this.suggestions,
    required this.modelVersion,
  });

  factory CreditProfile.fromJson(Map<String, dynamic> json) {
    return CreditProfile(
      score: (json['score'] as num?)?.toInt() ?? 600,
      band: creditBandFromApi(json['band'] as String? ?? 'YELLOW'),
      creditLimitInr: (json['creditLimitInr'] as num?)?.toInt() ?? 0,
      utilizationInr: (json['utilizationInr'] as num?)?.toInt() ?? 0,
      monthlyOrderValueInr: (json['monthlyOrderValueInr'] as num?)?.toInt(),
      components: CreditComponents.fromJson(
        json['components'] as Map<String, dynamic>? ?? {},
      ),
      suggestions: (json['suggestions'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      modelVersion: json['modelVersion'] as String? ?? '',
    );
  }

  final int score;
  final CreditBand band;
  final int creditLimitInr;
  final int utilizationInr;
  final int? monthlyOrderValueInr;
  final CreditComponents components;
  final List<String> suggestions;
  final String modelVersion;
}
