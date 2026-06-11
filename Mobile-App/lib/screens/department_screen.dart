import 'dart:math';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:incident_reporting_app/models/incident_model.dart';
import 'package:incident_reporting_app/constants/route_names.dart';
import 'package:incident_reporting_app/services/api_service.dart';
import 'package:incident_reporting_app/services/navigation_service.dart';
import 'package:incident_reporting_app/services/socket_service.dart';
import 'package:incident_reporting_app/services/notification_service.dart';
import 'package:shimmer/shimmer.dart';
import 'package:lottie/lottie.dart' hide Marker;
import 'package:flutter_animate/flutter_animate.dart';
import 'package:incident_reporting_app/services/incident_service.dart';
import 'package:incident_reporting_app/services/dashboard_service.dart';
import 'package:incident_reporting_app/services/user_service.dart';
import 'package:incident_reporting_app/services/auth_service.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:intl/intl.dart';
import 'package:incident_reporting_app/screens/department_tracking_screen.dart';
import 'package:incident_reporting_app/widgets/location_text.dart';
import 'package:incident_reporting_app/provider/language_provider.dart';
import 'package:provider/provider.dart';

// ─── Theme Constants (Unified Red & White — same as AdminDashboard) ─────────
const Color primaryRed = Color(0xFFC62828);
const Color primaryRedLight = Color(0xFFFFEBEE);
const Color white = Colors.white;
const Color backgroundGrey = Color(0xFFF5F5F5);
const Color textDark = Color(0xFF212121);
const Color textMedium = Color(0xFF757575);
const Color textLight = Color(0xFF9E9E9E);
const Color borderLight = Color(0xFFEEEEEE);
const Color successGreen = Color(0xFFC62828);
const Color warningOrange = Color(0xFFC62828); // Standardized to red

// ─── Driver Location Model ─────────────────────────────────────────────────
class DriverLocation {
  final String id;
  final String name;
  final String department;
  final LatLng location;
  final String status;
  final String? assignedIncidentId;
  final String? phone;

  const DriverLocation({
    required this.id,
    required this.name,
    required this.department,
    required this.location,
    required this.status,
    this.assignedIncidentId,
    this.phone,
  });

  void operator [](String other) {}
}

class DepartmentDashboard extends StatefulWidget {
  final String? departmentName;

  const DepartmentDashboard({
    super.key,
    this.departmentName,
  });

  @override
  State<DepartmentDashboard> createState() => _DepartmentDashboardState();
}

class _DepartmentDashboardState extends State<DepartmentDashboard>
    with TickerProviderStateMixin {
  String _tr(String key) => context.read<LanguageProvider>().tr(key);

  LanguageProvider get lang => context.watch<LanguageProvider>();
  late AnimationController _pulseController;
  late AnimationController _animController;
  late TabController _tabController; // Added manual TabController
  late MapController _mapController;
  Animation<double> _fadeAnim = const AlwaysStoppedAnimation<double>(1.0);
  final Map<String, Map<String, dynamic>> _incidentRankings = {};

  bool _isLoading = false;
  int _selectedTabIndex = 0;
  String _searchQuery = '';
  String _selectedFilter = 'all';
  List<String> _selectedIncidents = [];
  bool _showApprovalBanner = false;
Incident? _latestApprovedIncident;

// Add these to your state variables
bool _showPriorityBanner = false;
Map<String, dynamic>? _priorityBannerData;

bool _showInfoBanner = false;
Map<String, dynamic>? _infoBannerData;

bool _showSuccessBanner = false;
  Map<String, dynamic>? _successBannerData;

  Timer? _alertPollTimer;              // 🔔 polling fallback
  StreamSubscription? _fcmSubscription; // 🔔 FCM fallback

  // Direct Emergency Form Controllers
  final TextEditingController _directLocationController = TextEditingController();
  final TextEditingController _directDescriptionController = TextEditingController();
  bool _isSubmittingDirect = false;

  // Map
  DriverLocation? _selectedDriver;
  String? _selectedDriverId;
  String? _selectedDriverName;
  static const LatLng _karachiCenter = LatLng(24.8607, 67.0011);

  // Data
  List<Incident> activeIncidents = [];
  List<Map<String, dynamic>> drivers = [];
  List<DriverLocation> driverLocations = [];
  Map<String, dynamic> departmentStats = {};
  String _actualDepartmentName = 'Loading...';

  // Computed getters
  // Computed getters for Unified Portfolio
  int get totalToday => departmentStats['completedToday'] ?? 0;
  int get totalLifetime => departmentStats['totalAssigned'] ?? 0;
  int get pendingAssignment => 
      activeIncidents.where((i) => i.status == 'pending' || i.status == 'approved' || i.status == 'assigned').length;
  int get inProgress => 
      activeIncidents.where((i) => i.status == 'in_progress').length;
  int get completed => totalToday;
  int get avgResponseTime => departmentStats['avgResponseTime'] ?? 12;

  // Real-time Fleet Status (Synchronized with calculatedStatus from backend)
  int get fleetAvailable => drivers.where((d) => d['calculatedStatus'] == 'AVAILABLE').length;
  int get fleetOnDuty => drivers.where((d) => d['calculatedStatus'] == 'BUSY').length;
  int get fleetOffline => drivers.where((d) => d['calculatedStatus'] == 'OFFLINE').length;
  int get activeDrivers => fleetAvailable + fleetOnDuty;

  bool get hasAlerts => pendingAssignment > 5;
@override
void initState() {
  super.initState();
  _pulseController = AnimationController(
    duration: const Duration(seconds: 2),
    vsync: this,
  )..repeat();

  _tabController = TabController(length: 4, vsync: this);
  _tabController.addListener(() {
    if (mounted) setState(() => _selectedTabIndex = _tabController.index);
  });

  _animController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  _mapController = MapController();
  
  // Check vibration availability
  _checkVibration();
  
  // Initialize socket first
  SocketService.initialize();
  
  // Then load user department
  _loadUserDepartmentWithVerification();
  
  _directLocationController.addListener(_onLocationChanged);
  _startAlertPolling(); // 🔔 polling fallback
  _subscribeFcm();      // 🔔 FCM fallback
}

bool _mapTriggered = false;
void _onLocationChanged() {
  final text = _directLocationController.text.toLowerCase();
  if (text.contains('gulshan-e-iqbal') && !_mapTriggered) {
    _mapTriggered = true;
    _showManualLocationMap();
    
    // Reset trigger after some time to allow re-triggering if needed
    Future.delayed(const Duration(minutes: 5), () {
      _mapTriggered = false;
    });
  }
}

@override
void dispose() {
  _alertPollTimer?.cancel();
  _fcmSubscription?.cancel();
  _pulseController.dispose();
  _animController.dispose();
  _tabController.dispose();
  _directLocationController.dispose();
  _directDescriptionController.dispose();
  SocketService.removeDepartmentListeners();
  super.dispose();
}

Future<void> _checkVibration() async {
  try {
    HapticFeedback.lightImpact();
    print('✅ Vibration is available');
  } catch (e) {
    print('⚠️ Vibration not available: $e');
  }
}

/// 🔔 Poll every 10 seconds for new approved incidents (fallback when socket times out)
void _startAlertPolling() {
  _alertPollTimer = Timer.periodic(const Duration(seconds: 10), (_) async {
    if (!mounted) return;
    try {
      // Just silently refresh active incidents
      final result = await DashboardService.getDepartmentDashboard();
      if (result['success'] == true && mounted) {
        final data = result['data'];
        final incidentsRaw = data?['activeIncidents'] ?? data?['incidents'] ?? [];
        if (incidentsRaw is List && incidentsRaw.isNotEmpty) {
          final incidents = (incidentsRaw as List)
              .map((i) { try { return Incident.fromJson(Map<String, dynamic>.from(i)); } catch(_) { return null; } })
              .whereType<Incident>().toList();
          final before = activeIncidents.length;
          if (mounted) setState(() => activeIncidents = incidents);
          // New incident arrived?
          if (incidents.length > before && before > 0 && mounted) {
            setState(() {
              _showApprovalBanner = true;
              _latestApprovedIncident = incidents.first;
            });
            _triggerVibration(type: 'heavy');
            Future.delayed(const Duration(seconds: 8), () {
              if (mounted) setState(() => _showApprovalBanner = false);
            });
          }
        }
      }
    } catch (e) {
      // silent
    }
  });
}

/// 🔔 FCM foreground stream — fires immediately when any push arrives
void _subscribeFcm() {
  _fcmSubscription = NotificationService.onFcmMessage.listen((data) {
    print('🔔 FCM received on department screen: $data');
    if (!mounted) return;
    // Refresh active incidents immediately
    _loadUserDepartmentWithVerification();
  });
}


// In _DepartmentDashboardState class, add this new method to handle auto-assignment

Future<void> _autoAssignToClosestDriver(Incident incident) async {
  try {
    // Get available drivers in this department
    final availableDrivers = drivers.where((driver) {
      final driverStatus = driver['status']?.toString().toUpperCase();
      return driverStatus == 'AVAILABLE' || driverStatus == 'ACTIVE';
    }).toList();

    if (availableDrivers.isEmpty) {
      print('⚠️ No available drivers in ${_actualDepartmentName} for auto-assignment');
      
      // Show warning in department dashboard
      _showSnack(
        '⚠️ No available drivers in your department. Incident added to pending list.',
        warningOrange,
      );
      
      // Keep incident in active list for manual assignment later
      setState(() {
        if (!activeIncidents.any((i) => i.id == incident.id)) {
          activeIncidents.insert(0, incident);
        }
      });
      return;
    }

    // Find closest driver to incident location
    DriverLocation? closestDriver;
    double minDistance = double.infinity;
    
    final incLat = incident.location.latitude ?? 24.8607;
    final incLng = incident.location.longitude ?? 67.0011;

    for (final driver in driverLocations) {
      if (availableDrivers.any((d) => d['_id'] == driver.id)) {
        final dist = _calculateDistance(
          driver.location.latitude,
          driver.location.longitude,
          incLat,
          incLng,
        );
        if (dist < minDistance) {
          minDistance = dist;
          closestDriver = driver;
        }
      }
    }

    if (closestDriver == null) {
      print('⚠️ Could not determine closest driver');
      return;
    }

    print('🚗 Auto-assigning incident ${incident.id} to closest driver: ${closestDriver.name}');
    print('📏 Distance: ${minDistance.toStringAsFixed(2)} km');

    // Assign to the closest driver
    await IncidentService.assignDriver(
      incident,
      closestDriver.id,
      _actualDepartmentName,
    );

    // Remove from active incidents list
    setState(() {
      activeIncidents.removeWhere((i) => i.id == incident.id);
    });

    // Show success message
    _showSnack(
      '✅ Incident auto-assigned to ${closestDriver.name}',
      successGreen,
    );

    // The driver will receive notification via socket
    // No need to do anything else

  } catch (e) {
    print('❌ Error in auto-assignment: $e');
    _showSnack('Error assigning driver: $e', primaryRed);
  }
}


void _initSocketListeners() {
  SocketService.joinDepartmentRoom(_actualDepartmentName);

  // ── NEW INCIDENT APPROVED ──────────────────────────────────────────
  SocketService.onIncidentApproved((data) {
    print('🚨 SOCKET: incidentApproved received!');
    try {
      final incident = Incident.fromJson(data);
      
      // Check if this incident is for our department (based on ranking)
      // The backend should include department info in the data
      final assignedDepartment = data['assignedDepartment'] ?? _actualDepartmentName;
      
      if (assignedDepartment == _actualDepartmentName) {
        // This incident is for our department - auto-assign to closest driver
        _autoAssignToClosestDriver(incident);
        
        // Show banner in department dashboard
        if (mounted) {
          setState(() {
            _showApprovalBanner = true;
            _latestApprovedIncident = incident;
          });
          
          _showIncidentSnackbar(incident);
          _triggerVibration(type: 'heavy');
          
          Future.delayed(const Duration(seconds: 8), () {
            if (mounted) setState(() => _showApprovalBanner = false);
          });
        }
      } else {
        // Incident for another department - just show info
        print('📢 Incident assigned to $assignedDepartment, not our department');
      }
      
    } catch (e) {
      print('⚠️ Socket parse error: $e');
    }
  });

  // ── INCIDENT AVAILABLE (for ranking info) ──────────────────────────
  SocketService.onIncidentAvailable((data) {
    print('📊 SOCKET: incidentAvailable received: $data');
    
    if (!mounted) return;
    
    final incidentId = data['incidentId']?.toString();
    if (incidentId == null) return;

    setState(() {
      _incidentRankings[incidentId] = {
        'rank': data['yourRank'],
        'eta': data['yourBestETA'],
        'distances': data['distances'],
        'priorityWindow': data['priorityWindow'],
      };
    });

    // Show banner based on rank
    if (data['yourRank'] == 1) {
      showPriorityBanner(
        incidentId: incidentId,
        message: '🎯 Your department is closest! Auto-assigning to nearest driver...',
        eta: data['yourBestETA']?.toDouble() ?? 0,
      );
      _triggerVibration(type: 'heavy');
    } else {
      showInfoBanner(
        incidentId: incidentId,
        message: 'New incident available (Rank #${data['yourRank']}) - Another department is closer',
        color: primaryRed,
      );
      _triggerVibration(type: 'light');
    }
  });

  // ── DRIVER ASSIGNED (confirmation) ─────────────────────────────────
  SocketService.onDriverAssigned((data) {
    print('✅ SOCKET: driverAssigned received: $data');
    
    if (!mounted) return;
    
    final incidentId = data['incidentId']?.toString();
    final driverName = data['driverName']?.toString();
    
    if (incidentId != null) {
      setState(() {
        activeIncidents.removeWhere((i) => i.id == incidentId);
        _incidentRankings.remove(incidentId);
      });
      
      showSuccessBanner(
        incidentId: incidentId,
        message: '✅ Driver $driverName has accepted the incident',
        driverName: driverName,
      );
    }
  });
}

// ─── PRIORITY BANNER (Premium Gradient - You're closest) ──────────────────
void showPriorityBanner({
  required String incidentId,
  required String message,
  required double eta,
}) {
  if (!mounted) return;
  
  // Clear any existing banners
  ScaffoldMessenger.of(context).clearMaterialBanners();
  
  // Show as MaterialBanner for better positioning
  ScaffoldMessenger.of(context).showMaterialBanner(
    MaterialBanner(
      content: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Colors.white, Colors.white70],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                    child: const Icon(
                      Icons.stars_rounded,
                      color: primaryRed,
                      size: 18,
                    ),
                ),
                const SizedBox(width: 10),
                Text(_tr('PRIORITY ACCESS'),
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              message,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.timer_rounded, color: Colors.white, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    'ETA: ${(eta/60).toStringAsFixed(1)} min',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      leading: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          gradient: const RadialGradient(
            colors: [Colors.white54, Colors.white12],
            center: Alignment.center,
            radius: 0.8,
          ),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              return Transform.scale(
                scale: 1.0 + 0.1 * _pulseController.value,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.bolt_rounded,
                    color: primaryRed,
                    size: 28,
                  ),
                ),
              );
            },
          ),
        ),
      ),
      backgroundColor: primaryRed, // Red theme
      elevation: 8,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      actions: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            boxShadow: [
              BoxShadow(
                color: Colors.white.withOpacity(0.3),
                blurRadius: 8,
                spreadRadius: 0,
              ),
            ],
          ),
          child: TextButton(
            onPressed: () {
              ScaffoldMessenger.of(context).hideCurrentMaterialBanner();
              setState(() => _selectedTabIndex = 0);
            },
            style: TextButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: primaryRed,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
            ),
            child: Text(_tr('VIEW INCIDENT'),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.2),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
            onPressed: () => ScaffoldMessenger.of(context).hideCurrentMaterialBanner(),
            padding: const EdgeInsets.all(8),
            constraints: const BoxConstraints(),
          ),
        ),
      ],
    ),
  );
  
  _triggerVibration(type: 'heavy');
}


// ─── INFO BANNER (Elegant Blue/Orange) ────────────────────────────────────
void showInfoBanner({
  required String incidentId,
  required String message,
  required Color color,
}) {
  if (!mounted) return;
  
  ScaffoldMessenger.of(context).clearMaterialBanners();
  
  // Determine gradient based on color
  final gradientColors = color == warningOrange 
      ? [const Color(0xFFF57C00), const Color(0xFFEF6C00)]
      : [const Color(0xFF1976D2), const Color(0xFF1565C0)];
  
  ScaffoldMessenger.of(context).showMaterialBanner(
    MaterialBanner(
      content: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
      leading: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.4),
              blurRadius: 8,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Center(
          child: Icon(
            color == warningOrange ? Icons.info_rounded : Icons.info_outline_rounded,
            color: Colors.white,
            size: 24,
          ),
        ),
      ),
      backgroundColor: color,
      elevation: 6,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      actions: [
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white.withOpacity(0.5), width: 1.5),
            borderRadius: BorderRadius.circular(20),
          ),
          child: TextButton(
            onPressed: () => ScaffoldMessenger.of(context).hideCurrentMaterialBanner(),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: Text(_tr('DISMISS'),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ],
    ),
  );
  
  _triggerVibration(type: 'light');
}


// ─── SUCCESS BANNER (Premium Green with Confetti Effect) ──────────────────
void showSuccessBanner({
  required String incidentId,
  required String message,
  String? driverName,
}) {
  if (!mounted) return;
  
  ScaffoldMessenger.of(context).clearMaterialBanners();
  
  ScaffoldMessenger.of(context).showMaterialBanner(
    MaterialBanner(
      content: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text('✅', style: TextStyle(fontSize: 14)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(_tr('ASSIGNMENT CONFIRMED'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              message,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
              softWrap: true,
            ),
            if (driverName != null) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.person_rounded, color: Colors.white, size: 14),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        driverName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      leading: Stack(
        alignment: Alignment.center,
        children: [
          // Animated rings
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              return Container(
                width: 56 + 10 * _pulseController.value,
                height: 56 + 10 * _pulseController.value,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withOpacity(0.3 - 0.1 * _pulseController.value),
                    width: 2,
                  ),
                ),
              );
            },
          ),
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [primaryRed, Color(0xFFB71C1C)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: primaryRed.withOpacity(0.5),
                  blurRadius: 12,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.check_circle_rounded,
                color: Colors.white,
                size: 32,
              ),
            ),
          ),
        ],
      ),
      backgroundColor: primaryRed, // Red theme
      elevation: 8,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      actions: [
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.white, Colors.white.withOpacity(0.9)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(30),
          ),
          child: TextButton(
            onPressed: () {
              ScaffoldMessenger.of(context).hideCurrentMaterialBanner();
              setState(() => _selectedTabIndex = 0);
            },
            style: TextButton.styleFrom(
              foregroundColor: primaryRed,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
            ),
            child: Text(_tr('VIEW CASE'),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ],
    ),
  );
  
  _triggerVibration(type: 'medium');
}



// ─── APPROVAL BANNER (Premium Orange - New Incident) ──────────────────────
Widget _buildApprovalBanner(Incident incident) {
  return GestureDetector(
    onTap: () {
      setState(() {
        _showApprovalBanner = false;
        _selectedTabIndex = 0;
      });
    },
    child: Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [primaryRed, Color(0xFFB71C1C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: primaryRed.withOpacity(0.4),
            blurRadius: 20,
            offset: const Offset(0, 8),
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        children: [
          // Top accent bar
          Container(
            height: 4,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
            ),
          ),
          
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Left animated icon
                AnimatedBuilder(
                  animation: _pulseController,
                  builder: (_, __) => Transform.scale(
                    scale: 1.0 + 0.1 * _pulseController.value,
                    child: Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: Text(
                              '🚨',
                              style: TextStyle(fontSize: 24),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),

                // Content
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_tr('NEW INCIDENT APPROVED'),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        incident.category ?? 'Incident',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_rounded,
                            color: Colors.white.withOpacity(0.8),
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              incident.location.address ?? 'Location unknown',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.9),
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Action buttons
                Column(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      child: TextButton(
                        onPressed: () {
                          setState(() {
                            _showApprovalBanner = false;
                            _selectedTabIndex = 0;
                          });
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: primaryRed,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(_tr('VIEW'),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () => setState(() => _showApprovalBanner = false),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 18,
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
    ),
  ).animate().slideY(begin: -1, duration: 400.ms).fadeIn();
}


// ─── SNACKBAR (Red - Bottom notification) ─────────────────────────────────
void _showIncidentSnackbar(Incident incident) {
  if (!mounted) return;
  
  ScaffoldMessenger.of(context).clearSnackBars();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 6),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      padding: EdgeInsets.zero,
      backgroundColor: Colors.transparent,
      elevation: 0,
      content: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFC62828), // primaryRed
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFC62828).withOpacity(0.4),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Top colored strip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.1),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text('🚨', style: TextStyle(fontSize: 14)),
                  ),
                  const SizedBox(width: 8),
                  Text(_tr('NEW CASE'),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
            
            // Main content
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          incident.category ?? 'Incident',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          incident.location.address,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.9),
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () {
                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      setState(() => _selectedTabIndex = 0);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(_tr('VIEW'),
                        style: TextStyle(
                          color: Color(0xFFC62828),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
void _triggerVibration({required String type}) {
  // Check if device can vibrate
  try {
    switch (type) {
      case 'heavy':
        HapticFeedback.heavyImpact();
        // Also add a longer vibration for critical alerts
        Future.delayed(const Duration(milliseconds: 200), () {
          HapticFeedback.heavyImpact();
        });
        break;
      case 'medium':
        HapticFeedback.mediumImpact();
        break;
      case 'light':
        HapticFeedback.lightImpact();
        break;
      default:
        HapticFeedback.selectionClick();
    }
    print('📳 Vibration triggered: $type');
  } catch (e) {
    print('⚠️ Vibration error: $e');
  }
}

// Add these banner methods:


  // Calculate distance between two coordinates in KM (Haversine formula)
double _calculateDistance(double lat1, double lng1, double lat2, double lng2) {
  const R = 6371.0; // Earth radius in km
  final dLat = (lat2 - lat1) * pi / 180;
  final dLng = (lng2 - lng1) * pi / 180;
  final a = sin(dLat / 2) * sin(dLat / 2) +
      cos(lat1 * pi / 180) * cos(lat2 * pi / 180) *
      sin(dLng / 2) * sin(dLng / 2);
  final c = 2 * atan2(sqrt(a), sqrt(1 - a));
  return R * c;
}

// Get nearest driver distance to an incident
String _getNearestDriverDistance(Incident incident) {
  if (driverLocations.isEmpty) return _tr('No drivers');
  
  final incLat = incident.location.latitude ?? 24.8607;
  final incLng = incident.location.longitude ?? 67.0011;

  double minDistance = double.infinity;
  String nearestDriver = '';

  for (final driver in driverLocations) {
    final dist = _calculateDistance(
      driver.location.latitude,
      driver.location.longitude,
      incLat,
      incLng,
    );
    if (dist < minDistance) {
      minDistance = dist;
      nearestDriver = driver.name;
    }
  }

  if (minDistance == double.infinity) return _tr('Unknown');
  
  final distStr = minDistance < 1
      ? '${(minDistance * 1000).round()}m'
      : '${minDistance.toStringAsFixed(1)}km';
  
  return '$distStr away · $nearestDriver';
}
// void _initSocketListeners() {
//   SocketService.joinOnConnect(_actualDepartmentName);

//   // New incident approved — race to assign!
//   SocketService.onIncidentApproved((data) {
//     print('🚨 Department received approval alert!');
//     try {
//       final incident = Incident.fromJson(data);
//       if (mounted) {
//         setState(() {
//           final exists = activeIncidents.any((i) => i.id == incident.id);
//           if (!exists) activeIncidents.insert(0, incident);
//           _showApprovalBanner = true;
//           _latestApprovedIncident = incident;
//         });
//         HapticFeedback.heavyImpact();
//         Future.delayed(const Duration(seconds: 8), () {
//           if (mounted) setState(() => _showApprovalBanner = false);
//         });
//       }
//     } catch (e) {
//       print('⚠️ Socket parse error: $e');
//     }
//   });

//   // Another department claimed it — remove from our list
//   SocketService.onIncidentClaimed((data) {
//     final incidentId = data['incidentId']?.toString();
//     final claimedBy = data['claimedBy']?.toString() ?? 'Another department';
    
//     if (incidentId != null && mounted) {
//       setState(() {
//         activeIncidents.removeWhere((i) => i.id == incidentId);
//       });
//       // Show "taken" snackbar only if WE didn't claim it
//       if (claimedBy != _actualDepartmentName) {
//         _showSnack('⚡ Incident taken by $claimedBy', textMedium);
//       }
//     }
//   });
// }
  // ─── Data Loading Methods ────────────────────────────────────────────────
 Future<void> _loadUserDepartmentWithVerification() async {
  try {
    print('🔍 Loading department with verification...');
    
    final userResult = await AuthService.getCurrentUser();
    
    if (userResult['success']) {
      final user = userResult['data'];
      
      // Get department - try multiple field names
      String? apiDepartment = user['department'];
      
      // Determine department from email first
      final email = user['email']?.toString().toLowerCase() ?? '';
      
      if (email.contains('chippa')) {
        apiDepartment = 'Chippa Ambulance';
      } else if (email.contains('edhi')) {
        apiDepartment = 'Edhi Foundation';
      } else if (email.contains('aman')) {
        apiDepartment = 'Aman Foundation';
      } else if (apiDepartment == null || apiDepartment.isEmpty) {
        apiDepartment = 'Emergency Department';
      }
      
      setState(() {
        _actualDepartmentName = apiDepartment ?? 'Emergency Department';
      });
      
      // Initialize socket listeners AFTER department is set
      _initSocketListeners();
      
      await _loadDashboardData();
      
    } else {
      // Fallback based on stored user
      final storedResult = await AuthService.getStoredUser();
      if (storedResult['success']) {
        final storedUser = storedResult['data'];
        final storedEmail = storedUser['email']?.toString().toLowerCase() ?? '';
        
        String fallbackDepartment = 'Emergency Department';
        
        if (storedEmail.contains('chippa')) {
          fallbackDepartment = 'Chippa Ambulance';
        } else if (storedEmail.contains('edhi')) {
          fallbackDepartment = 'Edhi Foundation';
        } else if (storedEmail.contains('aman')) {
          fallbackDepartment = 'Aman Foundation';
        }
        
        setState(() {
          _actualDepartmentName = fallbackDepartment;
        });
      } else {
        setState(() {
          _actualDepartmentName = widget.departmentName ?? 'Emergency Department';
        });
      }
      
      // Initialize socket listeners AFTER department is set
      _initSocketListeners();
      
      await _loadDashboardData();
    }
  } catch (e) {
    setState(() {
      _actualDepartmentName = widget.departmentName ?? 'Emergency Department';
    });
    
    // Initialize socket listeners even with fallback
    _initSocketListeners();
    
    await _loadDashboardData();
  }
}

  Future<void> _loadDashboardData() async {
  if (_actualDepartmentName.isEmpty) return;

  setState(() {
    _isLoading = true;
    _incidentRankings.clear();
  });

  try {
    // Load incidents
    final incidentResponse = await IncidentService.getIncidents();
    
    if (incidentResponse.success) {
      final allIncidents = incidentResponse.data;

      print('📊 Total incidents from API: ${allIncidents.length}');
      
      // Filter incidents
      final filteredIncidents = allIncidents.where((incident) {
        // Show approved incidents (not yet assigned to any dept)
        final isApproved = incident.status == 'approved' && 
                           (incident.assignedTo?.department == null || 
                            incident.assignedTo?.department?.isEmpty == true);
        
        // OR incidents specifically assigned to this department
        final isAssignedToUs = incident.assignedTo?.department == _actualDepartmentName;
        
        return (isApproved || isAssignedToUs) &&
               incident.status != 'completed' &&
               incident.status != 'rejected';
      }).toList();
      
      setState(() {
        activeIncidents = filteredIncidents;
      });
      
      print('📊 Active incidents count: ${activeIncidents.length}');
      
      // Calculate stats manually
      final pendingCount = activeIncidents
          .where((i) => i.status == 'pending' || i.status == 'approved' || i.status == 'assigned')
          .length;
      
      final inProgressCount = activeIncidents
          .where((i) => i.status == 'in_progress')
          .length;
      
      final completedCount = activeIncidents
          .where((i) => i.status == 'completed')
          .length;
      
      // Update departmentStats with calculated values
      setState(() {
        departmentStats = {
          ...departmentStats,
          'totalAssigned': activeIncidents.length,
          'pendingCount': pendingCount,
          'inProgressCount': inProgressCount,
          'completedToday': completedCount,
        };
      });
    }

    // Load drivers (initial set)
    await _loadDriversForDepartment();
    
    // Load department stats from API (primary source for statistics)
    final statsResult = await DashboardService.getDepartmentDashboard();
    print('📊 [DepartmentStats] API Response received: ${statsResult['success']}');
    
    if (statsResult['success'] == true) {
      final apiData = statsResult['data'] ?? {};
      final summary = apiData['summary'] ?? {};
      
      print('📉 [DepartmentStats] Summary data: $summary');
      
      setState(() {
        // Correctly map lifetime and today stats
        departmentStats = {
          ...apiData,
          ...summary,
          'totalAssigned': summary['totalAssigned'] ?? 0, // LIFETIME
          'completedToday': summary['completedToday'] ?? 0, // TODAY
          'avgResponseTime': summary['avgResponseTime'] ?? 12,
        };

        // NEW: Update drivers list with real-time status from backend
        if (apiData['availableDrivers'] != null && (apiData['availableDrivers'] as List).isNotEmpty) {
           final List<Map<String, dynamic>> newDrivers = List<Map<String, dynamic>>.from(apiData['availableDrivers']);
           
           setState(() {
             drivers = newDrivers;
             
             // Also update locations for the map with the latest statuses
             driverLocations = drivers.map((d) {
               final loc = d['location'] ?? {};
               final coords = loc['coordinates'] ?? [67.0011, 24.8607];
               return DriverLocation(
                 id: d['_id']?.toString() ?? '',
                 name: d['name'] ?? 'Driver',
                 department: _actualDepartmentName,
                 location: LatLng(coords[1].toDouble(), coords[0].toDouble()),
                 status: d['calculatedStatus']?.toString().toLowerCase() ?? 'available',
                 phone: d['phone']?.toString(),
               );
             }).toList();
           });
           print('📈 [DepartmentStats] Updated ${drivers.length} drivers with calculatedStatus');
        }
      });
      
      print('✅ [DepartmentStats] State updated: totalAssigned=${departmentStats['totalAssigned']}');
    }
    
    _animController.forward(from: 0);
    
  } catch (e) {
    print('❌ Error loading dashboard: $e');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_tr('Error loading data:')} $e'),
          backgroundColor: primaryRed,
        ),
      );
    }
  } finally {
    setState(() => _isLoading = false);
  }
}
  Future<void> _loadDriversForDepartment() async {
    try {
      final usersResult = await UserService.getUsers();
      
      if (usersResult['success'] == true) {
        List<dynamic> allUsers = [];
        
        if (usersResult['data'] is List) {
          allUsers = usersResult['data'];
        } else if (usersResult['data'] is Map && 
                   usersResult['data']['data'] is List) {
          allUsers = usersResult['data']['data'];
        }
        
        final departmentDrivers = allUsers.where((user) {
          if (user is! Map<String, dynamic>) return false;
          
          final userRole = user['role']?.toString().toLowerCase();
          final userDept = user['department']?.toString();
          final userStatus = user['status']?.toString().toLowerCase();
          
          if (userRole != 'driver') return false;
          
          bool isInDepartment = false;
          
          if (userDept != null) {
            final userDeptLower = userDept.toLowerCase();
            final actualDeptLower = _actualDepartmentName.toLowerCase();
            
            if (userDeptLower == actualDeptLower) {
              isInDepartment = true;
            } else if (actualDeptLower.contains('chippa') && userDeptLower.contains('chippa')) {
              isInDepartment = true;
            } else if (actualDeptLower.contains('edhi') && userDeptLower.contains('edhi')) {
              isInDepartment = true;
            } else if (actualDeptLower.contains('aman') && userDeptLower.contains('aman')) {
              isInDepartment = true;
            }
          }
          
          final isActive = userStatus == 'active' || userStatus == null;
          
          return isInDepartment && isActive;
        }).toList();
        
        final transformedDrivers = departmentDrivers.map((driver) {
          final driverMap = driver as Map<String, dynamic>;
          
          String driverDept = _actualDepartmentName;
          if (driverMap['department'] != null) {
            final dept = driverMap['department'].toString();
            if (dept.toLowerCase().contains('chippa')) {
              driverDept = 'Chippa Ambulance';
            } else if (dept.toLowerCase().contains('edhi')) {
              driverDept = 'Edhi Foundation';
            } else if (dept.toLowerCase().contains('aman')) {
              driverDept = 'Aman Foundation';
            } else {
              driverDept = dept;
            }
          }
          
          final String rawStatus = driverMap['status']?.toString()?.toLowerCase() ?? 'active';
          final String calculatedStatus = rawStatus == 'active' ? 'AVAILABLE' : 'OFFLINE';
          
          return {
            ...driverMap,
            '_id': driverMap['_id']?.toString() ?? '',
            'id': driverMap['_id']?.toString() ?? '',
            'userId': driverMap['_id']?.toString() ?? '',
            'name': driverMap['name']?.toString() ?? 'Unknown Driver',
            'email': driverMap['email']?.toString() ?? '',
            'phone': driverMap['phone']?.toString() ?? 'No phone',
            'role': 'driver',
            'department': driverDept,
            'ambulanceService': driverDept,
            'drivingLicense': driverMap['drivingLicense']?.toString() ?? '',
            'status': rawStatus.toUpperCase(),
            'calculatedStatus': calculatedStatus, // Fallback until dashboard API loads
            'location': driverMap['location'] ?? 'Unknown Location',
          };
        }).toList();
        
        setState(() {
          drivers = List<Map<String, dynamic>>.from(transformedDrivers);
          driverLocations = _createDriverLocations(transformedDrivers);
        });
      }
    } catch (e) {
      print('💥 Error loading drivers: $e');
    }
  }

  List<DriverLocation> _createDriverLocations(List<Map<String, dynamic>> driverList) {
    // Create mock locations for demo - replace with actual location data
    final baseLocations = [
      const LatLng(24.8607, 67.0011),
      const LatLng(24.8750, 67.0200),
      const LatLng(24.8450, 67.0300),
      const LatLng(24.8900, 67.0150),
      const LatLng(24.8300, 66.9900),
    ];
    
    return driverList.asMap().entries.map((entry) {
      final index = entry.key;
      final driver = entry.value;
      return DriverLocation(
        id: driver['_id'] ?? '',
        name: driver['name'] ?? 'Unknown',
        department: driver['department'] ?? _actualDepartmentName,
        location: baseLocations[index % baseLocations.length],
        status: driver['status']?.toString().toLowerCase() ?? 'available',
        assignedIncidentId: null,
        phone: driver['phone'],
      );
    }).toList();
  }

  // ─── Helper Methods ──────────────────────────────────────────────────────
  Color _orgColor(String dept) {
    switch (dept.toLowerCase()) {
      case 'edhi foundation':
        return const Color(0xFF1565C0);
      case 'chippa ambulance':
        return const Color(0xFF2E7D32);
      case 'aman foundation':
        return const Color(0xFF6A1B9A);
      default:
        return primaryRed;
    }
  }

  IconData _orgIcon(String dept) {
    switch (dept.toLowerCase()) {
      case 'edhi foundation':
        return Icons.local_hospital_rounded;
      case 'chippa ambulance':
        return Icons.emergency_rounded;
      case 'aman foundation':
        return Icons.medical_services_rounded;
      default:
        return Icons.directions_car_rounded;
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return warningOrange;
      case 'assigned':
        return primaryRed;
      case 'in_progress':
        return Colors.purple;
      case 'completed':
        return successGreen;
      case 'rejected':
        return primaryRed;
      default:
        return Colors.grey;
    }
  }

  Color _getPriorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'critical':
      case 'urgent':
        return primaryRed;
      case 'high':
        return warningOrange;
      case 'medium':
        return const Color(0xFFFBC02D);
      case 'low':
        return successGreen;
      default:
        return primaryRed;
    }
  }

  Color _getDriverStatusColor(String status) {
    final statusStr = status.toString().toUpperCase();
    switch (statusStr) {
      case 'AVAILABLE':
      case 'ACTIVE':
        return successGreen;
      case 'BUSY':
      case 'ASSIGNED':
        return warningOrange;
      case 'OFFLINE':
      case 'INACTIVE':
        return primaryRed;
      default:
        return Colors.grey;
    }
  }

  String _getDriverInitials(String name) {
    if (name.isEmpty) return '?';
    final parts = name.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.length >= 2
        ? name.substring(0, 2).toUpperCase()
        : name[0].toUpperCase();
  }

  String _formatDateTime(dynamic dateTime) {
    try {
      DateTime actualDateTime;
      
      if (dateTime is String) {
        actualDateTime = DateTime.parse(dateTime);
      } else if (dateTime is DateTime) {
        actualDateTime = dateTime;
      } else {
        return _tr('Unknown time');
      }
      
      final now = DateTime.now();
      final difference = now.difference(actualDateTime);

      if (difference.inMinutes < 1) {
        return _tr('Just now');
      } else if (difference.inHours < 1) {
        return '${difference.inMinutes} min ago';
      } else if (difference.inDays < 1) {
        return '${difference.inHours} hours ago';
      } else {
        return DateFormat('MMM d, yyyy').format(actualDateTime);
      }
    } catch (e) {
      return _tr('Unknown time');
    }
  }

  String _getGreeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning';
    if (h < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  String _getFormattedDate() =>
      DateFormat('EEEE, MMMM d, yyyy').format(DateTime.now());

  // ─── BUILD ────────────────────────────────────────────────────────────────



@override
Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
  return Scaffold(
      backgroundColor: backgroundGrey,
      floatingActionButton: _buildFloatingActionButton(),
      body: RefreshIndicator(
        color: primaryRed,
        backgroundColor: white,
        onRefresh: _loadDashboardData,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            decelerationRate: ScrollDecelerationRate.fast,
          ),
          slivers: [
            // 1️⃣ AppBar (pinned)
            _buildSliverAppBar(),

            // 2️⃣ BANNERS SECTION - Right after AppBar
            SliverToBoxAdapter(
              child: Column(
                children: [
                  // Priority Banner (Green - You're closest)
                  if (_showPriorityBanner && _priorityBannerData != null)
                    _buildBannerInSliver(
                      title: _tr('PRIORITY ACCESS'),
                      message: _priorityBannerData!['message'],
                      icon: Icons.stars_rounded,
                      color: successGreen,
                      actionText: 'VIEW',
                      onAction: () {
setState(() {
                          _showPriorityBanner = false;
                          _selectedTabIndex = 0;
                        });
                      },
                      eta: _priorityBannerData!['eta'],
                    ),
                  
                  // Info Banner (Blue - General info)
                  if (_showInfoBanner && _infoBannerData != null)
                    _buildBannerInSliver(
                      title: _tr('INFORMATION'),
                      message: _infoBannerData!['message'],
                      icon: Icons.info_outline,
                      color: _infoBannerData!['color'],
                      actionText: 'DISMISS',
                      onAction: () {
                        setState(() {
                          _showInfoBanner = false;
                        });
                      },
                    ),
                  
                  // Success Banner (Green - Auto-assigned)
                  if (_showSuccessBanner && _successBannerData != null)
                    _buildBannerInSliver(
                      title: _tr('ASSIGNED'),
                      message: _successBannerData!['message'],
                      icon: Icons.check_circle,
                      color: successGreen,
                      actionText: 'OK',
                      onAction: () {
                        setState(() {
                          _showSuccessBanner = false;
                          _selectedTabIndex = 0;
                        });
                      },
                      subtitle: _successBannerData!['driverName'] != null 
                          ? 'Driver: ${_successBannerData!['driverName']}'
                          : null,
                    ),
                  
                  // Approval Banner (Orange - New incident)
                  if (_showApprovalBanner && _latestApprovedIncident != null)
                    _buildBannerInSliver(
                      title: _tr('NEW INCIDENT REPORTED'),
                      message: _latestApprovedIncident!.category ?? 'Incident',
                      icon: Icons.warning_amber_rounded,
                      color: warningOrange,
                      actionText: 'VIEW',
                      onAction: () {
                        setState(() {
                          _showApprovalBanner = false;
                          _selectedTabIndex = 0;
                        });
                      },
                      subtitle: _latestApprovedIncident!.location.address,
                    ),
                ],
              ),
            ),

            // 3️⃣ Rest of your content
            SliverToBoxAdapter(child: _buildDepartmentGreeting()),
            SliverToBoxAdapter(child: _buildQuickActions()),
            SliverToBoxAdapter(child: _buildSearchFilterBar()),
            SliverToBoxAdapter(child: _buildTabSelector()),
            
            if (_isLoading)
              const SliverFillRemaining(
                child: Center(
                  child: CircularProgressIndicator(color: primaryRed),
                ),
              )
            else
              SliverToBoxAdapter(child: _buildTabContent()),
            
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      ),
    );
  }
SliverAppBar _buildSliverAppBar() {
  return SliverAppBar(
    pinned: true,
    expandedHeight: 60,
    backgroundColor: primaryRed,
    elevation: 0,
    automaticallyImplyLeading: false,
    title: Row(
      children: [
        GestureDetector(
          onTap: () => NavigationService.navigateWithReplacement(
              RouteNames.roleSelection),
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
                    )
                  ],
                ),
                child: Center(
                  child: Icon(
                    _orgIcon(_actualDepartmentName),
                    color: primaryRed,
                    size: 22,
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
                    border: Border.all(color: white, width: 2),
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
              Text(_tr('Department Dashboard'),
                style: TextStyle(
                  color: white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                _actualDepartmentName,
                style: TextStyle(
                  color: white.withOpacity(0.8),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
    actions: [
      // Notification badge
      Stack(
        children: [
          IconButton(
            icon: const Icon(Icons.notifications_none_rounded,
                color: white, size: 26),
            onPressed: () => _showNotificationsDialog(),
          ),
          if (pendingAssignment > 0)
            Positioned(
              right: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: warningOrange,
                  shape: BoxShape.circle,
                  border: Border.all(color: white, width: 1.5),
                ),
                child: Text(
                  '$pendingAssignment',
                  style: const TextStyle(
                    color: white,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
      PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert, color: white),
        onSelected: _handleMenuSelection,
        itemBuilder: (_) => [
          PopupMenuItem(
              value: 'analytics_tab',
              child: Row(children: [
                const Icon(Icons.analytics_rounded, size: 20, color: primaryRed),
                const SizedBox(width: 8),
                Text(_tr('Go to Analytics'))
              ])),
          PopupMenuItem(
              value: 'export',
              child: Row(children: [
                const Icon(Icons.download_rounded, size: 20, color: successGreen),
                const SizedBox(width: 8),
                Text(_tr('Export Data'))
              ])),
          PopupMenuItem(
              value: 'settings',
              child: Row(children: [
                const Icon(Icons.settings_rounded, size: 20, color: textMedium),
                const SizedBox(width: 8),
                Text(_tr('Settings'))
              ])),
        ],
      ),
      const SizedBox(width: 8),
    ],
    // Tab bar pinned below app bar title
    bottom: TabBar(
      controller: _tabController,
      isScrollable: false, // Keep it fixed-width for now but if it still overflows, user might need more space
      onTap: (index) => setState(() => _selectedTabIndex = index),
      labelColor: white,
      unselectedLabelColor: white.withOpacity(0.7),
      indicatorColor: white,
      indicatorWeight: 3,
      labelPadding: const EdgeInsets.symmetric(horizontal: 4), // Further reduction
      labelStyle:
          const TextStyle(fontSize: 11, fontWeight: FontWeight.bold), // Bold and smaller
      tabs: [
        Tab(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_tr('Active')),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${activeIncidents.length}',
                  style: const TextStyle(
                    color: white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Tab(text: 'Report'),
        Tab(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_tr('Drivers')),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$activeDrivers',
                  style: const TextStyle(
                    color: white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Tab(text: 'Analytics'),
      ],
    ),
  );
}

Widget _buildTabSelector() {
  final tabs = ['Active', 'Report', 'Drivers', 'Analytics'];
  return Container(
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: white,
      borderRadius: BorderRadius.circular(14),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.03),
          blurRadius: 8,
          offset: const Offset(0, 2),
        )
      ],
    ),
    child: Row(
      children: List.generate(tabs.length, (index) {
        final isActive = _selectedTabIndex == index;
        return Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _selectedTabIndex = index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: isActive ? primaryRed : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                tabs[index],
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isActive ? white : textMedium,
                  fontSize: 12, // Reduced from 13
                  fontWeight: isActive
                      ? FontWeight.bold
                      : FontWeight.w500,
                ),
              ),
            ),
          ),
        );
      }),
    ),
  );
}
  Widget _buildDepartmentGreeting() {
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
              offset: const Offset(0, 4))
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_getGreeting(),
                    style: const TextStyle(color: white, fontSize: 14)),
                const SizedBox(height: 4),
                Text(_tr('Department Ops'),
                    style: TextStyle(
                        color: white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(_getFormattedDate(),
                    style: TextStyle(color: white.withOpacity(0.8), fontSize: 12)),
              ],
            ),
          ),
          if (hasAlerts)
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) => Transform.scale(
                scale: 1.0 + 0.08 * _pulseController.value,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: primaryRedLight,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.warning_amber_rounded,
                      color: white, size: 28),
                ),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(_orgIcon(_actualDepartmentName),
                  color: white, size: 28),
            ),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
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
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr('QUICK ACTIONS'),
              style: TextStyle(
                  color: textLight,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildActionButton(
                  icon: Icons.pending_actions_rounded,
                  label: _tr('Pending'),
                  count: pendingAssignment,
                  isActive: _selectedTabIndex == 0,
                  onTap: () => _tabController.animateTo(0),
                ),
              ),
              const SizedBox(width: 8), // Reduced from 12
              Expanded(
                child: _buildActionButton(
                  icon: Icons.people_rounded,
                  label: _tr('Drivers'),
                  count: activeDrivers,
                  isActive: _selectedTabIndex == 2, // Updated index to 2 (Drivers is now 3rd tab)
                  onTap: () => _tabController.animateTo(2),
                ),
              ),
              const SizedBox(width: 8), // Reduced from 12
              Expanded(
                child: _buildActionButton(
                  icon: Icons.map_rounded,
                  label: 'Map',
                  count: driverLocations.length,
                  isActive: false,
                  onTap: () => _showMapView(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  TabController get _tabControllerAlias => _tabController;

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    int? count,
    required bool isActive,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isActive ? primaryRedLight : backgroundGrey,
            borderRadius: BorderRadius.circular(12),
            border: isActive ? Border.all(color: primaryRed, width: 1) : null,
          ),
          child: Column(
            children: [
              Icon(icon,
                  color: isActive ? primaryRed : textMedium, size: 22),
              const SizedBox(height: 4),
              Text(label,
                  style: TextStyle(
                      color: isActive ? primaryRed : textMedium,
                      fontSize: 10,
                      fontWeight: FontWeight.w600)),
              if (count != null)
                Container(
                  margin: const EdgeInsets.only(top: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: isActive ? primaryRed : textLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$count',
                    style: const TextStyle(
                      color: white,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

  Widget _buildTabContent() {
    switch (_selectedTabIndex) {
      case 1:
        return _buildReportEmergencyTab();
      case 2:
        return _buildDriverManagementTab();
      case 3:
        return _buildAnalyticsTab(); 
      default:
        return _buildActiveIncidentsTab();
    }
  }

  Widget _buildReportEmergencyTab() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: primaryRed.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.emergency_rounded, color: primaryRed, size: 24),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_tr('Direct Emergency Report'),
                    style: const TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  Text(_tr('Bypass admin approval'),
                    style: const TextStyle(color: textMedium, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(_tr('Manually report an incident received via phone call. A driver from your foundation will be automatically assigned based on proximity.'),
            style: TextStyle(color: textMedium, fontSize: 14, height: 1.5),
          ),
          const SizedBox(height: 32),
          
          // Location Field
          Text(_tr('LOCATION / ADDRESS'),
            style: TextStyle(
              color: textLight, 
              fontSize: 11, 
              fontWeight: FontWeight.bold, 
              letterSpacing: 1.2
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _directLocationController,
            style: const TextStyle(fontSize: 15, color: textDark),
            decoration: InputDecoration(
              hintText: _tr('e.g. Near Star Gate, Shahrah-e-Faisal'),
              hintStyle: const TextStyle(color: textLight, fontSize: 14),
              prefixIcon: const Icon(Icons.location_on_rounded, color: primaryRed, size: 22),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
              filled: true,
              fillColor: backgroundGrey,
              contentPadding: const EdgeInsets.all(18),
            ),
          ),
          
          const SizedBox(height: 24),
          
          // Description Field
          Row(
            children: [
              Text(_tr('SHORT DESCRIPTION'),
                style: TextStyle(
                  color: textLight, 
                  fontSize: 11, 
                  fontWeight: FontWeight.bold, 
                  letterSpacing: 1.2
                ),
              ),
              const SizedBox(width: 6),
              Text(_tr('(OPTIONAL)'),
                style: TextStyle(
                  color: textLight.withOpacity(0.6), 
                  fontSize: 9, 
                  fontWeight: FontWeight.bold, 
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _directDescriptionController,
            maxLines: 3,
            style: const TextStyle(fontSize: 15, color: textDark),
            decoration: InputDecoration(
              hintText: _tr('e.g. Traffic accident, elderly person collapsed...'),
              hintStyle: const TextStyle(color: textLight, fontSize: 14),
              prefixIcon: const Padding(
                padding: EdgeInsets.only(bottom: 40),
                child: Icon(Icons.description_rounded, color: primaryRed, size: 22),
              ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
              filled: true,
              fillColor: backgroundGrey,
              contentPadding: const EdgeInsets.all(18),
            ),
          ),
          
          const SizedBox(height: 40),
          
          // Submit Button
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: _isSubmittingDirect ? null : _handleDirectEmergencySubmit,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryRed,
                foregroundColor: white,
                elevation: 4,
                shadowColor: primaryRed.withOpacity(0.4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: _isSubmittingDirect
                ? const SizedBox(
                    height: 24,
                    width: 24,
                    child: CircularProgressIndicator(color: white, strokeWidth: 2.5),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.send_rounded, size: 20),
                      const SizedBox(width: 12),
                      Text(
                        _selectedDriverId != null 
                          ? 'SUBMIT & ASSIGN TO ${_selectedDriverName?.split(' ')[0].toUpperCase()}'
                          : 'SUBMIT EMERGENCY',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 1.0),
                      ),
                    ],
                  ),
            ),
          ),
          if (_selectedDriverId != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: InkWell(
                onTap: () => setState(() {
                  _selectedDriverId = null;
                  _selectedDriverName = null;
                }),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.close_rounded, size: 14, color: textMedium),
                    const SizedBox(width: 4),
                    Text(_tr('Clear manual driver assignment'),
                      style: TextStyle(color: textMedium, fontSize: 12, decoration: TextDecoration.underline),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ).animate().fadeIn().slideY(begin: 0.1);
  }

  void _showManualLocationMap() {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Container(
          width: MediaQuery.of(context).size.width * 0.9,
          height: MediaQuery.of(context).size.height * 0.7,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: white,
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                color: primaryRed,
                child: Row(
                  children: [
                    const Icon(Icons.map_rounded, color: white),
                    const SizedBox(width: 12),
                    Text(_tr('Select Closest Driver'),
                      style: const TextStyle(color: white, fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    FlutterMap(
                      options: const MapOptions(
                        initialCenter: LatLng(24.9180, 67.0971), // Gulshan-e-Iqbal area
                        initialZoom: 13,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                          subdomains: const ['a', 'b', 'c'],
                        ),
                        MarkerLayer(
                          markers: [
                            // Current Incident Location
                            Marker(
                              point: const LatLng(24.9180, 67.0971),
                              width: 80,
                              height: 80,
                              child: Column(
                                children: [
                                  const Icon(Icons.location_on_rounded, color: primaryRed, size: 40),
                                  Text(_tr('INCIDENT'), style: const TextStyle(color: primaryRed, fontWeight: FontWeight.bold, fontSize: 10)),
                                ],
                              ),
                            ),
                            // Demo Driver 1: Edhi Driver
                            Marker(
                              point: const LatLng(24.9200, 67.1000),
                              width: 80,
                              height: 80,
                              child: GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _selectedDriverId = 'driver1@irs.com'; // Using email as demo ID or fetch actual ID
                                    _selectedDriverName = 'Edhi Driver 1';
                                    _directLocationController.text = 'Gulshan-e-Iqbal, Karachi';
                                  });
                                  Navigator.pop(context);
                                  _showSnack('Edhi Driver 1 assigned for this emergency', successGreen);
                                },
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: const BoxDecoration(color: Colors.blue, shape: BoxShape.circle),
                                      child: const Icon(Icons.local_shipping_rounded, color: white, size: 20),
                                    ),
                                    Text(_tr('EDHI DRIVER'), style: TextStyle(color: Colors.blue, fontWeight: FontWeight.bold, fontSize: 9)),
                                  ],
                                ),
                              ),
                            ),
                            // Demo Driver 2: Chhipa Driver
                            Marker(
                              point: const LatLng(24.9150, 67.0900),
                              width: 80,
                              height: 80,
                              child: GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _selectedDriverId = 'driver2@irs.com';
                                    _selectedDriverName = 'Chhipa Driver 1';
                                    _directLocationController.text = 'Gulshan-e-Iqbal, Karachi';
                                  });
                                  Navigator.pop(context);
                                  _showSnack('Chhipa Driver 1 assigned for this emergency', successGreen);
                                },
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: const BoxDecoration(color: Colors.orange, shape: BoxShape.circle),
                                      child: const Icon(Icons.local_shipping_rounded, color: white, size: 20),
                                    ),
                                    Text(_tr('CHHIPA DRIVER'), style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold, fontSize: 9)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Positioned(
                      bottom: 20,
                      left: 20,
                      right: 20,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: white.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(_tr('Tap on a driver marker to assign them to this emergency.'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleDirectEmergencySubmit() async {
    final location = _directLocationController.text.trim();
    final description = _directDescriptionController.text.trim();

    if (location.isEmpty) {
      _showSnack('Please enter a location', warningOrange);
      return;
    }

    setState(() => _isSubmittingDirect = true);

    try {
      final locationData = {
        'address': location,
        'coordinates': [67.0011, 24.8607], // Default coordinates for کراچی
      };

      final result = await IncidentService.createDirectEmergency(
        locationData: locationData,
        description: description,
        driverId: _selectedDriverId,
      );

      if (result['success'] == true && mounted) {
        _showSnack('✅ Emergency reported and driver assigned!', successGreen);
        _directLocationController.clear();
        _directDescriptionController.clear();
        
        // Switch back to "Active" tab to see the incident
        _tabController.animateTo(0);
        _refreshData();
      } else if (mounted) {
        final error = result['error'] ?? 'Failed to report emergency';
        _showSnack('❌ $error', primaryRed);
      }
    } catch (e) {
      if (mounted) _showSnack('❌ Error: $e', primaryRed);
    } finally {
      if (mounted) setState(() => _isSubmittingDirect = false);
    }
  }

  Widget _buildAnalyticsTab() {
    // Dummy Data for Department Analytics
    final categoryStats = [
      {'_id': 'Accident', 'count': 35},
      {'_id': 'Severe Injury', 'count': 22},
      {'_id': 'Normal Injury', 'count': 15},
      {'_id': 'Burn Injuries', 'count': 6},
    ];
    
    final efficiencyStats = [
      {'_id': 'Dispatch Time', 'avgTime': 2.5},
      {'_id': 'Arrival at Scene', 'avgTime': 12.2},
      {'_id': 'Hospital Handover', 'avgTime': 6.0},
    ];

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildOperationalInsights(),
          
          // Performance Details Section
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_tr('PERFORMANCE DETAILS'),
                  style: TextStyle(
                    color: textLight,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10),
                    ],
                  ),
                  child: Column(
                    children: [
                      _buildAnalyticsRow('Daily Goal Progress', '${((completed / 10) * 100).clamp(0, 100).round()}%'),
                      const Divider(height: 24),
                      _buildAnalyticsRow('Active Response Units', '$activeDrivers'),
                      const Divider(height: 24),
                      _buildAnalyticsRow('Success Rate', '94%'),
                      const Divider(height: 24),
                      _buildAnalyticsRow('System Uptime', '99.9%'),
                    ],
                  ),
                ),
                
                const SizedBox(height: 16),
                
                // Dummy charts added to match other screens
                Container(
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
                      Text(_tr('COMMON CASES'), 
                          style: TextStyle(fontWeight: FontWeight.bold, color: textLight, fontSize: 11, letterSpacing: 0.5)),
                      const SizedBox(height: 16),
                      ...categoryStats.take(3).map((cat) => Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: Row(
                          children: [
                            Container(width: 8, height: 8, decoration: const BoxDecoration(color: primaryRed, shape: BoxShape.circle)),
                            const SizedBox(width: 12),
                            Expanded(child: Text(cat['_id'] as String, style: const TextStyle(fontSize: 14, color: textDark, fontWeight: FontWeight.w500))),
                            Text('${cat['count']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: textDark)),
                          ],
                        ),
                      )),
                      
                      const Divider(height: 48),
                      Text(_tr('EFFICIENCY METRICS (AVG MIN)'), 
                          style: TextStyle(fontWeight: FontWeight.bold, color: textLight, fontSize: 11, letterSpacing: 0.5)),
                      const SizedBox(height: 16),
                      ...efficiencyStats.map((eff) => Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: Row(
                          children: [
                            Icon(Icons.timer_outlined, size: 16, color: primaryRed.withOpacity(0.6)),
                            const SizedBox(width: 12),
                            Expanded(child: Text(eff['_id'] as String, style: const TextStyle(fontSize: 14, color: textDark, fontWeight: FontWeight.w500))),
                            Text('${((eff['avgTime'] as num?) ?? 0).round()} min', 
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: primaryRed)),
                          ],
                        ),
                      )),
                    ],
                  ),
                ),
              ],
            ),
          ),
          
          const SizedBox(height: 120),
        ],
      ),
    );
  }

  Widget _buildRecentActivitySection() {
    final recent = departmentStats['recentAssignments'] ?? [];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr('RECENT ACTIVITY'),
            style: TextStyle(
              color: textLight,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 12),
          if (recent.isEmpty)
             Container(
               padding: const EdgeInsets.all(20),
               decoration: BoxDecoration(color: white, borderRadius: BorderRadius.circular(20)),
               child: Center(child: Text(_tr('No recent activity recorded'), style: const TextStyle(color: textLight, fontSize: 12))),
             )
          else
            ...recent.take(5).map((activity) => _buildRecentActivityItem(activity)).toList(),
        ],
      ),
    );
  }

  Widget _buildRecentActivityItem(dynamic activity) {
    // Basic mapping for activity display
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: const BoxDecoration(color: backgroundGrey, shape: BoxShape.circle),
            child: const Icon(Icons.assignment_turned_in_rounded, color: primaryRed, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  activity['category'] ?? 'Incident Assignment',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: textDark),
                ),
                Text(
                  'Driver: ${activity['assignedTo']?['driverName'] ?? 'Unknown'}',
                  style: const TextStyle(color: textLight, fontSize: 11),
                ),
              ],
            ),
          ),
          Text(_tr('Just now'), // Placeholder for relative time
            style: TextStyle(color: textLight, fontSize: 10),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveIncidentsTab() {
    return Column(
      children: [
        if (hasAlerts) _buildAlertBanner(),
        if (_selectedIncidents.isNotEmpty) _buildBulkActionsBar(),
        const SizedBox(height: 16),
        _buildActiveIncidentsList(),
      ],
    );
  }

  Widget _buildAlertBanner() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: primaryRed,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: primaryRed.withOpacity(0.3),
              blurRadius: 15,
              offset: const Offset(0, 8))
        ],
      ),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) => Transform.scale(
              scale: 1.0 + 0.1 * _pulseController.value,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.warning_amber_rounded,
                    color: white, size: 22),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_tr('Urgent Assignments Needed'),
                    style: TextStyle(
                        color: white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15)),
                Text('$pendingAssignment incidents awaiting driver assignment',
                    style: TextStyle(
                        color: white.withOpacity(0.9), fontSize: 13)),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward_ios_rounded,
              color: white, size: 16),
        ],
      ),
    ).animate().fadeIn().slideY(begin: -0.2);
  }

  Widget _buildSearchFilterBar() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: backgroundGrey,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderLight),
              ),
              child: TextField(
                decoration: InputDecoration(
                  hintText: _tr('Search incidents...'),
                  hintStyle:
                      const TextStyle(color: textLight, fontSize: 13),
                  border: InputBorder.none,
                  prefixIcon: const Icon(Icons.search_rounded,
                      color: textLight, size: 20),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16),
                ),
                style: const TextStyle(fontSize: 13, color: textDark),
                onChanged: (value) => setState(() => _searchQuery = value),
              ),
            ),
          ),
          const SizedBox(width: 12),
          PopupMenuButton<String>(
            icon: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: backgroundGrey,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderLight),
              ),
              child: const Icon(Icons.filter_list_rounded,
                  size: 20, color: textDark),
            ),
            onSelected: (value) => setState(() => _selectedFilter = value),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'all', child: Text(_tr('All'))),
              PopupMenuItem(value: 'pending', child: Text(_tr('Pending'))),
              PopupMenuItem(value: 'assigned', child: Text(_tr('Assigned'))),
              PopupMenuItem(value: 'critical', child: Text(_tr('Critical'))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBulkActionsBar() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: primaryRedLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primaryRed.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration:
                const BoxDecoration(color: primaryRed, shape: BoxShape.circle),
            child: const Icon(Icons.checklist_rounded,
                color: white, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${_selectedIncidents.length} selected',
              style: const TextStyle(
                  color: primaryRed,
                  fontWeight: FontWeight.bold,
                  fontSize: 14),
            ),
          ),
          PopupMenuButton<String>(
            icon: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: primaryRed,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(_tr('Actions'),
                  style: TextStyle(
                      color: white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
            ),
            onSelected: _handleBulkAction,
            itemBuilder: (_) => [
              PopupMenuItem(
                  value: 'assign',
                  child: Row(children: [
                    const Icon(Icons.assignment_ind, color: primaryRed, size: 18),
                    const SizedBox(width: 8),
                    Text(_tr('Assign Drivers'))
                  ])),
              PopupMenuItem(
                  value: 'clear',
                  child: Row(children: [
                    const Icon(Icons.clear_all, color: textLight, size: 18),
                    const SizedBox(width: 8),
                    Text(_tr('Clear Selection'))
                  ])),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOperationalInsights() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_tr('OPERATIONAL INSIGHTS'),
                style: TextStyle(
                  color: textLight,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                ),
              ),
              GestureDetector(
                onTap: _showAnalyticsDialog,
                child: Text(_tr('DETAILED REPORT'),
                  style: TextStyle(
                    color: primaryRed,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 3,
            childAspectRatio: 1.1,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            children: [
              // Row 1: Fleet Status (Real-time)
              _buildStatCard('Available', fleetAvailable.toString(), Icons.check_circle_rounded, successGreen),
              _buildStatCard('On Duty', fleetOnDuty.toString(), Icons.local_shipping_rounded, warningOrange),
              _buildStatCard('Offline', fleetOffline.toString(), Icons.cancel_rounded, textLight),
              
              // Row 2: Today's Missions
              _buildStatCard('Today', totalToday.toString(), Icons.today_rounded, primaryRed),
              _buildStatCard('Pending', pendingAssignment.toString(), Icons.pending_actions_rounded, warningOrange),
              _buildStatCard('In Progress', inProgress.toString(), Icons.trending_up_rounded, Colors.purple),
              
              // Row 3: Performance
              _buildStatCard('Completed', completed.toString(), Icons.verified_rounded, successGreen),
              _buildStatCard('Avg Time', '${avgResponseTime}m', Icons.timer_rounded, primaryRed),
              _buildStatCard('Lifetime', totalLifetime.toString(), Icons.history_rounded, primaryRed),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
      String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8), // Reduced padding
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(6), // Reduced padding
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 14), // Reduced size
          ),
          const SizedBox(height: 4),
          FittedBox( // Prevent overflow for large values
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 1),
          FittedBox( // Prevent overflow for titles
            fit: BoxFit.scaleDown,
            child: Text(
              title,
              style: TextStyle(
                fontSize: 9,
                color: textLight,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: const Duration(milliseconds: 100));
  }

  Widget _buildActiveIncidentsList() {
    if (activeIncidents.isEmpty) {
      return _buildEmptyState(
        'No active incidents',
        'All incidents have been assigned',
        Icons.check_circle_outline_rounded,
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: activeIncidents.length,
      itemBuilder: (context, index) {
        final incident = activeIncidents[index];
        final isSelected = _selectedIncidents.contains(incident.id);
        return Column(
          children: [
            if (index > 0) const SizedBox(height: 12),
            FadeTransition(
              opacity: _animController,
              child: GestureDetector(
                onLongPress: () => _toggleIncidentSelection(incident.id),
                child: Stack(
                  children: [
                    _buildIncidentCard(incident),
                    if (isSelected)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                              color: primaryRed, shape: BoxShape.circle),
                          child: const Icon(Icons.check_rounded,
                              color: white, size: 14),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

 Widget _buildIncidentCard(Incident incident) {
  return Container(
    decoration: BoxDecoration(
      color: white,
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: Colors.grey.withOpacity(0.1),
          spreadRadius: 2,
          blurRadius: 10,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── IMAGE SECTION (Only if photos exist) ──────────────────────────
        if (incident.photos.isNotEmpty)
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                children: [
                  _buildIncidentImage(incident),
                  if (incident.aiDetectionScore != null)
                    Positioned(
                      top: 12,
                      right: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.1),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              incident.aiDetectionScore! >= 50 ? Icons.verified_user_rounded : Icons.gpp_maybe_rounded,
                              size: 14,
                              color: incident.aiDetectionScore! >= 50 ? successGreen : primaryRed,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              incident.aiDetectionScore! >= 50 ? 'VERIFIED' : 'FALSE REPORT',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: incident.aiDetectionScore! >= 50 ? successGreen : primaryRed,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

        // ── AI SCORE BAR (Only if score exists) ──────────────────────────
        if (incident.aiDetectionScore != null)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(_tr('AI CONFIDENCE ANALYSIS'),
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: textLight,
                        letterSpacing: 1.2,
                      ),
                    ),
                    Text(
                      '${incident.aiDetectionScore}%',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: incident.aiDetectionScore! >= 75 
                            ? successGreen 
                            : (incident.aiDetectionScore! >= 50 ? warningOrange : primaryRed),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: incident.aiDetectionScore! / 100,
                    minHeight: 8,
                    backgroundColor: backgroundGrey,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      incident.aiDetectionScore! >= 75 
                          ? successGreen 
                          : (incident.aiDetectionScore! >= 50 ? warningOrange : primaryRed),
                    ),
                  ),
                ),
                if (incident.aiDetectionScore! < 50)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '⚠ LOW CONFIDENCE: Verification Required',
                      style: TextStyle(color: primaryRed, fontSize: 9, fontWeight: FontWeight.bold),
                    ),
                  ),
              ],
            ),
          ),

        // ── STATUS + PRIORITY ROW ──────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _getStatusColor(incident.status).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _getStatusColor(incident.status), width: 1.5),
                ),
                child: Text(
                  incident.status.toUpperCase(),
                  style: TextStyle(
                    color: _getStatusColor(incident.status),
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _getPriorityColor(incident.priority ?? 'Medium'),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  (incident.priority ?? 'MEDIUM').toUpperCase(),
                  style: const TextStyle(color: white, fontWeight: FontWeight.bold, fontSize: 11),
                ),
              ),
            ],
          ),
        ),

        // ── INCIDENT INFO ──────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                incident.description ?? 'Incident ${incident.id}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textDark),
              ),
              const SizedBox(height: 12),
              _buildLocationRow(Icons.location_on, incident.location?.address ?? 'Unknown Location', incident.location?.latitude, incident.location?.longitude, primaryRed),
              const SizedBox(height: 8),
              _buildInfoRow(Icons.access_time, 'Reported ${_formatDateTime(incident.createdAt)}', primaryRed),
              const SizedBox(height: 8),
              _buildDistanceComparison(incident,
              ),
              if (incident.assignedTo?.department != null) ...[
                const SizedBox(height: 8),
                _buildInfoRow(Icons.business, 'Dept: ${incident.assignedTo?.department}', _orgColor(incident.assignedTo?.department ?? '')),

                const SizedBox(height: 8),
Container(
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
  decoration: BoxDecoration(
    color: successGreen.withOpacity(0.1),
    borderRadius: BorderRadius.circular(10),
    border: Border.all(color: successGreen.withOpacity(0.3)),
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.directions_car_rounded, size: 14, color: successGreen),
      const SizedBox(width: 6),
      Text(
        'Nearest: ${_getNearestDriverDistance(incident)}',
        style: const TextStyle(
          color: successGreen,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  )),
              ],
            ],
          ),
        ),

        // ── ACTION BUTTONS ─────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    side: const BorderSide(color: primaryRed),
                  ),
                  icon: const Icon(Icons.visibility, size: 18, color: primaryRed),
                  label: Text(_tr('Details'), style: TextStyle(fontWeight: FontWeight.w600, color: primaryRed, fontSize: 13)),
                  onPressed: () => _viewIncidentDetails(incident),
                ),
              ),
              // const SizedBox(width: 12),
              // Expanded(
              //   child: ElevatedButton.icon(
              //     style: ElevatedButton.styleFrom(
              //       backgroundColor: primaryRed,
              //       foregroundColor: white,
              //       padding: const EdgeInsets.symmetric(vertical: 12),
              //       shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              //     ),
              //     icon: const Icon(Icons.assignment_ind, size: 18),
              //     label: Text(_tr('Assign'), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              //     onPressed: () => _showDriverAssignmentDialog(incident),
              //   ),
              // ),
            ],
          ),
        ),
      ],
    ),
  );
}

// ── IMAGE BUILDER ────────────────────────────────────────────────────────
Widget _buildIncidentImage(Incident incident) {
  if (incident.photos.isNotEmpty) {
    final photo = incident.photos.first;
    final imageUrl = ApiService.getImageUrl(photo.url.isNotEmpty ? photo.url : photo.filename);

    if (imageUrl.isNotEmpty) {
      return Image.network(
        imageUrl,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Container(
            color: backgroundGrey,
            child: const Center(child: CircularProgressIndicator(color: primaryRed, strokeWidth: 2)),
          );
        },
        errorBuilder: (_, __, ___) => _buildImagePlaceholder(incident),
      );
    }
  }
  return _buildImagePlaceholder(incident);
}

Widget _buildImagePlaceholder(Incident incident) {
  return Container(
    color: backgroundGrey,
    child: Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.image_not_supported_rounded, color: textLight, size: 36),
          const SizedBox(height: 8),
          Text(incident.category ?? 'Incident', style: const TextStyle(color: textMedium, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    ),
  );
}
  Widget _buildInfoRow(IconData icon, String text, Color color) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13,
              color: textDark,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLocationRow(IconData icon, String address, double? lat, double? lng, Color color) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: LocationText(
            address: address,
            latitude: lat,
            longitude: lng,
            style: const TextStyle(
              fontSize: 13,
              color: textDark,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDriverManagementTab() {
    return Column(
      children: [
        // Statistics are now unified at the top
        if (driverLocations.isNotEmpty) _buildDriverMapPreview(),
        const SizedBox(height: 16),
        _buildDriverManagementList(),
      ],
    );
  }

  Widget _buildDriverMapPreview() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        height: 200,
        decoration: BoxDecoration(
          color: white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 15,
                offset: const Offset(0, 5))
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: driverLocations.isNotEmpty
                      ? driverLocations.first.location
                      : _karachiCenter,
                  initialZoom: 13.0,
                  maxZoom: 18.0,
                  minZoom: 8.0,
                  interactionOptions: const InteractionOptions(
                    flags: ~InteractiveFlag.doubleTapZoom,
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                    subdomains: const ['a', 'b', 'c'],
                    userAgentPackageName: 'com.incident.reporting.app',
                  ),
                  MarkerLayer(
                    markers: driverLocations.map((driver) {
                      final color = _orgColor(driver.department);
                      return Marker(
                        point: driver.location,
                        width: 40,
                        height: 48,
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedDriver = driver),
                          child: Column(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: white, width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                        color: color.withOpacity(0.4),
                                        blurRadius: 8,
                                        offset: const Offset(0, 3))
                                  ],
                                ),
                                child: Icon(_orgIcon(driver.department),
                                    color: white, size: 16),
                              ),
                              Container(
                                margin: const EdgeInsets.only(top: 2),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 1),
                                decoration: BoxDecoration(
                                  color: driver.status == 'available'
                                      ? successGreen
                                      : warningOrange,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  driver.status == 'available' ? '●' : '■',
                                  style: const TextStyle(
                                      color: white, fontSize: 8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  MarkerLayer(
                    markers: activeIncidents.take(3).map((incident) {
                      return Marker(
                        point: LatLng(
                          incident.location.latitude ?? 24.8607,
                          incident.location.longitude ?? 67.0011,
                        ),
                        width: 36,
                        height: 42,
                        child: Column(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: primaryRed,
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: white, width: 2),
                                boxShadow: [
                                  BoxShadow(
                                      color: primaryRed.withOpacity(0.4),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3))
                                ],
                              ),
                              child: const Icon(Icons.warning_amber_rounded,
                                  color: white, size: 14),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
              Positioned(
                bottom: 8,
                right: 8,
                child: GestureDetector(
                  onTap: _showFullMapView,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: primaryRed,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.fullscreen,
                        color: white, size: 18),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }



  // Unified Operational Insights is now used instead of separate sections

  Widget _buildDriverStatCard(
      String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            title,
            style: TextStyle(
              fontSize: 10,
              color: textLight,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDriverManagementList() {
    if (drivers.isEmpty) {
      return _buildEmptyState(
        'No drivers available',
        'Add drivers to your department',
        Icons.person_outline_rounded,
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: drivers.length,
      itemBuilder: (context, index) {
        final driver = drivers[index];
        final driverName = driver['name']?.toString() ?? 'Unknown Driver';
        final driverStatus = driver['status']?.toString()?.toUpperCase() ?? 'UNKNOWN';
        final phone = driver['phone']?.toString() ?? 'No phone';
        final ambulanceService = driver['ambulanceService']?.toString() ?? '';

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.1),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: _getDriverStatusColor(driverStatus).withOpacity(0.2),
                child: Text(
                  _getDriverInitials(driverName),
                  style: TextStyle(
                    color: _getDriverStatusColor(driverStatus),
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      driverName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      phone,
                      style: TextStyle(
                        fontSize: 13,
                        color: textLight,
                      ),
                    ),
                    if (ambulanceService.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        ambulanceService,
                        style: TextStyle(
                          fontSize: 12,
                          color: _orgColor(ambulanceService),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _getDriverStatusColor(driverStatus).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _getDriverStatusColor(driverStatus),
                      ),
                    ),
                    child: Text(
                      driverStatus,
                      style: TextStyle(
                        color: _getDriverStatusColor(driverStatus),
                        fontWeight: FontWeight.bold,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPerformanceTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr('PERFORMANCE METRICS'),
            style: TextStyle(
              color: textLight,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 16),
          _buildPerformanceCard(
            'Response Time',
            '${avgResponseTime} minutes',
            Icons.timer_rounded,
            primaryRed,
            'Average time to respond',
          ),
          const SizedBox(height: 12),
          _buildPerformanceCard(
            'Completion Rate',
            _calculateCompletionRate(),
            Icons.check_circle_rounded,
            successGreen,
            'Successfully resolved incidents',
          ),
          const SizedBox(height: 12),
          _buildPerformanceCard(
            'Total Incidents',
            totalToday.toString(),
            Icons.description_rounded,
            Colors.purple,
            'Handled today',
          ),
          const SizedBox(height: 12),
          _buildPerformanceCard(
            'Driver Utilization',
            _calculateUtilization(),
            Icons.people_rounded,
            primaryRed,
            'Active vs Total drivers',
          ),
        ],
      ),
    );
  }

  String _calculateCompletionRate() {
    if (totalToday == 0) return '0%';
    return '${((completed / totalToday) * 100).round()}%';
  }

  String _calculateUtilization() {
    if (drivers.isEmpty) return '0%';
    final active = drivers.where((d) => d['status'] == 'AVAILABLE' || d['status'] == 'BUSY').length;
    return '${((active / drivers.length) * 100).round()}%';
  }

  Widget _buildPerformanceCard(
    String title,
    String value,
    IconData icon,
    Color color,
    String subtitle,
  ) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    color: textLight,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: textLight,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShimmerLoading() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 3,
      itemBuilder: (context, index) {
        return Shimmer.fromColors(
          baseColor: Colors.grey[300]!,
          highlightColor: Colors.grey[100]!,
          child: Container(
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: white,
              borderRadius: BorderRadius.circular(16),
            ),
            height: 200,
          ),
        );
      },
    );
  }

  // Add this method to build a banner inside your sliver list
Widget _buildBannerInSliver({
  required String title,
  required String message,
  required IconData icon,
  required Color color,
  required String actionText,
  required VoidCallback onAction,
  String? subtitle,
  double? eta,
}) {
  return Container(
    margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: color.withOpacity(0.4),
          blurRadius: 15,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Column(
      children: [
        // Top strip with icon and title
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.15),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, color: Colors.white, size: 14),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              GestureDetector(
                onTap: () {
                  setState(() {
                    _showApprovalBanner = false;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.all(4),
                  child: const Icon(Icons.close, color: Colors.white, size: 16),
                ),
              ),
            ],
          ),
        ),
        
        // Main content
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              // Left icon
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              
              // Content
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.9),
                          fontSize: 13,
                        ),
                      ),
                    ],
                    if (eta != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.access_time, color: Colors.white.withOpacity(0.8), size: 14),
                          const SizedBox(width: 4),
                          Text(
                            'ETA: ~${(eta/60).toStringAsFixed(1)} min',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.9),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              
              // Action button
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onAction,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    actionText,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

  Widget _buildEmptyState(String title, String subtitle, IconData icon) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
          color: white, borderRadius: BorderRadius.circular(20)),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
                color: primaryRedLight, shape: BoxShape.circle),
            child:
                Icon(icon, size: 40, color: primaryRed.withOpacity(0.5)),
          ),
          const SizedBox(height: 16),
          Text(title,
              style: const TextStyle(
                  color: textDark,
                  fontSize: 16,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text(subtitle,
              style: const TextStyle(color: textLight, fontSize: 13),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _buildFloatingActionButton() {
    // Only show "Create Emergency" for Edhi and Chippa foundations
    final name = _actualDepartmentName.toLowerCase();
    bool canCreateDirect = name.contains('edhi') || name.contains('chippa') || name.contains('emergency');

    if (canCreateDirect) {
      return FloatingActionButton.extended(
        onPressed: () {
          _tabController.animateTo(1);
          setState(() => _selectedTabIndex = 1);
        },
        backgroundColor: primaryRed,
        icon: const Icon(Icons.add_alert_rounded, color: white),
        label: Text(_tr('CREATE EMERGENCY'),
          style: TextStyle(
            color: white, 
            fontWeight: FontWeight.bold, 
            letterSpacing: 0.5
          ),
        ),
      ).animate().scale(delay: 400.ms, duration: 400.ms, curve: Curves.easeOutBack);
    }

    return FloatingActionButton(
      onPressed: _refreshData,
      backgroundColor: primaryRed,
      elevation: 2,
      child: RotationTransition(
        turns: _pulseController,
        child: const Icon(Icons.refresh, color: white, size: 24),
      ),
    );
  }



  void _refreshData() {
    setState(() => _isLoading = true);
    _pulseController.repeat();

    _loadDashboardData().then((_) {
      _pulseController.stop();
      _pulseController.reset();
      _showSnack('Dashboard refreshed', successGreen);
    });
  }

  void _showMapView() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _buildFullMapView(),
    );
  }

  void _showFullMapView() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(
            backgroundColor: primaryRed,
            title: Text(_tr('Live Driver Map')),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: _buildFullMapView(),
        ),
      ),
    );
  }

  Widget _buildFullMapView() {
    return Container(
      color: backgroundGrey,
      child: Column(
        children: [
          _buildMapLegend(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: FlutterMap(
                  mapController: _mapController,
                  options: const MapOptions(
                    initialCenter: _karachiCenter,
                    initialZoom: 12.0,
                    maxZoom: 18.0,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                      subdomains: const ['a', 'b', 'c'],
                      userAgentPackageName: 'com.incident.reporting.app',
                    ),
                    MarkerLayer(
                      markers: driverLocations.map((driver) {
                        final color = _orgColor(driver.department);
                        return Marker(
                          point: driver.location,
                          width: 56,
                          height: 64,
                          child: GestureDetector(
                            onTap: () => setState(() => _selectedDriver = driver),
                            child: Column(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: color,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: white, width: 2.5),
                                    boxShadow: [
                                      BoxShadow(
                                          color: color.withOpacity(0.4),
                                          blurRadius: 8,
                                          offset: const Offset(0, 3))
                                    ],
                                  ),
                                  child: Icon(_orgIcon(driver.department),
                                      color: white, size: 20),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: driver.status == 'available'
                                        ? successGreen
                                        : warningOrange,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    driver.status == 'available' ? '●' : '■',
                                    style: const TextStyle(
                                        color: white, fontSize: 8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    MarkerLayer(
                      markers: activeIncidents.map((incident) {
                        return Marker(
                          point: LatLng(
                            incident.location.latitude ?? 24.8607,
                            incident.location.longitude ?? 67.0011,
                          ),
                          width: 44,
                          height: 50,
                          child: Column(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: primaryRed,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: white, width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                        color: primaryRed.withOpacity(0.4),
                                        blurRadius: 8,
                                        offset: const Offset(0, 3))
                                  ],
                                ),
                                child: const Icon(Icons.warning_amber_rounded,
                                    color: white, size: 18),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 1),
                                decoration: BoxDecoration(
                                  color: primaryRed,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(_tr('INC'),
                                    style: TextStyle(
                                        color: white,
                                        fontSize: 7,
                                        fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_selectedDriver != null) _buildDriverInfoCard(_selectedDriver!),
        ],
      ),
    );
  }

  Widget _buildMapLegend() {
    final orgs = [
      (_actualDepartmentName, _orgColor(_actualDepartmentName)),
      ('Incident', primaryRed),
    ];
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr('MAP LEGEND'),
              style: TextStyle(
                  color: textLight,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: orgs.map((org) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                        color: org.$2, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Text(org.$1,
                      style: const TextStyle(
                          color: textDark,
                          fontSize: 11,
                          fontWeight: FontWeight.w500)),
                ],
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                    color: successGreen, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(_tr('Available'),
                  style: TextStyle(color: textDark, fontSize: 11)),
              const SizedBox(width: 16),
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                    color: warningOrange, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(_tr('Busy'),
                  style: TextStyle(color: textDark, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDriverInfoCard(DriverLocation driver) {
    final color = _orgColor(driver.department);
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.3), width: 1.5),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(_orgIcon(driver.department), color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(driver.name,
                    style: const TextStyle(
                        color: textDark,
                        fontSize: 15,
                        fontWeight: FontWeight.bold)),
                Text(driver.department,
                    style: TextStyle(color: color, fontSize: 12)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: driver.status == 'available'
                            ? successGreen.withOpacity(0.1)
                            : warningOrange.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        driver.status == 'available'
                            ? '● Available'
                            : '■ Busy',
                        style: TextStyle(
                            color: driver.status == 'available'
                                ? successGreen
                                : warningOrange,
                            fontSize: 11,
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (driver.phone != null) ...[
                      const SizedBox(width: 8),
                      Icon(Icons.phone, color: textLight, size: 14),
                      const SizedBox(width: 4),
                      Text(driver.phone!,
                          style:
                              const TextStyle(color: textLight, fontSize: 11)),
                    ],
                  ],
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: () => setState(() => _selectedDriver = null),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                  color: backgroundGrey, shape: BoxShape.circle),
              child: const Icon(Icons.close_rounded, color: textLight, size: 16),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Dialogs ──────────────────────────────────────────────────────────────
  void _showNotificationsDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: white,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: const BoxDecoration(
                color: primaryRedLight, shape: BoxShape.circle),
            child: const Icon(Icons.notifications_rounded,
                color: primaryRed, size: 20),
          ),
          const SizedBox(width: 12),
          Text(_tr('Notifications'),
              style: TextStyle(
                  color: textDark,
                  fontSize: 18,
                  fontWeight: FontWeight.bold)),
        ]),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildNotifItem('Pending Assignments',
                  '$pendingAssignment incidents need drivers',
                  Icons.warning_amber_rounded, primaryRed),
              _buildNotifItem('Driver Status',
                  '$activeDrivers drivers available',
                  Icons.directions_car_rounded, successGreen),
              _buildNotifItem('Completed',
                  '$completed incidents completed today',
                  Icons.check_circle_rounded, primaryRed),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(_tr('Close'),
                  style: TextStyle(
                      color: primaryRed, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }

  Widget _buildNotifItem(
      String title, String subtitle, IconData icon, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundGrey,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderLight),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: color.withOpacity(0.1), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: textDark,
                        fontWeight: FontWeight.w600,
                        fontSize: 13)),
                Text(subtitle,
                    style: const TextStyle(color: textLight, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showDriverAssignmentDialog(Incident incident) {
    final availableDrivers = drivers.where((driver) {
      final driverStatus = driver['status']?.toString();
      return driverStatus == 'AVAILABLE' || driverStatus == 'ACTIVE';
    }).toList();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: primaryRedLight,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.assignment_ind, color: primaryRed, size: 20),
            ),
            const SizedBox(width: 12),
            Text(_tr('Assign Driver'),
              style: TextStyle(fontSize: 18, color: textDark),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Select a driver for incident ${incident.id.substring(0, 8)}...',
                style: const TextStyle(fontSize: 14, color: textMedium),
              ),
              const SizedBox(height: 16),
              if (availableDrivers.isEmpty) _buildNoDriversAvailable(),
              if (availableDrivers.isNotEmpty)
                ...availableDrivers
                    .map((driver) => _buildDriverListItem(driver, incident)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_tr('Cancel'),
              style: TextStyle(
                color: textMedium,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoDriversAvailable() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Icon(Icons.error_outline, size: 48, color: textLight),
          const SizedBox(height: 12),
          Text(_tr('No drivers available'),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: textDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'No active drivers found in $_actualDepartmentName',
            style: TextStyle(
              fontSize: 14,
              color: textLight,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _loadDashboardData();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryRed,
              foregroundColor: white,
            ),
            child: Text(_tr('Refresh Drivers')),
          ),
        ],
      ),
    );
  }

  Widget _buildDriverListItem(Map<String, dynamic> driver, Incident incident) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: backgroundGrey,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderLight),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: _orgColor(driver['department'] ?? '').withOpacity(0.2),
          child: Text(
            _getDriverInitials(driver['name'] ?? 'Driver'),
            style: TextStyle(
              color: _orgColor(driver['department'] ?? ''),
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ),
        title: Text(
          driver['name'] ?? 'Unknown Driver',
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: textDark,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              driver['phone'] ?? 'No phone',
              style: const TextStyle(fontSize: 12, color: textMedium),
            ),
            if (driver['ambulanceService'] != null)
              Text(
                driver['ambulanceService']!,
                style: TextStyle(
                    fontSize: 11, color: _orgColor(driver['ambulanceService']!)),
              ),
          ],
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: textLight),
        onTap: () {
          Navigator.pop(context);
          _assignDriver(incident, driver['_id'] ?? driver['id']);
        },
      ),
    );
  }

  void _assignDriver(Incident incident, String driverId) async {
  try {
    // Remove the assignment from current list optimistically
    setState(() => activeIncidents.removeWhere((i) => i.id == incident.id));
    
    // Call the service and check response
    final response = await IncidentService.assignDriver(
      incident, driverId, _actualDepartmentName
    );

    if (mounted) {
      if (response['success'] == true) {
        _showSnack('✅ Driver assigned successfully!', successGreen);
      } else {
        _showSnack('❌ Assignment failed: ${response['error'] ?? 'Unknown error'}', primaryRed);
      }
      await _loadDashboardData();
    }
  } catch (e) {
    if (mounted) {
      _showSnack('Error: $e', primaryRed);
      // Reload data to restore the incident if assignment failed
      await _loadDashboardData();
    }
  }
}

  void _viewIncidentDetails(Incident incident) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DepartmentTrackingScreen(incident: incident),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: textLight,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              color: textDark,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  void _showAnalyticsDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: white,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(_tr('Department Analytics'),
            style: TextStyle(
                color: textDark,
                fontSize: 18,
                fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildAnalyticsRow('Total Today', '$totalToday'),
            _buildAnalyticsRow('Lifetime Missions', '$totalLifetime'), // FIXED TYPO: Lifestyle -> Lifetime
            _buildAnalyticsRow('Pending', '$pendingAssignment'),
            _buildAnalyticsRow('In Progress', '$inProgress'),
            _buildAnalyticsRow('Completed Today', '$completed'),
            _buildAnalyticsRow('Avg Response', '${avgResponseTime} min'),
            _buildAnalyticsRow('Active Drivers', '$activeDrivers'),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(_tr('Close'),
                  style: TextStyle(color: primaryRed))),
        ],
      ),
    );
  }

  Widget _buildAnalyticsRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: textMedium)),
          Text(value,
              style: const TextStyle(
                  color: textDark, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }



Widget _buildDistanceComparison(Incident incident) {
  // Calculate our closest driver
  double ourMinDistance = double.infinity;
  DriverLocation? ourClosest;
  
  // FIX: Check if driverLocations is empty or contains valid objects
  if (driverLocations.isEmpty) {
    return const SizedBox.shrink();
  }
  
  for (final driver in driverLocations) {
    // Ensure driver is a DriverLocation object
    if (driver is DriverLocation) {
      final dist = _calculateDistance(
        driver.location.latitude,
        driver.location.longitude,
        incident.location.latitude ?? 24.8607,
        incident.location.longitude ?? 67.0011,
      );
      if (dist < ourMinDistance) {
        ourMinDistance = dist;
        ourClosest = driver;
      }
    }
  }
  
  // If no drivers found, don't show
  if (ourClosest == null) {
    return const SizedBox.shrink();
  }
  
  // Get ranking info if available
  final ranking = _incidentRankings[incident.id];
  final isClosest = ranking != null && ranking['rank'] == 1;
  final ourRank = ranking != null ? ranking['rank'] : null;
  final ourETA = ranking != null ? ranking['eta'] : null;
  
  return Container(
    margin: const EdgeInsets.symmetric(vertical: 8),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: backgroundGrey,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: borderLight),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('🚑 RESPONSE DISTANCES',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textLight)),
        const SizedBox(height: 8),
        
        // Our department
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: isClosest ? successGreen : primaryRed,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _actualDepartmentName,
                style: TextStyle(
                  fontWeight: isClosest ? FontWeight.bold : FontWeight.normal,
                  fontSize: 13,
                  color: isClosest ? successGreen : textDark,
                ),
              ),
            ),
            if (ourRank != null)
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: ourRank == 1 ? successGreen.withOpacity(0.1) : textLight.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Rank #$ourRank',
                  style: TextStyle(
                    color: ourRank == 1 ? successGreen : textLight,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: (isClosest ? successGreen : primaryRed).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                ourMinDistance < 1
                    ? '${(ourMinDistance * 1000).round()}m'
                    : '${ourMinDistance.toStringAsFixed(1)}km',
                style: TextStyle(
                  color: isClosest ? successGreen : primaryRed,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        
        // ETA if available
        if (ourETA != null) ...[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text(
              'ETA: ~${ourETA} minutes',
              style: TextStyle(
                color: textLight,
                fontSize: 11,
              ),
            ),
          ),
        ],
        
        const SizedBox(height: 8),
        
        // Priority badge if we're closest
        if (isClosest)
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: successGreen.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: successGreen),
            ),
            child: Row(
              children: [
                Icon(Icons.timer, color: successGreen, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'You are closest! Priority claim window: ${ranking?['priorityWindow'] ?? 15} seconds',
                    style: const TextStyle(color: successGreen, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

  void _toggleIncidentSelection(String id) {
    setState(() {
      if (_selectedIncidents.contains(id)) {
        _selectedIncidents.remove(id);
      } else {
        _selectedIncidents.add(id);
      }
    });
  }

  void _handleBulkAction(String action) async {
    if (action == 'clear') {
      setState(() => _selectedIncidents.clear());
      return;
    }
    if (_selectedIncidents.isEmpty) return;
    
    if (action == 'assign') {
      // Show driver selection for bulk assignment
      final availableDrivers = drivers.where((d) => 
        d['status'] == 'AVAILABLE' || d['status'] == 'ACTIVE'
      ).toList();
      
      if (availableDrivers.isEmpty) {
        _showSnack('No available drivers', warningOrange);
        return;
      }
      
      // Show driver selection dialog (simplified for bulk)
      _showSnack('Bulk assign coming soon', primaryRed);
    }
  }

  void _handleMenuSelection(String value) {
    switch (value) {
      case 'analytics_tab':
        setState(() => _selectedTabIndex = 2); // Switch to Analytics tab
        break;
      case 'export':
        _showSnack('Export feature coming soon', primaryRed);
        break;
      case 'settings':
        showDialog(
          context: context,
          builder: (_) => AlertDialog(
            backgroundColor: white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20)),
            title: Text(_tr('Settings')),
            content: Text(_tr('Department settings will be available in the next update.')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(_tr('Close'),
                      style: TextStyle(color: primaryRed))),
            ],
          ),
        );
        break;
    }
  }

  void _showSnack(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message, style: const TextStyle(color: white)),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }
}

