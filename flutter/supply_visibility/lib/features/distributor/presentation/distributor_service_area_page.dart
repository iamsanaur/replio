import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../core/app_providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/location/location_service.dart';
import '../../../core/widgets/replio_shimmer.dart';

class DistributorServiceAreaPage extends ConsumerStatefulWidget {
  const DistributorServiceAreaPage({super.key});

  @override
  ConsumerState<DistributorServiceAreaPage> createState() =>
      _DistributorServiceAreaPageState();
}

enum _AreaMode { polygon, radius }

class _DistributorServiceAreaPageState
    extends ConsumerState<DistributorServiceAreaPage> {
  GoogleMapController? _mapController;
  final TextEditingController _search = TextEditingController();
  final List<LatLng> _points = [];
  final List<_PlaceSuggestion> _predictions = [];
  Timer? _debounce;

  bool _loading = true;
  bool _searching = false;
  LatLng _center = const LatLng(kDefaultLat, kDefaultLng);
  LatLng? _userPin;
  /// Dropped when user picks a Places result (search target).
  LatLng? _searchPin;

  _AreaMode _mode = _AreaMode.radius;
  /// Hub for radius coverage (saved as profile lat/lng).
  LatLng _hubLatLng = const LatLng(kDefaultLat, kDefaultLng);
  double _radiusKm = 25;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final me = await ref.read(replioApiProvider).getMe();
      final dp = me.distributorProfile;
      if (dp != null) {
        _hubLatLng = LatLng(dp.latitude, dp.longitude);
        _center = _hubLatLng;
        _radiusKm = dp.serviceRadiusKm ?? 25;
        final geo = dp.serviceAreaGeojson;
        var hasPolygon = false;
        if (geo != null && geo['type'] == 'Polygon') {
          final coords = geo['coordinates'] as List<dynamic>?;
          if (coords != null && coords.isNotEmpty) {
            final ring = coords.first as List<dynamic>;
            _points.clear();
            for (final p in ring) {
              final c = p as List<dynamic>;
              _points.add(LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()));
            }
            if (_points.length > 1) {
              final first = _points.first;
              final last = _points.last;
              if (first.latitude == last.latitude && first.longitude == last.longitude) {
                _points.removeLast();
              }
            }
            hasPolygon = _points.length >= 3;
          }
        }
        _mode = hasPolygon ? _AreaMode.polygon : _AreaMode.radius;
      } else {
        final loc = await resolveLocation();
        _center = LatLng(loc.lat, loc.lng);
        _hubLatLng = _center;
      }
      await _refreshUserPin();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _refreshUserPin() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        return;
      }
      final p = await Geolocator.getCurrentPosition();
      if (mounted) setState(() => _userPin = LatLng(p.latitude, p.longitude));
    } catch (_) {}
  }

  Set<Polygon> get _polygons {
    if (_mode != _AreaMode.polygon) return <Polygon>{};
    if (_points.length < 3) return <Polygon>{};
    return <Polygon>{
      Polygon(
        polygonId: const PolygonId('service_area'),
        points: [..._points, _points.first],
        fillColor: Colors.blue.withValues(alpha: 0.22),
        strokeColor: Colors.blue.shade700,
        strokeWidth: 2,
      ),
    };
  }

  Set<Circle> get _circles {
    if (_mode != _AreaMode.radius) return <Circle>{};
    return <Circle>{
      Circle(
        circleId: const CircleId('service_radius'),
        center: _hubLatLng,
        radius: _radiusKm * 1000,
        fillColor: Colors.deepPurple.withValues(alpha: 0.18),
        strokeColor: Colors.deepPurple.shade700,
        strokeWidth: 2,
      ),
    };
  }

  Map<String, dynamic>? _toGeoJson() {
    if (_points.length < 3) return null;
    final ring = _points.map((p) => [p.longitude, p.latitude]).toList();
    ring.add([_points.first.longitude, _points.first.latitude]);
    return {
      'type': 'Polygon',
      'coordinates': [ring],
    };
  }

  Future<void> _save() async {
    if (_mode == _AreaMode.polygon) {
      final geo = _toGeoJson();
      if (geo == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add at least 3 taps on the map')),
        );
        return;
      }
      try {
        await ref.read(replioApiProvider).patchMe({'serviceAreaGeojson': geo});
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Polygon service area saved')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
        }
      }
      return;
    }

    try {
      await ref.read(replioApiProvider).patchMe({
        'serviceAreaGeojson': null,
        'serviceRadiusKm': _radiusKm,
        'latitude': _hubLatLng.latitude,
        'longitude': _hubLatLng.longitude,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Radius service area saved')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _clearPolygon() async {
    try {
      await ref.read(replioApiProvider).patchMe({'serviceAreaGeojson': null});
      setState(() {
        _points.clear();
        _mode = _AreaMode.radius;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Polygon removed — use radius below or save again')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  void _useSearchPinAsHub() {
    final p = _searchPin;
    if (p == null) return;
    setState(() => _hubLatLng = p);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Hub moved to pin — adjust radius and save')),
    );
  }

  Future<void> _goToMyLocation() async {
    final loc = await resolveLocation();
    final ll = LatLng(loc.lat, loc.lng);
    setState(() => _userPin = ll);
    await _mapController?.animateCamera(CameraUpdate.newLatLngZoom(ll, 14));
  }

  Future<void> _runPlacesSearch(String query) async {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final q = query.trim();
      if (q.length < 2) {
        if (mounted) setState(() => _predictions.clear());
        return;
      }
      final key = await AppConfig.resolveGoogleMapsApiKey();
      if (key.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Missing Google Maps API key. Set GOOGLE_MAPS_API_KEY in '
                'android/local.properties and ios/Flutter/*.xcconfig (or use '
                '--dart-define=GOOGLE_MAPS_API_KEY=...).',
              ),
            ),
          );
        }
        return;
      }
      setState(() => _searching = true);
      try {
        final dio = Dio();
        final res = await dio.get<Map<String, dynamic>>(
          'https://maps.googleapis.com/maps/api/place/autocomplete/json',
          queryParameters: {
            'input': q,
            'components': 'country:in',
            'key': key,
          },
        );
        final predictions = (res.data?['predictions'] as List<dynamic>? ?? [])
            .map((e) => _PlaceSuggestion.fromJson(e as Map<String, dynamic>))
            .toList();
        if (mounted) {
          setState(() {
            _predictions
              ..clear()
              ..addAll(predictions);
          });
        }
      } catch (_) {
        if (mounted) setState(() => _predictions.clear());
      } finally {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  Future<void> _selectPrediction(_PlaceSuggestion s) async {
    final key = await AppConfig.resolveGoogleMapsApiKey();
    if (s.placeId.isEmpty || key.isEmpty) return;
    try {
      final dio = Dio();
      final res = await dio.get<Map<String, dynamic>>(
        'https://maps.googleapis.com/maps/api/place/details/json',
        queryParameters: {
          'place_id': s.placeId,
          'fields': 'geometry,name',
          'key': key,
        },
      );
      final loc = (res.data?['result'] as Map<String, dynamic>?)?['geometry'];
      final l = (loc as Map<String, dynamic>?)?['location'] as Map<String, dynamic>?;
      final lat = (l?['lat'] as num?)?.toDouble();
      final lng = (l?['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) return;
      final ll = LatLng(lat, lng);
      setState(() {
        _center = ll;
        _searchPin = ll;
        _search.text = s.mainText;
        _predictions.clear();
      });
      await _mapController?.animateCamera(CameraUpdate.newLatLngZoom(ll, 15));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: ReplioShimmerLoading()),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Service area')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<_AreaMode>(
                  segments: const [
                    ButtonSegment(
                      value: _AreaMode.radius,
                      label: Text('Radius'),
                      icon: Icon(Icons.radio_button_checked_outlined),
                    ),
                    ButtonSegment(
                      value: _AreaMode.polygon,
                      label: Text('Polygon'),
                      icon: Icon(Icons.pentagon_outlined),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) {
                    if (s.isEmpty) return;
                    setState(() => _mode = s.first);
                  },
                ),
                const SizedBox(height: 10),
                Text(
                  _mode == _AreaMode.polygon
                      ? 'Tap the map to add boundary points (min 3). '
                          'Or search a place — a pin drops so you can orient the zone.'
                      : 'Circle shows who you can serve from your hub. '
                          'Search a place to drop a pin, optionally “Use pin as hub”, '
                          'or tap the map to move the hub. Adjust radius (km) and save.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                if (_mode == _AreaMode.radius) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        '${_radiusKm.toStringAsFixed(0)} km',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      Expanded(
                        child: Slider(
                          value: _radiusKm.clamp(1, 150),
                          min: 1,
                          max: 150,
                          divisions: 149,
                          label: '${_radiusKm.round()} km',
                          onChanged: (v) => setState(() => _radiusKm = v),
                        ),
                      ),
                    ],
                  ),
                  if (_searchPin != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _useSearchPinAsHub,
                        icon: const Icon(Icons.location_on_outlined),
                        label: const Text('Use search pin as service hub'),
                      ),
                    ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: _search,
                  onChanged: _runPlacesSearch,
                  decoration: InputDecoration(
                    hintText: 'Search places',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searching
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: ReplioShimmerInline(size: 16),
                          )
                        : null,
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (_predictions.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    constraints: const BoxConstraints(maxHeight: 220),
                    decoration: BoxDecoration(
                      border: Border.all(color: Theme.of(context).dividerColor),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: ListView.separated(
                      itemCount: _predictions.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final p = _predictions[i];
                        return ListTile(
                          dense: true,
                          title: Text(p.mainText),
                          subtitle:
                              p.secondaryText.isEmpty ? null : Text(p.secondaryText),
                          onTap: () => _selectPrediction(p),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                GoogleMap(
                  initialCameraPosition:
                      CameraPosition(target: _center, zoom: 12),
                  onMapCreated: (c) => _mapController = c,
                  onTap: (point) {
                    if (_mode == _AreaMode.polygon) {
                      setState(() => _points.add(point));
                    } else {
                      setState(() => _hubLatLng = point);
                    }
                  },
                  myLocationEnabled: true,
                  myLocationButtonEnabled: false,
                  polygons: _polygons,
                  circles: _circles,
                  markers: {
                    ..._points.asMap().entries.map(
                          (e) => Marker(
                            markerId: MarkerId('p_${e.key}'),
                            position: e.value,
                            infoWindow: InfoWindow(title: 'Point ${e.key + 1}'),
                          ),
                        ),
                    if (_mode == _AreaMode.radius)
                      Marker(
                        markerId: const MarkerId('hub'),
                        position: _hubLatLng,
                        icon: BitmapDescriptor.defaultMarkerWithHue(
                          BitmapDescriptor.hueViolet,
                        ),
                        infoWindow: const InfoWindow(title: 'Service hub'),
                      ),
                    if (_searchPin != null)
                      Marker(
                        markerId: const MarkerId('search'),
                        position: _searchPin!,
                        icon: BitmapDescriptor.defaultMarkerWithHue(
                          BitmapDescriptor.hueOrange,
                        ),
                        infoWindow: const InfoWindow(title: 'Search result'),
                      ),
                    if (_userPin != null)
                      Marker(
                        markerId: const MarkerId('me'),
                        position: _userPin!,
                        icon: BitmapDescriptor.defaultMarkerWithHue(
                          BitmapDescriptor.hueGreen,
                        ),
                      ),
                  },
                ),
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: FloatingActionButton.small(
                    heroTag: 'svc_loc',
                    onPressed: _goToMyLocation,
                    child: const Icon(Icons.gps_fixed_rounded),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: () {
                      if (_points.isNotEmpty) setState(() => _points.removeLast());
                    },
                    child: const Text('Undo last'),
                  ),
                  OutlinedButton(
                    onPressed: () => setState(_points.clear),
                    child: const Text('Clear points'),
                  ),
                  FilledButton(
                    onPressed: _save,
                    child: Text(_mode == _AreaMode.polygon ? 'Save polygon' : 'Save radius'),
                  ),
                  if (_mode == _AreaMode.polygon)
                    TextButton(
                      onPressed: _clearPolygon,
                      child: const Text('Clear polygon → radius'),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaceSuggestion {
  _PlaceSuggestion({
    required this.placeId,
    required this.mainText,
    required this.secondaryText,
  });

  factory _PlaceSuggestion.fromJson(Map<String, dynamic> json) {
    final f = json['structured_formatting'] as Map<String, dynamic>?;
    return _PlaceSuggestion(
      placeId: json['place_id'] as String? ?? '',
      mainText: f?['main_text'] as String? ?? (json['description'] as String? ?? ''),
      secondaryText: f?['secondary_text'] as String? ?? '',
    );
  }

  final String placeId;
  final String mainText;
  final String secondaryText;
}
