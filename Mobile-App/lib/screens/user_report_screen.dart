import 'dart:async';
import 'package:flutter/material.dart';
import 'package:incident_reporting_app/services/incident_service.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'dart:io';
import 'package:incident_reporting_app/services/navigation_service.dart';
import 'package:incident_reporting_app/constants/route_names.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:incident_reporting_app/provider/language_provider.dart';
import 'package:provider/provider.dart';
import 'package:incident_reporting_app/widgets/language_toggle_button.dart';


class QuickIncidentReportScreen extends StatefulWidget {
  const QuickIncidentReportScreen({super.key});

  @override
  State<QuickIncidentReportScreen> createState() =>
      _QuickIncidentReportScreenState();
}

class _QuickIncidentReportScreenState extends State<QuickIncidentReportScreen>
    with SingleTickerProviderStateMixin {
  // Theme Constants
  static const Color primaryRed = Color(0xFFC62828);
  static const Color primaryRedLight = Color(0xFFFFEBEE);
  static const Color white = Colors.white;
  static const Color backgroundGrey = Color(0xFFF5F5F5);
  static const Color textDark = Color(0xFF212121);
  static const Color textMedium = Color(0xFF757575);
  static const Color textLight = Color(0xFF9E9E9E);
  static const Color borderLight = Color(0xFFEEEEEE);
  static const Color successGreen = Color(0xFFC62828);

  // Form Data
  final ImagePicker _picker = ImagePicker();
  File? _image;
  String _location = 'Getting location...';
  String _exactAddress = 'Fetching address...';
  double? _latitude;
  double? _longitude;
  bool _isLoading = false;
  bool _isGettingLocation = false;
  LatLng? _currentLocation;
  late MapController _mapController;
  final TextEditingController _descriptionController = TextEditingController();
  late AnimationController _scanController;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _getLocation());
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _mapController.dispose();
    _scanController.dispose();
    super.dispose();
  }

  // ─── Location Methods ─────────────────────────────────────────────────────
  Future<void> _getLocation() async {
    if (_isGettingLocation) return;

    setState(() {
      _isGettingLocation = true;
      _location = 'Getting location...';
      _exactAddress = 'Fetching address...';
    });

    try {
      bool enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        _setLocationError('Location services disabled', 'Enable in settings');
        return;
      }

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
        if (perm == LocationPermission.denied) {
          _setLocationError('Permission denied', 'Grant location permission');
          return;
        }
      }

      if (perm == LocationPermission.deniedForever) {
        _setLocationError('Permission denied', 'Enable in app settings');
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 30));

      List<Placemark> placemarks = [];
      try {
        placemarks = await placemarkFromCoordinates(pos.latitude, pos.longitude)
            .timeout(const Duration(seconds: 10));
      } catch (_) {}

      String addr =
          _formatAddress(placemarks.isNotEmpty ? placemarks.first : null);

      setState(() {
        _latitude = pos.latitude;
        _longitude = pos.longitude;
        _currentLocation = LatLng(pos.latitude, pos.longitude);
        _location =
            '${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}';
        _exactAddress = addr;
        _isGettingLocation = false;
      });

      if (_currentLocation != null && mounted) {
        _mapController.move(_currentLocation!, 15.0);
      }
    } on TimeoutException {
      _setLocationError('Location timeout', 'Tap to retry');
    } catch (e) {
      _setLocationError('Error getting location', 'Tap to retry');
    }
  }

  void _setLocationError(String loc, String addr) {
    if (mounted) {
      setState(() {
        _location = loc;
        _exactAddress = addr;
        _isGettingLocation = false;
      });
    }
  }

  String _formatAddress(Placemark? p) {
    if (p == null) {
      return _latitude != null && _longitude != null
          ? 'Lat: ${_latitude!.toStringAsFixed(6)}, Lng: ${_longitude!.toStringAsFixed(6)}'
          : 'Location unavailable';
    }

    final parts = [
      if (p.street?.isNotEmpty == true) p.street!,
      if (p.subLocality?.isNotEmpty == true) p.subLocality!,
      if (p.locality?.isNotEmpty == true) p.locality!,
    ];
    return parts.isNotEmpty ? parts.join(', ') : 'Location found';
  }

  // ─── Image Methods ────────────────────────────────────────────────────────
  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? photo = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (photo != null) {
        setState(() => _image = File(photo.path));
      }
    } catch (e) {
      _showSnackBar('Error picking image: $e');
    }
  }

  void _removeImage() {
    setState(() => _image = null);
  }

  // ─── Submit Method ────────────────────────────────────────────────────────
  Future<void> _submitReport() async {
    // Quick validation
    if (_image == null) {
      _showSnackBar('Please take a photo of the incident');
      return;
    }
    if (_latitude == null || _longitude == null) {
      _showSnackBar('Please wait for location');
      return;
    }

    setState(() => _isLoading = true);
    _scanController.repeat(reverse: true);

    try {
      final data = {
        'description': _descriptionController.text.isNotEmpty
            ? _descriptionController.text
            : 'Accident reported',
        'category': 'Accident',
        'priority': 'high',
        'location': {
          'type': 'Point',
          'coordinates': [_longitude, _latitude],
          'address': _exactAddress,
        },
      };

      final result =
          await IncidentService.createIncidentWithPhotos(data, [_image!]);

      _scanController.stop();
      setState(() => _isLoading = false);

      if (result['success']) {
        _showSuccessDialog();
      } else {
        _showSnackBar('Failed: ${result['error']}');
      }
    } catch (e) {
      _scanController.stop();
      setState(() => _isLoading = false);
      _showSnackBar('Error: $e');
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: primaryRed,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.all(24),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: successGreen.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_circle_rounded,
                  color: successGreen, size: 48),
            ),
            const SizedBox(height: 20),
            Text(context.watch<LanguageProvider>().tr('Report Submitted!'),
              style: TextStyle(
                color: textDark,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(context.watch<LanguageProvider>().tr('Admin have been notified. Track progress on your dashboard.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: textMedium, fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  NavigationService.navigateWithReplacement(
                      RouteNames.citizenDashboard);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryRed,
                  foregroundColor: white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(context.watch<LanguageProvider>().tr('Go to Dashboard'),
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCancelDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(context.watch<LanguageProvider>().tr('Cancel Report?'),
            style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text(context.watch<LanguageProvider>().tr('All information will be lost. Are you sure?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.watch<LanguageProvider>().tr('Continue'), style: TextStyle(color: textMedium)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryRed,
              foregroundColor: white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(context.watch<LanguageProvider>().tr('Cancel')),
          ),
        ],
      ),
    );
  }

  Future<void> _openInMaps() async {
    if (_latitude == null) return;
    final url =
        'https://www.google.com/maps/search/?api=1&query=$_latitude,$_longitude';
    if (await canLaunchUrl(Uri.parse(url))) {
      await launchUrl(Uri.parse(url));
    }
  }

  // ─── BUILD ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundGrey,
      appBar: AppBar(
        backgroundColor: primaryRed,
        foregroundColor: white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: _showCancelDialog,
        ),
        title: Text(context.watch<LanguageProvider>().tr('Report Emergency'),
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        actions: const [LanguageToggleButton()],
      ),
      body: _isLoading
          ? Container(
              color: Colors.black,
              width: double.infinity,
              height: double.infinity,
              child: Stack(
                children: [
                  // The image being scanned
                  Center(
                    child: Container(
                      width: 320,
                      height: 400,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: primaryRed.withOpacity(0.3),
                            blurRadius: 30,
                            spreadRadius: 5,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: _image != null
                            ? Image.file(_image!, fit: BoxFit.cover)
                            : Container(color: Colors.grey[900]),
                      ),
                    ),
                  ),

                  // Scanning Line (Horizontal movement as requested: "left and right")
                  AnimatedBuilder(
                    animation: _scanController,
                    builder: (context, child) {
                      return Positioned(
                        top: (MediaQuery.of(context).size.height - 400) / 2,
                        bottom: (MediaQuery.of(context).size.height - 400) / 2,
                        left: (MediaQuery.of(context).size.width - 320) / 2 +
                            (_scanController.value * 320) -
                            2,
                        child: Container(
                          width: 4,
                          decoration: BoxDecoration(
                            boxShadow: [
                              BoxShadow(
                                color: primaryRed,
                                blurRadius: 15,
                                spreadRadius: 2,
                              ),
                            ],
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                primaryRed.withOpacity(0),
                                primaryRed,
                                primaryRed,
                                primaryRed.withOpacity(0),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                  // UI Elements around the scan
                  Center(
                    child: Container(
                      width: 320,
                      height: 400,
                      decoration: BoxDecoration(
                        border: Border.all(
                            color: primaryRed.withOpacity(0.5), width: 1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Stack(
                        children: [
                          // Corners
                          Positioned(top: 0, left: 0, child: _buildCorner(0)),
                          Positioned(top: 0, right: 0, child: _buildCorner(1)),
                          Positioned(
                              bottom: 0, left: 0, child: _buildCorner(2)),
                          Positioned(
                              bottom: 0, right: 0, child: _buildCorner(3)),
                        ],
                      ),
                    ),
                  ),

                  // Text and Loading indicator - Centered as requested
                  Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const CircularProgressIndicator(
                          color: primaryRed,
                          strokeWidth: 4,
                        ),
                        const SizedBox(height: 32),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.6),
                            borderRadius: BorderRadius.circular(12),
                            border:
                                Border.all(color: primaryRed.withOpacity(0.3)),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(context.watch<LanguageProvider>().tr('AI IS VERIFYING YOUR IMAGE'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.5,
                                  shadows: [
                                    Shadow(color: primaryRed, blurRadius: 15),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(context.watch<LanguageProvider>().tr('Analyzing accident severity...'),
                                style: TextStyle(
                                  color: white.withOpacity(0.8),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // Photo Section
                  _buildPhotoSection(context),
                  const SizedBox(height: 16),

                  // Location Section (Hidden from UI but fetched in background)
                  // _buildLocationSection(context),
                  const SizedBox(height: 16),

                  // Description (Optional)
                  _buildDescriptionSection(context),
                  const SizedBox(height: 24),

                  // Submit Button
                  _buildSubmitButton(),
                  const SizedBox(height: 16),
                ],
              ),
            ),
    );
  }

  // ─── Photo Section ─────────────────────────────────────────────────────────
  Widget _buildPhotoSection(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: primaryRedLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.camera_alt_rounded,
                    color: primaryRed, size: 18),
              ),
              const SizedBox(width: 10),
              Text(context.watch<LanguageProvider>().tr('Photo Evidence'),
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600, color: textDark),
              ),
              const Spacer(),
              Text(context.watch<LanguageProvider>().tr('Required'),
                style: TextStyle(
                    fontSize: 11,
                    color: primaryRed,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_image == null) ...[
            GestureDetector(
              onTap: () => _pickImage(ImageSource.camera),
              child: Container(
                height: 180,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: backgroundGrey,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderLight, width: 1.5),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_photo_alternate_rounded,
                        size: 48, color: textLight),
                    const SizedBox(height: 12),
                    Text(context.watch<LanguageProvider>().tr('Tap to add photo'),
                      style: TextStyle(color: textLight, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                    Text(context.watch<LanguageProvider>().tr('Camera opens instantly'),
                      style: TextStyle(color: textLight, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_rounded, size: 18),
                    label: Text(context.watch<LanguageProvider>().tr('Camera')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryRed,
                      side: const BorderSide(color: primaryRed),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_rounded, size: 18),
                    label: Text(context.watch<LanguageProvider>().tr('Gallery')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryRed,
                      side: const BorderSide(color: primaryRed),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            Stack(
              children: [
                Container(
                  height: 200,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    image: DecorationImage(
                      image: FileImage(_image!),
                      fit: BoxFit.cover,
                    ),
                    border: Border.all(color: borderLight),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: GestureDetector(
                    onTap: _removeImage,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: primaryRed,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close_rounded,
                          color: white, size: 18),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 8,
                  right: 8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.check_circle,
                            color: successGreen, size: 12),
                        const SizedBox(width: 4),
                        Text(context.watch<LanguageProvider>().tr('Photo added'),
                          style: TextStyle(color: white, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ─── Location Section ──────────────────────────────────────────────────────
  Widget _buildLocationSection(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: primaryRedLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.location_on_rounded,
                    color: primaryRed, size: 18),
              ),
              const SizedBox(width: 10),
              Text(context.watch<LanguageProvider>().tr('Your Location'),
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600, color: textDark),
              ),
              const Spacer(),
              if (_isGettingLocation)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: primaryRed),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Mini Map
          Container(
            height: 140,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderLight),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: _currentLocation == null
                  ? Container(
                      color: backgroundGrey,
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircularProgressIndicator(
                                color: primaryRed, strokeWidth: 2),
                            SizedBox(height: 8),
                            Text(context.watch<LanguageProvider>().tr('Loading map...'),
                                style:
                                    TextStyle(color: textLight, fontSize: 12)),
                          ],
                        ),
                      ),
                    )
                  : FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(center: _currentLocation!, zoom: 15),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                          subdomains: const ['a', 'b', 'c'],
                        ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: _currentLocation!,
                              width: 40,
                              height: 40,
                              child: const Icon(Icons.location_pin,
                                  color: primaryRed, size: 40),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),

          // Address
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: backgroundGrey,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.my_location_rounded, color: primaryRed, size: 16),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _exactAddress,
                        style: const TextStyle(
                            color: textDark,
                            fontSize: 13,
                            fontWeight: FontWeight.w500),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (_latitude != null)
                        Text(
                          '${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)}',
                          style: TextStyle(color: textLight, fontSize: 10),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.refresh_rounded,
                      color: _isGettingLocation ? textLight : primaryRed),
                  onPressed: _isGettingLocation ? null : _getLocation,
                  tooltip: context.watch<LanguageProvider>().tr('Refresh location'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _openInMaps,
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: Text(context.watch<LanguageProvider>().tr('Open in Google Maps')),
            style: TextButton.styleFrom(foregroundColor: primaryRed),
          ),
        ],
      ),
    );
  }

  // ─── Description Section (Optional) ────────────────────────────────────────
  Widget _buildDescriptionSection(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: primaryRedLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.description_rounded,
                    color: primaryRed, size: 18),
              ),
              const SizedBox(width: 10),
              Text(context.watch<LanguageProvider>().tr('Additional Details'),
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600, color: textDark),
              ),
              const Spacer(),
              Text(context.watch<LanguageProvider>().tr('Optional'),
                style: TextStyle(
                    fontSize: 11,
                    color: textLight,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descriptionController,
            maxLines: 3,
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              hintText: context.watch<LanguageProvider>().tr('Any extra information? (e.g., number of people, specific location)'),
              hintStyle: TextStyle(color: textLight, fontSize: 13),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              filled: true,
              fillColor: backgroundGrey,
              contentPadding: const EdgeInsets.all(14),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Submit Button ─────────────────────────────────────────────────────────
  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _submitReport,
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryRed,
          foregroundColor: white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 2,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.send_rounded, size: 20),
            const SizedBox(width: 10),
            const Text(
              'SUBMIT EMERGENCY REPORT',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCorner(int type) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        border: Border(
          top: type < 2
              ? const BorderSide(color: primaryRed, width: 4)
              : BorderSide.none,
          bottom: type >= 2
              ? const BorderSide(color: primaryRed, width: 4)
              : BorderSide.none,
          left: type % 2 == 0
              ? const BorderSide(color: primaryRed, width: 4)
              : BorderSide.none,
          right: type % 2 != 0
              ? const BorderSide(color: primaryRed, width: 4)
              : BorderSide.none,
        ),
      ),
    );
  }
}
