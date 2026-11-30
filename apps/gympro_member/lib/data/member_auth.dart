import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'store.dart';

/// Faqat raqamlar, 998 bilan (admin paneldagi bilan bir xil bo'lishi shart)
String phoneKey(String p) {
  var d = p.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.length == 9) d = '998$d';
  return d;
}

/// Mijoz kirishi: telefon raqami + parol (Firebase email/parol, email raqamdan yasaladi).
class MemberAuth {
  /// Xato matnini qaytaradi, muvaffaqiyatli bo'lsa null
  static Future<String?> signIn(String phone, String password) async {
    final key = phoneKey(phone);
    final email = '$key@member.gympro.app';
    final fb = FirebaseAuth.instance;
    UserCredential? cred;
    var created = false;
    try {
      try {
        cred = await fb.signInWithEmailAndPassword(email: email, password: password);
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found' || e.code == 'invalid-credential') {
          try {
            cred = await fb.createUserWithEmailAndPassword(email: email, password: password);
            created = true;
          } on FirebaseAuthException catch (e2) {
            if (e2.code == 'email-already-in-use') return 'Parol noto\'g\'ri';
            if (e2.code == 'weak-password') return 'Parol kamida 6 belgidan iborat bo\'lsin';
            return 'Xatolik (${e2.code})';
          }
        } else {
          return _msg(e.code);
        }
      }
      final user = cred!.user!;
      final err = await _link(user, key, phone);
      if (err != null) {
        if (created) {
          try {
            await user.delete();
          } catch (_) {
            await fb.signOut();
          }
        } else {
          await fb.signOut();
        }
        return err;
      }
      return null;
    } catch (e) {
      return 'Xatolik: $e';
    }
  }

  static Future<String?> _link(User u, String key, String phone) async {
    final db = FirebaseFirestore.instance;
    try {
      final map = (await db.collection('memberPhones').doc(key).get()).data();
      if (map == null) {
        return 'Bu raqam zal bazasida topilmadi. Qabulxonaga murojaat qiling';
      }
      final g = map['gymId'] as String;
      final id = map['memberId'] as String;
      final ref = db.collection('gyms').doc(g).collection('members').doc(id);

      // Avval o'qib ko'ramiz: bu hisobga allaqachon bog'langan bo'lsa, o'qiy olamiz
      Map<String, dynamic>? d;
      try {
        d = (await ref.get()).data();
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
      }
      if (d == null) {
        // Hali bog'lanmagan: shu hisobga bog'laymiz (qoida faqat uid maydonini yozishga ruxsat beradi)
        try {
          await ref.update({'uid': u.uid});
        } on FirebaseException catch (e) {
          if (e.code == 'permission-denied') {
            return 'Bu raqam boshqa hisobga bog\'langan. Qabulxonaga murojaat qiling';
          }
          rethrow;
        }
        d = (await ref.get()).data();
      }
      if (d == null) return 'A\'zo profili topilmadi';
      if (d['archived'] == true) return 'Profilingiz arxivlangan. Qabulxonaga murojaat qiling';
      final name = '${d['first'] ?? ''} ${d['last'] ?? ''}'.trim();
      store.login(phone.trim(), name);
      store.attach(gym: g, member: id, uid: u.uid);
      return null;
    } on FirebaseException catch (e) {
      return e.code == 'permission-denied'
          ? 'Ruxsat yo\'q. Qabulxonaga murojaat qiling'
          : 'Bazaga ulanib bo\'lmadi (${e.code})';
    }
  }

  static String _msg(String code) => switch (code) {
        'too-many-requests' => 'Juda ko\'p urinish. Birozdan keyin qayta urining',
        'network-request-failed' => 'Internet yo\'q yoki ulanish uzildi',
        'invalid-email' => 'Raqam noto\'g\'ri yozilgan',
        _ => 'Kirishda xatolik ($code)',
      };
}
