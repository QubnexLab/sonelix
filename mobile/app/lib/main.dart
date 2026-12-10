import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'src/app.dart';
import 'src/audio/audio_barrel.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize shared preferences for theme persistence
  await SharedPreferences.getInstance();

  // Start the player and its media session before the UI, so background
  // playback and lock-screen controls are ready from the first frame.
  await initPlayerController();

  runApp(const YtmApp());
}