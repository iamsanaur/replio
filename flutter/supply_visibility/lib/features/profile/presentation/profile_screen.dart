import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/app_providers.dart';
import '../../../core/api/replio_api.dart';
import '../../../core/config/app_config.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/replio_theme.dart';
import '../../../core/widgets/replio_shimmer.dart';
import '../../distributor/presentation/distributor_service_area_page.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _displayName = TextEditingController();
  final _bio = TextEditingController();
  final _businessName = TextEditingController();
  final _gstin = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _pincode = TextEditingController();
  final _serviceRadius = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _photoUrl;
  UserMe? _user;
  RatingSummary? _myRating;

  @override
  void dispose() {
    _displayName.dispose();
    _bio.dispose();
    _businessName.dispose();
    _gstin.dispose();
    _address.dispose();
    _city.dispose();
    _state.dispose();
    _pincode.dispose();
    _serviceRadius.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final api = ref.read(replioApiProvider);
      final me = await api.getMe();
      if (!mounted) return;
      _user = me;
      _displayName.text = me.displayName ?? '';
      _bio.text = me.profileBio ?? '';
      _photoUrl = me.profileImageUrl;
      if (me.isRetailer && me.retailerProfile != null) {
        final r = me.retailerProfile!;
        _businessName.text = r.businessName ?? '';
        _gstin.text = r.gstin ?? '';
        _address.text = r.addressLine ?? '';
        _city.text = r.city ?? '';
        _state.text = r.state ?? '';
        _pincode.text = r.pincode ?? '';
      }
      if (me.isDistributor && me.distributorProfile != null) {
        final d = me.distributorProfile!;
        _businessName.text = d.businessName;
        _gstin.text = d.gstin ?? '';
        _address.text = d.addressLine ?? '';
        _city.text = d.city;
        _state.text = d.state ?? '';
        _pincode.text = d.pincode ?? '';
        _serviceRadius.text = d.serviceRadiusKm != null ? d.serviceRadiusKm!.toString() : '';
      }
      _myRating = me.isDistributor
          ? await api.getDistributorRatingSummary(me.id)
          : await api.getRetailerRatingSummary(me.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load profile: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickAndUploadPhoto() async {
    final picker = ImagePicker();
    final x = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (x == null) return;
    setState(() => _saving = true);
    try {
      final api = ref.read(replioApiProvider);
      final url = await api.uploadProfilePhoto(x.path, filename: x.name);
      await api.patchMe({'profileImageUrl': url});
      await ref.read(authNotifierProvider.notifier).refreshMe();
      if (mounted) {
        setState(() => _photoUrl = url);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Photo updated')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final api = ref.read(replioApiProvider);
      final u = _user;
      if (u == null) return;

      final body = <String, dynamic>{
        'displayName': _displayName.text.trim().isEmpty ? null : _displayName.text.trim(),
        'profileBio': _bio.text.trim().isEmpty ? null : _bio.text.trim(),
        if (u.isRetailer) ...{
          'businessName': _businessName.text.trim().isEmpty ? null : _businessName.text.trim(),
          'gstin': _gstin.text.trim().isEmpty ? null : _gstin.text.trim(),
          'addressLine': _address.text.trim().isEmpty ? null : _address.text.trim(),
          'city': _city.text.trim().isEmpty ? null : _city.text.trim(),
          'state': _state.text.trim().isEmpty ? null : _state.text.trim(),
          'pincode': _pincode.text.trim().isEmpty ? null : _pincode.text.trim(),
        },
        if (u.isDistributor) ...{
          'businessName': _businessName.text.trim().isEmpty ? null : _businessName.text.trim(),
          'gstin': _gstin.text.trim().isEmpty ? null : _gstin.text.trim(),
          'addressLine': _address.text.trim().isEmpty ? null : _address.text.trim(),
          'city': _city.text.trim().isEmpty ? null : _city.text.trim(),
          'state': _state.text.trim().isEmpty ? null : _state.text.trim(),
          'pincode': _pincode.text.trim().isEmpty ? null : _pincode.text.trim(),
          if (_serviceRadius.text.trim().isNotEmpty)
            'serviceRadiusKm': double.tryParse(_serviceRadius.text.trim()),
        },
      };

      await api.patchMe(body);
      await ref.read(authNotifierProvider.notifier).refreshMe();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile saved')),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return widget.embedded
          ? const Center(child: ReplioShimmerLoading())
          : const Scaffold(
              body: Center(child: ReplioShimmerLoading()),
            );
    }

    final u = _user;
    final img = AppConfig.resolveMediaUrl(_photoUrl);

    final content = Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Center(
              child: Column(
                children: [
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: img != null
                            ? CachedNetworkImage(
                                imageUrl: img,
                                width: 112,
                                height: 112,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) => _ph(),
                              )
                            : _ph(),
                      ),
                      Material(
                        color: ReplioColors.navy,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          onTap: _saving ? null : _pickAndUploadPhoto,
                          borderRadius: BorderRadius.circular(20),
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.camera_alt_rounded, color: Colors.white, size: 20),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _saving ? null : _pickAndUploadPhoto,
                    child: const Text('Change photo'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _displayName,
              decoration: const InputDecoration(
                labelText: 'Display name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _bio,
              decoration: const InputDecoration(
                labelText: 'About (visible to others)',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
            const SizedBox(height: 20),
            _buildRatingCard(context),
            const SizedBox(height: 16),
            Text(
              'Business',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _businessName,
              decoration: InputDecoration(
                labelText: u?.isDistributor == true ? 'Business name *' : 'Business name',
                border: const OutlineInputBorder(),
              ),
              validator: (v) {
                if (u?.isDistributor == true && (v == null || v.trim().isEmpty)) {
                  return 'Required';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _gstin,
              decoration: const InputDecoration(
                labelText: 'GSTIN (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _address,
              decoration: const InputDecoration(
                labelText: 'Address',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _city,
                    decoration: const InputDecoration(
                      labelText: 'City',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _state,
                    decoration: const InputDecoration(
                      labelText: 'State',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _pincode,
              decoration: const InputDecoration(
                labelText: 'PIN code',
                border: OutlineInputBorder(),
              ),
            ),
            if (u?.isDistributor == true) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _serviceRadius,
                decoration: const InputDecoration(
                  labelText: 'Service radius (km)',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: _saving
                    ? null
                    : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const DistributorServiceAreaPage(),
                          ),
                        ),
                icon: const Icon(Icons.map_rounded),
                label: const Text('Manage service area'),
              ),
            ],
            if (widget.embedded) ...[
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const ReplioShimmerInline(size: 20, onPrimary: true)
                    : const Text('Save profile'),
              ),
            ],
          ],
        ),
      );

    if (widget.embedded) return content;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Your profile'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const ReplioShimmerInline(size: 22)
                : const Text('Save'),
          ),
        ],
      ),
      body: content,
    );
  }

  Widget _buildRatingCard(BuildContext context) {
    final rs = _myRating;
    final line = rs == null
        ? 'Loading rating...'
        : rs.ratingCount > 0
            ? '${rs.averageRating?.toStringAsFixed(1) ?? '—'} / 5 from ${rs.ratingCount} ratings'
            : 'No ratings yet';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ReplioColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ReplioColors.outlineSoft),
      ),
      child: Row(
        children: [
          const Icon(Icons.star_rounded, color: ReplioColors.orange, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your rating',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  line,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ph() {
    return Container(
      width: 112,
      height: 112,
      color: ReplioColors.outlineSoft.withValues(alpha: 0.4),
      child: const Icon(Icons.person_rounded, size: 48),
    );
  }
}
