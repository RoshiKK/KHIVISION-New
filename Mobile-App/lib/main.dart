// // main.dart - FIXED VERSION
// import 'dart:async';

// import 'package:flutter/material.dart';
// import 'package:flutter/services.dart';
// import 'package:flutter_localizations/flutter_localizations.dart';
// import 'package:incident_reporting_app/constants/route_names.dart';
// import 'package:incident_reporting_app/screens/case_detail.dart';
// import 'package:incident_reporting_app/screens/citizen_dashboard.dart';
// import 'package:incident_reporting_app/services/navigation_service.dart';
// import 'package:incident_reporting_app/services/auth_service.dart';
// import 'package:incident_reporting_app/services/api_service.dart';
// import 'package:incident_reporting_app/theme/app_theme.dart';
// import 'package:incident_reporting_app/screens/splash_screen.dart';
// import 'package:incident_reporting_app/screens/onboarding_screen.dart';
// import 'package:incident_reporting_app/screens/auth/login_screen.dart';
// import 'package:incident_reporting_app/screens/auth/register_screen.dart';
// import 'package:incident_reporting_app/screens/department_screen.dart';
// import 'package:incident_reporting_app/screens/driver_screen.dart';
// import 'package:incident_reporting_app/screens/hospital_screen.dart';
// import 'package:incident_reporting_app/screens/super_admin_screen.dart';
// import 'package:incident_reporting_app/screens/user_report_screen.dart';
// import 'package:incident_reporting_app/screens/auth_wrapper.dart';
// import 'package:incident_reporting_app/screens/admin_dashboard.dart';

// void main() {
//   WidgetsFlutterBinding.ensureInitialized();
//   SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp])
//       .then((_) async {
//     print('🚀 Starting application...');
    
//     // Initialize with timeout to prevent white screen
//     await _initializeAppWithTimeout();
    
//     runApp(const MyApp());
//   });
// }

// // Initialize with timeout to prevent hanging
// Future<void> _initializeAppWithTimeout() async {
//   try {
//     // Set a timeout for initialization
//     await ApiService.initialize().timeout(const Duration(seconds: 10));
//     print('✅ API service initialized successfully');
//   } on TimeoutException {
//     print('⚠️ API initialization timed out, continuing anyway');
//   } catch (e) {
//     print('❌ API initialization error: $e, continuing anyway');
//   }
// }

// class MyApp extends StatefulWidget {
//   const MyApp({super.key});

//   @override
//   State<MyApp> createState() => _MyAppState();
// }

// class _MyAppState extends State<MyApp> {
//   bool isDarkMode = false;

//   void toggleTheme(bool value) {
//     setState(() {
//       isDarkMode = value;
//     });
//   }

//   @override
//   Widget build(BuildContext context) {
//     return MaterialApp(
//       navigatorKey: NavigationService.navigatorKey,
//       title: 'Emergency Response',
//       debugShowCheckedModeBanner: false,
//       theme: isDarkMode ? AppTheme.darkTheme : AppTheme.lightTheme,
//       darkTheme: AppTheme.darkTheme,
//       themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
//       localizationsDelegates: const [
//         GlobalMaterialLocalizations.delegate,
//         GlobalWidgetsLocalizations.delegate,
//         GlobalCupertinoLocalizations.delegate,
//       ],
//       supportedLocales: const [Locale('en', 'US')],
//       initialRoute: RouteNames.splash,
//       routes: {
//         RouteNames.splash: (context) => const SplashScreen(),
//         RouteNames.onboarding: (context) =>
//             OnboardingScreen(toggleTheme: toggleTheme),
//         RouteNames.login: (context) => const LoginScreen(),
//         RouteNames.register: (context) => const RegisterScreen(),
//         RouteNames.roleSelection: (context) => const AuthWrapper(),
//         RouteNames.adminDashboard: (context) => const AdminDashboard(),
//         RouteNames.departmentScreen: (context) => const DepartmentDashboard(),
//         RouteNames.driverScreen: (context) => const DriverScreen(),
//         RouteNames.hospitalScreen: (context) => const MainHospitalScreen(),
//         RouteNames.superAdminScreen: (context) => const SuperAdminScreen(),
//         RouteNames.userReportScreen: (context) => const EnhancedIncidentScreen(),
//         RouteNames.caseDetailScreen: (context) => const CaseDetailScreen(
//           incident: {}, // Pass actual incident data when navigating
//         ),      
//         RouteNames.citizenDashboard: (context) => const CitizenDashboardScreen(),
//       },
//     );
//   }
// }

// main.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:incident_reporting_app/provider/auth_provider.dart';
import 'package:incident_reporting_app/provider/language_provider.dart';
import 'package:provider/provider.dart';

import 'package:incident_reporting_app/constants/route_names.dart';
import 'package:incident_reporting_app/screens/case_detail.dart';
import 'package:incident_reporting_app/screens/citizen_dashboard.dart';
import 'package:incident_reporting_app/services/navigation_service.dart';
import 'package:incident_reporting_app/services/api_service.dart';
import 'package:incident_reporting_app/theme/app_theme.dart';
import 'package:incident_reporting_app/screens/splash_screen.dart';
import 'package:incident_reporting_app/screens/onboarding_screen.dart';
import 'package:incident_reporting_app/screens/auth/login_screen.dart';
import 'package:incident_reporting_app/screens/auth/register_screen.dart';
import 'package:incident_reporting_app/screens/department_screen.dart';
import 'package:incident_reporting_app/screens/driver_screen.dart';
import 'package:incident_reporting_app/screens/hospital_screen.dart';
import 'package:incident_reporting_app/screens/super_admin_screen.dart';
import 'package:incident_reporting_app/screens/user_report_screen.dart';
import 'package:incident_reporting_app/screens/auth_wrapper.dart';
import 'package:incident_reporting_app/screens/admin_dashboard.dart';

import 'package:incident_reporting_app/services/auth_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:incident_reporting_app/firebase_options.dart';
import 'package:incident_reporting_app/services/notification_service.dart';
import 'package:incident_reporting_app/widgets/vpn_guard.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp])
      .then((_) async {
    print('🚀 Starting application...');

    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await _initializeAppWithTimeout();

    // Ensure Auth token is loaded BEFORE we try to send the FCM token to the backend
    await AuthService.initialize();

    final authProvider = AuthProvider();
    authProvider.initialize(); // Let this run in background for splash screen delay
    
    // Initialize notification service (MUST be awaited)
    await NotificationService().initialize();


    final languageProvider = LanguageProvider();

    runApp(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
          ChangeNotifierProvider<LanguageProvider>.value(value: languageProvider),
        ],
        child: const MyApp(),
      ),
    );
  });
}

Future<void> _initializeAppWithTimeout() async {
  try {
    await ApiService.initialize().timeout(const Duration(seconds: 10));
    print('✅ API service initialized successfully');
  } on TimeoutException {
    print('⚠️ API initialization timed out, continuing anyway');
  } catch (e) {
    print('❌ API initialization error: $e, continuing anyway');
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool isDarkMode = false;

  void toggleTheme(bool value) {
    setState(() => isDarkMode = value);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: NavigationService.navigatorKey,
      title: 'Emergency Response',
      debugShowCheckedModeBanner: false,
      theme: isDarkMode ? AppTheme.darkTheme : AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('en', 'US'),
        Locale('ur', 'PK'),
      ],
      locale: context.watch<LanguageProvider>().locale,
      // FIX 1: Use home: instead of initialRoute.
      // Flutter does not allow both home: AND a '/' key in routes at the same time.
      // RouteNames.splash (which was '/' before) is removed from the routes map.
      home: VpnGuard(child: AuthGate(toggleTheme: toggleTheme)),
      routes: {
        // ⚠️  RouteNames.splash intentionally removed.
        //     SplashScreen is shown by AuthGate (status == unknown).
        //     If you ever need to push to it manually, use Navigator.push() not pushNamed.
        RouteNames.onboarding: (context) =>
            OnboardingScreen(toggleTheme: toggleTheme),
        RouteNames.login: (context) => const LoginScreen(),
        RouteNames.register: (context) => const RegisterScreen(),
        RouteNames.roleSelection: (context) => const AuthWrapper(),
        RouteNames.adminDashboard: (context) => const AdminDashboard(),
        RouteNames.citizenDashboard: (context) => const CitizenDashboardScreen(),
        RouteNames.departmentScreen: (context) => const DepartmentDashboard(),
        RouteNames.driverScreen: (context) => const DriverScreen(),
        RouteNames.hospitalScreen: (context) => const MainHospitalScreen(),
        RouteNames.superAdminScreen: (context) => const SuperAdminScreen(),
        RouteNames.userReportScreen: (context) => const QuickIncidentReportScreen(),
        RouteNames.caseDetailScreen: (context) => const CaseDetailScreen(
          incident: {},
        ),
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// AuthGate
// ─────────────────────────────────────────────────────────────────────────────

class AuthGate extends StatelessWidget {
  final Function(bool) toggleTheme;
  const AuthGate({super.key, required this.toggleTheme});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    switch (auth.status) {
      case AuthStatus.unknown:
        if (auth.hasSeenSplash) {
          return const Scaffold(
            backgroundColor: Colors.black,
            body: Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFC62828)),
              ),
            ),
          );
        }
        return const SplashScreen();
      case AuthStatus.authenticated:
        return _dashboardForRole(auth.userRole ?? '');
      case AuthStatus.unauthenticated:
        if (!auth.hasSeenOnboarding) {
          return OnboardingScreen(toggleTheme: toggleTheme);
        }
        return const LoginScreen();
    }
  }

  Widget _dashboardForRole(String role) {
    switch (role) {
      case 'citizen':
        return const CitizenDashboardScreen();
      case 'admin':
        return const AdminDashboard();
      case 'department':
        return const DepartmentDashboard();
      case 'driver':
        return const DriverScreen();
      case 'hospital':
        return const MainHospitalScreen();
      case 'superadmin':
        return const SuperAdminScreen();
      default:
        return const LoginScreen();
    }
  }
}