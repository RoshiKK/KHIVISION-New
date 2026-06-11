import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';

class LocationText extends StatefulWidget {
  final String address;
  final double? latitude;
  final double? longitude;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  const LocationText({
    super.key,
    required this.address,
    this.latitude,
    this.longitude,
    this.style,
    this.maxLines,
    this.overflow,
  });

  @override
  State<LocationText> createState() => _LocationTextState();
}

class _LocationTextState extends State<LocationText> {
  String _displayAddress = '';
  bool _isResolving = false;

  @override
  void initState() {
    super.initState();
    _displayAddress = widget.address;
    if (_shouldResolveAddress(_displayAddress)) {
      _resolveAddress();
    }
  }

  @override
  void didUpdateWidget(LocationText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.address != widget.address) {
      _displayAddress = widget.address;
      if (_shouldResolveAddress(_displayAddress)) {
        _resolveAddress();
      }
    }
  }

  bool _shouldResolveAddress(String address) {
    if (address.isEmpty || 
        address == 'Address not available' || 
        address == 'Unknown Location' || 
        address == 'Address resolving...' || 
        address == 'Location unknown') return true;
    
    if (address.contains('Lat:') || address.contains('Lng:')) return true;
    
    // Regex for coordinates like "24.8607, 67.0011" or "(24.8607, 67.0011)"
    final coordRegex = RegExp(r'^-?\d+(\.\d+)?,\s*-?\d+(\.\d+)?$');
    final bracketCoordRegex = RegExp(r'^\(-?\d+(\.\d+)?,\s*-?\d+(\.\d+)?\)$');
    
    final trimmed = address.trim();
    if (coordRegex.hasMatch(trimmed) || bracketCoordRegex.hasMatch(trimmed)) return true;
    
    // If it's just a long number sequence with dots, it's probably coordinates
    if (RegExp(r'^\d+\.\d+\s+\d+\.\d+$').hasMatch(trimmed)) return true;

    return false;
  }

  Future<void> _resolveAddress() async {
    if (widget.latitude == null || widget.longitude == null) {
      // Try to parse from address if coordinates are null but address looks like coordinates
      if (_shouldResolveAddress(widget.address)) {
        // We might want to try parsing here, but for now we rely on the passed lat/lng
      }
      if (widget.latitude == null || widget.longitude == null) return;
    }
    
    if (!mounted) return;
    setState(() => _isResolving = true);

    try {
      List<Placemark> placemarks = await placemarkFromCoordinates(
        widget.latitude!,
        widget.longitude!
      ).timeout(const Duration(seconds: 8));

      if (placemarks.isNotEmpty && mounted) {
        final p = placemarks.first;
        
        // Build a very detailed address
        final parts = <String>[];
        
        if (p.name != null && p.name!.isNotEmpty && p.name != p.street) {
          parts.add(p.name!);
        }
        if (p.street != null && p.street!.isNotEmpty) {
          parts.add(p.street!);
        }
        if (p.thoroughfare != null && p.thoroughfare!.isNotEmpty && p.thoroughfare != p.name) {
          parts.add(p.thoroughfare!);
        }
        if (p.subLocality != null && p.subLocality!.isNotEmpty) {
          parts.add(p.subLocality!);
        }
        if (p.locality != null && p.locality!.isNotEmpty) {
          parts.add(p.locality!);
        }

        final addr = parts.toSet().join(', ');
        
        if (addr.isNotEmpty) {
          setState(() {
            _displayAddress = addr;
            _isResolving = false;
          });
        } else {
          setState(() => _isResolving = false);
        }
      } else {
        if (mounted) setState(() => _isResolving = false);
      }
    } catch (e) {
      debugPrint('Error resolving address in LocationText: $e');
      if (mounted) setState(() => _isResolving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _isResolving ? 'Resolving location...' : _displayAddress,
      style: widget.style,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
  }
}
