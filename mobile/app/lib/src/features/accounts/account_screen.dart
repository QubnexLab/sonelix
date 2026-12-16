/// Account selection screen with real OAuth 2.0 integration.
///
/// Only supports:
/// 1. Connect Spotify (OAuth 2.0 with PKCE)
/// 2. Connect Google / YouTube Music (OAuth 2.0 read-only)
/// 3. Continue as Guest
///
/// Removes: Apple Music, Apple ID login, manual API key entry, developer account setup.
library;

import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../data/auth_controller.dart';
import '../../data/auth_service.dart';

// Use simple parallel lists - initialized in initState to avoid top-level issues
final List<String> _optionTitles = [
  'Connect Spotify',
  'Connect Google / YouTube Music',
  'Continue as Guest',
];

final List<String> _optionSubtitles = [
  'Link your Spotify account',
  'Link your Google or YouTube Music account',
  'Browse and play without an account',
];

final List<String> _optionImages = [
  'spotify', // used for color/icon mapping
  'google',
  'guest',
];

/// The account selection screen showing simplified provider options.
///
/// Features:
/// - Connect Spotify (official OAuth 2.0 with PKCE)
/// - Connect Google / YouTube Music (official OAuth 2.0 read-only scopes)
/// - Continue as Guest (no authentication)
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  // Track which service is being authenticated
  String? _currentAuthService;
  bool _isAuthenticating = false;
  AccountDto? _signedInAccount;
  late List<void Function()> _optionTaps;

  @override
  void initState() {
    super.initState();
    _signedInAccount = AuthController.instance.account;
    _optionTaps = [
      _handleSpotifyTap,
      _handleGoogleTap,
      _handleGuestTap,
    ];
  }

  Future<void> _handleSpotifyTap() async {
    if (_isAuthenticating) return;
    setState(() => _isAuthenticating = true);
    _currentAuthService = 'spotify';

    try {
      final storage = FlutterSecureStorage();
      // Get Spotify client ID from app configuration (set by Sonelix project owner)
      final clientId = _getSpotifyClientId();
      final redirectUri = 'app://sonelix://auth/spotify';

      if (clientId == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Spotify connection not configured. '
                'Contact Sonelix project owner to set up Spotify Developer integration.',
              ),
            ),
          );
        }
        return;
      }

      // Perform Spotify OAuth 2.0 PKCE flow
      await authenticateSpotify(
        clientId: clientId,
        redirectUri: redirectUri,
        storage: storage,
      );
    } catch (e) {
      debugPrint('Spotify tap error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Spotify connection failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isAuthenticating = false);
    }
  }

  String? _getSpotifyClientId() {
    // In a real implementation, this would read from a secure configuration
    // that the Sonelix project owner sets up. For now, return null to indicate
    // that configuration is needed.
    // TODO: Read from secure storage or build config that is gitignored
    return null;
  }

  Future<void> _handleGoogleTap() async {
    if (_isAuthenticating) return;
    setState(() => _isAuthenticating = true);
    _currentAuthService = 'google';

    try {
      final storage = FlutterSecureStorage();

      // Perform Google OAuth 2.0 flow with read-only YouTube permissions
      await authenticateGoogle(
        storage: storage,
      );
    } catch (e) {
      debugPrint('Google tap error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Google connection failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isAuthenticating = false);
    }
  }

  Future<void> _handleGuestTap() async {
    // Sign out any existing account and go guest mode
    try {
      await AuthController.instance.signOut();
      if (mounted) {
        setState(() {
          _signedInAccount = null;
        });
        AuthController.instance.notifyListeners();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Signed out. Continuing as guest.')),
        );
      }
    } catch (e) {
      debugPrint('Guest sign-out error: $e');
    }
  }

  /// Spotify OAuth 2.0 with PKCE authentication
  /// Uses app-level client configuration so users never enter developer API keys
  Future<void> _authenticateSpotify() async {
    // This is now handled by the auth_service flow in _handleSpotifyTap
    // kept for backwards compatibility
  }

  /// Google OAuth 2.0 authentication
  /// Uses Google Sign-In for Flutter with appropriate read-only scopes
  Future<void> _authenticateGoogle() async {
    // This is now handled by the auth_service flow in _handleGoogleTap
    // kept for backwards compatibility
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text('Accounts'),
        actions: [
          // TODO: Add version info or help link
        ],
      ),
      body: Column(
        children: [
          // Theme indicator at top
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Sonelix ${
                isDark ? 'Dark' : 'Light'
              } Mode — ${_signedInAccount != null ? 'Connected Account' : 'Guest Mode'}
              ',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          const SizedBox(height: 8),
          // Account options
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _optionTitles.length,
              itemBuilder: (ctx, idx) {
                return _buildOption(idx);
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomBar(isDark),
    );
  }

  Widget _buildOption(int idx) {
    final labelImage = _optionImages[idx];
    // Map label image to a color/icon
    Color? accentColor;
    IconData? iconData;
    switch (labelImage) {
      case 'spotify':
        accentColor = Colors.green;
        iconData = Icons.music_note;
        break;
      case 'google':
        accentColor = Colors.red;
        iconData = Icons.g_mobiledata;
        break;
      case 'guest':
        accentColor = Colors.grey;
        iconData = Icons.person_off;
        break;
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: accentColor?.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            iconData,
            color: accentColor,
            size: 28,
          ),
        ),
        title: Text(
          _optionTitles[idx],
          style: Theme.of(context).textTheme.titleMedium,
        ),
        subtitle: Text(
          _optionSubtitles[idx],
          style: Theme.of(context).textTheme.bodySmall,
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          size: 14,
          color: Color(0xFF777777),
        ),
        tileColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        onTap: _isAuthenticating ? null : _optionTaps[idx],
        enabled: !_isAuthenticating,
      ),
    );
  }

  Widget _buildBottomBar(bool isDark) {
    return Container(
      color: isDark ? const Color(0xFF1A1A1A) : Colors.white,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: _isAuthenticating
                  ? null
                  : () => _handleGuestTap(),
              icon: const Icon(Icons.person_off),
              label: const Text('Continue as Guest'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}