import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class VpnGuard extends StatefulWidget {
  final Widget child;

  const VpnGuard({Key? key, required this.child}) : super(key: key);

  @override
  _VpnGuardState createState() => _VpnGuardState();
}

class _VpnGuardState extends State<VpnGuard> {
  bool _isVpnOn = false;
  bool _isChecking = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _checkVpnStatus();
    // Poll every 5 seconds to detect if VPN is turned on while using the app
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      _checkVpnStatus();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _checkVpnStatus() async {
    bool vpnDetected = false;
    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.any,
      );
      
      for (var interface in interfaces) {
        final name = interface.name.toLowerCase();
        if (name.contains('tun') || 
            name.contains('tap') || 
            name.contains('ppp') || 
            name.contains('pptp') || 
            name.contains('ipsec') || 
            name.contains('vpn')) {
          vpnDetected = true;
          break;
        }
      }
    } catch (e) {
      debugPrint('Failed to check VPN status: $e');
    }

    if (mounted) {
      setState(() {
        _isVpnOn = vpnDetected;
        _isChecking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isChecking) {
      // Splash screen equivalent while initial check is happening
      return const Scaffold(
        backgroundColor: Color(0xFFF5F7FA),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFDC2626)),
              ),
              SizedBox(height: 24),
              Text(
                'Initializing Application...',
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 18,
                  fontFamily: 'Inter',
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_isVpnOn) {
      // Shuts the app down by rendering nothing except the dialog overlay
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Container(color: Colors.black),
            Center(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 32,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'VPN Detected',
                      style: TextStyle(
                        color: Color(0xFFDC2626),
                        fontWeight: FontWeight.bold,
                        fontSize: 24,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Please close the VPN then reopen the app.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'The application has been shut down for security reasons.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () {
                          // Try to exit the app
                          SystemNavigator.pop();
                        },
                        child: const Text(
                          'Exit App',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return widget.child;
  }
}
