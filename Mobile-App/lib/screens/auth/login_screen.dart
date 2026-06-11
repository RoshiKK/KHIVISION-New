import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:http/http.dart';
import 'package:provider/provider.dart';
import 'package:incident_reporting_app/provider/auth_provider.dart';
import 'package:incident_reporting_app/provider/language_provider.dart';
import 'package:incident_reporting_app/screens/auth/register_screen.dart';
import 'package:incident_reporting_app/constants/route_names.dart';
import 'package:incident_reporting_app/services/navigation_service.dart';
import 'package:incident_reporting_app/services/auth_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String _tr(String key) => context.read<LanguageProvider>().tr(key);

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _loginError;
  bool _showError = false;
  bool _autovalidate = false;

 void _login() async {
   // Enable auto-validation after first submit attempt
   setState(() {
     _autovalidate = true;
     _loginError = null;
     _showError = false;
   });

   if (_formKey.currentState!.validate()) {
     setState(() => _isLoading = true);

     final auth = context.read<AuthProvider>();
     final success = await auth.login(
       _emailController.text.trim(),
       _passwordController.text,
     );

     if (!mounted) return;

     setState(() => _isLoading = false);

     if (success) {
       ScaffoldMessenger.of(context).showSnackBar(
         SnackBar(
           content: Row(
             children: [
               const Icon(Icons.check_circle, color: Colors.white, size: 20),
               const SizedBox(width: 8),
               Text('${_tr('Welcome')} ${auth.userName}'),
             ],
           ),
           backgroundColor: const Color(0xFFC62828),
           behavior: SnackBarBehavior.floating,
           shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
           margin: const EdgeInsets.all(16),
         ),
       );
       // AuthGate will automatically rebuild and navigate to the right
       // dashboard because it watches AuthProvider — no manual navigation needed!
     } else {
       setState(() {
         _loginError = auth.error ?? 'Login failed. Please try again.';
         _showError = true;
       });
     }
   }
 }

  void _navigateBasedOnRole(String role) {
    String routeName;

    switch (role) {
      case 'citizen':
        routeName = RouteNames.citizenDashboard;
        break;
      case 'admin':
        routeName = RouteNames.adminDashboard;
        break;
      case 'department':
        routeName = RouteNames.departmentScreen;
        break;
      case 'driver':
        routeName = RouteNames.driverScreen;
        break;
      case 'hospital':
        routeName = RouteNames.hospitalScreen;
        break;
      case 'superadmin':
        routeName = RouteNames.superAdminScreen;
        break;
      default:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_tr('Unknown role'))),
        );
        return;
    }

    NavigationService.navigateWithReplacement(routeName);
  }

  IconData _getErrorIcon(String error) {
    final lower = error.toLowerCase();
    if (lower.contains('password') || lower.contains('incorrect')) {
      return Icons.lock_outline;
    } else if (lower.contains('email') || lower.contains('account found')) {
      return Icons.person_off_outlined;
    } else if (lower.contains('deactivated')) {
      return Icons.block;
    } else if (lower.contains('restricted')) {
      return Icons.gpp_bad_outlined;
    } else if (lower.contains('connection') || lower.contains('internet') || lower.contains('network')) {
      return Icons.wifi_off_rounded;
    } else if (lower.contains('timeout')) {
      return Icons.timer_off_outlined;
    }
    return Icons.error_outline;
  }

  Color _getErrorColor(String error) {
    final lower = error.toLowerCase();
    if (lower.contains('deactivated') || lower.contains('restricted')) {
      return Colors.orange.shade700;
    } else if (lower.contains('connection') || lower.contains('internet') || lower.contains('network') || lower.contains('timeout')) {
      return Colors.blue.shade700;
    }
    return const Color(0xFFC62828);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(_tr('Login')),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          GestureDetector(
            onTap: () {
              context.read<LanguageProvider>().setLanguage(context.read<LanguageProvider>().isUrdu ? 'en' : 'ur');
            },
            child: Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Center(
                child: Text(
                  context.watch<LanguageProvider>().isUrdu ? 'English' : 'اردو',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              color: Colors.red,
              image: DecorationImage(
                image: AssetImage('assets/images/bg_pattern.jpeg'),
                fit: BoxFit.cover,
              ),
            ),
          ),
          SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Form(
                key: _formKey,
                autovalidateMode: _autovalidate
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 40),
                    Hero(
                      tag: 'logo',
                      child: Image.asset(
                        'assets/images/logo.png',
                        height: 120,
                      ),
                    ).animate().fadeIn(duration: 500.ms).scale(),
                    Text(_tr('Welcome Back'),
                      style: Theme.of(context).textTheme.displayLarge?.copyWith(
                            color: const Color(0xFFC62828),
                            fontWeight: FontWeight.bold,
                          ),
                      textAlign: TextAlign.center,
                    )
                        .animate()
                        .fadeIn(duration: 500.ms)
                        .slideY(begin: -0.5, end: 0),
                    const SizedBox(height: 8),
                    Text(_tr('Sign in to continue'),
                      style: Theme.of(context).textTheme.bodyLarge,
                      textAlign: TextAlign.center,
                    )
                        .animate()
                        .fadeIn(duration: 500.ms)
                        .slideY(begin: -0.5, end: 0),
                    const SizedBox(height: 32),

                    // ── Inline Error Banner ──
                    if (_showError && _loginError != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 20),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _getErrorColor(_loginError!).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _getErrorColor(_loginError!).withOpacity(0.4),
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: _getErrorColor(_loginError!).withOpacity(0.15),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _getErrorIcon(_loginError!),
                                color: _getErrorColor(_loginError!),
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_tr('Login Failed'),
                                    style: TextStyle(
                                      color: _getErrorColor(_loginError!),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _loginError!,
                                    style: TextStyle(
                                      color: _getErrorColor(_loginError!).withOpacity(0.85),
                                      fontSize: 13,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: () => setState(() {
                                _showError = false;
                                _loginError = null;
                              }),
                              child: Icon(
                                Icons.close,
                                size: 18,
                                color: _getErrorColor(_loginError!).withOpacity(0.6),
                              ),
                            ),
                          ],
                        ),
                      )
                          .animate()
                          .fadeIn(duration: 300.ms)
                          .slideY(begin: -0.3, end: 0)
                          .shake(hz: 3, duration: 400.ms),

                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _emailController,
                      decoration: InputDecoration(
                        labelText: _tr('Email'),
                        prefixIcon: Icon(Icons.email),
                      ),
                      keyboardType: TextInputType.emailAddress,
                      onChanged: (_) {
                        // Clear server error when user starts editing
                        if (_showError) {
                          setState(() {
                            _showError = false;
                            _loginError = null;
                          });
                        }
                      },
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return _tr('Please enter your email');
                        }
                        value = value.trim();
                        if (!value.contains('@')) {
                          return _tr('Please enter a valid email address');
                        }
                        // More thorough email validation
                        final emailRegex = RegExp(
                          r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
                        );
                        if (!emailRegex.hasMatch(value)) {
                          return _tr('Invalid email format (e.g. user@example.com)');
                        }
                        return null;
                      },
                    )
                        .animate()
                        .fadeIn(delay: 200.ms, duration: 500.ms)
                        .slideX(begin: -0.5, end: 0),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _passwordController,
                      decoration: InputDecoration(
                        labelText: _tr('Password'),
                        prefixIcon: const Icon(Icons.lock),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility
                                : Icons.visibility_off,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                        ),
                      ),
                      obscureText: _obscurePassword,
                      onChanged: (_) {
                        // Clear server error when user starts editing
                        if (_showError) {
                          setState(() {
                            _showError = false;
                            _loginError = null;
                          });
                        }
                      },
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return _tr('Please enter your password');
                        }
                        if (value.length < 6) {
                          return _tr('Password must be at least 6 characters');
                        }
                        return null;
                      },
                    )
                        .animate()
                        .fadeIn(delay: 300.ms, duration: 500.ms)
                        .slideX(begin: -0.5, end: 0),
                    const SizedBox(height: 24),
                    _isLoading
                        ? Center(
                            child: Column(
                              children: [
                                const SizedBox(
                                  height: 48,
                                  width: 48,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 3,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      Color(0xFFC62828),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(_tr('Signing in...'),
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.8),
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ElevatedButton(
                            onPressed: _login,
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              backgroundColor: Theme.of(context).primaryColor,
                            ),
                            child: Text(_tr('Sign In'),
                              style:
                                  TextStyle(fontSize: 18, color: Colors.white),
                            ),
                          )
                            .animate()
                            .fadeIn(delay: 400.ms, duration: 500.ms)
                            .slideY(begin: 0.5, end: 0),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _tr('Don\'t have an account?'),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const RegisterScreen(),
                              ),
                            );
                          },
                          child: Text(_tr('Sign Up')),
                        ),
                      ],
                    )
                        .animate()
                        .fadeIn(delay: 500.ms, duration: 500.ms)
                        .slideY(begin: 0.5, end: 0),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
