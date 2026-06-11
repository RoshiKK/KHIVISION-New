// providers/auth_provider.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:incident_reporting_app/endpoint.dart';
import 'package:incident_reporting_app/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:incident_reporting_app/services/api_service.dart';
import 'package:incident_reporting_app/services/navigation_service.dart';
import 'package:incident_reporting_app/constants/route_names.dart';

enum AuthStatus {
  unknown,      // App just launched, checking stored session
  authenticated,
  unauthenticated,
}

class AuthProvider extends ChangeNotifier {
  static const String _tokenKey = 'auth_token';
  static const String _userKey = 'user_data';
  static const String _onboardingKey = 'has_seen_onboarding';
  static const String _splashKey = 'has_seen_splash';
  static const String _expiryKey = 'token_expiry';

  AuthStatus _status = AuthStatus.unknown;
  Map<String, dynamic>? _user;
  String? _token;
  String? _error;
  bool _isLoading = false;
  bool _hasSeenOnboarding = false;
  bool _hasSeenSplash = false;

  // ─── Getters ──────────────────────────────────────────
  AuthStatus get status => _status;
  Map<String, dynamic>? get user => _user;
  String? get token => _token;
  String? get error => _error;
  bool get isLoading => _isLoading;
  bool get isAuthenticated => _status == AuthStatus.authenticated;
  bool get hasSeenOnboarding => _hasSeenOnboarding;
  bool get hasSeenSplash => _hasSeenSplash;
  String? get userRole => _user?['role'];
  String? get userName => _user?['name'];
  String? get userEmail => _user?['email'];
  String? get userDepartment => _user?['department'];
  String? get userId => _user?['_id'] ?? _user?['id'];

  // ─── Initialize (called on app start) ─────────────────
  /// Call this in main.dart before runApp, or in a FutureBuilder.
  /// Restores session from SharedPreferences so the user is not
  /// sent back to the login screen after closing the app.
  Future<void> initialize() async {
    _setLoading(true);

    try {
      final prefs = await SharedPreferences.getInstance();
      _hasSeenOnboarding = prefs.getBool(_onboardingKey) ?? false;

      final storedToken = prefs.getString(_tokenKey);
      final storedUserString = prefs.getString(_userKey);
      final expiry = prefs.getInt(_expiryKey);

      bool isExpired = false;
      if (expiry != null) {
        if (DateTime.now().millisecondsSinceEpoch > expiry) {
          isExpired = true;
          debugPrint('⏳ Persistent mobile token has expired');
        }
      }

      if (storedToken != null && storedUserString != null && !isExpired) {
        // Restore token into ApiService headers
        ApiService.setAuthToken(storedToken);
        _token = storedToken;

        final storedUser = json.decode(storedUserString) as Map<String, dynamic>;
        _normaliseUserIds(storedUser);
        _user = storedUser;

        // ── Verify token with server (best-effort only) ──────────────────
        // IMPORTANT: Only clear the session on an explicit 401 (token rejected
        // by the server). On network errors, timeouts, or any other failure we
        // KEEP the cached session so the user is not kicked to the login screen
        // just because the backend is slow or unreachable.
        try {
          final verifyResponse = await ApiService.get(ApiEndpoints.verifyToken)
              .timeout(const Duration(seconds: 8));

          if (verifyResponse['success'] == true) {
            _status = AuthStatus.authenticated;
            debugPrint('✅ Session restored for: ${_user!['email']}');
          } else if (verifyResponse['statusCode'] == 401) {
            // Token explicitly rejected — force re-login
            await _clearStorage(prefs);
            _status = AuthStatus.unauthenticated;
            debugPrint('🔒 Token rejected by server (401) — clearing session');
          } else {
            // Server error, non-401 failure, etc. — keep cached session
            _status = AuthStatus.authenticated;
            debugPrint(
              '⚠️ Token verify returned non-401 failure '
              '(statusCode: ${verifyResponse['statusCode']}) — '
              'keeping cached session for: ${_user!['email']}',
            );
          }
        } catch (e) {
          // Network error / timeout — keep cached session, DO NOT clear storage
          _status = AuthStatus.authenticated;
          debugPrint(
            '⚠️ Token verify failed (network/timeout) — '
            'keeping cached session for: ${_user!['email']} | error: $e',
          );
        }
        // ────────────────────────────────────────────────────────────────
      } else {
        if (isExpired) {
          await _clearStorage(prefs);
        }
        _status = AuthStatus.unauthenticated;
        debugPrint('ℹ️ No stored session found or token expired');
      }
    } catch (e) {
      debugPrint('💥 Error during AuthProvider.initialize: $e');
      _status = AuthStatus.unauthenticated;
    }

    // Wait 4 seconds to show splash screen on every launch
    await Future.delayed(const Duration(seconds: 4));
    _setLoading(false);
  }

  // ─── Onboarding ───────────────────────────────────────
  Future<void> completeOnboarding() async {
    _hasSeenOnboarding = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingKey, true);
    notifyListeners();
  }

  // ─── Login ────────────────────────────────────────────
  Future<bool> login(String email, String password) async {
    _setLoading(true);
    _error = null;

    try {
      final cleanedEmail = email.trim().toLowerCase();

      final response = await ApiService.post(ApiEndpoints.login, {
        'email': cleanedEmail,
        'password': password,
      });

      if (response['success'] == true) {
        final token = response['data']['token'] as String;
        final user = Map<String, dynamic>.from(response['data']['user']);

        _normaliseUserIds(user);
        _applyDepartmentFallback(user, cleanedEmail);

        // Persist to storage
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_tokenKey, token);
        await prefs.setString(_userKey, json.encode(user));
        // Add 30-day token expiry
        final expiry = DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch;
        await prefs.setInt(_expiryKey, expiry);

        ApiService.setAuthToken(token);
        _token = token;
        _user = user;
        _status = AuthStatus.authenticated;

        // Send the latest FCM token to the backend now that we're authenticated.
        // This covers the case where the token was obtained before login.
        NotificationService().sendTokenAfterLogin();

        debugPrint('✅ Login successful: ${user['email']} | role: ${user['role']}');
        _setLoading(false);
        return true;

      } else {
        _error = response['error'] ?? 'Login failed';
        _status = AuthStatus.unauthenticated;
        debugPrint('❌ Login failed: $_error');
        _setLoading(false);
        return false;
      }
    } catch (e) {
      _error = 'Connection error. Please check your internet.';
      debugPrint('💥 Login exception: $e');
      _setLoading(false);
      return false;
    }
  }

  // ─── Register ─────────────────────────────────────────
  Future<bool> register(Map<String, dynamic> userData) async {
    _setLoading(true);
    _error = null;

    try {
      final response = await ApiService.post(ApiEndpoints.register, userData);

      if (response['success'] == true) {
        final token = response['data']['token'] as String;
        final user = Map<String, dynamic>.from(response['data']['user']);

        _normaliseUserIds(user);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_tokenKey, token);
        await prefs.setString(_userKey, json.encode(user));
        // Add 30-day token expiry
        final expiry = DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch;
        await prefs.setInt(_expiryKey, expiry);

        ApiService.setAuthToken(token);
        _token = token;
        _user = user;
        _status = AuthStatus.authenticated;

        // Register FCM token with the backend for the newly created account.
        NotificationService().sendTokenAfterLogin();

        debugPrint('✅ Registration successful: ${user['email']}');
        _setLoading(false);
        return true;

      } else {
        _error = response['error'] ?? 'Registration failed';
        debugPrint('❌ Registration failed: $_error');
        _setLoading(false);
        return false;
      }
    } catch (e) {
      _error = 'Connection error. Please check your internet.';
      debugPrint('💥 Register exception: $e');
      _setLoading(false);
      return false;
    }
  }

  // ─── Logout ───────────────────────────────────────────
  Future<void> logout() async {
    _setLoading(true);

    try {
      // Best-effort server logout (don't block on failure)
      await ApiService.post(ApiEndpoints.logout, {}).timeout(
        const Duration(seconds: 5),
      );
    } catch (_) {
      debugPrint('⚠️ Server logout failed — clearing local session anyway');
    }

    final prefs = await SharedPreferences.getInstance();
    await _clearStorage(prefs);

    _status = AuthStatus.unauthenticated;
    _user = null;
    _token = null;
    _error = null;

    debugPrint('👋 User logged out - clearing navigation stack');
    _setLoading(false);

    // Clear the navigation stack to return to the root (AuthGate)
    NavigationService.navigatorKey.currentState?.popUntil((route) => route.isFirst);
  }

  // ─── Refresh current user from server ─────────────────
  Future<void> refreshUser() async {
    try {
      final response = await ApiService.get(ApiEndpoints.me);
      if (response['success'] == true) {
        final user = Map<String, dynamic>.from(response['data']);
        _normaliseUserIds(user);
        _user = user;

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_userKey, json.encode(user));

        notifyListeners();
        debugPrint('🔄 User data refreshed');
      }
    } catch (e) {
      debugPrint('❌ Failed to refresh user: $e');
    }
  }

  // ─── Update profile ───────────────────────────────────
  Future<bool> updateDetails(Map<String, dynamic> details) async {
    _setLoading(true);
    _error = null;

    try {
      final response = await ApiService.put(ApiEndpoints.updateDetails, details);
      if (response['success'] == true) {
        await refreshUser();
        _setLoading(false);
        return true;
      } else {
        _error = response['error'] ?? 'Update failed';
        _setLoading(false);
        return false;
      }
    } catch (e) {
      _error = 'Connection error';
      _setLoading(false);
      return false;
    }
  }

  // ─── Update password ──────────────────────────────────
  Future<bool> updatePassword(String current, String newPass) async {
    _setLoading(true);
    _error = null;

    try {
      final response = await ApiService.put(ApiEndpoints.updatePassword, {
        'currentPassword': current,
        'newPassword': newPass,
      });
      _setLoading(false);
      if (response['success'] == true) return true;
      _error = response['error'] ?? 'Password update failed';
      return false;
    } catch (e) {
      _error = 'Connection error';
      _setLoading(false);
      return false;
    }
  }

  // ─── Clear error ──────────────────────────────────────
  void clearError() {
    _error = null;
    notifyListeners();
  }

  // ─── Private helpers ──────────────────────────────────
  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _normaliseUserIds(Map<String, dynamic> user) {
    if (user['_id'] != null) {
      user['id'] = user['_id'];
      user['userId'] = user['_id'];
    }
  }

  /// Temporary fallback: auto-fill department from email if backend returns null.
  void _applyDepartmentFallback(Map<String, dynamic> user, String email) {
    if (user['department'] == null) {
      if (email.contains('chippa')) {
        user['department'] = 'Chippa Ambulance';
      } else if (email.contains('edhi')) {
        user['department'] = 'Edhi Foundation';
      }
    }
  }

  Future<void> _clearStorage(SharedPreferences prefs) async {
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);
    await prefs.remove(_expiryKey);
    ApiService.removeAuthToken();
  }
}