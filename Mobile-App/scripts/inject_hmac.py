import os

filepath = r'd:\KHIVISION\Mobile-App\lib\services\api_service.dart'
with open(filepath, 'r', encoding='utf8') as f:
    content = f.read()

# Add import
if 'package:crypto/crypto.dart' not in content:
    content = content.replace("import 'dart:convert';", "import 'dart:convert';\nimport 'package:crypto/crypto.dart';")

# Add generateLocationSignature
sig_func = '''
  static String generateLocationSignature(dynamic locationData) {
    try {
      if (locationData == null) return '';
      
      Map<String, dynamic> locMap;
      if (locationData is String) {
        try {
          import 'dart:convert'; // Just to ensure it compiles if missing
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
        coordsStr = coords.replaceAll(RegExp(r'[\\[\\]\\s]'), '');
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

'''

if 'generateLocationSignature' not in content:
    # Insert before get method
    content = content.replace('  // HTTP METHODS', sig_func + '  // HTTP METHODS')

# Modify post
post_target = '''      final response = await http.post(
        Uri.parse('$_baseUrl/api$endpoint'),
        headers: headers,
        body: json.encode(data),
      ).timeout(const Duration(seconds: 15));'''

post_replace = '''      final requestHeaders = Map<String, String>.from(headers);
      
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
      ).timeout(const Duration(seconds: 15));'''

if post_target in content:
    content = content.replace(post_target, post_replace)

# Modify postMultipart
multi_target = '''    // Add headers
    request.headers.addAll(headers);'''

multi_replace = '''    // Add headers
    final requestHeaders = Map<String, String>.from(headers);
    
    // Inject location security signature if location exists
    if (fields.containsKey('location')) {
      final sig = generateLocationSignature(fields['location']);
      if (sig.isNotEmpty) {
        requestHeaders['x-location-signature'] = sig;
        if (kDebugMode) print('🔒 Security: Location signature attached to multipart');
      }
    }
    
    request.headers.addAll(requestHeaders);'''

if multi_target in content:
    content = content.replace(multi_target, multi_replace)

with open(filepath, 'w', encoding='utf8') as f:
    f.write(content)
print('Updated api_service.dart with HMAC logic.')
