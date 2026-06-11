import 'package:incident_reporting_app/provider/auth_provider.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:incident_reporting_app/models/incident_model.dart';
import 'package:incident_reporting_app/widgets/incident_card.dart';
import 'package:shimmer/shimmer.dart';
import 'package:incident_reporting_app/constants/route_names.dart';
import 'package:incident_reporting_app/services/navigation_service.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:incident_reporting_app/services/admin_service.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:intl/intl.dart';
import 'package:incident_reporting_app/services/socket_service.dart';
import 'package:incident_reporting_app/services/notification_service.dart';
import 'package:incident_reporting_app/provider/language_provider.dart';
import 'package:provider/provider.dart';

// ─── Theme Constants (Unified Red & White — same as CitizenDashboard) ─────────
const Color primaryRed = Color(0xFFC62828);
const Color primaryRedLight = Color(0xFFFFEBEE);
const Color white = Colors.white;
const Color backgroundGrey = Color(0xFFF5F5F5);
const Color textDark = Color(0xFF212121);
const Color textMedium = Color(0xFF757575);
const Color textLight = Color(0xFF9E9E9E);
const Color borderLight = Color(0xFFEEEEEE);
const Color successGreen = Color(0xFF2E7D32);
const Color warningOrange = Color(0xFFC62828); // Changed from orange to red as requested

// ─── Mock Driver Data Model ─────────────────────────────────────────────────
class DriverLocation {
  final String id;
  final String name;
  final String department; // 'Edhi Foundation', 'Chippa Ambulance', 'Aman Foundation'
  final LatLng location;
  final String status; // 'available', 'busy', 'offline'
  final String? assignedIncidentId;

  const DriverLocation({
    required this.id,
    required this.name,
    required this.department,
    required this.location,
    required this.status,
    this.assignedIncidentId,
  });
}

// Org colors
Color _orgColor(String dept) {
  switch (dept.toLowerCase()) {
    case 'edhi foundation':
      return const Color(0xFF1565C0); // Blue
    case 'chippa ambulance':
      return const Color(0xFF2E7D32); // Green
    case 'aman foundation':
      return const Color(0xFF6A1B9A); // Purple
    default:
      return const Color(0xFFC62828); // Red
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

// ─── Mock drivers (replace with real API data) ──────────────────────────────
final List<DriverLocation> _mockDrivers = [
  DriverLocation(
    id: 'd1',
    name: 'Ahmed Khan',
    department: 'Edhi Foundation',
    location: const LatLng(24.8607, 67.0011),
    status: 'available',
  ),
  DriverLocation(
    id: 'd2',
    name: 'Bilal Raza',
    department: 'Edhi Foundation',
    location: const LatLng(24.8750, 67.0200),
    status: 'busy',
    assignedIncidentId: 'INC001',
  ),
  DriverLocation(
    id: 'd3',
    name: 'Farhan Ali',
    department: 'Chippa Ambulance',
    location: const LatLng(24.8450, 67.0300),
    status: 'available',
  ),
  DriverLocation(
    id: 'd4',
    name: 'Usman Tariq',
    department: 'Chippa Ambulance',
    location: const LatLng(24.8900, 67.0150),
    status: 'busy',
    assignedIncidentId: 'INC002',
  ),
  DriverLocation(
    id: 'd5',
    name: 'Kamran Shah',
    department: 'Aman Foundation',
    location: const LatLng(24.8300, 66.9900),
    status: 'available',
  ),
];

// ═══════════════════════════════════════════════════════════════════════════════
//  ADMIN DASHBOARD
// ═══════════════════════════════════════════════════════════════════════════════
class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard>
    with TickerProviderStateMixin {
  String _tr(String key) => context.read<LanguageProvider>().tr(key);

  LanguageProvider get lang => context.watch<LanguageProvider>();
  late AnimationController _pulseController;
  late AnimationController _animController;
  Animation<double> _fadeAnim = const AlwaysStoppedAnimation<double>(1.0);
Timer? _alertPollTimer;
int _lastKnownPendingCount = 0;
bool _showNewIncidentBanner = false;
Incident? _latestNewIncident;
StreamSubscription? _fcmSubscription; // 🔔 FCM stream subscription
  bool _isLoading = true;
  String _searchQuery = '';
  String _selectedFilter = 'all';
  List<String> _selectedIncidents = [];
  String _selectedTab = 'pending'; // 'pending' | 'processed' | 'map' | 'analytics'

  // Map
  late MapController _mapController;
  DriverLocation? _selectedDriver;
  static const LatLng _karachiCenter = LatLng(24.8607, 67.0011);

  // Data
  List<Incident> pendingIncidents = [];
  List<Incident> processedIncidents = [];
  List<Incident> allIncidents = [];
  Map<String, dynamic> dashboardStats = {};
  List<dynamic> userStats = [];
  List<dynamic> departmentStats = [];

  // Computed getters
  int get totalReports => dashboardStats['totalIncidents'] ?? 0;
  int get pendingReview => dashboardStats['pendingIncidents'] ?? 0;
  int get approvedReports => dashboardStats['approvedIncidents'] ?? 0;
  int get completedReports => dashboardStats['completedIncidents'] ?? 0;
  int get rejectedReports => dashboardStats['rejectedIncidents'] ?? 0;
  double get avgResponseTime =>
      (dashboardStats['avgResponseTime'] ?? 0).toDouble();
  bool get hasAlerts => pendingReview > 5;

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: primaryRed,
      statusBarIconBrightness: Brightness.light,
    ));

    _pulseController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat();

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnim =
        CurvedAnimation(parent: _animController, curve: Curves.easeOutQuint);
    _animController.forward(); // start immediately so cards are visible on first build

    _mapController = MapController();
    _loadDashboardData();
    _startAlertPolling();
    SocketService.initialize();
    _initSocketListeners();
    _subscribeFcm(); // 🔔 listen to FCM foreground messages
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _animController.dispose();
    _mapController.dispose();
    _alertPollTimer?.cancel();
    _fcmSubscription?.cancel(); // 🔔 cancel FCM listener
    SocketService.removeAdminListeners();
    super.dispose();
  }


void _initSocketListeners() {
  SocketService.joinAdminOnConnect('admin');

  SocketService.onNewIncident((data) {
    try {
      final incident = Incident.fromJson(data);
      if (mounted) {
        setState(() {
          pendingIncidents.insert(0, incident);
          allIncidents.insert(0, incident);
          _showNewIncidentBanner = true;
          _latestNewIncident = incident;
        });
        HapticFeedback.heavyImpact();
        Future.delayed(const Duration(seconds: 8), () {
          if (mounted) setState(() => _showNewIncidentBanner = false);
        });
      }
    } catch (e) {
      print('⚠️ Socket incident parse error: $e');
    }
  });

  SocketService.onIncidentUpdated((_) {
    if (mounted) _loadDashboardData();
  });
}

/// 🔔 Subscribe to FCM foreground messages — immediately refresh when a notification arrives.
/// This is the reliable fallback when socket times out.
void _subscribeFcm() {
  _fcmSubscription = NotificationService.onFcmMessage.listen((data) {
    print('🔔 FCM message received on admin screen — refreshing data');
    if (!mounted) return;
    // Reload data immediately
    _checkForNewIncidents();
    _loadIncidentsWithFilters();
  });
}
  Future<void> _loadDashboardData() async {
  setState(() => _isLoading = true);
  try {
    final dashboardResult = await AdminService.getAdminDashboard();
    
    print('🔍 Full dashboard result: $dashboardResult');
    
    if (dashboardResult['success'] == true) {
      final raw = dashboardResult['data'];
      
      // Backend may nest under 'data' or return flat
      final data = (raw is Map && raw.containsKey('data'))
          ? raw['data']
          : raw;
      
      print('🔍 Parsed data keys: ${data?.keys?.toList()}');
      
      setState(() {
        // Try multiple possible key names the backend might use
        final statsSource = data?['overview'] ?? data?['stats'] ?? data?['summary'] ?? data;
        
        dashboardStats = {
          'totalIncidents': statsSource?['totalIncidents'] ?? statsSource?['total'] ?? 0,
          'pendingIncidents': statsSource?['pendingIncidents'] ?? statsSource?['pending'] ?? 0,
          'approvedIncidents': statsSource?['approvedIncidents'] ?? statsSource?['approved'] ?? 0,
          'completedIncidents': statsSource?['completedIncidents'] ?? statsSource?['completed'] ?? 0,
          'rejectedIncidents': statsSource?['rejectedIncidents'] ?? statsSource?['rejected'] ?? 0,
          'avgResponseTime': statsSource?['avgResponseTime'] ?? 0.0,
        };

        print('📊 dashboardStats resolved: $dashboardStats');

        // Parse recent incidents safely
        final recentRaw = data?['recentIncidents'] ??
            data?['incidents'] ??
            data?['data'] ??
            [];

        if (recentRaw is List && recentRaw.isNotEmpty) {
          final list = recentRaw
              .map((i) {
                try {
                  return Incident.fromJson(Map<String, dynamic>.from(i));
                } catch (e) {
                  print('⚠️ Failed to parse incident: $e');
                  print('⚠️ Incident data: $i');
                  return null;
                }
              })
              .whereType<Incident>()
              .toList();

          pendingIncidents = list
              .where((i) =>
                  i.status == 'pending' ||
                  (i.status == 'rejected' && i.verificationNeeded == true))
              .toList();
          processedIncidents = list
              .where((i) =>
                  i.status != 'pending' &&
                  !(i.status == 'rejected' && i.verificationNeeded == true))
              .toList();
          allIncidents = list;
        }
      });
    }

    // Always load incidents from the dedicated endpoint
    await _loadIncidentsWithFilters();

  } catch (e, stack) {
    print('💥 _loadDashboardData error: $e');
    print('   $stack');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_tr('Error:')} $e'), backgroundColor: primaryRed),
      );
    }
  } finally {
    if (mounted) {
      setState(() => _isLoading = false);
      _animController.forward(from: 0);
    }
  }
}


void _startAlertPolling() {
  // Poll every 10 seconds for new incidents (was 30s)
  _alertPollTimer = Timer.periodic(const Duration(seconds: 10), (_) async {
    await _checkForNewIncidents();
  });
}

Future<void> _checkForNewIncidents() async {
  try {
    final result = await AdminService.getAdminIncidents(status: 'pending');
    if (result['success'] == true) {
      final outer = result['data'];
      List<dynamic> rawList = [];
      if (outer is Map) {
        final inner = outer['data'] ?? outer['incidents'] ?? outer['docs'] ?? outer;
        rawList = inner is List ? inner : [];
      } else if (outer is List) {
        rawList = outer;
      }

      final newCount = rawList.length;
      if (newCount > _lastKnownPendingCount && _lastKnownPendingCount > 0) {
        // New incident arrived
        final newIncident = rawList.isNotEmpty
            ? Incident.fromJson(Map<String, dynamic>.from(rawList.first))
            : null;

        if (mounted) {
          setState(() {
            _showNewIncidentBanner = true;
            _latestNewIncident = newIncident;
          });

          // Auto-hide banner after 8 seconds
          Future.delayed(const Duration(seconds: 8), () {
            if (mounted) setState(() => _showNewIncidentBanner = false);
          });
        }
      }
      _lastKnownPendingCount = newCount;
    }
  } catch (e) {
    print('⚠️ Alert poll error: $e');
  }
}
  Future<void> _loadIncidentsWithFilters() async {
  try {
    final result = await AdminService.getAdminIncidents(
      status: _selectedFilter == 'all' ? null : _selectedFilter,
      search: _searchQuery.isNotEmpty ? _searchQuery : null,
    );

    print('🔍 getAdminIncidents raw: ${result.keys.toList()}');
    print('🔍 result[data] type: ${result['data'].runtimeType}');

    if (result['success'] == true) {
      // Unwrap nested data — handle all possible structures
      final outer = result['data'];
      List<dynamic> rawList = [];

      if (outer is List) {
        rawList = outer;
      } else if (outer is Map) {
        // Try common nesting patterns
        final inner = outer['data'] ?? outer['incidents'] ?? outer['docs'] ?? outer;
        if (inner is List) {
          rawList = inner;
        } else if (inner is Map) {
          rawList = inner['data'] ?? inner['docs'] ?? [];
        }
      }

      print('📋 Raw incidents count: ${rawList.length}');

      final incidents = rawList
          .map((item) {
            try {
              return Incident.fromJson(Map<String, dynamic>.from(item as Map));
            } catch (e) {
              print('⚠️ Skipping malformed incident: $e');
              print('   Data: $item');
              return null;
            }
          })
          .whereType<Incident>()
          .toList();

      print('✅ Parsed ${incidents.length} incidents');

      if (mounted) {
        setState(() {
          pendingIncidents = incidents
              .where((i) =>
                  i.status == 'pending' ||
                  (i.status == 'rejected' && i.verificationNeeded == true))
              .toList();
          processedIncidents = incidents
              .where((i) =>
                  i.status != 'pending' &&
                  !(i.status == 'rejected' && i.verificationNeeded == true))
              .toList();
          allIncidents = incidents;
        });
      }
    }
  } catch (e, stack) {
    print('💥 Error loading incidents: $e');
    print('   $stack');
  }
}
  // ─── BUILD ────────────────────────────────────────────────────────────────

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_tr('Logout'), style: const TextStyle(color: Colors.black87)),
        content: Text(_tr('Are you sure you want to logout?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_tr('Cancel'), style: const TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              final auth = context.read<AuthProvider>();
              Navigator.pop(context);
              auth.logout();
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFC62828)),
            child: Text(_tr('Logout'), style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return Scaffold(
      backgroundColor: backgroundGrey,
      body: RefreshIndicator(
        color: primaryRed,
        backgroundColor: white,
        onRefresh: _loadDashboardData,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            decelerationRate: ScrollDecelerationRate.fast,
          ),
          slivers: [
            _buildAppBar(),
            if (_showNewIncidentBanner && _latestNewIncident != null)
  SliverToBoxAdapter(child: _buildNewIncidentBanner(_latestNewIncident!)),
            SliverToBoxAdapter(child: _buildAdminGreeting(context)),
            SliverToBoxAdapter(child: _buildMetricsCards()),
            SliverToBoxAdapter(child: _buildQuickActions(context)),
            SliverToBoxAdapter(child: _buildSearchFilterBar()),
            SliverToBoxAdapter(child: _buildTabSelector()),
            if (_isLoading)
              const SliverFillRemaining(
                child: Center(
                    child: CircularProgressIndicator(color: primaryRed)),
              )
            else
              SliverToBoxAdapter(child: _buildTabContent()),
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _loadDashboardData,
        backgroundColor: primaryRed,
        child: const Icon(Icons.refresh_rounded, color: white),
      ),
    );
  }

  // ─── SliverAppBar (same pattern as CitizenDashboard) ─────────────────────
  SliverAppBar _buildAppBar() {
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
                          offset: const Offset(0, 2))
                    ],
                  ),
                  child: const Center(
                    child: Icon(Icons.admin_panel_settings_rounded,
                        color: primaryRed, size: 22),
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
                Text(_tr('Admin Control Center'),
                    style: TextStyle(
                        color: white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
                Text(_tr('Incident Management System'),
                    style:
                        TextStyle(color: white.withOpacity(0.8), fontSize: 11)),
              ],
            ),
          ),
          // Notification badge
          Stack(
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_none_rounded,
                    color: white, size: 26),
                onPressed: () => _showNotificationsDialog(),
              ),
              if (pendingReview > 0)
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
                    child: Text('$pendingReview',
                        style: const TextStyle(
                            color: white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold)),
                  ),
                ),
            ],
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: white),
            onSelected: _handleMenuSelection,
            itemBuilder: (_) => [
              PopupMenuItem(
                  value: 'analytics',
                  child: Row(children: [
                    Icon(Icons.analytics_rounded, size: 20, color: primaryRed),
                    SizedBox(width: 8),
                    Text(_tr('Analytics'))
                  ])),
              PopupMenuItem(
                  value: 'export',
                  child: Row(children: [
                    Icon(Icons.download_rounded,
                        size: 20, color: successGreen),
                    SizedBox(width: 8),
                    Text(_tr('Export Data'))
                  ])),
              PopupMenuItem(
                  value: 'settings',
                  child: Row(children: [
                    Icon(Icons.settings_rounded,
                        size: 20, color: textMedium),
                    SizedBox(width: 8),
                    Text(_tr('Settings'))
                  ])),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Admin Greeting (mirrors CitizenDashboard greeting card) ─────────────
  Widget _buildAdminGreeting(BuildContext context) {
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
                Text(_tr(_getGreeting()),
                    style: const TextStyle(color: white, fontSize: 14)),
                const SizedBox(height: 4),
                Text(_tr('Admin Dashboard'),
                    style: TextStyle(
                        color: white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(_getFormattedDate(),
                    style: TextStyle(color: white.withOpacity(0.8), fontSize: 12)),
              ],
            ),
          ),
          // Language Toggle
          GestureDetector(
            onTap: () {
              context.read<LanguageProvider>().setLanguage(context.read<LanguageProvider>().isUrdu ? 'en' : 'ur');
            },
            child: Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: white.withOpacity(0.3)),
              ),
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
          // Alert indicator
          if (hasAlerts)
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) => Transform.scale(
                scale: 1.0 + 0.08 * _pulseController.value,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.warning_amber_rounded,
                      color: primaryRed, size: 28),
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
              child: const Icon(Icons.shield_rounded,
                  color: white, size: 28),
            ),
        ],
      ),
    );
  }

  // ─── Metrics Cards (3-column, same as CitizenDashboard) ──────────────────
  Widget _buildMetricsCards() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            children: [
              _buildMetricCard('Total', '$totalReports', Icons.folder_copy_rounded),
              const SizedBox(width: 12),
              _buildMetricCard('Pending', '$pendingReview', Icons.pending_actions_rounded),
              const SizedBox(width: 12),
              _buildMetricCard('Approved', '$approvedReports', Icons.verified_user_rounded, color: successGreen),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildMetricCard('Done', '$completedReports', Icons.check_circle_rounded),
              const SizedBox(width: 12),
              _buildMetricCard('Rejected', '$rejectedReports', Icons.cancel_rounded, color: primaryRed),
              const SizedBox(width: 12),
              // Time card
              _buildMetricCard('Avg Triage', '${avgResponseTime.toInt()}m', Icons.timer_outlined),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard(String label, String value, IconData icon, {Color? color}) {
    final activeColor = color ?? primaryRed;
    final activeBg = color != null ? color.withOpacity(0.1) : primaryRedLight;
    
    return Expanded(
      child: Container(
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: activeBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: activeColor, size: 18),
            ),
            const SizedBox(height: 12),
            Text(value,
                style: const TextStyle(
                    color: textDark,
                    fontSize: 22,
                    fontWeight: FontWeight.bold)),
            Text(label,
                style: const TextStyle(
                    color: textLight,
                    fontSize: 11,
                    fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  // ─── Quick Actions (same structure as CitizenDashboard) ───────────────────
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
                  isActive: _selectedTab == 'pending',
                  onTap: () => setState(() => _selectedTab = 'pending'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildActionButton(
                  icon: Icons.done_all_rounded,
                  label: _tr('Processed'),
                  isActive: _selectedTab == 'processed',
                  onTap: () => setState(() => _selectedTab = 'processed'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildActionButton(
                  icon: Icons.map_rounded,
                  label: _tr('Live Map'),
                  isActive: _selectedTab == 'map',
                  onTap: () => setState(() => _selectedTab = 'map'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildActionButton(
                  icon: Icons.analytics_rounded,
                  label: _tr('Analytics'),
                  isActive: _selectedTab == 'analytics',
                  onTap: () => setState(() => _selectedTab = 'analytics'),
                ),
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
            ],
          ),
        ),
      );
    }

  // ─── Search & Filter Bar ──────────────────────────────────────────────────
  Widget _buildSearchFilterBar() {
    if (_selectedTab == 'map') return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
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
                onChanged: (value) {
                  setState(() => _searchQuery = value);
                  _debounceSearch();
                },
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
            onSelected: (value) {
              setState(() => _selectedFilter = value);
              _loadIncidentsWithFilters();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                  value: 'all', child: Text(_tr('All Incidents'))),
              PopupMenuItem(
                  value: 'pending', child: Text(_tr('Pending'))),
              PopupMenuItem(
                  value: 'approved', child: Text(_tr('Approved'))),
              PopupMenuItem(
                  value: 'assigned', child: Text('Assigned')),
              PopupMenuItem(
                  value: 'completed', child: Text(_tr('Completed'))),
              PopupMenuItem(
                  value: 'rejected', child: Text(_tr('Rejected'))),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Tab Selector ─────────────────────────────────────────────────────────
  Widget _buildTabSelector() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Text(
            _selectedTab == 'pending'
                ? 'PENDING INCIDENTS'
                : _selectedTab == 'processed'
                    ? 'PROCESSED INCIDENTS'
                    : _selectedTab == 'map'
                        ? 'LIVE DRIVER MAP'
                        : 'SYSTEM ANALYTICS',
            style: const TextStyle(
                color: textLight,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5),
          ),
          const SizedBox(width: 8),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: primaryRedLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _selectedTab == 'pending'
                  ? '${pendingIncidents.length}'
                  : _selectedTab == 'processed'
                      ? '${processedIncidents.length}'
                      : _selectedTab == 'map'
                          ? '${_mockDrivers.length}'
                          : 'Live',
              style: const TextStyle(
                  color: primaryRed,
                  fontSize: 10,
                  fontWeight: FontWeight.bold),
            ),
          ),
          if (_selectedIncidents.isNotEmpty) ...[
            const SizedBox(width: 8),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: primaryRedLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: primaryRed),
              ),
              child: Text(
                '${_selectedIncidents.length} selected',
                style: const TextStyle(
                    color: primaryRed,
                    fontSize: 10,
                    fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ─── Tab Content ──────────────────────────────────────────────────────────
  Widget _buildTabContent() {
    switch (_selectedTab) {
      case 'map':
        return _buildDriverMapSection();
      case 'processed':
        return _buildProcessedContent();
      case 'analytics':
        return _buildAnalyticsSection();
      default:
        return _buildPendingContent();
    }
  }

  // ─── ANALYTICS SECTION ────────────────────────────────────────────────────
  Widget _buildAnalyticsSection() {
    return FutureBuilder<Map<String, dynamic>>(
      future: AdminService.getDetailedAnalytics(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 400,
            child: Center(child: CircularProgressIndicator(color: primaryRed)),
          );
        }

        if (snapshot.hasError || snapshot.data?['success'] != true) {
          return SizedBox(
            height: 200,
            child: Center(
              child: Text('Error loading analytics: ${snapshot.error ?? "Unknown error"}', 
                style: const TextStyle(color: textLight)),
            ),
          );
        }

        final analytics = snapshot.data!['data'] ?? {};
        
        // Fallback Dummy Data for UI (Ensures a full dashboard for demo)
        final rawCategoryStats = List.from(analytics['categoryStats'] ?? []);
        final categoryStats = rawCategoryStats.isNotEmpty ? rawCategoryStats : [
          {'_id': 'Car Accident', 'count': 84},
          {'_id': 'Bike Accident', 'count': 62},
          {'_id': 'Dumper Accident', 'count': 28},
          {'_id': 'Bus Accident', 'count': 15},
          {'_id': 'Truck Accident', 'count': 9},
        ];

        final rawEfficiencyStats = List.from(analytics['efficiencyStats'] ?? []);
        final efficiencyStats = rawEfficiencyStats.isNotEmpty ? rawEfficiencyStats : [
          {'_id': 'Car Accident', 'avgTime': 14.5},
          {'_id': 'Bike Accident', 'avgTime': 18.2},
          {'_id': 'Dumper Accident', 'avgTime': 24.0},
          {'_id': 'Bus Accident', 'avgTime': 12.8},
        ];

        final rawDepartmentVolume = List.from(analytics['departmentVolume'] ?? []);
        final departmentVolume = rawDepartmentVolume.isNotEmpty ? rawDepartmentVolume : [
          {'_id': 'Edhi Foundation', 'count': 125},
          {'_id': 'Chippa Ambulance', 'count': 98},
          {'_id': 'Aman Foundation', 'count': 42},
        ];

        final userMetricsList = List.from(analytics['userMetrics'] ?? []);
        final userMetrics = userMetricsList.isNotEmpty ? userMetricsList[0] : {};
        final roles = List.from(userMetrics['roles'] ?? []);
        
        final driverRole = roles.firstWhere((r) => r['_id'] == 'driver', orElse: () => {'count': 0});
        final totalDrivers = driverRole['count'] as int;
        
        int displayTotalReports = totalReports;
        if (displayTotalReports == 0) {
          displayTotalReports = categoryStats.fold(0, (sum, c) => sum + (c['count'] as int));
        }

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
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
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                        color: primaryRedLight, shape: BoxShape.circle),
                    child: const Icon(Icons.analytics_rounded,
                        color: primaryRed, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Text(_tr('System Performance'),
                      style: TextStyle(
                          color: textDark,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 24),
              _buildAnalyticsRow('Total Reports', '$displayTotalReports', subtitle: 'System-wide cases'),
              _buildAnalyticsRow('Fleet Status', '$totalDrivers', 
                subtitle: 'Total drivers in database', trailing: 'Drivers'),
              const Divider(height: 48),
              
              Text(_tr('DECISION ANALYTICS (LIFETIME)'), 
                  style: TextStyle(fontWeight: FontWeight.bold, color: textLight, fontSize: 11, letterSpacing: 0.5)),
              const SizedBox(height: 16),
              _buildDecisionStatsInline(approvedReports, rejectedReports),
              const Divider(height: 48),
              
              Text(_tr('ACCIDENT CATEGORIES'), 
                  style: TextStyle(fontWeight: FontWeight.bold, color: textLight, fontSize: 11, letterSpacing: 0.5)),
              const SizedBox(height: 16),
              ...categoryStats.take(5).map((cat) => Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: Row(
                  children: [
                    Container(width: 8, height: 8, decoration: const BoxDecoration(color: successGreen, shape: BoxShape.circle)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(cat['_id'], style: const TextStyle(fontSize: 14, color: textDark, fontWeight: FontWeight.w500))),
                    Text('${cat['count']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: textDark)),
                  ],
                ),
              )),
              
              const Divider(height: 48),
              Text(_tr('DEPARTMENT WORKLOAD'), 
                  style: TextStyle(fontWeight: FontWeight.bold, color: textLight, fontSize: 11, letterSpacing: 0.5)),
              const SizedBox(height: 16),
              ...departmentVolume.map((dep) => Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: Row(
                  children: [
                    Icon(Icons.business_center_outlined, size: 16, color: textMedium),
                    const SizedBox(width: 12),
                    Expanded(child: Text(dep['_id'], style: const TextStyle(fontSize: 14, color: textDark, fontWeight: FontWeight.w500))),
                    Text('${dep['count']} cases', 
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: textDark)),
                  ],
                ),
              )),

              const Divider(height: 48),
              Text(_tr('TRIAGE EFFICIENCY (AVG MIN)'), 
                  style: TextStyle(fontWeight: FontWeight.bold, color: textLight, fontSize: 11, letterSpacing: 0.5)),
              const SizedBox(height: 16),
              ...efficiencyStats.map((eff) => Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: Row(
                  children: [
                    Icon(Icons.timer_outlined, size: 16, color: primaryRed.withOpacity(0.6)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(eff['_id'], style: const TextStyle(fontSize: 14, color: textDark, fontWeight: FontWeight.w500))),
                    Text('${((eff['avgTime'] ?? 0) as num).round()} min', 
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: primaryRed)),
                  ],
                ),
              )),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  // ─── PENDING CONTENT ──────────────────────────────────────────────────────
  Widget _buildPendingContent() {
    final filtered = _searchQuery.isEmpty
        ? pendingIncidents
        : pendingIncidents
            .where((i) =>
                (i.description
                        ?.toLowerCase()
                        .contains(_searchQuery.toLowerCase()) ??
                    false) ||
                i.id.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                i.location.address
                    .toLowerCase()
                    .contains(_searchQuery.toLowerCase()))
            .toList();

    return Column(
      children: [
        if (hasAlerts) _buildAlertBanner(context),
        if (_selectedIncidents.isNotEmpty) _buildBulkActionsBar(),
        _buildIncidentsList(filtered, isPending: true),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildAlertBanner(BuildContext context) {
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
                Text(_tr('High Priority Alert'),
                    style: TextStyle(
                        color: white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15)),
                Text('$pendingReview incidents awaiting review',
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

  // ─── Dashboard Overview (inline stats) ───────────────────────────────────
  Widget _buildDashboardOverview() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr('DASHBOARD OVERVIEW'),
              style: TextStyle(
                  color: textLight,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5)),
          const SizedBox(height: 12),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            childAspectRatio: 1.5,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            children: [
              _buildStatCard('Total Reports', '$totalReports',
                  Icons.description_rounded, primaryRed),
              _buildStatCard('Pending', '$pendingReview',
                  Icons.pending_actions_rounded, warningOrange),
              _buildStatCard('Approved', '$approvedReports',
                  Icons.check_circle_rounded, successGreen),
              _buildStatCard('Completed', '$completedReports',
                  Icons.done_all_rounded, const Color(0xFF1565C0)),
            ],
          ),
          const SizedBox(height: 12),
          _buildPerformanceCard(),
        ],
      ),
    );
  }

  Widget _buildStatCard(
      String title, String value, IconData icon, Color color) {
    return Container(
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
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(height: 8),
          Text(title,
              style:
                  const TextStyle(color: textLight, fontSize: 10),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          Text(value,
              style: const TextStyle(
                  color: textDark,
                  fontSize: 20,
                  fontWeight: FontWeight.bold)),
        ],
      ),
    ).animate().fadeIn(delay: const Duration(milliseconds: 100));
  }

  Widget _buildPerformanceCard() {
    return Container(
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr('PERFORMANCE METRICS'),
              style: TextStyle(
                  color: textLight,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildPerfItem('Response',
                  '${avgResponseTime.toStringAsFixed(1)}m',
                  Icons.timer_rounded, primaryRed),
              _buildPerfItem('Success Rate',
                  '${_calculateSuccessRate()}%',
                  Icons.trending_up_rounded, successGreen),
              _buildPerfItem('Drivers',
                  '${_mockDrivers.where((d) => d.status == 'available').length} avail',
                  Icons.directions_car_rounded, const Color(0xFF1565C0)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPerfItem(
      String label, String value, IconData icon, Color color) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
              color: color.withOpacity(0.1), shape: BoxShape.circle),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(height: 6),
        Text(value,
            style: const TextStyle(
                color: textDark,
                fontSize: 14,
                fontWeight: FontWeight.bold)),
        Text(label,
            style: const TextStyle(color: textLight, fontSize: 10)),
      ],
    );
  }

  // ─── PROCESSED CONTENT ────────────────────────────────────────────────────
  Widget _buildProcessedContent() {
    final filtered = _searchQuery.isEmpty
        ? processedIncidents
        : processedIncidents
            .where((i) =>
                (i.description
                        ?.toLowerCase()
                        .contains(_searchQuery.toLowerCase()) ??
                    false) ||
                i.id.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                i.location.address
                    .toLowerCase()
                    .contains(_searchQuery.toLowerCase()))
            .toList();

    return Column(
      children: [
        _buildProcessedSummary(),
        const SizedBox(height: 16),
        _buildIncidentsList(filtered, isPending: false),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildProcessedSummary() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr('PROCESSING SUMMARY'),
              style: TextStyle(
                  color: textLight,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5)),
          const SizedBox(height: 12),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            childAspectRatio: 1.5,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            children: [
              _buildStatCard('Approved', '$approvedReports',
                  Icons.check_circle_rounded, successGreen),
              _buildStatCard('Completed', '$completedReports',
                  Icons.done_all_rounded, const Color(0xFF1565C0)),
              _buildStatCard('Rejected', '$rejectedReports',
                  Icons.cancel_rounded, primaryRed),
              _buildStatCard('Avg Response',
                  '${avgResponseTime.toStringAsFixed(1)}m',
                  Icons.timer_rounded, warningOrange),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Incidents List ───────────────────────────────────────────────────────
  Widget _buildIncidentsList(List<Incident> incidents,
      {required bool isPending}) {
    if (incidents.isEmpty) {
      return _buildEmptyState(
        isPending ? 'No pending incidents' : 'No processed incidents',
        isPending
            ? 'All incidents have been reviewed'
            : 'Processed incidents will appear here',
        isPending
            ? Icons.check_circle_outline_rounded
            : Icons.history_rounded,
      );
    }
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: incidents.length,
      itemBuilder: (context, index) {
        final incident = incidents[index];
        final isSelected = _selectedIncidents.contains(incident.id);
        return Column(
          children: [
            if (index > 0) const SizedBox(height: 12),
            FadeTransition(
              opacity: _fadeAnim,
              child: GestureDetector(
                onLongPress: isPending
                    ? () => _toggleIncidentSelection(incident.id)
                    : null,
                child: Stack(
                  children: [
                    IncidentCard(
                      incident: incident,
                      isPending: isPending,
                      isAdminView: true,
                      onApprove: isPending
                          ? () => _approveIncident(incident)
                          : null,
                      onReject: isPending
                          ? () => _rejectIncident(incident)
                          : null,
                      onAssignDepartment: isPending
                          ? () => _showDepartmentDialog(incident)
                          : null,
                    ),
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

  // ─── DRIVER MAP SECTION ───────────────────────────────────────────────────
  Widget _buildDriverMapSection() {
    return Column(
      children: [
        // Legend
        _buildMapLegend(),
        const SizedBox(height: 12),
        // Map
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            height: 380,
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
                    options: const MapOptions(
                      initialCenter: _karachiCenter,
                      initialZoom: 12.0,
                      maxZoom: 18.0,
                      minZoom: 8.0,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                        subdomains: const ['a', 'b', 'c'],
                        userAgentPackageName: 'com.incident.reporting.app',
                      ),
                      MarkerLayer(
                        markers: _mockDrivers.map((driver) {
                          final color = _orgColor(driver.department);
                          return Marker(
                            point: driver.location,
                            width: 56,
                            height: 64,
                            child: GestureDetector(
                              onTap: () =>
                                  setState(() => _selectedDriver = driver),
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
                                            color:
                                                color.withOpacity(0.4),
                                            blurRadius: 8,
                                            offset: const Offset(0, 3))
                                      ],
                                    ),
                                    child: Icon(
                                        _orgIcon(driver.department),
                                        color: white,
                                        size: 20),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 5, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: driver.status == 'available'
                                          ? successGreen
                                          : warningOrange,
                                      borderRadius:
                                          BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      driver.status == 'available'
                                          ? '●'
                                          : '■',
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
                      // Incident markers
                      MarkerLayer(
                        markers: pendingIncidents.map((incident) {
                          final lat =
                              incident.location.latitude ?? 24.8607;
                          final lng =
                              incident.location.longitude ?? 67.0011;
                          return Marker(
                            point: LatLng(lat, lng),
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
                                          color: primaryRed
                                              .withOpacity(0.4),
                                          blurRadius: 8,
                                          offset: const Offset(0, 3))
                                    ],
                                  ),
                                  child: const Icon(
                                      Icons.warning_amber_rounded,
                                      color: white,
                                      size: 18),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: primaryRed,
                                    borderRadius:
                                        BorderRadius.circular(4),
                                  ),
                                  child: Text(_tr('INC'),
                                      style: TextStyle(
                                          color: white, fontSize: 7,fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                  // Map header overlay
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: primaryRed,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(20),
                          topRight: Radius.circular(20),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                                color: white.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(8)),
                            child: const Icon(Icons.map_rounded,
                                color: white, size: 18),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_tr('LIVE DRIVER MAP'),
                                    style: TextStyle(
                                        color: white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.5)),
                                Text(_tr('Real-time ambulance locations'),
                                    style: TextStyle(
                                        color: white,
                                        fontSize: 10)),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedBuilder(
                                  animation: _pulseController,
                                  builder: (context, child) =>
                                      Transform.scale(
                                    scale:
                                        1.0 + 0.3 * _pulseController.value,
                                    child: Container(
                                      width: 7,
                                      height: 7,
                                      decoration: const BoxDecoration(
                                          color: successGreen,
                                          shape: BoxShape.circle),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(_tr('LIVE'),
                                    style: TextStyle(
                                        color: primaryRed,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Map controls
                  Positioned(
                    bottom: 12,
                    right: 12,
                    child: Column(
                      children: [
                        _buildMapControlBtn(Icons.add_rounded, () {
                          _mapController.move(
                              _mapController.camera.center,
                              _mapController.camera.zoom + 1);
                        }),
                        const SizedBox(height: 8),
                        _buildMapControlBtn(Icons.remove_rounded, () {
                          _mapController.move(
                              _mapController.camera.center,
                              _mapController.camera.zoom - 1);
                        }),
                        const SizedBox(height: 8),
                        _buildMapControlBtn(Icons.center_focus_strong_rounded,
                            () {
                          _mapController.move(_karachiCenter, 12.0);
                        }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // Selected driver info card
        if (_selectedDriver != null) _buildDriverInfoCard(_selectedDriver!),
        const SizedBox(height: 12),
        // Drivers list
        _buildDriversList(),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildMapControlBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 6,
                offset: const Offset(0, 2))
          ],
        ),
        child: Icon(icon, color: textDark, size: 18),
      ),
    );
  }

  Widget _buildMapLegend() {
    final orgs = [
      ('Edhi Foundation', const Color(0xFF1565C0)),
      ('Chippa Ambulance', const Color(0xFF2E7D32)),
      ('Aman Foundation', const Color(0xFF6A1B9A)),
      ('Incident', primaryRed),
    ];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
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
        ],
      ),
    );
  }

  Widget _buildDriverInfoCard(DriverLocation driver) {
    final color = _orgColor(driver.department);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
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
                    if (driver.assignedIncidentId != null) ...[
                      const SizedBox(width: 8),
                      Text('Case: ${driver.assignedIncidentId}',
                          style: const TextStyle(
                              color: textLight, fontSize: 11)),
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
              child:
                  const Icon(Icons.close_rounded, color: textLight, size: 16),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDriversList() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr('ALL DRIVERS'),
              style: TextStyle(
                  color: textLight,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5)),
          const SizedBox(height: 10),
          ..._mockDrivers.map((driver) {
            final color = _orgColor(driver.department);
            return GestureDetector(
              onTap: () {
                setState(() => _selectedDriver = driver);
                _mapController.move(driver.location, 15.0);
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: white,
                  borderRadius: BorderRadius.circular(14),
                  border: _selectedDriver?.id == driver.id
                      ? Border.all(color: color, width: 1.5)
                      : null,
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 2))
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                          color: color.withOpacity(0.1),
                          shape: BoxShape.circle),
                      child:
                          Icon(_orgIcon(driver.department), color: color, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(driver.name,
                              style: const TextStyle(
                                  color: textDark,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600)),
                          Text(driver.department,
                              style: const TextStyle(
                                  color: textLight, fontSize: 11)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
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
                                ? 'Available'
                                : 'Busy',
                            style: TextStyle(
                                color: driver.status == 'available'
                                    ? successGreen
                                    : warningOrange,
                                fontSize: 11,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Icon(Icons.arrow_forward_ios_rounded,
                            size: 12, color: textLight),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ─── Bulk Actions Bar ─────────────────────────────────────────────────────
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
                  value: 'approve',
                  child: Row(children: [
                    Icon(Icons.check_circle, color: successGreen, size: 18),
                    SizedBox(width: 8),
                    Text(_tr('Approve All'))
                  ])),
              PopupMenuItem(
                  value: 'reject',
                  child: Row(children: [
                    Icon(Icons.cancel, color: primaryRed, size: 18),
                    SizedBox(width: 8),
                    Text(_tr('Reject All'))
                  ])),
              PopupMenuItem(
                  value: 'assign',
                  child: Row(children: [
                    Icon(Icons.assignment, color: textMedium, size: 18),
                    SizedBox(width: 8),
                    Text(_tr('Assign Department'))
                  ])),
              PopupMenuItem(
                  value: 'clear',
                  child: Row(children: [
                    Icon(Icons.clear_all, color: textLight, size: 18),
                    SizedBox(width: 8),
                    Text(_tr('Clear Selection'))
                  ])),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Empty State ──────────────────────────────────────────────────────────
  Widget _buildEmptyState(
      String title, String subtitle, IconData icon) {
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
              _buildNotifItem('High Priority',
                  '$pendingReview incidents need review',
                  Icons.warning_amber_rounded, primaryRed),
              _buildNotifItem('Driver Status',
                  '${_mockDrivers.where((d) => d.status == 'available').length} drivers available',
                  Icons.directions_car_rounded, successGreen),
              _buildNotifItem('New Reports',
                  '${pendingIncidents.length} new reports today',
                  Icons.description_rounded, warningOrange),
            ],
          ),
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
                color: primaryRed,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withOpacity(0.5)),
              ),
              alignment: Alignment.center,
              child: Text(
                context.watch<LanguageProvider>().isUrdu ? 'English' : 'اردو',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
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

  void _showAnalyticsDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                  color: primaryRedLight, shape: BoxShape.circle),
              child: const Icon(Icons.analytics_rounded,
                  color: primaryRed, size: 20),
            ),
            const SizedBox(width: 12),
            Text(_tr('Detailed Analytics'),
                style: TextStyle(
                    color: textDark,
                    fontSize: 20,
                    fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: FutureBuilder<Map<String, dynamic>>(
            future: AdminService.getDetailedAnalytics(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox(
                  height: 200,
                  child: Center(child: CircularProgressIndicator(color: primaryRed)),
                );
              }

              if (snapshot.hasError || snapshot.data?['success'] != true) {
                return SizedBox(
                  height: 100,
                  child: Center(
                    child: Text(_tr('Error loading analytics'), 
                      style: TextStyle(color: textLight)),
                  ),
                );
              }

              final analytics = snapshot.data!['data'] ?? {};
              
              // Fallback Dummy Data for UI (Ensures a full dashboard for demo)
              final rawCategoryStats = List.from(analytics['categoryStats'] ?? []);
              final categoryStats = rawCategoryStats.isNotEmpty ? rawCategoryStats : [
                {'_id': 'Car Accident', 'count': 84},
                {'_id': 'Bike Accident', 'count': 62},
                {'_id': 'Dumper Accident', 'count': 28},
                {'_id': 'Bus Accident', 'count': 15},
                {'_id': 'Truck Accident', 'count': 9},
              ];

              final rawEfficiencyStats = List.from(analytics['efficiencyStats'] ?? []);
              final efficiencyStats = rawEfficiencyStats.isNotEmpty ? rawEfficiencyStats : [
                {'_id': 'Car Accident', 'avgTime': 14.5},
                {'_id': 'Bike Accident', 'avgTime': 18.2},
                {'_id': 'Dumper Accident', 'avgTime': 24.0},
                {'_id': 'Bus Accident', 'avgTime': 12.8},
              ];

              final rawDepartmentVolume = List.from(analytics['departmentVolume'] ?? []);
              final departmentVolume = rawDepartmentVolume.isNotEmpty ? rawDepartmentVolume : [
                {'_id': 'Edhi Foundation', 'count': 125},
                {'_id': 'Chippa Ambulance', 'count': 98},
                {'_id': 'Aman Foundation', 'count': 42},
              ];

              final volumeTrend = List.from(analytics['volumeTrend'] ?? []);
              final userMetricsList = List.from(analytics['userMetrics'] ?? []);
              final statusStats = List.from(analytics['statusStats'] ?? []);

              // New Faceted Parsing
              final userMetrics = userMetricsList.isNotEmpty ? userMetricsList[0] : {};
              final roles = List.from(userMetrics['roles'] ?? []);
              
              final driverRole = roles.firstWhere((r) => r['_id'] == 'driver', orElse: () => {'count': 0});
              final totalDrivers = driverRole['count'] as int;
              
              // Total Reports Fallback (if overview is 0, sum categories)
              int displayTotalReports = totalReports;
              if (displayTotalReports == 0) {
                displayTotalReports = categoryStats.fold(0, (sum, c) => sum + (c['count'] as int));
              }

              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildAnalyticsRow('Total Reports', '$displayTotalReports', subtitle: 'System-wide cases'),
                    _buildAnalyticsRow('Fleet Status', '$totalDrivers', 
                      subtitle: 'Total drivers in database', trailing: 'Drivers'),
                    const Divider(height: 32),
                    
                    Text(_tr('Decision Analytics (Lifetime)'), 
                        style: TextStyle(fontWeight: FontWeight.bold, color: textDark, fontSize: 13)),
                    const SizedBox(height: 12),
                    // Decision Analytics reads from already-loaded dashboardStats
                    // (always accurate — no dependency on stale statusStats)
                    _buildDecisionStatsInline(approvedReports, rejectedReports),
                    const Divider(height: 24),
                    
                    Text(_tr('Top Categories'), 
                        style: TextStyle(fontWeight: FontWeight.bold, color: textDark, fontSize: 13)),
                    const SizedBox(height: 12),
                    ...categoryStats.take(3).map((cat) => Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: Row(
                        children: [
                          Container(width: 8, height: 8, decoration: const BoxDecoration(color: successGreen, shape: BoxShape.circle)),
                          const SizedBox(width: 8),
                          Expanded(child: Text(cat['_id'], style: const TextStyle(fontSize: 12, color: textMedium))),
                          Text('${cat['count']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        ],
                      ),
                    )),
                    
                    const Divider(height: 24),
                    Text(_tr('Department Load'), 
                        style: TextStyle(fontWeight: FontWeight.bold, color: textDark, fontSize: 13)),
                    const SizedBox(height: 12),
                    ...departmentVolume.take(2).map((dep) => Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: Row(
                        children: [
                          Icon(Icons.business_center_outlined, size: 14, color: textLight),
                          const SizedBox(width: 8),
                          Expanded(child: Text(dep['_id'], style: const TextStyle(fontSize: 12, color: textMedium))),
                          Text('${dep['count']} cases', 
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: textDark)),
                        ],
                      ),
                    )),

                    const Divider(height: 24),
                    Text(_tr('Efficiency (Avg Min)'), 
                        style: TextStyle(fontWeight: FontWeight.bold, color: textDark, fontSize: 13)),
                    const SizedBox(height: 12),
                    ...efficiencyStats.take(2).map((eff) => Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: Row(
                        children: [
                          Icon(Icons.timer_outlined, size: 14, color: primaryRed.withOpacity(0.5)),
                          const SizedBox(width: 8),
                          Expanded(child: Text(eff['_id'], style: const TextStyle(fontSize: 12, color: textMedium))),
                          Text('${((eff['avgTime'] ?? 0) as num).round()} min', 
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: primaryRed)),
                        ],
                      ),
                    )),
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(_tr('Dismiss'),
                  style: TextStyle(color: textLight, fontWeight: FontWeight.bold))),
        ],
      ),
    );
  }

  Widget _buildAnalyticsRow(String label, String value, {String? subtitle, String? trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(color: textMedium, fontSize: 13)),
              Text(value, style: const TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 15)),
            ],
          ),
          if (subtitle != null || trailing != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (subtitle != null) Text(subtitle, style: const TextStyle(color: textLight, fontSize: 10)),
                if (trailing != null) Text(trailing, style: const TextStyle(color: successGreen, fontSize: 10, fontWeight: FontWeight.bold)),
              ],
            ),
        ],
      ),
    );
  }

  // Inline version: uses values already in memory, no async dependency.
  Widget _buildDecisionStatsInline(int approved, int rejected) {
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: successGreen.withOpacity(0.05),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: successGreen.withOpacity(0.2)),
            ),
            child: Column(
              children: [
                Text(_tr('Approved'),
                    style: TextStyle(
                        color: successGreen,
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('$approved',
                    style: const TextStyle(
                        color: textDark,
                        fontSize: 20,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(_tr('incl. in-progress'),
                    style: TextStyle(color: successGreen.withOpacity(0.6), fontSize: 9)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: primaryRed.withOpacity(0.05),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: primaryRed.withOpacity(0.2)),
            ),
            child: Column(
              children: [
                Text(_tr('Rejected'),
                    style: TextStyle(
                        color: primaryRed,
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('$rejected',
                    style: const TextStyle(
                        color: textDark,
                        fontSize: 20,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(_tr('admin rejected'),
                    style: TextStyle(color: primaryRed.withOpacity(0.6), fontSize: 9)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // Legacy version kept for reference (not used)
  Widget _buildDecisionStats(List<dynamic> stats) {
    final approvedObj = stats.firstWhere((s) => s['_id'] == 'approved', orElse: () => {'count': 0});
    final rejectedObj = stats.firstWhere((s) => s['_id'] == 'rejected', orElse: () => {'count': 0});
    final approved = approvedObj['count'] ?? 0;
    final rejected = rejectedObj['count'] ?? 0;
    return _buildDecisionStatsInline(approved as int, rejected as int);
  }

  Widget _buildNewIncidentBanner(Incident incident) {
  return GestureDetector(
    onTap: () {
      setState(() => _showNewIncidentBanner = false);
      // Switch to pending tab and show the incident
      setState(() => _selectedTab = 'pending');
      _loadDashboardData();
    },
    child: Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: warningOrange,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: warningOrange.withOpacity(0.4),
            blurRadius: 15,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: _pulseController,
            builder: (_, __) => Transform.scale(
              scale: 1.0 + 0.15 * _pulseController.value,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: white.withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.notification_important_rounded,
                    color: white, size: 22),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('🚨 NEW INCIDENT REPORTED',
                    style: TextStyle(
                        color: white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        letterSpacing: 0.3)),
                const SizedBox(height: 3),
                Text(
                  '${incident.category} · ${incident.location.address}',
                  style: TextStyle(color: white.withOpacity(0.9), fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(_tr('VIEW'),
                style: TextStyle(
                    color: warningOrange,
                    fontWeight: FontWeight.bold,
                    fontSize: 11)),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => setState(() => _showNewIncidentBanner = false),
            child: const Icon(Icons.close_rounded, color: white, size: 18),
          ),
        ],
      ),
    ),
  ).animate().slideY(begin: -1, duration: 400.ms).fadeIn();
}

  Future<String?> _showDepartmentSelectionDialog() {
    final departments = ['Edhi Foundation', 'Chippa Ambulance', 'Aman Foundation'];
    return showDialog<String?>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: white,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(_tr('Assign Department'),
            style: TextStyle(
                color: textDark,
                fontSize: 18,
                fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: departments.map((dept) {
            final color = _orgColor(dept);
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                  color: backgroundGrey,
                  borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                      color: color.withOpacity(0.1),
                      shape: BoxShape.circle),
                  child: Icon(_orgIcon(dept), color: color, size: 18),
                ),
                title: Text(dept,
                    style: const TextStyle(
                        color: textDark, fontWeight: FontWeight.w500)),
                trailing: const Icon(Icons.arrow_forward_ios_rounded,
                    size: 14, color: textLight),
                onTap: () => Navigator.pop(context, dept),
              ),
            );
          }).toList(),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(_tr('Cancel'),
                  style: TextStyle(color: textMedium))),
        ],
      ),
    );
  }

  Future<String?> _showRejectionReasonDialog() async {
    final controller = TextEditingController();
    return showDialog<String?>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: white,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(_tr('Rejection Reason'),
            style: TextStyle(
                color: textDark,
                fontSize: 18,
                fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_tr('Please provide a reason:'),
                style: TextStyle(color: textMedium)),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              maxLines: 3,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: _tr('Enter reason...'),
                hintStyle: const TextStyle(color: textLight),
                filled: true,
                fillColor: backgroundGrey,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(_tr('Cancel'),
                  style: TextStyle(color: textMedium))),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final bool hasText = value.text.trim().isNotEmpty;
              return AnimatedOpacity(
                duration: const Duration(milliseconds: 250),
                opacity: hasText ? 1.0 : 0.0,
                child: AbsorbPointer(
                  absorbing: !hasText,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, controller.text.trim()),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: primaryRed,
                        foregroundColor: white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10))),
                    child: Text(_tr('Submit')),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  void _showDepartmentDialog(Incident incident) {
    final departments = [
      'Edhi Foundation',
      'Chippa Ambulance',
      'Aman Foundation'
    ];
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: white,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(_tr('Assign Department'),
            style: TextStyle(
                color: textDark,
                fontSize: 18,
                fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: departments.map((dept) {
              final color = _orgColor(dept);
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                    color: backgroundGrey,
                    borderRadius: BorderRadius.circular(12)),
                child: ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: color.withOpacity(0.1),
                        shape: BoxShape.circle),
                    child: Icon(_orgIcon(dept), color: color, size: 18),
                  ),
                  title: Text(dept,
                      style: const TextStyle(color: textDark)),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded,
                      size: 14, color: textLight),
                  onTap: () {
                    Navigator.pop(context);
                    _assignToDepartment(incident, dept);
                  },
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  // ─── Action Methods ───────────────────────────────────────────────────────
  void _approveIncident(Incident incident) async {
  // Show simple confirmation — NO department selection
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      backgroundColor: white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: const BoxDecoration(color: primaryRedLight, shape: BoxShape.circle),
          child: const Icon(Icons.check_circle_rounded, color: primaryRed, size: 20),
        ),
        const SizedBox(width: 12),
        Text(_tr('Approve Incident'), style: TextStyle(color: textDark, fontSize: 18, fontWeight: FontWeight.bold)),
      ]),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Approve this ${incident.category} incident?',
              style: const TextStyle(color: textMedium, fontSize: 14)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: backgroundGrey, borderRadius: BorderRadius.circular(10)),
            child: Text(
              'ID: ${incident.id}\nLocation: ${incident.location.address}',
              style: const TextStyle(color: textDark, fontSize: 12),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(_tr('Cancel'), style: TextStyle(color: textMedium)),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryRed,
            foregroundColor: white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text(_tr('Approve')),
        ),
      ],
    ),
  );

  if (confirmed != true) return;

  try {
    final result = await AdminService.approveIncident(incident.id);
    if (result['success'] == true) {
      await _loadDashboardData();
      _showSnack('✅ Incident approved successfully', successGreen);
    } else {
      _showSnack('❌ Error: ${result['error']}', primaryRed);
    }
  } catch (e) {
    _showSnack('❌ Error: $e', primaryRed);
  }
}

 void _rejectIncident(Incident incident) async {
  final reason = await _showRejectionReasonDialog();
  if (reason == null || reason.isEmpty) return;
  try {
    final result = await AdminService.rejectIncident(incident.id, reason);
    if (result['success'] == true || result['data'] != null) {
      await _loadDashboardData();
      _showSnack('Incident rejected', successGreen);
    } else {
      _showSnack('Error: ${result['error'] ?? result['message']}', primaryRed);
    }
  } catch (e) {
    _showSnack('Error: $e', primaryRed);
  }
}
  void _assignToDepartment(Incident incident, String department) async {
    try {
      final result =
          await AdminService.bulkAssignDepartment([incident.id], department);
      if (result['success']) {
        await _loadDashboardData();
        _showSnack('Assigned to $department', successGreen);
      } else {
        _showSnack('Error: ${result['error']}', primaryRed);
      }
    } catch (e) {
      _showSnack('Error: $e', primaryRed);
    }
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
    try {
      switch (action) {
        case 'approve':
          final dept = await _showDepartmentSelectionDialog();
          if (dept != null) {
            final r = await AdminService.bulkApproveIncidents(
                _selectedIncidents,
                department: dept);
            if (r['success']) {
              _loadDashboardData();
              setState(() => _selectedIncidents.clear());
              _showSnack('Bulk approved → $dept', successGreen);
            }
          }
          break;
        case 'reject':
          final reason = await _showRejectionReasonDialog();
          if (reason != null && reason.isNotEmpty) {
            final r = await AdminService.bulkRejectIncidents(
                _selectedIncidents, reason);
            if (r['success']) {
              _loadDashboardData();
              setState(() => _selectedIncidents.clear());
              _showSnack('Bulk rejected', successGreen);
            }
          }
          break;
        case 'assign':
          final dept = await _showDepartmentSelectionDialog();
          if (dept != null) {
            final r = await AdminService.bulkAssignDepartment(
                _selectedIncidents, dept);
            if (r['success']) {
              _loadDashboardData();
              setState(() => _selectedIncidents.clear());
              _showSnack('Bulk assigned → $dept', successGreen);
            }
          }
          break;
      }
    } catch (e) {
      _showSnack('Error: $e', primaryRed);
    }
  }

  void _handleMenuSelection(String value) {
    switch (value) {
      case 'analytics':
        setState(() => _selectedTab = 'analytics');
        break;
      case 'export':
        _showSnack('Export coming soon...', const Color(0xFF1565C0));
        break;
      case 'settings':
        showDialog(
          context: context,
          builder: (_) => AlertDialog(
            backgroundColor: white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20)),
            title: Text(_tr('Settings')),
            content: Text(_tr('System settings will be available in the next update.')),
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

  // ─── Utility ──────────────────────────────────────────────────────────────
  int _calculateSuccessRate() {
    if (totalReports == 0) return 0;
    return ((completedReports / totalReports) * 100).round();
  }

  String _getGreeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning';
    if (h < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  String _getFormattedDate() =>
      DateFormat('EEEE, MMMM d, yyyy').format(DateTime.now());

  Timer? _debounceTimer;
  void _debounceSearch() {
    _debounceTimer?.cancel();
    _debounceTimer =
        Timer(const Duration(milliseconds: 500), _loadIncidentsWithFilters);
  }
}
