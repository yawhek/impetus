import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

// Sincronizzazione tra box Hive locali e Firestore
class SyncService {
  static FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  static FirebaseAuth get _auth => FirebaseAuth.instance;

  static Future<void> syncUserProfile(Box<dynamic> profileBox) async {
    if (Firebase.apps.isEmpty || !profileBox.isOpen) return;
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) return;

    try {
      final payload = <String, dynamic>{
        'updatedAt': FieldValue.serverTimestamp(),
      };
      final dynamic height = profileBox.get('height');
      final dynamic weight = profileBox.get('weight');
      if (height != null) payload['height'] = height;
      if (weight != null) payload['weight'] = weight;

      await _firestore
          .collection('users')
          .doc(user.uid)
          .set(payload, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Errore SyncService [Profilo]: $e');
    }
  }

  static Future<void> syncWorkoutHistory(Box<dynamic> historyBox) async {
    if (Firebase.apps.isEmpty || !historyBox.isOpen) return;
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) return;

    try {
      final stringifiedData = <String, dynamic>{
        for (final entry in historyBox.toMap().entries)
          entry.key.toString(): entry.value,
      };

      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('data')
          .doc('history')
          .set(
        {
          'records': stringifiedData,
          'lastSync': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('Errore SyncService [Storico]: $e');
    }
  }

  static Future<void> fetchAllFromFirestore(
    Box<dynamic> profileBox,
    Box<dynamic> historyBox,
  ) async {
    if (Firebase.apps.isEmpty) return;
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) return;

    final uid = user.uid;

    try {
      final profileDoc = await _firestore.collection('users').doc(uid).get();
      if (_auth.currentUser?.uid != uid) return;
      if (profileDoc.exists && profileDoc.data() != null && profileBox.isOpen) {
        final profileData = _sanitizeFirestoreData(profileDoc.data()!);
        profileData.remove('lastSync');
        profileData.remove('updatedAt');

        await profileBox.clear();
        await profileBox.putAll(profileData);
        await profileBox.flush();
      }

      final historyDoc = await _firestore
          .collection('users')
          .doc(uid)
          .collection('data')
          .doc('history')
          .get();
      if (_auth.currentUser?.uid != uid) return;
      if (historyDoc.exists && historyDoc.data() != null) {
        final docData = historyDoc.data()!;
        if (docData['records'] is Map && historyBox.isOpen) {
          final historyData = _sanitizeFirestoreData(
            Map<String, dynamic>.from(docData['records'] as Map),
          );
          await historyBox.clear();
          await historyBox.putAll(historyData);
          await historyBox.flush();
        }
      }
    } catch (e) {
      debugPrint('Errore lettura Firestore: $e');
    }
  }

  static Future<void> clearLocalUserData(
    Box<dynamic> profileBox,
    Box<dynamic> historyBox,
  ) async {
    if (profileBox.isOpen) {
      await profileBox.clear();
      await profileBox.flush();
    }
    if (historyBox.isOpen) {
      await historyBox.clear();
      await historyBox.flush();
    }
  }

  static Map<String, dynamic> _sanitizeFirestoreData(
      Map<String, dynamic> data) {
    final sanitized = <String, dynamic>{};
    data.forEach((key, value) {
      sanitized[key] = _sanitizeValue(value);
    });
    return sanitized;
  }

  static dynamic _sanitizeValue(dynamic value) => switch (value) {
        Timestamp() => value.toDate().toIso8601String(),
        DateTime() => value.toIso8601String(),
        Map() => _sanitizeFirestoreData(Map<String, dynamic>.from(value)),
        List() => value.map(_sanitizeValue).toList(),
        _ => value,
      };
}
