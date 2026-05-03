import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/replio_api.dart';
import '../../../core/app_providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/replio_theme.dart';
import '../../../core/widgets/replio_credit_compact.dart';
import '../../../core/widgets/replio_shimmer.dart';

Future<void> showPublicProfileSheet(
  BuildContext context,
  WidgetRef ref, {
  required String userId,
}) async {
  final api = ref.read(replioApiProvider);
  final viewerRole = ref.read(authNotifierProvider).valueOrNull?.user.role;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _PublicProfileBody(
      api: api,
      userId: userId,
      viewerRole: viewerRole,
    ),
  );
}

class _PublicProfileBody extends ConsumerStatefulWidget {
  const _PublicProfileBody({
    required this.api,
    required this.userId,
    this.viewerRole,
  });

  final ReplioApi api;
  final String userId;
  final String? viewerRole;

  @override
  ConsumerState<_PublicProfileBody> createState() => _PublicProfileBodyState();
}

class _PublicProfileBodyState extends ConsumerState<_PublicProfileBody> {
  PublicProfile? _p;
  String? _err;
  bool _loading = true;
  CreditProfile? _retailerCredit;
  String? _retailerCreditHint;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
      _retailerCredit = null;
      _retailerCreditHint = null;
    });
    try {
      final p = await widget.api.getPublicProfile(widget.userId);
      if (mounted) setState(() => _p = p);

      if (widget.viewerRole == 'DISTRIBUTOR' &&
          p.role == 'RETAILER' &&
          mounted) {
        try {
          final c = await widget.api.getCreditForRetailer(widget.userId);
          if (mounted) setState(() => _retailerCredit = c);
        } catch (e) {
          if (mounted) {
            setState(() {
              _retailerCreditHint = e is ReplioApiException
                  ? e.message
                  : 'Replio Score unavailable until you share order history.';
            });
          }
        }
      }
    } catch (e) {
      if (mounted) setState(() => _err = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + pad.bottom),
      child: _loading
          ? const SizedBox(
              height: 200,
              child: Center(child: ReplioShimmerLoading(compact: true)),
            )
          : _err != null
              ? Text(_err!, style: TextStyle(color: Theme.of(context).colorScheme.error))
              : _p == null
                  ? const SizedBox.shrink()
                  : _ProfileContent(
                      p: _p!,
                      viewerRole: widget.viewerRole,
                      retailerCredit: _retailerCredit,
                      retailerCreditHint: _retailerCreditHint,
                    ),
    );
  }
}

class _ProfileContent extends StatelessWidget {
  const _ProfileContent({
    required this.p,
    this.viewerRole,
    this.retailerCredit,
    this.retailerCreditHint,
  });

  final PublicProfile p;
  final String? viewerRole;
  final CreditProfile? retailerCredit;
  final String? retailerCreditHint;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final img = AppConfig.resolveMediaUrl(p.profileImageUrl);
    final rs = p.ratingSummary;
    final ratingLine = rs.ratingCount > 0
        ? '${rs.averageRating?.toStringAsFixed(1) ?? '—'}★ · ${rs.ratingCount} ratings'
        : 'No ratings yet';

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: img != null
                    ? CachedNetworkImage(
                        imageUrl: img,
                        width: 88,
                        height: 88,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => _placeholder(),
                      )
                    : _placeholder(),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.displayName?.trim().isNotEmpty == true
                          ? p.displayName!
                          : (p.distributorProfile?.businessName ??
                              p.retailerProfile?.businessName ??
                              'Business'),
                      style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      p.role == 'DISTRIBUTOR' ? 'Distributor' : 'Retailer',
                      style: t.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.star_rounded, size: 20, color: ReplioColors.orange),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            ratingLine,
                            style: t.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (p.profileBio != null && p.profileBio!.trim().isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('About', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(p.profileBio!, style: t.bodyMedium?.copyWith(height: 1.45)),
          ],
          const SizedBox(height: 16),
          if (viewerRole == 'DISTRIBUTOR' && p.role == 'RETAILER') ...[
            Text('Replio Score', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (retailerCredit != null)
              ReplioCreditCompactCard(profile: retailerCredit!)
            else if (retailerCreditHint != null)
              Text(
                retailerCreditHint!,
                style: t.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            const SizedBox(height: 16),
          ],
          Text('Details', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (p.distributorProfile != null)
            ..._distRows(
              context,
              p.distributorProfile!,
              showLogistics: viewerRole == 'RETAILER' && p.role == 'DISTRIBUTOR',
            ),
          if (p.retailerProfile != null) ..._retRows(context, p.retailerProfile!),
        ],
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      width: 88,
      height: 88,
      color: ReplioColors.outlineSoft.withValues(alpha: 0.5),
      child: const Icon(Icons.storefront_rounded, size: 40),
    );
  }

  List<Widget> _distRows(
    BuildContext context,
    DistributorProfile d, {
    bool showLogistics = false,
  }) {
    final logistics = <String?>[
      if (showLogistics && d.serviceRadiusKm != null && d.serviceRadiusKm! > 0)
        'Service radius: ${d.serviceRadiusKm!.toStringAsFixed(0)} km from hub',
      if (showLogistics &&
          d.serviceAreaGeojson != null &&
          d.serviceAreaGeojson!.isNotEmpty)
        'Delivery area: custom zone (polygon)',
    ];
    final lines = <String?>[
      ...logistics,
      d.city.isNotEmpty ? '${d.city}${d.state != null && d.state!.isNotEmpty ? ', ${d.state}' : ''}' : null,
      d.addressLine,
      d.gstin != null && d.gstin!.isNotEmpty ? 'GSTIN ${d.gstin}' : null,
      d.pincode != null && d.pincode!.isNotEmpty ? 'PIN ${d.pincode}' : null,
    ].whereType<String>().where((s) => s.trim().isNotEmpty).toList();

    return [
      for (final line in lines)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            line,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.35),
          ),
        ),
    ];
  }

  List<Widget> _retRows(BuildContext context, RetailerProfile r) {
    final lines = <String?>[
      r.city != null && r.city!.isNotEmpty
          ? '${r.city}${r.state != null && r.state!.isNotEmpty ? ', ${r.state}' : ''}'
          : null,
      r.addressLine,
      r.gstin != null && r.gstin!.isNotEmpty ? 'GSTIN ${r.gstin}' : null,
      r.pincode != null && r.pincode!.isNotEmpty ? 'PIN ${r.pincode}' : null,
    ].whereType<String>().where((s) => s.trim().isNotEmpty).toList();

    return [
      for (final line in lines)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            line,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.35),
          ),
        ),
    ];
  }
}
