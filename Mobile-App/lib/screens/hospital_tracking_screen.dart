import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:incident_reporting_app/services/socket_service.dart';
import 'package:incident_reporting_app/services/hospital_service.dart';
import 'package:incident_reporting_app/provider/language_provider.dart';
import 'package:provider/provider.dart';
import 'package:incident_reporting_app/widgets/language_toggle_button.dart';


class HospitalTrackingScreen extends StatefulWidget {
  final Map<String, dynamic> requestData;
  final String incidentId;

  const HospitalTrackingScreen({
    super.key,
    required this.requestData,
    required this.incidentId,
  });

  @override
  State<HospitalTrackingScreen> createState() => _HospitalTrackingScreenState();
}

class _HospitalTrackingScreenState extends State<HospitalTrackingScreen>
    with TickerProviderStateMixin {
  // ── Controllers ───────────────────────────────────────────────────────────
  late MapController _mapController;
  late AnimationController _pulseController;

  // ── State ─────────────────────────────────────────────────────────────────
  LatLng? _driverLocation;
  bool _driverArrived = false;
  bool _arrivalDialogShown = false;
  bool _isAdmitting = false;
  String _statusMessage = 'Waiting for driver location...';
  String _etaText = '';
  DateTime? _lastLocationUpdate;
  Timer? _interpolationTimer;
  LatLng? _interpolatedDriverLocation;

  // ── Locations ─────────────────────────────────────────────────────────────
  LatLng _hospitalLocation = const LatLng(24.8933, 67.0641);
  LatLng? _sceneLocation;

  // ── Theme ─────────────────────────────────────────────────────────────────
  static const Color _red = Color(0xFFC62828);
  static const Color _redLight = Color(0xFFFFEBEE);
  static const Color _white = Colors.white;
  static const Color _bgGrey = Color(0xFFF5F5F5);
  static const Color _dark = Color(0xFF212121);
  static const Color _medium = Color(0xFF757575);
  static const Color _light = Color(0xFF9E9E9E);
  static const Color _green = Color(0xFF2E7D32); // Actual Green
  static const Color _orange = Color(0xFFC62828); // Red for consistency
  static const Color _primaryRed = Color(0xFFC62828);

  @override
  void initState() {
    super.initState();

    _mapController = MapController();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    _etaText = '${widget.requestData['eta'] ?? '?'} min';
    _statusMessage =
        'Driver ${widget.requestData['driverName'] ?? ''} is on the way...';

    // 📍 1. Set Scene Location (where the incident is)
    final sceneLoc = widget.requestData['location'];
    if (sceneLoc != null && sceneLoc is Map) {
      final coords = sceneLoc['coordinates'];
      if (coords != null && coords is List && coords.length >= 2) {
        _sceneLocation = LatLng(
          (coords[1] as num).toDouble(),
          (coords[0] as num).toDouble(),
        );
      }
    }

    // 🏥 2. Set Hospital Location (where YOU are)
    final hLat = widget.requestData['hospitalLatitude'];
    final hLng = widget.requestData['hospitalLongitude'];
    if (hLat != null && hLng != null) {
      _hospitalLocation = LatLng(
        (hLat as num).toDouble(),
        (hLng as num).toDouble(),
      );
    } else {
      // Fallback to Karachi Jinnah Hospital if not provided
      _hospitalLocation = const LatLng(24.8933, 67.0641);
    }

    // 🚗 3. Initial driver position is usually the scene
    _driverLocation = _sceneLocation;

    _initSocketListeners();
  }

  @override
  void dispose() {
    _interpolationTimer?.cancel();
    SocketService.removeHospitalListeners();
    _pulseController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  // ── Socket listeners ──────────────────────────────────────────────────────
  void _initSocketListeners() {
    // Live driver GPS updates
    SocketService.onDriverLocationUpdate((data) {
      if (!mounted) return;

      final incomingId = data['incidentId']?.toString();
      if (incomingId != widget.incidentId) return;

      final lat = (data['latitude'] as num?)?.toDouble();
      final lng = (data['longitude'] as num?)?.toDouble();
      if (lat == null || lng == null) return;

      final newPos = LatLng(lat, lng);

      _startInterpolation(newPos);
    });

    // Driver arrived event
    SocketService.onDriverArrivedAtHospital((data) {
      if (!mounted) return;

      final incomingId = data['incidentId']?.toString();
      if (incomingId != widget.incidentId) return;

      setState(() {
        _driverArrived = true;
        _statusMessage = '🚑 Driver has arrived! Prepare to receive patient.';
        _etaText = 'ARRIVED';
      });

      if (!_arrivalDialogShown) {
        _arrivalDialogShown = true;
        _showArrivalDialog();
      }
    });

    // Also listen for general incident updates (delivered status)
    SocketService.onIncidentUpdated((data) {
      if (!mounted) return;

      final id = data['_id']?.toString() ?? data['id']?.toString();
      if (id != widget.incidentId) return;

      final driverStatus = data['driverStatus']?.toString();
      if (driverStatus == 'delivered' || driverStatus == 'completed') {
        if (!_driverArrived) {
          setState(() {
            _driverArrived = true;
            _statusMessage = '✅ Patient has been delivered to hospital.';
            _etaText = 'ARRIVED';
          });
          if (!_arrivalDialogShown) {
            _arrivalDialogShown = true;
            _showArrivalDialog();
          }
        }
      }
    });
  }

  // ── Dialogs ───────────────────────────────────────────────────────────────
  void _showArrivalDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: _white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _green.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.local_hospital, color: _green, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                context.watch<LanguageProvider>().tr('Patient Arriving!'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF212121),
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _green.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _green.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, color: _green, size: 20),
                  const SizedBox(width: 10),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'The ambulance has arrived at Jinnah Hospital.',
                      style: TextStyle(
                        color: _green,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _dialogInfoRow(
                'Driver', widget.requestData['driverName'] ?? 'Unknown'),
            const SizedBox(height: 8),
            _dialogInfoRow('Condition',
                widget.requestData['patientCondition'] ?? 'Not specified'),
            const SizedBox(height: 8),
            _dialogInfoRow(
                'Priority',
                (widget.requestData['priority'] ?? 'Medium')
                    .toString()
                    .toUpperCase()),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.medical_services, color: _white),
              label: const Text(
                'Prepare to Admit Patient',
                style: TextStyle(color: _white, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _admitPatient() async {
    setState(() => _isAdmitting = true);
    try {
      await HospitalService.updateHospitalWorkflowStatus(
        widget.incidentId,
        'admitted',
        medicalNotes: 'Patient admitted via live tracking',
        bedNumber: 'AUTO-ADMIT',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Patient admitted successfully!'),
            backgroundColor: _green,
          ),
        );
        Navigator.pop(context); // Go back to dashboard
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ Error: $e'), backgroundColor: _red),
        );
      }
    } finally {
      if (mounted) setState(() => _isAdmitting = false);
    }
  }

  void _startInterpolation(LatLng target) {
    _interpolationTimer?.cancel();

    LatLng start = _interpolatedDriverLocation ?? _driverLocation ?? target;
    _driverLocation = target; // Update the reference location

    // 20 steps * 100ms = 2 seconds total duration
    // Matches the driver's emission frequency for better sync
    int steps = 20;
    int currentStep = 0;

    _interpolationTimer =
        Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (currentStep >= steps) {
        timer.cancel();
        return;
      }

      currentStep++;
      double ratio = currentStep / steps;

      try {
        // Safe interpolation
        double lat =
            start.latitude + (target.latitude - start.latitude) * ratio;
        double lng =
            start.longitude + (target.longitude - start.longitude) * ratio;

        if (lat.isNaN || lat.isInfinite || lng.isNaN || lng.isInfinite) {
          return; // Skip invalid frames
        }

        final newPos = LatLng(lat, lng);

        if (!mounted) return;

        setState(() {
          _interpolatedDriverLocation = newPos;
          _lastLocationUpdate = DateTime.now();
          _statusMessage =
              'Driver ${widget.requestData['driverName'] ?? ''} is approaching...';

          final dist = _haversine(
            lat,
            lng,
            _hospitalLocation.latitude,
            _hospitalLocation.longitude,
          );

          // Robust ETA calculation to avoid Infinity/NaN
          double speedKmh = 40.0;
          if (dist.isFinite && !dist.isNaN && dist > 0.001) {
            final rawEta = dist / speedKmh * 60;
            if (rawEta.isFinite && !rawEta.isNaN && rawEta < 1000) {
              _etaText = '${rawEta.round()} min away';
            } else {
              _etaText = 'NEARBY';
            }
          } else if (dist <= 0.001) {
            _etaText = 'NEARBY';
          } else {
            _etaText = '...';
          }
        });

        // Periodically fit camera, but not every step to avoid jitter
        if (currentStep % 10 == 0 || currentStep == 1) {
          try {
            // Guard: only fit if points are meaningfully apart (prevents Infinity zoom on zero-size bounds)
            final latDiff =
                (newPos.latitude - _hospitalLocation.latitude).abs();
            final lngDiff =
                (newPos.longitude - _hospitalLocation.longitude).abs();
            if (latDiff > 0.0001 || lngDiff > 0.0001) {
              final bounds =
                  LatLngBounds.fromPoints([newPos, _hospitalLocation]);
              _mapController.fitCamera(
                CameraFit.bounds(
                  bounds: bounds,
                  padding: const EdgeInsets.all(70),
                  maxZoom:
                      16.0, // Prevents Infinity/NaN toInt when points are identical
                ),
              );
            }
          } catch (e) {
            debugPrint('Camera fit error (safe): $e');
          }
        }
      } catch (e) {
        debugPrint('Interpolation error: $e');
      }
    });
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  double _haversine(double lat1, double lng1, double lat2, double lng2) {
    try {
      const R = 6371.0;
      final dLat = (lat2 - lat1) * math.pi / 180;
      final dLng = (lng2 - lng1) * math.pi / 180;
      final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
          math.cos(lat1 * math.pi / 180) *
              math.cos(lat2 * math.pi / 180) *
              math.sin(dLng / 2) *
              math.sin(dLng / 2);

      // Clamp 'a' to [0, 1] to avoid NaN in sqrt
      final clampedA = a.clamp(0.0, 1.0);
      return R * 2 * math.atan2(math.sqrt(clampedA), math.sqrt(1 - clampedA));
    } catch (e) {
      return 0.0;
    }
  }

  Widget _dialogInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: _medium, fontSize: 13)),
        Text(value,
            style: const TextStyle(
                color: _dark, fontWeight: FontWeight.w600, fontSize: 13)),
      ],
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────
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
          Text(context.watch<LanguageProvider>().tr('Live Driver Tracking'),
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          Text(
            _driverArrived ? 'Patient Arrived' : 'Driver En Route',
            style: TextStyle(fontSize: 11, color: _white.withOpacity(0.85)),
          ),
        ],
      ),
      actions: [
        const LanguageToggleButton(),
        Container(
          margin: const EdgeInsets.only(right: 12),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _driverArrived
                ? _green
                : (_driverLocation != null ? _orange : _white.withOpacity(0.2)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _driverArrived
                    ? Icons.check_circle
                    : (_driverLocation != null
                        ? Icons.directions_car
                        : Icons.hourglass_empty),
                color: _white,
                size: 14,
              ),
              const SizedBox(width: 4),
              Text(
                _etaText.isNotEmpty ? _etaText : '...',
                style: const TextStyle(
                    color: _white, fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStatusBanner(BuildContext context) {
    final color =
        _driverArrived ? _green : (_driverLocation != null ? _orange : _primaryRed);
    final icon = _driverArrived
        ? Icons.check_circle_rounded
        : (_driverLocation != null
            ? Icons.directions_car_rounded
            : Icons.hourglass_empty_rounded);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: color,
      child: Row(
        children: [
          if (!_driverArrived && _driverLocation != null)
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
          if (_lastLocationUpdate != null && !_driverArrived)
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
                initialCenter: _driverLocation ?? _hospitalLocation,
                initialZoom: 13,
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                  subdomains: const ['a', 'b', 'c'],
                  userAgentPackageName: 'com.incident.reporting.app',
                ),
                // Route line between driver and hospital
                if (_interpolatedDriverLocation != null ||
                    _driverLocation != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: [
                          _sceneLocation ??
                              (_interpolatedDriverLocation ?? _driverLocation!),
                          _hospitalLocation
                        ],
                        color: _red.withOpacity(0.5),
                        strokeWidth: 4,
                        isDotted: true,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    // Scene marker (Start)
                    if (_sceneLocation != null)
                      _buildMapMarker(
                        point: _sceneLocation!,
                        color: _medium,
                        icon: Icons.emergency_rounded,
                        label: 'SCENE',
                      ),
                    // Hospital marker (Destination)
                    _buildMapMarker(
                      point: _hospitalLocation,
                      color: _red,
                      icon: Icons.local_hospital_rounded,
                      label: 'JINNAH HOSPITAL',
                    ),
                    // Driver marker (Moving)
                    if (_interpolatedDriverLocation != null ||
                        _driverLocation != null)
                      _buildMapMarker(
                        point: _interpolatedDriverLocation ?? _driverLocation!,
                        color: _driverArrived ? _red : _red, // Always Red
                        icon: _driverArrived
                            ? Icons.check_circle_rounded
                            : Icons.medical_services_rounded,
                        label: _driverArrived ? 'ARRIVED' : 'AMBULANCE',
                        pulse: !_driverArrived,
                      ),
                  ],
                ),
              ],
            ),

            // "No location yet" overlay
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
    Widget markerWidget = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: _white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: color.withOpacity(0.4),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(icon, color: _white, size: 20),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            label,
            style: const TextStyle(
                color: _white, fontSize: 8, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );

    if (pulse) {
      markerWidget = AnimatedBuilder(
        animation: _pulseController,
        builder: (context, child) {
          return Transform.scale(
            scale: 1.0 + (_pulseController.value * 0.12),
            child: child,
          );
        },
        child: markerWidget,
      );
    }

    return Marker(
      point: point,
      width: 70,
      height: 70,
      child: markerWidget,
    );
  }

  Widget _buildInfoCard(BuildContext context) {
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
            'INCOMING PATIENT DETAILS',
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
                  value: widget.requestData['driverName'] ?? 'Unknown',
                  color: _primaryRed,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _infoTile(
                  icon: Icons.timer_rounded,
                  label: 'ETA',
                  value: _etaText.isNotEmpty
                      ? _etaText
                      : '${widget.requestData['eta'] ?? '?'} min',
                  color: _driverArrived ? _green : _orange,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _infoTile(
                  icon: Icons.medical_information_rounded,
                  label: 'Condition',
                  value:
                      widget.requestData['patientCondition'] ?? 'Not specified',
                  color: _red,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _infoTile(
                  icon: Icons.priority_high_rounded,
                  label: context.watch<LanguageProvider>().tr('Priority'),
                  value: (widget.requestData['priority'] ?? 'Medium')
                      .toString()
                      .toUpperCase(),
                  color: _priorityColor(
                      widget.requestData['priority']?.toString()),
                ),
              ),
            ],
          ),

          // Arrived action button
          if (_driverArrived) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isAdmitting ? null : _admitPatient,
                icon: _isAdmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            color: _white, strokeWidth: 2))
                    : const Icon(Icons.medical_services_rounded, color: _white),
                label: Text(
                  _isAdmitting ? 'Admitting...' : 'ADMIT PATIENT NOW',
                  style: const TextStyle(
                      color: _white, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _green,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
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
                    color: color, fontSize: 10, fontWeight: FontWeight.w600),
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

  Color _priorityColor(String? priority) {
    switch (priority?.toLowerCase()) {
      case 'urgent':
      case 'critical':
        return _red;
      case 'high':
        return _orange;
      case 'medium':
        return _red.withOpacity(0.7);
      default:
        return _medium;
    }
  }
}
