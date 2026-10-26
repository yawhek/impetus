import "dart:convert";

import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_secure_storage/flutter_secure_storage.dart";
import "package:hive_flutter/hive_flutter.dart";
import "package:impetus/core/globals.dart";
import "package:impetus/core/ui_constants.dart";

Future<HiveAesCipher> _initEncryptedHive() async {
  await Hive.initFlutter();
  const secureStorage = FlutterSecureStorage();
  final existing = await secureStorage.read(key: "hive_key");
  if (existing != null) {
    return HiveAesCipher(base64Url.decode(existing));
  }
  final key = Hive.generateSecureKey();
  await secureStorage.write(key: "hive_key", value: base64UrlEncode(key));
  return HiveAesCipher(key);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final cipher = await _initEncryptedHive();
  final openedProfileBox =
      await Hive.openBox<dynamic>("user_profile", encryptionCipher: cipher);
  final openedHistoryBox =
      await Hive.openBox<dynamic>("workout_history", encryptionCipher: cipher);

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
      title: "IMPETUS",
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: UIConstants.primaryCyan,
        scaffoldBackgroundColor: UIConstants.deepBlack,
        cardColor: UIConstants.cardGrey,
        useMaterial3: true,
      ),
      home: const MainScreen(),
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
          "IMPETUS",
          style: TextStyle(color: Colors.white, fontSize: 18),
        ),
      ),
    );
  }
}
