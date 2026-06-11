import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:incident_reporting_app/screens/case_detail.dart';
import 'package:incident_reporting_app/services/auth_service.dart';
import 'package:incident_reporting_app/services/incident_service.dart';
import 'package:incident_reporting_app/services/navigation_service.dart';
import 'package:incident_reporting_app/constants/route_names.dart';
import 'package:incident_reporting_app/models/incident_model.dart';
import 'package:incident_reporting_app/services/socket_service.dart';
import 'package:incident_reporting_app/services/notification_service.dart';
import 'package:intl/intl.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:incident_reporting_app/provider/auth_provider.dart';
import 'package:incident_reporting_app/provider/language_provider.dart';
import 'package:provider/provider.dart';

class CitizenDashboardScreen extends StatefulWidget {
  const CitizenDashboardScreen({super.key});

  @override
  State<CitizenDashboardScreen> createState() => _CitizenDashboardScreenState();
}

class _CitizenDashboardScreenState extends State<CitizenDashboardScreen>
    with TickerProviderStateMixin {
  String _tr(String key) => context.read<LanguageProvider>().tr(key);

  // ─── Theme Constants (Unified Red & White) ────────────────────────────────
  static const Color primaryRed = Color(0xFFC62828);
  static const Color primaryRedLight = Color(0xFFFFEBEE);
  static const Color primaryRedExtraLight = Color(0xFFFFF5F5);
  static const Color white = Colors.white;
  static const Color backgroundGrey = Color(0xFFF5F5F5);
  static const Color textDark = Color(0xFF212121);
  static const Color textMedium = Color(0xFF757575);
  static const Color textLight = Color(0xFF9E9E9E);
  static const Color borderLight = Color(0xFFEEEEEE);
  static const Color successGreen = Color(0xFFC62828); // Standardized to Red
  static const Color warningOrange = Color(0xFFC62828); // Standardized to Red

  // ─── State Variables ──────────────────────────────────────────────────────
  Map<String, dynamic>? _user;
  List<dynamic> _allCases = [];
  dynamic _activeCase; // Case in progress (if any)
  bool _isLoading = true;
  bool _isGridView = false;
  String _selectedFilter = 'All';
  final List<String> _filters = ['All', 'Pending', 'In Progress', 'Resolved'];

  // Animation
  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  final MapController _mapController = MapController();
  List<Marker> _mapMarkers = [];
  List<Polyline> _mapPolylines = [];
  static const LatLng _defaultLocation = LatLng(24.8607, 67.0011);

  // ─── Live Driver Tracking ─────────────────────────────────────────────────
  LatLng? _liveDriverLocation;
  LatLng? _interpolatedDriverLocation;
  String _liveDriverStatus = ''; // en_route, arrived, transporting, delivered
  DateTime? _lastDriverUpdate;
  Timer? _interpolationTimer;
  late AnimationController _pulseController;

  Timer? _alertPollTimer;              // 🔔 polling fallback
  StreamSubscription? _fcmSubscription; // 🔔 FCM fallback

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnim =
        CurvedAnimation(parent: _animController, curve: Curves.easeOutQuint);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
    _loadUser();
    _loadCases();
    _initSocket();
    _startAlertPolling(); // 🔔 fallback
    _subscribeFcm();      // 🔔 fallback
  }

  void _initSocket() {
    SocketService.initialize();
    final auth = context.read<AuthProvider>();
    final userId = auth.user?['_id'] ?? auth.user?['id'];
    if (userId != null) {
      SocketService.joinCitizenRoom(userId.toString());
    }

    // Listen for incident status updates
    SocketService.onIncidentUpdated((data) {
      if (!mounted) return;
      final activeId =
          _activeCase?['_id']?.toString() ?? _activeCase?['id']?.toString();
      final incomingId = data['_id']?.toString() ?? data['id']?.toString();
      if (activeId != null && incomingId == activeId) {
        final driverStatus = data['driverStatus']?.toString() ?? '';
        if (driverStatus.isNotEmpty) {
          setState(() => _liveDriverStatus = driverStatus);
        }

        // ✅ NEW: Update hospital coordinates if they changed
        if (data['hospitalLatitude'] != null &&
            data['hospitalLongitude'] != null) {
          setState(() {
            _activeCase?['hospitalLatitude'] = data['hospitalLatitude'];
            _activeCase?['hospitalLongitude'] = data['hospitalLongitude'];
          });
          // Refresh the map with new hospital location
          if (_liveDriverLocation != null) {
            _updateMapWithLiveDriver(_liveDriverLocation!);
          } else if (_interpolatedDriverLocation != null) {
            _updateMapWithLiveDriver(_interpolatedDriverLocation!);
          } else {
            _setupJourneyMap();
          }
        }
      }
      _loadCases();
    });

    // Listen for live driver GPS location updates
    SocketService.onDriverLocationUpdate((data) {
      if (!mounted) return;
      final activeId =
          _activeCase?['_id']?.toString() ?? _activeCase?['id']?.toString();
      if (activeId == null) return;
      final incomingId = data['incidentId']?.toString();
      if (incomingId != activeId) return;

      final lat = (data['latitude'] as num?)?.toDouble();
      final lng = (data['longitude'] as num?)?.toDouble();
      if (lat == null || lng == null) return;

      final newPos = LatLng(lat, lng);
      _startInterpolation(newPos);
    });
  }

  @override
  void dispose() {
    _alertPollTimer?.cancel();
    _fcmSubscription?.cancel();
    _interpolationTimer?.cancel();
    _pulseController.dispose();
    _mapController.dispose();
    _animController.dispose();
    super.dispose();
  }

  void _startAlertPolling() {
    _alertPollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) _loadCases(); // Silent refresh
    });
  }

  void _subscribeFcm() {
    _fcmSubscription = NotificationService.onFcmMessage.listen((data) {
      if (mounted) _loadCases(); // Instant refresh on notification
    });
  }

  Future<void> _loadUser() async {
    final auth = context.read<AuthProvider>();
    if (mounted) setState(() => _user = auth.user);
  }

  Future<void> _loadCases() async {
    setState(() => _isLoading = true);
    try {
      final result =
          await IncidentService.getIncidents(); // returns IncidentResponse

      if (mounted) {
        final incidents = result.data; // List<Incident>

        Incident? active;
        try {
          active = incidents.firstWhere(
            (i) => [
              'approved',
              'assigned',
              'enroute',
              'en_route',
              'arrived',
              'in progress',
              'in_progress',
              'transporting',
              'picked_up'
            ].contains(i.status.toLowerCase()),
          );
        } catch (_) {
          active = null;
        }

        setState(() {
          _allCases = incidents.map((i) => i.toJson()).toList();
          _activeCase = active?.toJson();
          _isLoading = false;
        });

        _animController.forward(from: 0);

        if (_activeCase != null) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _setupJourneyMap());
        }
      }
    } catch (e) {
      print('💥 _loadCases error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _setupJourneyMap() {
    if (_activeCase == null) return;

    final incidentLoc = LatLng(
      _activeCase['location']?['coordinates']?[1] ?? 24.8607,
      _activeCase['location']?['coordinates']?[0] ?? 67.0011,
    );

    // ✅ FIX: Use the SAME hospital coordinate logic as driver tracking
    LatLng hospitalLoc;
    final hLat = _activeCase['hospitalLatitude'];
    final hLng = _activeCase['hospitalLongitude'];

    if (hLat != null && hLng != null) {
      hospitalLoc = LatLng((hLat as num).toDouble(), (hLng as num).toDouble());
    } else {
      final selLat = _activeCase['selectedHospitalLatitude'];
      final selLng = _activeCase['selectedHospitalLongitude'];
      if (selLat != null && selLng != null) {
        hospitalLoc =
            LatLng((selLat as num).toDouble(), (selLng as num).toDouble());
      } else {
        hospitalLoc = const LatLng(24.8933, 67.0641);
      }
    }

    // Initial ambulance position (slightly between incident and hospital)
    final ambulanceLoc = LatLng(
      incidentLoc.latitude +
          (hospitalLoc.latitude - incidentLoc.latitude) * 0.1,
      incidentLoc.longitude +
          (hospitalLoc.longitude - incidentLoc.longitude) * 0.1,
    );

    final List<LatLng> routePoints = [incidentLoc, hospitalLoc];

    setState(() {
      _mapMarkers = [
        _buildMarker(
          point: ambulanceLoc,
          color: primaryRed,
          icon: Icons.medical_services_rounded,
          label: 'AMBULANCE',
          pulse: true,
        ),
        _buildMarker(
          point: incidentLoc,
          color: primaryRed,
          icon: Icons.warning_amber_rounded,
          label: 'INCIDENT',
        ),
        _buildMarker(
          point: hospitalLoc,
          color: primaryRed,
          icon: Icons.local_hospital_rounded,
          label: 'Jinnah Hospital',
        ),
      ];

      _mapPolylines = [
        Polyline(
          points: routePoints,
          color: const Color(0xFFC62828),
          strokeWidth: 4,
          isDotted: true,
        ),
      ];
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final bounds = LatLngBounds.fromPoints(routePoints);
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(50),
        ),
      );
    });
  }

  // ─── Live Driver Map Update ────────────────────────────────────────────────
  void _updateMapWithLiveDriver(LatLng driverPos) {
    if (_activeCase == null || !mounted) return;

    final incidentLoc = LatLng(
      (_activeCase['location']?['coordinates']?[1] as num?)?.toDouble() ??
          24.8607,
      (_activeCase['location']?['coordinates']?[0] as num?)?.toDouble() ??
          67.0011,
    );

    // ✅ FIX: Always use hospital coordinates from the incident data
    // The driver tracking screen uses widget.incident.hospitalLatitude/Longitude
    // Make sure we're using the EXACT same logic
    LatLng hospitalLoc;
    final hLat = _activeCase['hospitalLatitude'];
    final hLng = _activeCase['hospitalLongitude'];

    if (hLat != null && hLng != null) {
      hospitalLoc = LatLng((hLat as num).toDouble(), (hLng as num).toDouble());
    } else {
      // Try to get from selectedHospital field if available
      final selLat = _activeCase['selectedHospitalLatitude'];
      final selLng = _activeCase['selectedHospitalLongitude'];
      if (selLat != null && selLng != null) {
        hospitalLoc =
            LatLng((selLat as num).toDouble(), (selLng as num).toDouble());
      } else {
        // Fallback to Jinnah Hospital (but this shouldn't happen with proper data)
        hospitalLoc = const LatLng(24.8933, 67.0641);
      }
    }

    setState(() {
      _mapMarkers = [
        // 🚑 Live Ambulance
        _buildMarker(
          point: driverPos,
          color: primaryRed,
          icon: Icons.medical_services_rounded,
          label: 'AMBULANCE',
          pulse: true,
        ),
        // 📍 Incident
        _buildMarker(
          point: incidentLoc,
          color: primaryRed,
          icon: Icons.warning_amber_rounded,
          label: 'INCIDENT',
        ),
        // 🏥 Hospital - Now using correct coordinates
        _buildMarker(
          point: hospitalLoc,
          color: primaryRed,
          icon: Icons.local_hospital_rounded,
          label: 'Jinnah Hospital',
        ),
      ];

      // ✅ FIX: Show proper route - driver to hospital when transporting
      final currentStatus = _liveDriverStatus.isNotEmpty
          ? _liveDriverStatus
          : (_activeCase['status']?.toString().toLowerCase() ?? '');

      final isTransporting = currentStatus == 'transporting' ||
          currentStatus == 'delivered' ||
          _activeCase['status']?.toString().toLowerCase() == 'transporting';

      if (isTransporting) {
        // When transporting: Show path from incident → driver → hospital
        // Or driver → hospital if already moving
        _mapPolylines = [
          // Completed path: incident → driver (where driver has been)
          Polyline(
            points: [incidentLoc, driverPos],
            color: primaryRed.withOpacity(0.6),
            strokeWidth: 4,
          ),
          // Upcoming path: driver → hospital
          Polyline(
            points: [driverPos, hospitalLoc],
            color: primaryRed.withOpacity(0.8),
            strokeWidth: 4,
            isDotted: true,
          ),
        ];
      } else {
        // Before pickup: Show driver → incident → hospital (future)
        _mapPolylines = [
          // Driver to incident
          Polyline(
            points: [driverPos, incidentLoc],
            color: primaryRed.withOpacity(0.6),
            strokeWidth: 4,
          ),
          // Future path: incident to hospital (dotted)
          Polyline(
            points: [incidentLoc, hospitalLoc],
            color: primaryRed.withOpacity(0.3),
            strokeWidth: 3,
            isDotted: true,
          ),
        ];
      }
    });

    // ✅ FIX: Better camera following logic
    // Only re-fit camera occasionally to avoid jitter
    if (_lastDriverUpdate == null ||
        DateTime.now().difference(_lastDriverUpdate!).inSeconds > 3) {
      try {
        final currentStatus = _liveDriverStatus.isNotEmpty
            ? _liveDriverStatus
            : (_activeCase['status']?.toString().toLowerCase() ?? '');

        final isTransporting =
            currentStatus == 'transporting' || currentStatus == 'delivered';

        if (isTransporting) {
          // When transporting, show driver + hospital
          _mapController.fitCamera(
            CameraFit.bounds(
              bounds: LatLngBounds.fromPoints([driverPos, hospitalLoc]),
              padding: const EdgeInsets.all(70),
              maxZoom: 15.0,
            ),
          );
        } else {
          // Before pickup, show incident + driver
          _mapController.fitCamera(
            CameraFit.bounds(
              bounds: LatLngBounds.fromPoints([incidentLoc, driverPos]),
              padding: const EdgeInsets.all(70),
              maxZoom: 15.0,
            ),
          );
        }
      } catch (e) {
        debugPrint('Citizen map camera fit error: $e');
      }
    }
  }

  Marker _buildMarker({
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
            border: Border.all(color: white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: color.withOpacity(0.4),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(icon, color: white, size: 20),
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
                color: white, fontSize: 8, fontWeight: FontWeight.bold),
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

  Widget _buildAiVerificationBadge(dynamic score) {
    final int scoreVal = (score is num) ? score.toInt() : 0;
    final bool isVerified = scoreVal >= 50;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isVerified
            ? primaryRed.withOpacity(0.08)
            : Colors.grey.withOpacity(0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isVerified
              ? primaryRed.withOpacity(0.3)
              : Colors.grey.withOpacity(0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isVerified ? Icons.verified_user_rounded : Icons.gpp_maybe_rounded,
            size: 11,
            color: isVerified ? primaryRed : Colors.grey,
          ),
          const SizedBox(width: 4),
          Text(
            isVerified
                ? 'VERIFIED BY AI ($scoreVal%)'
                : 'NOT VERIFIED BY AI ($scoreVal%)',
            style: TextStyle(
              color: isVerified ? primaryRed : Colors.grey,
              fontSize: 8.5,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }

  void _startInterpolation(LatLng target) {
    _interpolationTimer?.cancel();

    LatLng start = _interpolatedDriverLocation ?? _liveDriverLocation ?? target;
    _liveDriverLocation = target; // Update the reference location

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
          _lastDriverUpdate = DateTime.now();
        });

        _updateMapWithLiveDriver(newPos);
      } catch (e) {
        debugPrint('Interpolation error: $e');
      }
    });
  }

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

  void _fitCameraToRoute(List<LatLng> points) {
    if (points.isEmpty) return;

    final bounds = LatLngBounds.fromPoints(points);

    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds(
          LatLng(bounds.south - 0.01, bounds.west - 0.01),
          LatLng(bounds.north + 0.01, bounds.east + 0.01),
        ),
        padding: const EdgeInsets.all(50),
      ),
    );
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  String _getFormattedDate() {
    return DateFormat('EEEE, MMMM d, yyyy').format(DateTime.now());
  }

  List<dynamic> _getFilteredCases() {
    if (_selectedFilter == 'All') return _allCases;
    return _allCases.where((c) {
      final status = (c['status'] ?? 'Pending').toLowerCase();
      final filter = _selectedFilter.toLowerCase();
      if (filter == 'in progress') {
        return ['in progress', 'transporting', 'assigned'].contains(status);
      }
      if (filter == 'resolved') {
        return ['resolved', 'admitted', 'delivered'].contains(status);
      }
      return status.contains(filter);
    }).toList();
  }

  int _getActiveCasesCount() {
    return _allCases.where((c) {
      final status = (c['status'] ?? '').toLowerCase();
      return [
        'approved',
        'assigned',
        'enroute',
        'en_route',
        'arrived',
        'in progress',
        'in_progress',
        'transporting',
        'picked_up'
      ].contains(status);
    }).length;
  }

  int _getResolvedCasesCount() {
    return _allCases.where((c) {
      final status = (c['status'] ?? '').toLowerCase();
      return ['resolved', 'admitted', 'delivered'].contains(status);
    }).length;
  }

  Future<void> _logout() async {
    await context.read<AuthProvider>().logout();
  }

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(_tr('Logout'), style: const TextStyle(color: textDark)),
        content: Text(_tr('Are you sure you want to logout?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_tr('Cancel'), style: const TextStyle(color: textMedium)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _logout();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryRed,
              foregroundColor: white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(_tr('Logout')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: primaryRed,
      statusBarIconBrightness: Brightness.light,
    ));

    return Scaffold(
      backgroundColor: backgroundGrey,
      body: RefreshIndicator(
        color: primaryRed,
        backgroundColor: white,
        onRefresh: _loadCases,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            _buildAppBar(),
            SliverToBoxAdapter(child: _buildUserGreeting(context)),
            SliverToBoxAdapter(child: _buildMetricsCards()),
            if (_activeCase != null) ...[
              SliverToBoxAdapter(child: _buildActiveJourneyTracker()),
            ],
            SliverToBoxAdapter(child: _buildQuickActions(context)),
            SliverToBoxAdapter(child: _buildCasesHeader(context)),
            if (_isLoading)
              const SliverFillRemaining(
                child:
                    Center(child: CircularProgressIndicator(color: primaryRed)),
              )
            else
              _buildCasesList(context),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () =>
            NavigationService.navigateTo(RouteNames.userReportScreen),
        backgroundColor: primaryRed,
        child: const Icon(Icons.add_rounded, color: white),
      ),
    );
  }

  SliverAppBar _buildAppBar() {
    context.watch<LanguageProvider>();
    return SliverAppBar(
      pinned: true,
      expandedHeight: 60,
      backgroundColor: primaryRed,
      elevation: 0,
      automaticallyImplyLeading: false,
      title: Row(
        children: [
          GestureDetector(
            onTap: _showLogoutDialog,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      _user?['name']?.isNotEmpty == true
                          ? _user!['name'][0].toUpperCase()
                          : 'U',
                      style: const TextStyle(
                        color: primaryRed,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: const Color(0xFF4CAF50),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: white,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tr('Citizen Dashboard'),
                  style: const TextStyle(
                    color: white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _user?['email'] ?? 'user@example.com',
                  style: TextStyle(
                    color: white.withOpacity(0.8),
                    fontSize: 11,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
          // Language Toggle
          GestureDetector(
            onTap: () {
              context.read<LanguageProvider>().setLanguage(context.read<LanguageProvider>().isUrdu ? 'en' : 'ur');
            },
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: white.withOpacity(0.3)),
              ),
              alignment: Alignment.center,
              child: Text(
                context.watch<LanguageProvider>().isUrdu ? 'English' : 'اردو',
                style: const TextStyle(
                  color: white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
    );
  }

  Widget _buildUserGreeting(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: primaryRed,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tr(_getGreeting()),
                  style: const TextStyle(
                    color: white,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _user?['name'] ?? 'User',
                  style: const TextStyle(
                    color: white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _getFormattedDate(),
                  style: TextStyle(
                    color: white.withOpacity(0.8),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricsCards() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: _buildMetricCard(
              'Active',
              _getActiveCasesCount().toString(),
              Icons.trending_up,
              primaryRed,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: _buildMetricCard(
              'Resolved',
              _getResolvedCasesCount().toString(),
              Icons.check_circle_outline,
              const Color(0xFF4CAF50),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              color: textDark,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _tr(title),
            style: const TextStyle(
              color: textMedium,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveJourneyTracker() {
    if (_activeCase == null) return const SizedBox.shrink();
    final status = _activeCase!['status'] ?? 'pending';
    final hospital = _activeCase!['hospitalName'] ?? 'Unknown Hospital';

    // Use live driver status for richer timeline if available
    final driverStatus = _liveDriverStatus.isNotEmpty ? _liveDriverStatus : '';
    final isEnRoute = ['en_route', 'arrived', 'transporting', 'delivered']
        .contains(driverStatus);
    final isArrived =
        ['arrived', 'transporting', 'delivered'].contains(driverStatus);
    final isTransporting = ['transporting', 'delivered'].contains(driverStatus);
    final isDelivered = driverStatus == 'delivered';
    final liveStatusLabel = driverStatus == 'en_route'
        ? _tr('En Route to Scene')
        : driverStatus == 'arrived'
            ? _tr('Arrived at scene')
            : driverStatus == 'transporting'
                ? _tr('Transporting to Hospital')
                : driverStatus == 'delivered'
                    ? _tr('Delivered to Hospital')
                    : status.toLowerCase() == 'assigned'
                        ? _tr('Responder Assigned')
                        : _tr('Processing...');
    final eta = _liveDriverLocation != null ? _tr('Live Tracking') : '8 ${_tr('mins')}';

    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: primaryRed,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.location_on_rounded,
                    color: white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_tr('ACTIVE CASE TRACKING'),
                        style: TextStyle(
                          color: white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Case #${_activeCase!['id'] ?? 'INC001'}',
                        style: const TextStyle(
                          color: white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _liveDriverLocation != null
                              ? primaryRed
                              : successGreen,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _liveDriverLocation != null ? '🔴 LIVE' : 'ETA: $eta',
                        style: const TextStyle(
                          color: textDark,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // AI Verification Badge
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: _buildAiVerificationBadge(_activeCase?['aiDetectionScore']),
          ),

          Container(
            height: 200,
            decoration: BoxDecoration(border: Border.all(color: borderLight)),
            child: ClipRRect(
              borderRadius: BorderRadius.zero,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _interpolatedDriverLocation ??
                          _liveDriverLocation ??
                          _defaultLocation,
                      initialZoom: 13,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName:
                            'com.example.incident_reporting_app',
                        maxZoom: 19,
                      ),
                      PolylineLayer(polylines: _mapPolylines),
                      MarkerLayer(markers: _mapMarkers),
                    ],
                  ),
                  if (_liveDriverLocation == null)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black.withOpacity(0.35),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              color: white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                      color: primaryRed, strokeWidth: 2.5),
                                ),
                                const SizedBox(height: 12),
                                Text(_tr('Waiting for responder...'),
                                  style: const TextStyle(
                                      color: textDark,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600),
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

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(_tr('JOURNEY TIMELINE'),
                      style: TextStyle(
                          color: textLight,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5),
                    ),
                    if (_liveDriverLocation != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: primaryRed,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.circle, color: Colors.white, size: 6),
                            const SizedBox(width: 4),
                            Text(_tr('LIVE'),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1)),
                          ],
                        ),
                      ),
                  ],
                ),
                if (driverStatus.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: primaryRedLight,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: primaryRed.withOpacity(0.2)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.local_shipping_rounded,
                            color: primaryRed, size: 16),
                        const SizedBox(width: 8),
                        Text(
                          liveStatusLabel,
                          style: const TextStyle(
                              color: primaryRed,
                              fontSize: 12,
                              fontWeight: FontWeight.w700),
                        ),
                        if (_lastDriverUpdate != null) ...[
                          const Spacer(),
                          Text(_tr('just now'),
                              style: TextStyle(
                                  color: primaryRed.withOpacity(0.6),
                                  fontSize: 10)),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                _buildTimelineItem(
                  _tr('Incident Reported'),
                  _formatDate(_activeCase!['createdAt'] ?? ''),
                  true,
                  isFirst: true,
                ),
                _buildTimelineItem(
                  _tr('Responder Assigned'),
                  status != 'pending' ? _tr('Confirmed') : _tr('Pending'),
                  status != 'pending',
                ),
                _buildTimelineItem(
                  _tr('En Route to Scene'),
                  isEnRoute ? _tr('En Route') : _tr('Awaiting'),
                  isEnRoute ||
                      ['transporting', 'assigned', 'enroute', 'in progress']
                          .contains(status.toLowerCase()),
                ),
                _buildTimelineItem(
                  _tr('Patient Picked Up'),
                  isArrived ? _tr('At Scene') : _tr('Awaiting'),
                  isArrived || status.toLowerCase() == 'transporting',
                ),
                _buildTimelineItem(
                  _tr('Transporting to Hospital'),
                  isTransporting ? _tr('Live') : _tr('Awaiting'),
                  isTransporting || status.toLowerCase() == 'transporting',
                ),
                _buildTimelineItem(
                  _tr('Hospital Admitted'),
                  isDelivered || status.toLowerCase() == 'admitted'
                      ? _tr('Done')
                      : _tr('Expected'),
                  isDelivered || status.toLowerCase() == 'admitted',
                  isLast: true,
                ),
              ],
            ),
          ),

          if (status.toLowerCase() == 'admitted')
            Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: primaryRedLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: primaryRed.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: primaryRed,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      color: white,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_tr('Case Resolved'),
                          style: TextStyle(
                            color: textDark,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${_tr('Patient admitted to')} $hospital',
                          style: const TextStyle(
                            color: textMedium,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              CaseDetailScreen(incident: _activeCase!),
                        ),
                      );
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: primaryRed,
                    ),
                    child: Text(_tr('View Summary')),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTimelineItem(
    String title,
    String time,
    bool isCompleted, {
    bool isFirst = false,
    bool isLast = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            if (!isFirst)
              Container(
                width: 2,
                height: 20,
                color: isCompleted ? primaryRed : borderLight,
              ),
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: isCompleted ? primaryRed : borderLight,
                shape: BoxShape.circle,
                border: isCompleted ? null : Border.all(color: textLight),
              ),
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 40,
                color: isCompleted ? primaryRed : borderLight,
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: isFirst ? 0 : 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: isCompleted ? textDark : textLight,
                    fontSize: 13,
                    fontWeight:
                        isCompleted ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
                Text(
                  time,
                  style: TextStyle(
                    color: isCompleted ? textMedium : textLight,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _tr('Quick Actions').toUpperCase(),
            style: const TextStyle(
              color: textLight,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _buildActionButton(
                icon: Icons.add_circle_rounded,
                label: _tr('Report Incident').split(' ').first,
                color: primaryRed,
                onTap: () =>
                    NavigationService.navigateTo(RouteNames.userReportScreen),
              ),
              const SizedBox(width: 12),
              _buildActionButton(
                icon: Icons.list_alt_rounded,
                label: _tr('My Cases'),
                color: textMedium,
                onTap: () => _scrollToCases(),
              ),
              const SizedBox(width: 12),
              _buildActionButton(
                icon: Icons.contact_phone_rounded,
                label: _tr('Help'),
                color: textMedium,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const HelpScreen()),
                ),
              ),
              const SizedBox(width: 12),
              _buildActionButton(
                icon: Icons.map_rounded,
                label: _tr('Track'),
                color: _activeCase != null ? primaryRed : textLight,
                onTap: _activeCase != null ? () => _scrollToTracker() : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    VoidCallback? onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: color == primaryRed ? primaryRedLight : backgroundGrey,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                color: color,
                size: 22,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _scrollToCases() {}
  void _scrollToTracker() {}

  Widget _buildCasesHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(_tr('MY CASES'),
                style: TextStyle(
                  color: textLight,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: primaryRedLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_getFilteredCases().length}',
                  style: const TextStyle(
                    color: primaryRed,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderLight),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedFilter,
                    icon: const Icon(Icons.arrow_drop_down,
                        size: 16, color: textMedium),
                    style: const TextStyle(fontSize: 12, color: textDark),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _selectedFilter = value);
                      }
                    },
                    items: _filters.map((filter) {
                      return DropdownMenuItem(
                        value: filter,
                        child: Text(_tr(filter)),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(
                  color: white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderLight),
                ),
                child: Row(
                  children: [
                    _buildViewToggleButton(Icons.grid_view_rounded, true),
                    _buildViewToggleButton(Icons.list_rounded, false),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildViewToggleButton(IconData icon, bool isGrid) {
    final isSelected = (isGrid && _isGridView) || (!isGrid && !_isGridView);

    return GestureDetector(
      onTap: () => setState(() => _isGridView = isGrid),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: isSelected ? primaryRedLight : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(
          icon,
          size: 16,
          color: isSelected ? primaryRed : textMedium,
        ),
      ),
    );
  }

  Widget _buildCasesList(BuildContext context) {
    final filteredCases = _getFilteredCases();

    if (filteredCases.isEmpty) {
      return SliverToBoxAdapter(
        child: Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(40),
          decoration: BoxDecoration(
            color: white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              Icon(
                Icons.inbox_rounded,
                size: 48,
                color: textLight.withOpacity(0.5),
              ),
              const SizedBox(height: 16),
              Text(_tr('No cases found'),
                style: TextStyle(
                  color: textDark,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(_tr('Tap + to report a new incident'),
                style: TextStyle(
                  color: textLight,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_isGridView) {
      return SliverPadding(
        padding: const EdgeInsets.all(16),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 0.9,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) => _buildCaseGridCard(filteredCases[index]),
            childCount: filteredCases.length,
          ),
        ),
      );
    }

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) => FadeTransition(
          opacity: _fadeAnim,
          child: _buildCaseListCard(filteredCases[index]),
        ),
        childCount: filteredCases.length,
      ),
    );
  }

  Widget _buildCaseListCard(Map<String, dynamic> incident) {
    final status = incident['status'] ?? 'Pending';
    final category = incident['category'] ?? 'Incident';
    final date = _formatDate(incident['createdAt']);
    final isActive = ['in progress', 'transporting', 'assigned']
        .contains(status.toLowerCase());

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => CaseDetailScreen(incident: incident)),
      ),
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: white,
          borderRadius: BorderRadius.circular(16),
          border: isActive ? Border.all(color: primaryRed, width: 1.5) : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: primaryRedLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.warning_rounded,
                color: primaryRed,
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    category,
                    style: const TextStyle(
                      color: textDark,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    date,
                    style: const TextStyle(
                      color: textLight,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _buildAiVerificationBadge(incident['aiDetectionScore']),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _getStatusColor(status).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                      color: _getStatusColor(status),
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: textLight,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCaseGridCard(Map<String, dynamic> incident) {
    final status = incident['status'] ?? 'Pending';
    final category = incident['category'] ?? 'Incident';

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => CaseDetailScreen(incident: incident)),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: primaryRedLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.warning_rounded,
                color: primaryRed,
                size: 20,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              category,
              style: const TextStyle(
                color: textDark,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              _formatDate(incident['createdAt']),
              style: const TextStyle(
                color: textLight,
                fontSize: 10,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _getStatusColor(status).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                status,
                style: TextStyle(
                  color: _getStatusColor(status),
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'resolved':
      case 'admitted':
      case 'delivered':
        return successGreen;
      case 'in progress':
      case 'transporting':
      case 'assigned':
      case 'enroute':
        return primaryRed;
      case 'pending':
      default:
        return textMedium;
    }
  }

  String _formatDate(String? isoDate) {
    if (isoDate == null) return '—';
    try {
      return DateFormat('dd MMM yyyy · hh:mm a')
          .format(DateTime.parse(isoDate).toLocal());
    } catch (_) {
      return isoDate;
    }
  }
}

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  String _tr(BuildContext context, String key) =>
      context.read<LanguageProvider>().tr(key);

  static const Color primaryRed = Color(0xFFC62828);
  static const Color primaryRedLight = Color(0xFFFFEBEE);
  static const Color white = Colors.white;
  static const Color backgroundGrey = Color(0xFFF5F5F5);
  static const Color textDark = Color(0xFF212121);
  static const Color textMedium = Color(0xFF757575);
  static const Color textLight = Color(0xFF9E9E9E);
  static const Color borderLight = Color(0xFFEEEEEE);

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return Scaffold(
      backgroundColor: backgroundGrey,
      appBar: AppBar(
        backgroundColor: primaryRed,
        foregroundColor: white,
        elevation: 0,
        title: Text(_tr(context, 'Help & Support'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildEmergencyContacts(context),
          const SizedBox(height: 20),
          _buildFrequentlyAskedQuestions(context),
          const SizedBox(height: 20),
          _buildSafetyGuidelines(context),
          const SizedBox(height: 20),
          _buildContactSupport(context),
        ],
      ),
    );
  }

  Widget _buildEmergencyContacts(BuildContext context) {
    final contacts = [
      {
        'name': 'Ambulance',
        'number': '115',
        'icon': Icons.local_hospital_rounded
      },
      {'name': 'Police', 'number': '15', 'icon': Icons.local_police_rounded},
      {
        'name': 'Fire Brigade',
        'number': '16',
        'icon': Icons.fire_truck_rounded
      },
      {'name': 'Rescue', 'number': '1122', 'icon': Icons.emergency_rounded},
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr(context, 'EMERGENCY CONTACTS'),
            style: TextStyle(
              color: textLight,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 16),
          ...contacts.map((c) => _buildContactTile(context, c)),
        ],
      ),
    );
  }

  Widget _buildContactTile(BuildContext context, Map<String, dynamic> contact) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: primaryRedLight,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(contact['icon'], color: primaryRed, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tr(context, contact['name']),
                  style: const TextStyle(
                    color: textDark,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  contact['number'],
                  style: const TextStyle(
                    color: primaryRed,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: const BoxDecoration(
              color: white,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.phone_rounded,
              color: primaryRed,
              size: 18,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFrequentlyAskedQuestions(BuildContext context) {
    final faqs = [
      {
        'q': 'How do I report an incident?',
        'a':
            'Tap the + button on dashboard, fill in the details, add photos, and submit.',
      },
      {
        'q': 'Can I track my case?',
        'a':
            'Yes, active cases appear at the top of dashboard with live tracking map.',
      },
      {
        'q': 'What if my location is wrong?',
        'a':
            'Use the refresh location button on the report screen to update GPS.',
      },
      {
        'q': 'How will I know when help arrives?',
        'a':
            'You\'ll receive real-time updates and can track responder on the map.',
      },
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr(context, 'FREQUENTLY ASKED QUESTIONS'),
            style: TextStyle(
              color: textLight,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 16),
          ...faqs.map((faq) => _buildFaqTile(context, faq)),
        ],
      ),
    );
  }

  Widget _buildFaqTile(BuildContext context, Map<String, String> faq) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundGrey,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 4,
                decoration: const BoxDecoration(
                  color: primaryRed,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr(context, faq['q']!),
                  style: const TextStyle(
                    color: textDark,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Text(
              _tr(context, faq['a']!),
              style: const TextStyle(
                color: textMedium,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSafetyGuidelines(BuildContext context) {
    final guidelines = [
      {
        'icon': Icons.safety_check_rounded,
        'text': 'Stay at a safe distance from incident'
      },
      {
        'icon': Icons.people_rounded,
        'text': 'Clear the area for emergency vehicles'
      },
      {
        'icon': Icons.camera_alt_rounded,
        'text': 'Take clear photos from multiple angles'
      },
      {
        'icon': Icons.description_rounded,
        'text': 'Provide accurate description of situation'
      },
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr(context, 'SAFETY GUIDELINES'),
            style: TextStyle(
              color: textLight,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 16),
          ...guidelines.map((g) => _buildGuidelineItem(context, g)),
        ],
      ),
    );
  }

  Widget _buildGuidelineItem(BuildContext context, Map<String, dynamic> guideline) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: primaryRedLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(guideline['icon'], color: primaryRed, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _tr(context, guideline['text']),
              style: const TextStyle(
                color: textDark,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactSupport(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: primaryRed,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(_tr(context, 'Need more help?'),
                  style: const TextStyle(
                    color: white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(_tr(context, 'Contact our support team'),
                  style: const TextStyle(
                    color: white,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: white,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.support_agent_rounded,
              color: primaryRed,
              size: 24,
            ),
          ),
        ],
      ),
    );
  }
}
