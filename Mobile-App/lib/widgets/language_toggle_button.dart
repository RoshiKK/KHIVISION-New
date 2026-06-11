import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:incident_reporting_app/provider/language_provider.dart';

class LanguageToggleButton extends StatelessWidget {
  const LanguageToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        context.read<LanguageProvider>().setLanguage(
            context.read<LanguageProvider>().isUrdu ? 'en' : 'ur');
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
    );
  }
}
