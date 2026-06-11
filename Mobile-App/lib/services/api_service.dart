// services/api_service.dart - FIXED VERSION
import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'network_service.dart';

import '../endpoint.dart';

class ApiService {
  static String _baseUrl = ApiEndpoints.baseUrl;


  static const String _storageKey = 'api_base_url';
  
  static Map<String, String> headers = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  // Set authentication token
  static void setAuthToken(String token) {
    headers['Authorization'] = 'Bearer $token';
    print('🔑 Auth token set in headers');
  }

  // Remove authentication token
  static void removeAuthToken() {
    headers.remove('Authorization');
    print('🔑 Auth token removed from headers');
  }

  // Initialize with manual configuration
  static Future<void> initialize() async {
  print('🚀 Starting server initialization for Railway...');
  
  final prefs = await SharedPreferences.getInstance();
  
  // Try stored URL first
  // final storedUrl = prefs.getString(_storageKey);
  // if (storedUrl != null) {
  //   print('🔄 Using stored URL: $storedUrl');
  //   _baseUrl = storedUrl;
  //   return;
  // }
  
  // Otherwise use the default Railway URL
  print('✅ Using Railway server: $_baseUrl');
}

  // Get current base URL
  static String get baseUrl => _baseUrl;

  // Manual server configuration
  static Future<Map<String, dynamic>> setManualServer(String ip, String port) async {
    try {
      final url = 'http://$ip:$port';
      _baseUrl = url;
      
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, _baseUrl);
      
      print('✅ Manual server configuration: $_baseUrl');
      return {
        'success': true,
        'message': 'Server configured successfully',
        'serverUrl': _baseUrl,
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Error setting URL: $e',
      };
    }
  }

  // Test connection to current server
  static Future<Map<String, dynamic>> testConnection() async {
    try {
      final stopwatch = Stopwatch()..start();
      final response = await http.get(
        Uri.parse('$_baseUrl/api/health'),
        headers: headers,
      ).timeout(const Duration(seconds: 5));

      stopwatch.stop();

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        return {
          'success': true,
          'data': responseData,
          'responseTime': '${stopwatch.elapsedMilliseconds}ms',
          'serverUrl': _baseUrl,
          'message': 'Connected successfully to $_baseUrl',
        };
      } else {
        return {
          'success': false,
          'error': 'Server returned ${response.statusCode}',
          'serverUrl': _baseUrl,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Connection failed: $e',
        'serverUrl': _baseUrl,
      };
    }
  }


  static String generateLocationSignature(dynamic locationData) {
    try {
      if (locationData == null) return '';
      
      Map<String, dynamic> locMap;
      if (locationData is String) {
        try {
          locMap = json.decode(locationData);
        } catch (e) {
          return '';
        }
      } else if (locationData is Map) {
        locMap = Map<String, dynamic>.from(locationData);
      } else {
        return '';
      }
      
      final coords = locMap['coordinates'];
      if (coords == null) return '';
      
      String coordsStr = '';
      if (coords is String) {
        coordsStr = coords.replaceAll(RegExp(r'[\[\]\s]'), '');
      } else if (coords is List) {
        coordsStr = coords.join(',');
      } else {
        return '';
      }
      
      final key = utf8.encode('khivision_secure_location_key_2026');
      final bytes = utf8.encode(coordsStr);
      
      final hmacSha256 = Hmac(sha256, key);
      final digest = hmacSha256.convert(bytes);
      
      return digest.toString();
    } catch (e) {
      if (kDebugMode) print('Security: Error generating location signature: $e');
      return '';
    }
  }

  // HTTP METHODS
  static Future<Map<String, dynamic>> get(String endpoint) async {
    try {
      if (kDebugMode) {
        print('🌐 GET: $_baseUrl/api$endpoint');
      }

      final response = await http.get(
        Uri.parse('$_baseUrl/api$endpoint'),
        headers: headers,
      ).timeout(const Duration(seconds: 15));

      final responseData = json.decode(response.body);

      if (response.statusCode == 200) {
        return {
          'success': true,
          'data': responseData,
        };
      } else if (response.statusCode == 401) {
        return {
          'success': false,
          'error': 'Authentication failed. Please login again.',
          'statusCode': response.statusCode,
        };
      } else {
        return {
          'success': false,
          'error': responseData['message'] ?? 'Request failed with status ${response.statusCode}',
          'statusCode': response.statusCode,
        };
      }
    } on TimeoutException {
      return {
        'success': false,
        'error': 'Request timeout. Please check your connection.',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: $e',
      };
    }
  }

  static Future<Map<String, dynamic>> post(String endpoint, dynamic data) async {
    try {
      if (kDebugMode) {
        print('🌐 POST: $_baseUrl/api$endpoint');
        print('📤 Data: $data');
      }

      final requestHeaders = Map<String, String>.from(headers);
      
      // Inject location security signature if location exists
      if (data is Map && data.containsKey('location')) {
        final sig = generateLocationSignature(data['location']);
        if (sig.isNotEmpty) {
          requestHeaders['x-location-signature'] = sig;
          if (kDebugMode) print('🔒 Security: Location signature attached');
        }
      }

      final response = await http.post(
        Uri.parse('$_baseUrl/api$endpoint'),
        headers: requestHeaders,
        body: json.encode(data),
      ).timeout(const Duration(seconds: 15));

      final responseData = json.decode(response.body);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return {
          'success': true,
          'data': responseData,
        };
      } else if (response.statusCode == 401) {
        return {
          'success': false,
          'error': responseData['message'] ?? 'Authentication failed. Please login again.',
          'errorCode': responseData['errorCode'],
          'statusCode': response.statusCode,
        };
      } else {
        return {
          'success': false,
          'error': responseData['message'] ?? 'Request failed',
          'errorCode': responseData['errorCode'],
          'statusCode': response.statusCode,
        };
      }
    } on TimeoutException {
      return {
        'success': false,
        'error': 'Request timeout. Please check your connection.',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: $e',
      };
    }
  }

  static Future<Map<String, dynamic>> put(String endpoint, dynamic data) async {
    try {
      if (kDebugMode) {
        print('🌐 PUT: $_baseUrl/api$endpoint');
        print('📤 Data: $data');
      }

      final response = await http.put(
        Uri.parse('$_baseUrl/api$endpoint'),
        headers: headers,
        body: json.encode(data),
      ).timeout(const Duration(seconds: 15));

      final responseData = json.decode(response.body);

      if (response.statusCode == 200) {
        return {
          'success': true,
          'data': responseData,
        };
      } else if (response.statusCode == 401) {
        return {
          'success': false,
          'error': 'Authentication failed. Please login again.',
          'statusCode': response.statusCode,
        };
      } else {
        return {
          'success': false,
          'error': responseData['message'] ?? 'Request failed',
          'statusCode': response.statusCode,
        };
      }
    } on TimeoutException {
      return {
        'success': false,
        'error': 'Request timeout. Please check your connection.',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: $e',
      };
    }
  }
  /// Robust helper to clean and fix image URLs
  static String getImageUrl(dynamic imageInput) {
    if (imageInput == null) return '';

    String path = '';
    // Handle map or legacy objects
    if (imageInput is Map) {
      path = (imageInput['url'] ?? imageInput['filename'] ?? '').toString();
    } else {
      path = imageInput.toString();
    }

    if (path.isEmpty) return '';

    final baseUri = Uri.parse(_baseUrl);
    final currentHost = baseUri.host;
    final currentPort = baseUri.port;
    final cleanBase = _baseUrl.endsWith('/') ? _baseUrl.substring(0, _baseUrl.length - 1) : _baseUrl;

    // 1. If it's an absolute URL, check for IP mismatches (local network issues)
    if (path.startsWith('http')) {
      try {
        final uri = Uri.parse(path);
        // Replace local IPs or localhost if they don't match the current base URL
        if ((uri.host.contains('192.168.') || uri.host == 'localhost' || uri.host == '10.0.2.2' || uri.host == '127.0.0.1') &&
            uri.host != currentHost) {
          
          String fixedUrl = path.replaceFirst(uri.host, currentHost);
          // If port is different, sync it too
          if (uri.port != currentPort && currentPort != 0) {
             fixedUrl = fixedUrl.replaceFirst(':${uri.port}', ':$currentPort');
          }
          return fixedUrl;
        }
        return path;
      } catch (e) {
        // Fallback for malformed URLs
      }
    }

    // 2. If it's a relative path or filename, extract the filename
    // We treat everything as being served by the GridFS endpoint /api/upload/image/
    String filename = path;
    if (path.contains('/')) {
      filename = path.split('/').last;
    }
    
    // Clean up if filename still has query params or weirdness
    if (filename.contains('?')) {
       filename = filename.split('?').first;
    }

    return '$cleanBase/api/upload/image/$filename';
  }

// NEW: Method to check if server is reachable
static Future<bool> isServerReachable() async {
  try {
    final response = await http.get(
      Uri.parse('$_baseUrl/api/health'),
      headers: headers,
    ).timeout(const Duration(seconds: 5));
    return response.statusCode == 200;
  } catch (e) {
    return false;
  }
}

// Add this method to ApiService class
static Future<Map<String, dynamic>> postMultipart(String endpoint, Map<String, dynamic> fields) async {
  try {
    if (kDebugMode) {
      print('🌐 POST Multipart: $_baseUrl/api$endpoint');
      print('📤 Fields count: ${fields.length}');
    }

    var uri = Uri.parse('$_baseUrl/api$endpoint');
    var request = http.MultipartRequest('POST', uri);
    
    // Add headers
    final requestHeaders = Map<String, String>.from(headers);
    
    // Inject location security signature if location exists
    if (fields.containsKey('location')) {
      final sig = generateLocationSignature(fields['location']);
      if (sig.isNotEmpty) {
        requestHeaders['x-location-signature'] = sig;
        if (kDebugMode) print('🔒 Security: Location signature attached to multipart');
      }
    }
    
    request.headers.addAll(requestHeaders);
    
    // Add fields and files
    fields.forEach((key, value) {
      if (value is File) {
        // Handle file upload
        request.files.add(
          http.MultipartFile(
            key,
            value.readAsBytes().asStream(),
            value.lengthSync(),
            filename: value.path.split('/').last,
          ),
        );
        if (kDebugMode) {
          print('📎 Attaching file: ${value.path} for field: $key');
        }
      } else if (value is List<File>) {
        // Handle multiple files
        for (var i = 0; i < value.length; i++) {
          final file = value[i];
          request.files.add(
            http.MultipartFile(
              key, // Format: photos[0], photos[1], etc.
              file.readAsBytes().asStream(),
              file.lengthSync(),
              filename: file.path.split('/').last,
            ),
          );
          if (kDebugMode) {
            print('📎 Attaching file ${i + 1}: ${file.path} for field: $key[$i]');
          }
        }
      } else {
        // Handle regular field
        request.fields[key] = value.toString();
        if (kDebugMode) {
          print('📝 Field: $key = $value');
        }
      }
    });

    // Send request
    final streamedResponse = await request.send().timeout(const Duration(seconds: 30));
    final response = await http.Response.fromStream(streamedResponse);
    
    final responseData = json.decode(response.body);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (kDebugMode) {
        print('✅ Multipart upload successful');
      }
      return {
        'success': true,
        'data': responseData,
      };
    } else if (response.statusCode == 401) {
      return {
        'success': false,
        'error': 'Authentication failed. Please login again.',
        'statusCode': response.statusCode,
      };
    } else {
      return {
        'success': false,
        'error': responseData['message'] ?? 'Upload failed',
        'statusCode': response.statusCode,
      };
    }
  } on TimeoutException {
    return {
      'success': false,
      'error': 'Upload timeout. Please check your connection.',
    };
  } catch (e) {
    if (kDebugMode) {
      print('💥 Multipart upload error: $e');
    }
    return {
      'success': false,
      'error': 'Upload error: $e',
    };
  }
}

// You might also want to add this helper method for better file handling
static Future<Map<String, dynamic>> uploadImages(
  String endpoint, 
  List<File> images, 
  Map<String, dynamic> data
) async {
  try {
    final fields = <String, dynamic>{};
    
    // Add regular fields
    data.forEach((key, value) {
      if (value is Map || value is List) {
        // Convert complex objects to JSON string
        fields[key] = json.encode(value);
      } else {
        fields[key] = value.toString();
      }
    });
    
    // Add images
    if (images.isNotEmpty) {
      fields['photos'] = images;
    }
    
    return await postMultipart(endpoint, fields);
  } catch (e) {
    return {
      'success': false,
      'error': 'Failed to prepare upload: $e',
    };
  }
}
  static Future<Map<String, dynamic>> delete(String endpoint) async {
    try {
      if (kDebugMode) {
        print('🌐 DELETE: $_baseUrl/api$endpoint');
      }

      final response = await http.delete(
        Uri.parse('$_baseUrl/api$endpoint'),
        headers: headers,
      ).timeout(const Duration(seconds: 15));

      final responseData = json.decode(response.body);

      if (response.statusCode == 200) {
        return {
          'success': true,
          'data': responseData,
        };
      } else if (response.statusCode == 401) {
        return {
          'success': false,
          'error': 'Authentication failed. Please login again.',
          'statusCode': response.statusCode,
        };
      } else {
        return {
          'success': false,
          'error': responseData['message'] ?? 'Request failed',
          'statusCode': response.statusCode,
        };
      }
    } on TimeoutException {
      return {
        'success': false,
        'error': 'Request timeout. Please check your connection.',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: $e',
      };
    }
  }
}

