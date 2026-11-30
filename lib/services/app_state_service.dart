import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../core/di/backend_locator.dart';
import '../core/feature_flags.dart';
import '../core/logger.dart';
import '../data/models/auth_user.dart';
import 'session_preferences_service.dart';
import 'stealth_sos_service.dart';

class AppStateService extends ChangeNotifier {
  final _authRepo = BackendLocator.instance.authRepository;
  final SessionPreferencesService _sessionPrefs = SessionPreferencesService();
  final StealthSosService _stealthSosService = StealthSosService.instance;

  AuthUser? _currentUser;
  bool _isInitialized = false;
  Position? _currentLocation;
  StreamSubscription<AuthUser?>? _authSub;

  AuthUser? get currentUser => _currentUser;
  bool get isInitialized => _isInitialized;
  bool get isAuthenticated => _currentUser != null;
  Position? get currentLocation => _currentLocation;

  AppStateService() {
    _initialize();
  }

  Future<void> _initialize() async {
    final rememberMe = await _sessionPrefs.getRememberMe();
    _authSub = _authRepo.authStateChanges.listen((user) async {
      _currentUser = user;
      if (user != null) {
        await _onUserSignedIn(user);
      } else {
        await _onUserSignedOut();
      }
      _isInitialized = true;
      notifyListeners();
    });

    final restored = await _authRepo.restoreSession();
    if (!rememberMe && restored != null) {
      await _authRepo.logout();
      _currentUser = null;
    } else {
      _currentUser = restored;
    }
    _isInitialized = true;
    notifyListeners();
  }

  Future<void> _onUserSignedIn(AuthUser user) async {
    try {
      _updateLocation();
      await _stealthSosService.refreshFromPreferences();
      await FeatureFlags.instance.refresh(force: true);
      appLog('User signed in: ${user.email}');
    } catch (e) {
      appLog('Error in _onUserSignedIn: $e');
    }
  }

  Future<void> _onUserSignedOut() async {
    try {
      _currentLocation = null;
      _stealthSosService.stopListening();
      appLog('User signed out');
    } catch (e) {
      appLog('Error in _onUserSignedOut: $e');
    }
  }

  Future<void> _updateLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return;
      }
      if (permission == LocationPermission.deniedForever) return;
      final cached = await Geolocator.getLastKnownPosition();
      if (cached != null) {
        _currentLocation = cached;
        notifyListeners();
      }
      final position = await Geolocator.getCurrentPosition().timeout(const Duration(seconds: 12));
      _currentLocation = position;
      notifyListeners();
    } catch (e) {
      appLog('Error updating location: $e');
    }
  }

  Future<void> refreshLocation() async => _updateLocation();

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}
