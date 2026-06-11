import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:incident_reporting_app/models/incident_model.dart';
import 'package:incident_reporting_app/services/socket_service.dart';
import 'package:intl/intl.dart';
import 'package:incident_reporting_app/provider/language_provider.dart';
import 'package:provider/provider.dart';
import 'package:incident_reporting_app/widgets/language_toggle_button.dart';


// ─── Theme Constants ─────────────────────────────────────────────────────────
const Color _red = Color(0xFFC62828);
const Color _redLight = Color(0xFFFFEBEE);
const Color _white = Colors.white;
const Color _bgGrey = Color(0xFFF5F5F5);
const Color _dark = Color(0xFF212121);
const Color _medium = Color(0xFF757575);
const Color _light = Color(0xFF9E9E9E);
const Color _green = Color(0xFF2E7D32);
const Color _orange = Color(0xFFC62828);
const Color _blue = Color(0xFF1565C0);

class DepartmentTrackingScreen extends StatefulWidget {
  final Incident incident;

  const DepartmentTrackingScreen({
    super.key,
    required this.incident,
  });

  @override
  State<DepartmentTrackingScreen> createState() =>
      _DepartmentTrackingScreenState();
}

class _DepartmentTrackingScreenState extends State<DepartmentTrackingScreen>
    with TickerProviderStateMixin {
  late MapController _mapController;
  late AnimationController _pulseController;

  LatLng? _driverLocation;
  String _statusMessage = 'Tracking incident...';
  String _etaText = '';
  DateTime? _lastLocationUpdate;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    _initSocketListeners();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  LatLng get _incidentLatLng {
    final loc = widget.incident.location;
    if (loc.latitude != null && loc.longitude != null) {
      return LatLng(loc.latitude!, loc.longitude!);
    }
    return const LatLng(24.8607, 67.0011);
  }

  void _initSocketListeners() {
    SocketService.onDriverLocationUpdate((data) {
      if (!mounted) return;

      final incomingId = data['incidentId']?.toString();
      if (incomingId != widget.incident.id) return;

      final lat = (data['latitude'] as num?)?.toDouble();
      final lng = (data['longitude'] as num?)?.toDouble();
      if (lat == null || lng == null) return;

      final newPos = LatLng(lat, lng);

      setState(() {
        _driverLocation = newPos;
        _lastLocationUpdate = DateTime.now();
        _statusMessage = 'Driver is en route...';

        final dist = _haversine(
          lat,
          lng,
          _incidentLatLng.latitude,
          _incidentLatLng.longitude,
        );
        final eta = (dist / 40 * 60).round();
        _etaText = '$eta min away';
      });

      try {
        final bounds =
            LatLngBounds.fromPoints([newPos, _incidentLatLng]);
        _mapController.fitCamera(
          CameraFit.bounds(
            bounds: bounds,
            padding: const EdgeInsets.all(60),
          ),
        );
      } catch (_) {}
    });

    SocketService.onIncidentUpdated((data) {
      if (!mounted) return;
      final id = data['_id']?.toString() ?? data['id']?.toString();
      if (id != widget.incident.id) return;

      final driverStatus = data['driverStatus']?.toString();
      if (driverStatus != null) {
        setState(() {
          _statusMessage = _statusLabel(driverStatus);
        });
      }
    });
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'assigned':
        return 'Driver assigned — awaiting acceptance';
      case 'accepted':
        return 'Driver accepted — heading to scene';
      case 'arrived':
        return 'Driver arrived at scene';
      case 'transporting':
        return 'Transporting patient to hospital';
      case 'delivered':
        return 'Patient delivered to hospital';
      case 'completed':
        return 'Incident completed';
      default:
        return 'Status: $status';
    }
  }

  double _haversine(double lat1, double lng1, double lat2, double lng2) {
    const R = 6371.0;
    final dLat = (lat2 - lat1) * 3.141592653589793 / 180;
    final dLng = (lng2 - lng1) * 3.141592653589793 / 180;
    final a = _sin2(dLat / 2) +
        _cosR(lat1 * 3.141592653589793 / 180) *
            _cosR(lat2 * 3.141592653589793 / 180) *
            _sin2(dLng / 2);
    return R * 2 * _atan2R(_sqrtR(a), _sqrtR(1 - a));
  }

  double _sin2(double x) {
    final s = x - x * x * x / 6;
    return s * s;
  }

  double _cosR(double x) => 1 - x * x / 2;
  double _sqrtR(double x) => x <= 0 ? 0 : x;
  double _atan2R(double y, double x) => x > 0 ? y / x : 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgGrey,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          _buildStatusBanner(context),
          Expanded(child: _buildMap()),
          _buildInfoCard(context),
        ],
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: _red,
      foregroundColor: _white,
      elevation: 0,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.watch<LanguageProvider>().tr('Incident Tracking'),
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          Text(
            widget.incident.category ?? 'Incident',
            style: TextStyle(fontSize: 11, color: _white.withOpacity(0.85)),
          ),
        ],
      ),
      actions: [
        const LanguageToggleButton(),
        if (_etaText.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: _driverLocation != null
                  ? _orange
                  : _white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.timer_rounded, color: _white, size: 14),
                const SizedBox(width: 4),
                Text(
                  _etaText,
                  style: const TextStyle(
                    color: _white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildStatusBanner(BuildContext context) {
    final color = _driverLocation != null ? _orange : _blue;
    final icon = _driverLocation != null
        ? Icons.directions_car_rounded
        : Icons.hourglass_empty_rounded;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: color,
      child: Row(
        children: [
          if (_driverLocation != null)
            AnimatedBuilder(
              animation: _pulseController,
              builder: (_, child) => Transform.scale(
                scale: 1.0 + 0.1 * _pulseController.value,
                child: child,
              ),
              child: Icon(icon, color: _white, size: 20),
            )
          else
            Icon(icon, color: _white, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _statusMessage,
              style: const TextStyle(
                color: _white,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          if (_lastLocationUpdate != null)
            Text(context.watch<LanguageProvider>().tr('Updated just now'),
              style: TextStyle(color: _white.withOpacity(0.8), fontSize: 10),
            ),
        ],
      ),
    );
  }

  Widget _buildMap() {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _driverLocation ?? _incidentLatLng,
                initialZoom: 13,
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                  subdomains: const ['a', 'b', 'c'],
                  userAgentPackageName: 'com.incident.reporting.app',
                ),
                if (_driverLocation != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: [_driverLocation!, _incidentLatLng],
                        color: _orange.withOpacity(0.7),
                        strokeWidth: 4,
                        isDotted: true,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    // Incident marker
                    _buildMapMarker(
                      point: _incidentLatLng,
                      color: _red,
                      icon: Icons.location_on_rounded,
                      label: 'SCENE',
                    ),
                    // Driver marker
                    if (_driverLocation != null)
                      _buildMapMarker(
                        point: _driverLocation!,
                        color: _orange,
                        icon: Icons.local_shipping_rounded,
                        label: 'DRIVER',
                        pulse: true,
                      ),
                  ],
                ),
              ],
            ),
            if (_driverLocation == null)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withOpacity(0.35),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 16),
                      decoration: BoxDecoration(
                        color: _white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(color: _orange),
                          const SizedBox(height: 12),
                          const Text(
                            'Waiting for driver location...',
                            style: TextStyle(
                                color: _dark, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text(context.watch<LanguageProvider>().tr('Location updates every 10 seconds'),
                            style: TextStyle(color: _light, fontSize: 12),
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
    );
  }

  Marker _buildMapMarker({
    required LatLng point,
    required Color color,
    required IconData icon,
    required String label,
    bool pulse = false,
  }) {
    Widget markerContent = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: _white, width: 2),
            boxShadow: [
              BoxShadow(
                color: color.withOpacity(0.4),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(icon, color: _white, size: 18),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            label,
            style: const TextStyle(
              color: _white,
              fontSize: 8,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );

    if (pulse) {
      markerContent = AnimatedBuilder(
        animation: _pulseController,
        builder: (_, child) => Transform.scale(
          scale: 1.0 + 0.05 * _pulseController.value,
          child: child,
        ),
        child: markerContent,
      );
    }

    return Marker(
      point: point,
      width: 60,
      height: 60,
      child: markerContent,
    );
  }

  Widget _buildInfoCard(BuildContext context) {
    final incident = widget.incident;
    final driverName = incident.assignedTo?.driverName ?? 'Not assigned';
    final priority = incident.priority ?? 'medium';
    final status = incident.driverStatus ?? incident.status;
    final createdAt = incident.createdAt != null
        ? DateFormat('MMM dd, yyyy • hh:mm a').format(incident.createdAt!)
        : 'Unknown';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'INCIDENT DETAILS',
            style: TextStyle(
              color: _light,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _infoTile(
                  icon: Icons.person_rounded,
                  label: context.watch<LanguageProvider>().tr('Driver'),
                  value: driverName.toString(),
                  color: _blue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _infoTile(
                  icon: Icons.priority_high_rounded,
                  label: context.watch<LanguageProvider>().tr('Priority'),
                  value: priority.toUpperCase(),
                  color: _priorityColor(priority),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _infoTile(
                  icon: Icons.info_rounded,
                  label: context.watch<LanguageProvider>().tr('Status'),
                  value: (status ?? 'pending').toUpperCase(),
                  color: _green,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _infoTile(
                  icon: Icons.access_time_rounded,
                  label: 'Reported',
                  value: createdAt,
                  color: _medium,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoTile({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 14),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: _dark,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Color _priorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'urgent':
      case 'critical':
        return _red;
      case 'high':
        return _orange;
      case 'medium':
        return Colors.blue;
      default:
        return _medium;
    }
  }
}
