import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

extension AppTranslations on BuildContext {
  String tr(String key) => read<LanguageProvider>().tr(key);
}

class LanguageProvider extends ChangeNotifier {
  static const String _langKey = 'selected_language';
  
  Locale _locale = const Locale('en');
  Map<String, String> _localizedStrings = {};
  bool _isLoading = false;

  Locale get locale => _locale;
  bool get isUrdu => _locale.languageCode == 'ur';
  bool get isLoading => _isLoading;

  LanguageProvider() {
    _loadLocale();
  }

  // Load language preference from storage
  Future<void> _loadLocale() async {
    _isLoading = true;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final langCode = prefs.getString(_langKey) ?? 'en';
      _locale = Locale(langCode);

      if (langCode == 'ur') {
        await _loadUrduTranslations();
      }
    } catch (e) {
      debugPrint('💥 Error loading locale: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  // Change locale dynamically
  Future<void> setLanguage(String languageCode) async {
    if (_locale.languageCode == languageCode) return;

    _isLoading = true;
    notifyListeners();

    _locale = Locale(languageCode);
    
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_langKey, languageCode);

    if (languageCode == 'ur') {
      await _loadUrduTranslations();
    } else {
      _localizedStrings.clear();
    }

    _isLoading = false;
    notifyListeners();
  }

  // Load translations from assets/ur.json
  Future<void> _loadUrduTranslations() async {
    try {
      final jsonString = await rootBundle.loadString('assets/ur.json');
      final Map<String, dynamic> jsonMap = json.decode(jsonString);

      _localizedStrings = jsonMap.map((key, value) {
        return MapEntry(key, value.toString());
      });
      debugPrint('✅ Urdu translations loaded successfully');
    } catch (e) {
      debugPrint('💥 Error loading Urdu translations: $e');
    }
  }

  // Translate helper method
  String tr(String key) {
    if (_locale.languageCode == 'ur' && _localizedStrings.containsKey(key)) {
      return _localizedStrings[key]!;
    }
    // Fallback to the English key as-is
    return key;
  }
}
