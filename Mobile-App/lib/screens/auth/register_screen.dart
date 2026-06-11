import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:incident_reporting_app/provider/auth_provider.dart';
import 'package:incident_reporting_app/provider/language_provider.dart';
import 'package:incident_reporting_app/screens/auth/login_screen.dart';
import 'package:incident_reporting_app/services/auth_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  String _tr(String key) => context.read<LanguageProvider>().tr(key);

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();
  final _cnicController = TextEditingController();
  final _ambulanceServiceController = TextEditingController();
  final _licenseController = TextEditingController();
  final _vehicleRegController = TextEditingController();
  final _emergencyContactController = TextEditingController();
  final _experienceController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  String _selectedRole = 'citizen';
  String? _selectedAmbulanceService;
  String? _selectedBloodGroup;

  final List<String> _ambulanceServices = [
    'Edhi Foundation',
    'Chippa Ambulance',
  ];

  final List<String> _bloodGroups = [
    'A+',
    'A-',
    'B+',
    'B-',
    'O+',
    'O-',
    'AB+',
    'AB-'
  ];

  bool get isCitizen => _selectedRole == 'citizen';
  bool get isDriver => _selectedRole == 'driver';

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    _cnicController.dispose();
    _ambulanceServiceController.dispose();
    _licenseController.dispose();
    _vehicleRegController.dispose();
    _emergencyContactController.dispose();
    _experienceController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (_formKey.currentState!.validate()) {
      setState(() {
        _isLoading = true;
      });

      try {
        // Prepare user data
        Map<String, dynamic> userData = {
          'name': _nameController.text.trim(),
          'email': _emailController.text.trim(),
          'phone': _phoneController.text.trim(),
          'cnic': _cnicController.text.trim(),
          'password': _passwordController.text,
          'role': _selectedRole,
        };

        // Add driver-specific fields if role is driver
        if (isDriver) {
          userData.addAll({
            'ambulanceService': _selectedAmbulanceService,
            'drivingLicense': _licenseController.text.trim(),
            'department': _selectedAmbulanceService, // Same as ambulance service
            // Additional driver fields (optional)
            'bloodGroup': _selectedBloodGroup,
            'vehicleRegistration': _vehicleRegController.text.trim(),
            'emergencyContact': _emergencyContactController.text.trim(),
            'experience': _experienceController.text.trim(),
          });
        }

        print('📝 Registration data being sent: $userData');
        
        // Use AuthService for registration (don't update global state yet)
        final result = await AuthService.register(userData);

        setState(() {
          _isLoading = false;
        });

        if (result['success']) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(_tr('Registration successful! Please login to continue.')),
                backgroundColor: Theme.of(context).primaryColor,
              ),
            );
            
            // Just pop back to the login screen - we don't want to push a new LoginScreen
            // because AuthGate is already managing a LoginScreen at the root.
            Navigator.of(context).pop();
          }
        } else {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('${_tr('Registration failed:')} ${result['error']}'),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      } catch (e) {
        setState(() {
          _isLoading = false;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${_tr('Registration error:')} $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(_tr('Register')),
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
          // Background pattern image
          Container(
            decoration: const BoxDecoration(
              color: Color.fromARGB(255, 225, 40, 27),
              image: DecorationImage(
                image: AssetImage('assets/images/bg_pattern.jpeg'),
                fit: BoxFit.cover,
              ),
            ),
          ),
          SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 32),
                  Hero(
                    tag: 'logo',
                    child: Image.asset(
                      'assets/images/logo.png',
                      height: 100,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(_tr('Create Account'),
                    style: Theme.of(context).textTheme.headlineLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text(_tr('Fill in your details to get started'),
                    style: Theme.of(context).textTheme.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),

                  // Role Selection
                  Text(_tr('Select Your Role'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: RadioListTile<String>(
                          title: Text(_tr('Citizen')),
                          value: 'citizen',
                          groupValue: _selectedRole,
                          onChanged: (value) {
                            setState(() {
                              _selectedRole = value!;
                              // Clear driver-specific fields
                              _selectedAmbulanceService = null;
                              _licenseController.clear();
                              _vehicleRegController.clear();
                              _emergencyContactController.clear();
                              _experienceController.clear();
                              _selectedBloodGroup = null;
                            });
                          },
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: BorderSide(
                              color: _selectedRole == 'citizen'
                                  ? Theme.of(context).primaryColor
                                  : Colors.grey,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: RadioListTile<String>(
                          title: Text(_tr('Driver')),
                          value: 'driver',
                          groupValue: _selectedRole,
                          onChanged: (value) {
                            setState(() {
                              _selectedRole = value!;
                            });
                          },
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: BorderSide(
                              color: _selectedRole == 'driver'
                                  ? Theme.of(context).primaryColor
                                  : Colors.grey,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Full Name
                  TextFormField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      labelText: _tr('Full Name'),
                      prefixIcon: Icon(Icons.person),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return _tr('Enter your name');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Email
                  TextFormField(
                    controller: _emailController,
                    decoration: InputDecoration(
                      labelText: _tr('Email'),
                      prefixIcon: Icon(Icons.email),
                    ),
                    keyboardType: TextInputType.emailAddress,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return _tr('Enter your email');
                      }
                      if (!value.contains('@')) {
                        return _tr('Enter a valid email');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // CNIC (All users)
                  TextFormField(
                    controller: _cnicController,
                    decoration: InputDecoration(
                      labelText: _tr('CNIC Number (13 digits)'),
                      prefixIcon: Icon(Icons.credit_card),
                      hintText: '1234567890123',
                    ),
                    keyboardType: TextInputType.number,
                    maxLength: 13,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(13),
                    ],
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return _tr('Enter CNIC');
                      }
                      if (value.length != 13) {
                        return _tr('CNIC must be exactly 13 digits');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),

                  // Phone Number (All users) - FIXED: 11 digits validation
                  TextFormField(
                    controller: _phoneController,
                    decoration: InputDecoration(
                      labelText: _tr('Phone Number (11 digits)'),
                      prefixIcon: Icon(Icons.phone),
                      hintText: '03123456789',
                      helperText: _tr('Enter 11 digits starting with 03'),
                    ),
                    keyboardType: TextInputType.phone,
                    maxLength: 11,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(11),
                    ],
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return _tr('Enter phone number');
                      }
                      if (value.length != 11) {
                        return _tr('Phone must be exactly 11 digits');
                      }
                      if (!value.startsWith('03')) {
                        return _tr('Phone must start with 03');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Password
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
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
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return _tr('Enter password');
                      }
                      if (value.length < 6) {
                        return _tr('Minimum 6 characters required');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 24),

                  // Driver-specific fields section
                  if (isDriver) ...[
                    const Divider(),
                    const SizedBox(height: 8),
                    Text(_tr('Driver Information'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Colors.red,
                          ),
                    ),
                    const SizedBox(height: 16),

                    // Ambulance Service Dropdown (REQUIRED)
                    DropdownButtonFormField<String>(
                      value: _selectedAmbulanceService,
                      decoration: InputDecoration(
                        labelText: _tr('Ambulance Service *'),
                        prefixIcon: Icon(Icons.local_hospital),
                      ),
                      hint: Text(_tr('Select Ambulance Service')),
                      items: _ambulanceServices.map((service) {
                        return DropdownMenuItem(
                          value: service,
                          child: Text(service),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          _selectedAmbulanceService = value;
                        });
                      },
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return _tr('Ambulance service is required');
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Driving License (REQUIRED)
                    TextFormField(
                      controller: _licenseController,
                      decoration: InputDecoration(
                        labelText: _tr('Driving License Number *'),
                        prefixIcon: Icon(Icons.badge),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return _tr('License number is required');
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Vehicle Registration (REQUIRED)
                    TextFormField(
                      controller: _vehicleRegController,
                      decoration: InputDecoration(
                        labelText: _tr('Vehicle Registration Number *'),
                        prefixIcon: Icon(Icons.directions_car),
                        hintText: _tr('e.g., ABC-123'),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return _tr('Vehicle registration is required');
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Years of Experience (REQUIRED)
                    TextFormField(
                      controller: _experienceController,
                      decoration: InputDecoration(
                        labelText: _tr('Years of Driving Experience *'),
                        prefixIcon: Icon(Icons.calendar_today),
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return _tr('Years of experience is required');
                        }
                        int? years = int.tryParse(value);
                        if (years == null || years < 1) {
                          return _tr('Enter valid experience (minimum 1 year)');
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Emergency Contact (REQUIRED) - Also 11 digits
                    TextFormField(
                      controller: _emergencyContactController,
                      decoration: InputDecoration(
                        labelText: _tr('Emergency Contact Number *'),
                        prefixIcon: Icon(Icons.contact_phone),
                        hintText: '03123456789',
                        helperText: _tr('Enter 11 digits starting with 03'),
                      ),
                      keyboardType: TextInputType.phone,
                      maxLength: 11,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(11),
                      ],
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return _tr('Emergency contact is required');
                        }
                        if (value.length != 11) {
                          return _tr('Contact must be exactly 11 digits');
                        }
                        if (!value.startsWith('03')) {
                          return _tr('Contact must start with 03');
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Blood Group (Optional)
                    DropdownButtonFormField<String>(
                      value: _selectedBloodGroup,
                      decoration: InputDecoration(
                        labelText: _tr('Blood Group (Optional)'),
                        prefixIcon: Icon(Icons.bloodtype),
                      ),
                      hint: Text(_tr('Select Blood Group')),
                      items: _bloodGroups.map((bloodGroup) {
                        return DropdownMenuItem(
                          value: bloodGroup,
                          child: Text(bloodGroup),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          _selectedBloodGroup = value;
                        });
                      },
                    ),
                    const SizedBox(height: 24),
                  ],

                  _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : ElevatedButton(
                          onPressed: _register,
                          child: Text(_tr('Register'),
                            style: TextStyle(color: Colors.white),
                          ),
                          style: ElevatedButton.styleFrom(
                              backgroundColor: Theme.of(context).primaryColor),
                        ),

                  const SizedBox(height: 14),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_tr('Already have an account?')),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(_tr('Sign In')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}