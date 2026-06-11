import 'package:audioplayers/audioplayers.dart';

class AudioService {
  static final AudioService _instance = AudioService._internal();
  factory AudioService() => _instance;
  AudioService._internal();

  final AudioPlayer _player = AudioPlayer();

  /// Plays the notification sound from assets
  Future<void> playNotification() async {
    try {
      print('🔊 Playing notification sound...');
      // In audioplayers 5.x+, use AssetSource
      await _player.play(AssetSource('sounds/notification.mp3'));
    } catch (e) {
      print('❌ Error playing notification sound: $e');
    }
  }

  /// Disposes the audio player
  void dispose() {
    _player.dispose();
  }
}

// Global instance
final audioService = AudioService();
