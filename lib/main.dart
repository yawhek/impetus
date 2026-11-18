import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:impetus/core/globals.dart';
import 'package:impetus/core/services/sync_service.dart';
import 'package:impetus/core/ui_constants.dart';
import 'package:impetus/features/auth/providers/auth_provider.dart';
import 'package:impetus/features/auth/screens/login_screen.dart';
import 'package:impetus/firebase_options.dart';
Future<HiveAesCipher> _initEncryptedHive() async {
  await Hive.initFlutter();
  const secureStorage = FlutterSecureStorage();
  try {
    final existing = await secureStorage.read(key: 'hive_key');
    if (existing != null) {
      return HiveAesCipher(base64Url.decode(existing));
    }
    final key = Hive.generateSecureKey();
    await secureStorage.write(key: 'hive_key', value: base64UrlEncode(key));
    return HiveAesCipher(key);
  } catch (e) {
    debugPrint('Errore lettura keystore Hive: $e');
    return HiveAesCipher(Hive.generateSecureKey());
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    if (Firebase.apps.isEmpty) {
      if (DefaultFirebaseOptions.isConfiguredForCurrentPlatform) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      } else {
        await Firebase.initializeApp();
      }
    }
  } catch (e) {
    debugPrint('Inizializzazione Firebase non attiva (modalità locale): $e');
  }

  final hiveInit = await _initEncryptedHive();
  final openedProfileBox =
      await Hive.openBox<dynamic>('user_profile', encryptionCipher: hiveInit);
  final openedHistoryBox =
      await Hive.openBox<dynamic>('workout_history', encryptionCipher: hiveInit);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  runApp(
    ProviderScope(
      overrides: [
        profileBoxProvider.overrideWithValue(openedProfileBox),
        historyBoxProvider.overrideWithValue(openedHistoryBox),
      ],
      child: const ImpetusApp(),
    ),
  );
}

class ImpetusApp extends StatelessWidget {
  const ImpetusApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IMPETUS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: UIConstants.primaryCyan,
        scaffoldBackgroundColor: UIConstants.deepBlack,
        cardColor: UIConstants.cardGrey,
        useMaterial3: true,
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            elevation: 8,
            backgroundColor: UIConstants.primaryCyan,
            foregroundColor: Colors.black,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
              fontSize: 16,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: UIConstants.surfaceGrey,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: UIConstants.primaryCyan),
          ),
          labelStyle: const TextStyle(color: Colors.white70),
        ),
      ),
      home: const AuthWrapper(),
    );
  }
}

class AuthWrapper extends ConsumerWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AsyncValue<User?>>(authStateChangesProvider, (previous, next) {
      next.whenData((user) async {
        if (user == null) return;
        if (user.isAnonymous) {
          ref.read(isGuestProvider.notifier).state = true;
          return;
        }
        await SyncService.fetchAllFromFirestore(
          ref.read(profileBoxProvider),
        );
      });
    });

    final authState = ref.watch(authStateChangesProvider);
    final isGuest = ref.watch(isGuestProvider);

    if (isGuest) {
      return const MainScreen();
    }

    return authState.when(
      data: (user) => user != null ? const MainScreen() : const LoginScreen(),
      loading: () => const Scaffold(
        backgroundColor: UIConstants.deepBlack,
        body: Center(
          child: CircularProgressIndicator(color: UIConstants.primaryCyan),
        ),
      ),
      error: (e, trace) => Scaffold(
        backgroundColor: UIConstants.deepBlack,
        body: Center(
          child: Text('Errore: $e', style: const TextStyle(color: Colors.red)),
        ),
      ),
    );
  }
}

class MainScreen extends StatelessWidget {
  const MainScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Text(
          'IMPETUS',
          style: TextStyle(color: Colors.white, fontSize: 18),
        ),
      ),
    );
  }
}
