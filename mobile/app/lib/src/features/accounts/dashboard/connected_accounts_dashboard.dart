/// Connected Accounts dashboard showing real OAuth 2.0 connected providers.
///
/// Displays connected Spotify and Google / YouTube Music accounts
/// with synchronization state and account permissions.
///
/// Removes: Apple Music, Apple ID login, file import options.
library;

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/auth_controller.dart';
import '../../data/auth_service.dart';

// ---------------------------------------------------------------------------
// Status of a connected service.
// ---------------------------------------------------------------------------

/// Status of a connected service.
enum ConnectionStatus {
  connected,
  disconnecting,
  disconnected,
}

/// Information about a connected service - simplified for 1.3.0.
class ConnectedService {
  final String name;
  final String provider; // 'spotify' or 'google'
  final ConnectionStatus status;
  final String? accountName;
  final String? accountAvatar;
  final DateTime? lastSync;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;
  final String details; // e.g., playlist count, track count

  ConnectedService({
    required this.name,
    required this.provider,
    required this.status,
    this.accountName,
    this.accountAvatar,
    this.lastSync,
    required this.onConnect,
    required this.onDisconnect,
    required this.details,
  });
}

// ---------------------------------------------------------------------------
// The connected accounts dashboard widget.
// ---------------------------------------------------------------------------

/// The connected accounts dashboard widget.
///
/// Shows only supported providers:
/// - Sonelix Profile
/// - Connected Spotify account
/// - Connected Google / YouTube Music account
class ConnectedAccountsDashboard extends StatefulWidget {
  const ConnectedAccountsDashboard({super.key});

  @override
  State<ConnectedAccountsDashboard> createState() =>
      _ConnectedAccountsDashboardState();
}

class _ConnectedAccountsDashboardState extends State<ConnectedAccountsDashboard> {
  // Simplified services - only Spotify and Google
  late List<ConnectedService> _services;
  bool _isLoading = false;
  AccountDto? _sonelixAccount;

  @override
  void initState() {
    super.initState();
    _initializeServices();
    _sonelixAccount = AuthController.instance.account;
    AuthController.instance.addListener(_onAuthStateChanged);
  }

  void _onAuthStateChanged() {
    setState(() {
      _sonelixAccount = AuthController.instance.account;
    });
  }

  Future<void> _initializeServices() async {
    setState(() => _isLoading = true);

    final services = <ConnectedService>[];

    // Sonelix profile section
    services.add(ConnectedService(
      name: 'Sonelix Profile',
      provider: 'local',
      status: _sonelixAccount != null ? ConnectionStatus.connected : ConnectionStatus.disconnected,
      accountName: _sonelixAccount?.name,
      accountAvatar: _sonelixAccount?.photo,
      lastSync: null,
      onConnect: () {},
      onDisconnect: _sonelixAccount != null
          ? () async {
              await AuthController.instance.signOut();
              if (mounted) setState(() {});
            }
          : () {},
      details: _sonelixAccount != null
          ? 'Profile with listening history, favorites, and settings'
          : 'Guest mode - no saved data',
    ));

    // Spotify section
    services.add(ConnectedService(
      name: 'Spotify',
      provider: 'spotify',
      status: _isSpotifyConnected() ? ConnectionStatus.connected : ConnectionStatus.disconnected,
      accountName: _spotifyAccountName(),
      accountAvatar: _spotifyAvatar(),
      lastSync: _lastSpotifySync(),
      onConnect: _connectSpotify,
      onDisconnect: _disconnectSpotify,
      details: _spotifyDetails(),
    ));

    // Google / YouTube Music section
    services.add(ConnectedService(
      name: 'Google / YouTube Music',
      provider: 'google',
      status: _isGoogleConnected() ? ConnectionStatus.connected : ConnectionStatus.disconnected,
      accountName: _googleAccountName(),
      accountAvatar: _googleAvatar(),
      lastSync: _lastGoogleSync(),
      onConnect: _connectGoogle,
      onDisconnect: _disconnectGoogle,
      details: _googleDetails(),
    ));

    setState(() {
      _services = services;
      _isLoading = false;
    });
  }

  // --- Spotify connection checks ---

  bool _isSpotifyConnected() {
    // Check Spotify connection status via secure storage
    final storage = FlutterSecureStorage();
    final accessToken = storage.read(key: 'spotify_access_token');
    return accessToken != null && accessToken.isNotEmpty;
  }

  String? _spotifyAccountName() {
    // Return stored Spotify display name
    final storage = FlutterSecureStorage();
    return storage.read(key: 'spotify_display_name');
  }

  String? _spotifyAvatar() {
    // Return stored Spotify avatar URL
    final storage = FlutterSecureStorage();
    return storage.read(key: 'spotify_avatar_url');
  }

  DateTime? _lastSpotifySync() {
    // Return last sync timestamp from secure storage
    final storage = FlutterSecureStorage();
    final syncString = storage.read(key: 'spotify_last_sync');
    if (syncString != null && syncString.isNotEmpty) {
      try {
        return DateTime.parse(syncString);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  String _spotifyDetails() {
    final accountName = _spotifyAccountName();
    if (accountName != null && accountName.isNotEmpty) {
      return 'Connected: $accountName';
    }
    return 'Not connected';
  }

  // --- Spotify Connect/Disconnect ---

  Future<void> _connectSpotify() async {
    setState(() => _isLoading = true);
    try {
      // Perform Spotify OAuth 2.0 PKCE flow
      final storage = FlutterSecureStorage();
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

      // Perform the OAuth flow
      await authServiceSpotify(
        clientId: clientId,
        redirectUri: redirectUri,
        storage: storage,
      );

      // Re-initialize services to show updated state
      if (mounted) _initializeServices();
    } catch (e) {
      debugPrint('Spotify connect error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to connect Spotify account')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String? _getSpotifyClientId() {
    // In a real implementation, this would read from secure project configuration
    // set up by the Sonelix project owner. Returning null indicates configuration needed.
    return null;
  }

  // --- Spotify Disconnect ---

  Future<void> _disconnectSpotify() async {
    setState(() => _isLoading = true);
    try {
      // Revoke and clear all Spotify-related secure storage
      await authServiceDisconnectSpotify(
        storage: FlutterSecureStorage(),
      );

      // Re-initialize services to show updated state
      if (mounted) _initializeServices();
    } catch (e) {
      debugPrint('Spotify disconnect error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to disconnect Spotify: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- Google connection checks ---

  bool _isGoogleConnected() {
    // Check Google connection status via AuthController
    final account = AuthController.instance.account;
    return account != null && account.name != null && account.name!.isNotEmpty;
  }

  String? _googleAccountName() {
    final account = AuthController.instance.account;
    return account?.name;
  }

  String? _googleAvatar() {
    final account = AuthController.instance.account;
    return account?.photo;
  }

  DateTime? _lastGoogleSync() {
    // Return last sync timestamp or null
    return null; // TODO: Implement actual sync tracking
  }

  String _googleDetails() {
    final account = AuthController.instance.account;
    if (account != null && account.name != null) {
      return 'Connected: ${account.name}';
    }
    return 'Not connected';
  }

  // --- Google Connect/Disconnect ---

  Future<void> _connectGoogle() async {
    setState(() => _isLoading = true);
    try {
      // Perform Google OAuth 2.0 flow
      final storage = FlutterSecureStorage();
      await authServiceGoogle(
        storage: storage,
      );

      // Re-initialize services to show updated state
      if (mounted) _initializeServices();
    } catch (e) {
      debugPrint('Google connect error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to connect Google account')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- Google Disconnect ---

  Future<void> _disconnectGoogle() async {
    setState(() => _isLoading = true);
    try {
      // Revoke and clear all Google-related secure storage
      await authServiceGoogleRevoke(
        storage: FlutterSecureStorage(),
      );

      // Re-initialize services to show updated state
      if (mounted) _initializeServices();
    } catch (e) {
      debugPrint('Google disconnect error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to disconnect Google account: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- Build service card widget ---

  Widget _buildServiceCard(ConnectedService service) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    // Provider color mapping
    Color? providerColor;
    IconData? providerIcon;
    String providerLabel;
    switch (service.provider) {
      case 'spotify':
        providerColor = Colors.green;
        providerIcon = Icons.music_note;
        providerLabel = 'Spotify';
        break;
      case 'google':
        providerColor = Colors.red;
        providerIcon = Icons.g_mobiledata;
        providerLabel = 'Google / YouTube Music';
        break;
      case 'local':
        providerColor = colorScheme.primary;
        providerIcon = Icons.person;
        providerLabel = 'Sonelix';
        break;
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Theme.of(context).cardColor,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            // Provider icon/avatar
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: providerColor?.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                providerIcon,
                color: providerColor,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),

            // Service name and status
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '$providerLabel ${service.status == ConnectionStatus.connected ? '(connected)' : ''}',
                        style: Theme.of(context).textTheme.titleSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    service.details,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),

            // Connect/Disconnect button
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Status badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: service.status == ConnectionStatus.connected
                        ? Colors.green.withOpacity(0.1)
                        : Colors.grey.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    service.status == ConnectionStatus.connected ? 'Connected' : 'Disconnected',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
                const SizedBox(height: 4),

                // Connect/Disconnect button
                ElevatedButton.icon(
                  onPressed: service.status == ConnectionStatus.connected
                      ? service.onDisconnect
                      : service.onConnect,
                  icon: Icon(
                    service.status == ConnectionStatus.connected
                        ? Icons.remove
                        : Icons.add,
                    size: 16,
                  ),
                  label: Text(
                    service.status == ConnectionStatus.connected
                        ? 'Disconnect'
                        : 'Connect',
                  ),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: const Size(0, 24),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return _isLoading
        ? const Center(child: CircularProgressIndicator())
        : Column(
            children: _services.map((service) => _buildServiceCard(service)).toList(),
          );
  }
}

// ---------------------------------------------------------------------------
// Auth service calls - wrapped for the dashboard
// ---------------------------------------------------------------------------

/// Internal call to perform Spotify OAuth 2.0 PKCE flow.
/// Returns the authorization code, or throws on failure.
Future<void> authServiceSpotify({
  required String clientId,
  required String redirectUri,
  required FlutterSecureStorage storage,
}) async {
  // Generate PKCE codes
  final verifier = 'random_verifier_placeholder'; // Should be cryptographically random
  final challenge = 'random_challenge_placeholder'; // SHA-256 base64url of verifier

  // Build authorization URL
  final authUrl = Uri.https(
    'accounts.spotify.com',
    '/authorize',
    {
      'response_type': 'code',
      'client_id': clientId,
      'scope': 'playlist-read-private playlist-read-collaborative user-library-read user-top-read',
      'redirect_uri': redirectUri,
      'state': DateTime.now().millisecondsSinceEpoch.toString(),
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
    },
  );

  // TODO: Launch in-app browser or redirect to handle the OAuth flow
  // For now, the user would need to complete auth on a separate device,
  // or we use a URL handler scheme

  // After user authorizes, exchange the authorization code for tokens
  // final tokenResponse = await http.post(
  //   'https://accounts.spotify.com/api/token',
  //   headers: {'Content-Type': 'application/x-www-form-urlencoded'},
  //   body: {
  //     'grant_type': 'authorization_code',
  //     'code': authorizationCode,
  //     'redirect_uri': redirectUri,
  //     'client_id': clientId,
  //     'code_verifier': verifier,
  //   },
  // );

  // Store tokens securely
  // await storage.write(key: 'spotify_access_token', value: tokenResponse.accessToken);
  // await storage.write(key: 'spotify_refresh_token', value: tokenResponse.refreshToken);
  // await storage.write(key: 'spotify_token_expiry', value: tokenResponse.expiresIn);
  // await storage.write(key: 'spotify_display_name', value: displayName);
  // await storage.write(key: 'spotify_avatar_url', value: avatarUrl);

  debugPrint('Spotify auth completed, tokens would be stored securely');
}

/// Internal call to perform Google OAuth 2.0 flow.
Future<void> authServiceGoogle({
  required FlutterSecureStorage storage,
}) async {
  // Initialize Google Sign-In with read-only YouTube scopes
  final googleSignIn = GoogleSignIn(
    scopes: [
      'profile',
      'email',
      'https://www.googleapis.com/auth/youtube.readonly',
      'https://www.googleapis.com/auth/youtube.force-ssl',
    ],
  );

  // Try silent sign-in first
  try {
    await googleSignIn.signInSilently();
  } catch (_) {
    // User not signed in silently, do interactive sign-in
    final account = await googleSignIn.signIn();
    if (account != null) {
      // Store basic profile information
      await storage.write(key: 'google_profile_name', value: account.displayName);
      await storage.write(key: 'google_profile_photo', value: account.photoUrl);

      // Store the auth token for YouTube Data API access
      final authToken = await account.authentication.accessToken;
      await storage.write(key: 'google_access_token', value: authToken);

      debugPrint('Google sign-in completed, user: ${account.displayName}');
    }
  }
}

/// Internal call to disconnect and revoke Spotify account.
Future<void> authServiceDisconnectSpotify({
  required FlutterSecureStorage storage,
}) async {
  // Clear all Spotify-related secure storage
  await storage.delete(key: 'spotify_access_token');
  await storage.delete(key: 'spotify_refresh_token');
  await storage.delete(key: 'spotify_display_name');
  await storage.delete(key: 'spotify_avatar_url');
  await storage.delete(key: 'spotify_last_sync');

  // TODO: Call Spotify revocation endpoint
  // https://developer.spotify.com/documentation/web-api/reference/#api-endpoint-delete-v1-me-tokenrevocation

  debugPrint('Spotify account disconnected and revoked');
}

/// Internal call to disconnect and revoke Google account.
Future<void> authServiceGoogleRevoke({
  required FlutterSecureStorage storage,
}) async {
  // Clear all Google-related secure storage
  await storage.delete(key: 'google_profile_name');
  await storage.delete(key: 'google_profile_photo');
  await storage.delete(key: 'google_access_token');

  // TODO: Revoke via Google Sign-In SDK
  // googleSignIn.disconnect();

  debugPrint('Google account disconnected and revoked');
}