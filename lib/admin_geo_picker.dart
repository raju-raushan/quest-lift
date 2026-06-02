import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Design Tokens (mirrors admin_dashboard.dart)
// ─────────────────────────────────────────────────────────────────────────────

const _bg = Color(0xFF0B0616);
const _card = Color(0xFF1A1230);
const _green = Color(0xFF059669);
const _accent = Color(0xFF8B5CF6);
const _danger = Color(0xFFFF4C6A);

// ─────────────────────────────────────────────────────────────────────────────
//  PUBLIC WIDGET — Drop into the deploy modal when Movement is selected
// ─────────────────────────────────────────────────────────────────────────────

/// Stateful geo-section widget that the deploy modal embeds.
/// [latCtrl], [lngCtrl], [radiusCtrl] are the controllers that the parent
/// reads when the admin presses BROADCAST MISSION.
class AdminGeoSection extends StatefulWidget {
  final TextEditingController latCtrl;
  final TextEditingController lngCtrl;
  final TextEditingController radiusCtrl;

  const AdminGeoSection({
    super.key,
    required this.latCtrl,
    required this.lngCtrl,
    required this.radiusCtrl,
  });

  @override
  State<AdminGeoSection> createState() => _AdminGeoSectionState();
}

class _AdminGeoSectionState extends State<AdminGeoSection> {
  LatLng? _pinned;
  String? _pinnedName;

  // Called after the admin uses the map picker
  void _applyPin(LatLng loc, {String? name}) {
    final lat = double.parse(loc.latitude.toStringAsFixed(6));
    final lng = double.parse(loc.longitude.toStringAsFixed(6));
    setState(() {
      _pinned = LatLng(lat, lng);
      _pinnedName = name;
    });
    widget.latCtrl.text = lat.toString();
    widget.lngCtrl.text = lng.toString();
  }

  void _clearPin() {
    setState(() {
      _pinned = null;
      _pinnedName = null;
    });
    widget.latCtrl.clear();
    widget.lngCtrl.clear();
  }

  Future<void> _openPicker() async {
    final result = await Navigator.push<_GeoPickerResult>(
      context,
      MaterialPageRoute(
        builder: (_) => _GeoPickerScreen(initial: _pinned),
        fullscreenDialog: true,
      ),
    );
    if (result != null && mounted) {
      _applyPin(result.location, name: result.name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final radius = double.tryParse(widget.radiusCtrl.text) ?? 50.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),

        // ── Header ─────────────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: _green.withValues(alpha: .07),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _pinned != null
                  ? _green.withValues(alpha: .4)
                  : _green.withValues(alpha: .2),
            ),
          ),
          child: Row(
            children: [
              Icon(
                _pinned != null
                    ? Icons.location_on_rounded
                    : Icons.place_rounded,
                color: _pinned != null ? _green : _green.withValues(alpha: .6),
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'GEOLOCATION TARGET',
                      style: GoogleFonts.orbitron(
                        color: _green,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _pinned != null
                          ? (_pinnedName != null
                                ? '📍 $_pinnedName'
                                : '📍 ${_pinned!.latitude.toStringAsFixed(4)}, '
                                      '${_pinned!.longitude.toStringAsFixed(4)}')
                          : 'Students must reach this location to complete the quest',
                      style: TextStyle(
                        color: _pinned != null
                            ? Colors.white60
                            : Colors.white38,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              if (_pinned != null)
                GestureDetector(
                  onTap: _clearPin,
                  child: Icon(
                    Icons.close_rounded,
                    color: _danger.withValues(alpha: .5),
                    size: 18,
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // ── minimap preview (only when pinned) ────────────────────────────
        if (_pinned != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 160,
              width: double.infinity,
              child: Stack(
                children: [
                  FlutterMap(
                    options: MapOptions(
                      initialCenter: _pinned!,
                      initialZoom: 15.0,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.none, // read-only preview
                      ),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
                        subdomains: const ['a', 'b', 'c', 'd'],
                        userAgentPackageName: 'com.example.quest_lift',
                      ),
                      CircleLayer(
                        circles: [
                          CircleMarker(
                            point: _pinned!,
                            radius: radius,
                            color: _green.withValues(alpha: .12),
                            borderColor: _green.withValues(alpha: .5),
                            borderStrokeWidth: 1.8,
                            useRadiusInMeter: true,
                          ),
                        ],
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _pinned!,
                            width: 36,
                            height: 44,
                            child: const Icon(
                              Icons.location_on,
                              color: Colors.redAccent,
                              size: 36,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  // overlay: tap to re-open picker
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: _openPicker,
                      child: Container(
                        color: Colors.transparent,
                        alignment: Alignment.bottomRight,
                        padding: const EdgeInsets.all(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.edit_location_alt_rounded,
                                color: Colors.white70,
                                size: 12,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Change pin',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],

        // ── SEARCH / PICK BUTTON ──────────────────────────────────────────
        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _pinned != null
                  ? _green.withValues(alpha: .12)
                  : _green.withValues(alpha: .15),
              foregroundColor: _green,
              side: BorderSide(color: _green.withValues(alpha: .4)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
            ),
            onPressed: _openPicker,
            icon: Icon(
              _pinned != null
                  ? Icons.edit_location_alt_rounded
                  : Icons.map_rounded,
              size: 18,
            ),
            label: Text(
              _pinned != null ? 'CHANGE LOCATION' : 'SEARCH & PIN LOCATION',
              style: GoogleFonts.orbitron(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        // ── Manual lat/lng + radius row ───────────────────────────────────
        Row(
          children: [
            Expanded(
              child: _geoField(
                widget.latCtrl,
                'Latitude',
                Icons.keyboard_arrow_up_rounded,
                onChanged: (_) {
                  final lat = double.tryParse(widget.latCtrl.text.trim());
                  final lng = double.tryParse(widget.lngCtrl.text.trim());
                  if (lat != null && lng != null && mounted) {
                    setState(() {
                      _pinned = LatLng(lat, lng);
                      _pinnedName = null;
                    });
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _geoField(
                widget.lngCtrl,
                'Longitude',
                Icons.keyboard_arrow_right_rounded,
                onChanged: (_) {
                  final lat = double.tryParse(widget.latCtrl.text.trim());
                  final lng = double.tryParse(widget.lngCtrl.text.trim());
                  if (lat != null && lng != null && mounted) {
                    setState(() {
                      _pinned = LatLng(lat, lng);
                      _pinnedName = null;
                    });
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _geoField(
                widget.radiusCtrl,
                'Radius (m)',
                Icons.radio_button_checked_rounded,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _geoField(
    TextEditingController ctrl,
    String hint,
    IconData icon, {
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(
        signed: true,
        decimal: true,
      ),
      style: const TextStyle(color: Colors.white, fontSize: 12),
      onChanged: onChanged,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white24, fontSize: 10),
        prefixIcon: Icon(icon, color: _green.withValues(alpha: .5), size: 16),
        filled: true,
        fillColor: _bg,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: _green.withValues(alpha: .2)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: _green, width: 1.5),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  RESULT OBJECT
// ─────────────────────────────────────────────────────────────────────────────

class _GeoPickerResult {
  final LatLng location;
  final String? name;
  const _GeoPickerResult(this.location, {this.name});
}

// ─────────────────────────────────────────────────────────────────────────────
//  FULL-SCREEN GEO PICKER SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class _GeoPickerScreen extends StatefulWidget {
  final LatLng? initial;
  const _GeoPickerScreen({this.initial});

  @override
  State<_GeoPickerScreen> createState() => _GeoPickerScreenState();
}

class _GeoPickerScreenState extends State<_GeoPickerScreen> {
  // Default to Indore, India as fallback
  static const _defaultCenter = LatLng(22.7196, 75.8577);

  late LatLng _pinned;
  bool _locationPinned = false;
  String? _pinnedName;
  String? _pinBadge; // 'search' | 'tap'

  final MapController _mapController = MapController();
  final TextEditingController _searchCtrl = TextEditingController();

  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;
  bool _searchRan = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _pinned = widget.initial ?? _defaultCenter;
    _locationPinned = widget.initial != null;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  // ── Pin helpers ────────────────────────────────────────────────────────────

  void _applyPin(LatLng loc, {required String source, String? name}) {
    final lat = double.parse(loc.latitude.toStringAsFixed(6));
    final lng = double.parse(loc.longitude.toStringAsFixed(6));
    setState(() {
      _pinned = LatLng(lat, lng);
      _locationPinned = true;
      _pinBadge = source;
      if (source != 'search') {
        _pinnedName = null;
        _searchCtrl.clear();
        _searchResults = [];
      } else {
        _pinnedName = name;
      }
    });
    try {
      _mapController.move(_pinned, 15.0);
    } catch (_) {}
  }

  // ── Nominatim / Photon search ──────────────────────────────────────────────

  void _onSearchChanged(String q) {
    _debounce?.cancel();
    if (q.trim().length < 3) {
      setState(() => _searchResults = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 600), () {
      _searchPlaces(q.trim());
    });
  }

  Future<void> _searchPlaces(String q) async {
    setState(() {
      _isSearching = true;
      _searchRan = false;
    });
    try {
      final uri = Uri.https('photon.komoot.io', '/api/', {
        'q': q,
        'limit': '6',
        'lang': 'en',
      });
      final res = await http
          .get(uri, headers: {'User-Agent': 'QuestLift-Admin/1.0'})
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final decoded = json.decode(res.body) as Map<String, dynamic>;
        final features = (decoded['features'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        if (mounted) {
          setState(() {
            _searchResults = features;
            _searchRan = true;
          });
        }
      }
    } catch (_) {
      // silently ignore — user can tap the map
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _selectPlace(Map<String, dynamic> feat) {
    final coords = feat['geometry']?['coordinates'] as List<dynamic>?;
    if (coords == null || coords.length < 2) return;
    final lng = double.tryParse(coords[0].toString());
    final lat = double.tryParse(coords[1].toString());
    if (lat == null || lng == null) return;

    final props = feat['properties'] as Map<String, dynamic>? ?? {};
    final name = props['name']?.toString() ?? '';
    final city = props['city']?.toString() ?? props['town']?.toString() ?? '';
    final country = props['country']?.toString() ?? '';
    final shortName = [
      if (name.isNotEmpty) name,
      if (city.isNotEmpty && city != name) city,
    ].join(', ');
    final displayName = shortName.isNotEmpty ? shortName : country;

    _searchCtrl.text = displayName;
    setState(() {
      _searchResults = [];
      _searchRan = false;
    });
    _applyPin(LatLng(lat, lng), source: 'search', name: displayName);
  }

  void _confirm() {
    if (!_locationPinned) return;
    Navigator.pop(context, _GeoPickerResult(_pinned, name: _pinnedName));
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _card,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: Colors.white70),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'PIN QUEST DESTINATION',
          style: GoogleFonts.orbitron(
            color: _accent,
            fontSize: 13,
            letterSpacing: 1.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          if (_locationPinned)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton(
                onPressed: _confirm,
                style: TextButton.styleFrom(
                  backgroundColor: _green.withValues(alpha: .15),
                  foregroundColor: _green,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                ),
                child: Text(
                  'CONFIRM',
                  style: GoogleFonts.orbitron(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // ── Search bar ──────────────────────────────────────────────────
          _buildSearchBar(),

          // ── Search results dropdown ─────────────────────────────────────
          if (_isSearching)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: CircularProgressIndicator(
                  color: Colors.blueAccent,
                  strokeWidth: 2,
                ),
              ),
            )
          else if (_searchRan && _searchResults.isEmpty)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'No places found — try a different name or tap the map',
                style: TextStyle(color: Colors.white38, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            )
          else if (_searchResults.isNotEmpty)
            _buildSearchResults(),

          // ── Status / hint bar ───────────────────────────────────────────
          _buildHintBar(),

          // ── Map (fills remaining space) ─────────────────────────────────
          Expanded(child: _buildMap()),

          // ── Bottom confirm button ────────────────────────────────────────
          _buildConfirmBar(),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      color: _card,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: TextField(
        controller: _searchCtrl,
        style: const TextStyle(color: Colors.white, fontSize: 14),
        textInputAction: TextInputAction.search,
        onChanged: _onSearchChanged,
        onSubmitted: (q) {
          if (q.trim().isNotEmpty) _searchPlaces(q.trim());
        },
        decoration: InputDecoration(
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: Colors.blueAccent,
            size: 20,
          ),
          suffixIcon: _isSearching
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.blueAccent,
                    ),
                  ),
                )
              : _searchCtrl.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(
                    Icons.clear_rounded,
                    color: Colors.white38,
                    size: 18,
                  ),
                  onPressed: () => setState(() {
                    _searchCtrl.clear();
                    _searchResults = [];
                  }),
                )
              : null,
          hintText: 'Search college, mall, landmark…',
          hintStyle: const TextStyle(color: Colors.white24, fontSize: 13),
          filled: true,
          fillColor: _bg,
          contentPadding: const EdgeInsets.symmetric(
            vertical: 12,
            horizontal: 16,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Colors.blueAccent, width: 1.4),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchResults() {
    return Container(
      color: _card,
      constraints: const BoxConstraints(maxHeight: 220),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: _searchResults.length,
        separatorBuilder: (_, __) =>
            const Divider(height: 1, color: Colors.white10),
        itemBuilder: (_, i) {
          final feat = _searchResults[i];
          final props = feat['properties'] as Map<String, dynamic>? ?? {};
          final name = props['name']?.toString() ?? '';
          final city =
              props['city']?.toString() ?? props['town']?.toString() ?? '';
          final country = props['country']?.toString() ?? '';
          final subtitle = [
            if (city.isNotEmpty && city != name) city,
            if (country.isNotEmpty) country,
          ].join(', ');

          return ListTile(
            dense: true,
            leading: const Icon(
              Icons.location_on_rounded,
              color: Colors.blueAccent,
              size: 18,
            ),
            title: Text(
              name.isNotEmpty ? name : country,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
            subtitle: subtitle.isNotEmpty
                ? Text(
                    subtitle,
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                  )
                : null,
            onTap: () => _selectPlace(feat),
          );
        },
      ),
    );
  }

  Widget _buildHintBar() {
    final pinBadgeLabel = switch (_pinBadge) {
      'tap' => '👆 TAP',
      'search' => '🔍 SEARCH',
      _ => null,
    };

    return Container(
      color: _bg,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(
            _locationPinned
                ? Icons.check_circle_outline_rounded
                : Icons.touch_app_rounded,
            color: _locationPinned ? Colors.greenAccent : Colors.blueAccent,
            size: 15,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _locationPinned
                  ? '📍 ${_pinnedName ?? '${_pinned.latitude.toStringAsFixed(4)}, '
                            '${_pinned.longitude.toStringAsFixed(4)}'}'
                  : 'Tap anywhere on the map to pin the destination',
              style: TextStyle(
                color: _locationPinned ? Colors.greenAccent : Colors.white54,
                fontSize: 11,
              ),
            ),
          ),
          if (pinBadgeLabel != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.greenAccent.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.greenAccent.withValues(alpha: .4),
                ),
              ),
              child: Text(
                pinBadgeLabel,
                style: const TextStyle(
                  color: Colors.greenAccent,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMap() {
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: _pinned,
        initialZoom: _locationPinned ? 15.0 : 13.0,
        onTap: (_, latLng) => _applyPin(latLng, source: 'tap'),
      ),
      children: [
        TileLayer(
          urlTemplate:
              'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
          subdomains: const ['a', 'b', 'c', 'd'],
          userAgentPackageName: 'com.example.quest_lift',
        ),
        if (_locationPinned) ...[
          CircleLayer(
            circles: [
              CircleMarker(
                point: _pinned,
                radius: 80,
                color: _green.withValues(alpha: .12),
                borderColor: _green.withValues(alpha: .5),
                borderStrokeWidth: 1.5,
                useRadiusInMeter: true,
              ),
            ],
          ),
          MarkerLayer(
            markers: [
              Marker(
                point: _pinned,
                width: 40,
                height: 50,
                child: Column(
                  children: const [
                    Icon(Icons.location_on, color: Colors.redAccent, size: 36),
                  ],
                ),
              ),
            ],
          ),
        ],
        // "Tap to pin" corner label
        if (!_locationPinned) OverlayImageLayer(overlayImages: const []),
      ],
    );
  }

  Widget _buildConfirmBar() {
    return Container(
      color: _card,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: SizedBox(
        width: double.infinity,
        height: 50,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: _locationPinned ? _green : Colors.white12,
            foregroundColor: _locationPinned ? Colors.white : Colors.white38,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            elevation: 0,
          ),
          onPressed: _locationPinned ? _confirm : null,
          icon: Icon(
            Icons.check_rounded,
            size: 20,
            color: _locationPinned ? Colors.white : Colors.white24,
          ),
          label: Text(
            _locationPinned
                ? 'CONFIRM LOCATION'
                : 'TAP THE MAP TO SELECT A POINT',
            style: GoogleFonts.orbitron(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
        ),
      ),
    );
  }
}
