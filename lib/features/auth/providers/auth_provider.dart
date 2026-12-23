import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:impetus/core/globals.dart';
import 'package:impetus/core/services/sync_service.dart';
import 'package:impetus/core/ui_constants.dart';
import 'package:impetus/features/training/providers/training_controller.dart';

final firebaseAuthProvider = Provider<FirebaseAuth?>((ref) {
  if (Firebase.apps.isEmpty) return null;
  return FirebaseAuth.instance;
});

final authStateChangesProvider = StreamProvider<User?>((ref) {
  final auth = ref.watch(firebaseAuthProvider);
  if (auth == null) return Stream<User?>.value(null);
  return auth.authStateChanges();
});

final isGuestProvider = StateProvider<bool>((ref) => false);

String _mapFirebaseAuthError(FirebaseAuthException e, String fallback) =>
    switch (e.code) {
      'invalid-email' => "L'indirizzo email non è valido.",
      'user-disabled' => 'Questo account è stato disabilitato.',
      'user-not-found' => 'Nessun account trovato con questa email.',
      'wrong-password' || 'invalid-credential' =>
        'Email o password non corretti.',
      'email-already-in-use' =>
        'Esiste già un account registrato con questa email.',
      'weak-password' =>
        'La password è troppo debole (minimo 6 caratteri).',
      'operation-not-allowed' => 'Metodo di accesso non abilitato.',
      'too-many-requests' =>
        'Troppi tentativi falliti. Riprova tra qualche minuto.',
      'network-request-failed' =>
        'Errore di rete. Controlla la connessione Internet.',
      _ => fallback,
    };

class AuthController extends StateNotifier<AsyncValue<void>> {
  AuthController(this._auth, this._ref) : super(const AsyncData(null));

  final FirebaseAuth? _auth;
  final Ref _ref;

  Future<void> _runEmailAuth({
    required Future<void> Function(FirebaseAuth auth) action,
    required String unconfiguredMessage,
    required String authFallback,
    required String genericError,
  }) async {
    final auth = _auth;
    if (auth == null) {
      state = AsyncError(unconfiguredMessage, StackTrace.current);
      return;
    }

    state = const AsyncLoading();
    try {
      await action(auth);
      if (!mounted) return;
      _ref.read(isGuestProvider.notifier).state = false;
      state = const AsyncData(null);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      state = AsyncError(
        _mapFirebaseAuthError(e, authFallback),
        StackTrace.current,
      );
    } catch (e) {
      debugPrint('Errore autenticazione inatteso: $e');
      if (!mounted) return;
      state = AsyncError(genericError, StackTrace.current);
    }
  }

  Future<void> signInWithEmailAndPassword(String email, String password) =>
      _runEmailAuth(
        action: (auth) =>
            auth.signInWithEmailAndPassword(email: email, password: password),
        unconfiguredMessage:
            'Servizi cloud non configurati su questo dispositivo. Usa Entra come Ospite.',
        authFallback: 'Credenziali non valide.',
        genericError: 'Errore di connessione. Verifica la rete.',
      );

  Future<void> signUpWithEmailAndPassword(String email, String password) =>
      _runEmailAuth(
        action: (auth) => auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        ),
        unconfiguredMessage:
            'Registrazione non disponibile senza configurazione Firebase.',
        authFallback: 'Errore durante la registrazione.',
        genericError: 'Impossibile completare la registrazione.',
      );

  Future<void> signInAsGuest() async {
    final auth = _auth;
    state = const AsyncLoading();
    try {
      await auth?.signInAnonymously();
    } catch (e) {
      debugPrint('Accesso anonimo remoto non disponibile (uso locale): $e');
    }
    if (!mounted) return;
    _ref.read(isGuestProvider.notifier).state = true;
    state = const AsyncData(null);
  }

  Future<void> signOut() async {
    final wasGuest =
        _ref.read(isGuestProvider) || (_auth?.currentUser?.isAnonymous ?? false);
    state = const AsyncLoading();
    try {
      await _auth?.signOut();
      if (!wasGuest) {
        await SyncService.clearLocalUserData(
          _ref.read(profileBoxProvider),
          _ref.read(historyBoxProvider),
        );
      }
      _ref.invalidate(trainingControllerProvider);
      if (!mounted) return;
      _ref.read(isGuestProvider.notifier).state = false;
      state = const AsyncData(null);
    } catch (e) {
      debugPrint('Errore durante il logout: $e');
      if (!mounted) return;
      state = AsyncError(
        'Impossibile completare il logout. Riprova.',
        StackTrace.current,
      );
    }
  }
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AsyncValue<void>>((ref) {
  return AuthController(ref.watch(firebaseAuthProvider), ref);
});

Future<void> showLogoutDialog(BuildContext context, WidgetRef ref) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: UIConstants.surfaceGrey,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text(
        'LOGOUT',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
      ),
      content: const Text(
        'Sei sicuro di voler uscire dal tuo account?',
        style: TextStyle(color: Colors.white70),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('ANNULLA', style: TextStyle(color: Colors.white54)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: UIConstants.errorRed),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('ESCI', style: TextStyle(color: Colors.white)),
        ),
      ],
    ),
  );
  if (!context.mounted) return;
  if (confirm ?? false) {
    await ref.read(authControllerProvider.notifier).signOut();
  }
}
