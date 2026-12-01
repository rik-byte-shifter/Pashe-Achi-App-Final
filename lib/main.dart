import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/app_colors.dart';
import 'core/di/backend_locator.dart';
import 'core/feature_flags.dart';
import 'core/locale_controller.dart';
import 'core/network/server_config.dart';
import 'l10n/l10n.dart';
import 'services/ai/ai_consent.dart';
import 'services/ai/alert_ai.dart';
import 'services/ai/on_device/on_device_ml.dart';
import 'core/logger.dart';
import 'services/low_battery_share.dart';
import 'services/safe_timer_service.dart';
import 'services/sos_service.dart';
import 'views/auth/login_screen.dart';
import 'views/auth/signup_screen.dart';
import 'views/welcome_screen.dart';
import 'views/home/home_screen.dart';
import 'views/splash/intro_animation_screen.dart';
import 'services/notification_service.dart';
import 'services/stealth_sos_service.dart';
import 'views/women/calculator_disguise.dart';
import 'views/women/quick_exit.dart';
import 'services/app_state_service.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> _safeInit(String name, Future<void> Function() step) async {
  try {
    await step();
  } catch (error, stack) {
    appLog('Startup step "$name" failed', error, stack);
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ServerConfig.addListener((apiBase) {
    BackendLocator.instance.apiClient.baseUrl = apiBase;
    if (BackendLocator.instance.authRepository.currentUser != null) {
      // Reconnect WebSocket to the newly discovered/selected server.
      // ignore: discarded_futures
      BackendLocator.instance.wsClient.disconnect().then((_) => BackendLocator.instance.wsClient.connect());
    }
  });
  final serverReady = ServerConfig.resolve();
  await _safeInit('feature flags', FeatureFlags.instance.loadCache);
  await _safeInit('ai consent', AiConsent.instance.load);
  await _safeInit('locale', LocaleController.instance.load);
  await _safeInit('alert ai', AlertAi.instance.init);
  // Warm on-device TFLite classifiers in the background (heuristics if missing).
  // ignore: discarded_futures
  _safeInit('on-device ml', OnDeviceMl.instance.init);
  await _safeInit('safe timer', SafeTimerService.instance.restore);
  await _safeInit('notifications', NotificationService.initialize);
  NotificationService.setNavigatorKey(appNavigatorKey);
  if (!kIsWeb) {
    await _safeInit('stealth sos', StealthSosService.instance.refreshFromPreferences);
    await _safeInit('low battery share', LowBatteryShare.instance.start);
  }
  await serverReady.timeout(const Duration(seconds: 10), onTimeout: () => false);
  // ignore: discarded_futures
  _safeInit('sos queue', SosService.instance.flushQueue);

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ...BackendLocator.instance.providers,
        ChangeNotifierProvider(create: (context) => AppStateService()),
      ],
      child: ListenableBuilder(
        listenable: LocaleController.instance,
        builder: (context, _) {
          final appLocale = LocaleController.instance.locale;
          return MaterialApp(
            navigatorKey: appNavigatorKey,
            debugShowCheckedModeBanner: false,
            onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
            locale: appLocale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: AppColors.primary,
                brightness: Brightness.dark,
                primary: AppColors.primary,
                surface: AppColors.surfaceDark,
              ),
              scaffoldBackgroundColor: AppColors.backgroundDark,
              useMaterial3: true,
            ),
            home: const _BootGate(),
            routes: {
              '/login': (context) => LoginScreen(),
              '/signup': (context) => SignupScreen(),
              '/home': (context) => const HomeScreen(),
            },
          );
        },
      ),
    );
  }
}

class _BootGate extends StatefulWidget {
  const _BootGate();

  @override
  State<_BootGate> createState() => _BootGateState();
}

class _BootGateState extends State<_BootGate> {
  bool? _locked;
  bool _decoy = false;

  @override
  void initState() {
    super.initState();
    PinStore.enabled().then((enabled) {
      if (mounted) setState(() => _locked = enabled);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_decoy) return const DecoyWeatherScreen();
    if (_locked == null) {
      return const Scaffold(backgroundColor: Colors.black);
    }
    if (_locked!) {
      return CalculatorDisguise(
        onUnlock: () => setState(() => _locked = false),
        onDuress: () async {
          await StealthSosService.instance.sendSilentSos();
          if (mounted) setState(() => _decoy = true);
        },
      );
    }
    return const _AppEntry();
  }
}

/// Shows intro animation once on app open, then the main app (init / welcome / home).
class _AppEntry extends StatefulWidget {
  const _AppEntry();

  @override
  State<_AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<_AppEntry> {
  bool _introComplete = false;

  @override
  Widget build(BuildContext context) {
    if (!_introComplete) {
      return IntroAnimationScreen(
        onComplete: () => setState(() => _introComplete = true),
      );
    }
    return Consumer<AppStateService>(
      builder: (context, appState, child) {
        if (!appState.isInitialized) {
          return Scaffold(
            backgroundColor: AppColors.backgroundDark,
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(color: AppColors.primary),
                  const SizedBox(height: 16),
                  Text(
                    context.tr('Initializing...'),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
          );
        }
        if (appState.isAuthenticated) {
          return const HomeScreen();
        } else {
          return const WelcomeScreen();
        }
      },
    );
  }
}
