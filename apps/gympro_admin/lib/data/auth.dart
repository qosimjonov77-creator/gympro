import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'store.dart';

class StaffProfile {
  final String uid, name, role;
  final List<String> gymIds;
  const StaffProfile(this.uid, this.name, this.role, this.gymIds);
}

/// Xodim kirishi: Firebase Auth (email + parol).
/// Rol Firestore'dan olinadi: users/{uid} -> gymIds, gyms/{g}/staff/{uid} -> role, active.
class AuthState extends ChangeNotifier {
  static const roles = {'owner', 'admin', 'reception', 'trainer'};
  static const _bootstrapGym = 'main';

  StaffProfile? profile;
  String? gymId;
  bool gymChosen = false;
  String? lastError;
  bool _signingIn = false;
  StreamSubscription<User?>? _sub;

  bool get signedIn => profile != null;
  String get role => profile?.role ?? '';
  String get name => profile?.name ?? '';
  bool get isOwnerOrAdmin => role == 'owner' || role == 'admin';

  String get roleLabel => switch (role) {
        'owner' => 'Egasi',
        'admin' => 'Administrator',
        'reception' => 'Qabulxona',
        'trainer' => 'Trener',
        _ => '',
      };

  // Huquqlar (asosiy tekshiruv Firestore Rules'da, bu yerda faqat interfeys uchun)
  bool get canCancelPayment => isOwnerOrAdmin;
  bool get canManageExpenses => isOwnerOrAdmin;

  String get homePath => role == 'trainer' ? '/members' : '/dashboard';

  bool canOpen(String path) {
    if (!signedIn) return false;
    if (isOwnerOrAdmin) return true;
    final parts = path.split('/').where((s) => s.isNotEmpty).toList();
    final first = parts.isEmpty ? '' : parts.first;
    const reception = {'dashboard', 'members', 'sale', 'visits', 'entrance', 'finance', 'requests', 'gyms'};
    const trainer = {'members', 'visits', 'gyms'};
    if (role == 'reception') return reception.contains(first);
    if (role == 'trainer') return trainer.contains(first);
    return false;
  }

  Future<void> init() async {
    final first = Completer<void>();
    _sub = FirebaseAuth.instance.authStateChanges().listen((u) async {
      await _onUser(u);
      if (!first.isCompleted) first.complete();
    });
    await first.future;
  }

  Future<void> _onUser(User? u) async {
    if (_signingIn) return;
    if (u == null) {
      store.detach();
      profile = null;
      gymId = null;
      notifyListeners();
      return;
    }
    final ok = await _loadProfile(u);
    if (!ok) {
      await FirebaseAuth.instance.signOut();
      profile = null;
    }
    notifyListeners();
  }

  /// Birinchi kirish: zalda ega hali yo'q bo'lsa, shu foydalanuvchini Ega qiladi.
  /// gyms/main, gyms/main/staff/{uid} va users/{uid} bitta paketda yoziladi.
  /// Zalda ega allaqachon belgilangan bo'lsa, Firestore qoidalari rad etadi.
  Future<bool> _bootstrapOwner(FirebaseFirestore db, User u) async {
    try {
      final batch = db.batch();
      final gym = db.collection('gyms').doc(_bootstrapGym);
      batch.set(gym, {
        'name': 'Asosiy filial',
        'ownerSet': true,
        'ownerUid': u.uid,
      });
      batch.set(gym.collection('staff').doc(u.uid), {
        'name': 'Egasi',
        'role': 'owner',
        'active': true,
      });
      batch.set(db.collection('users').doc(u.uid), {
        'role': 'owner',
        'displayName': 'Egasi',
        'gymIds': [_bootstrapGym],
      });
      await batch.commit();
      return true;
    } on FirebaseException catch (e) {
      lastError = 'Ega yaratib bo\'lmadi (${e.code}): ${e.message}';
      return false;
    }
  }

  Future<bool> _loadProfile(User u) async {
    try {
      final db = FirebaseFirestore.instance;
      final ud = await db.collection('users').doc(u.uid).get();
      Map<String, dynamic>? data = ud.data();
      if (data == null) {
        final created = await _bootstrapOwner(db, u);
        if (!created) {
          return false;
        }
        data = {
          'role': 'owner',
          'displayName': 'Egasi',
          'gymIds': [_bootstrapGym],
        };
      }
      final gyms = [for (final g in (data['gymIds'] as List? ?? [])) g.toString()];
      if (gyms.isEmpty) {
        lastError = 'Hisobingiz hech qaysi zalga biriktirilmagan.';
        return false;
      }
      final sd = await db.collection('gyms').doc(gyms.first).collection('staff').doc(u.uid).get();
      final s = sd.data();
      if (s == null || s['active'] != true) {
        lastError = 'Hisobingiz faol emas. Egasiga murojaat qiling.';
        return false;
      }
      final role = (s['role'] ?? '').toString();
      if (!roles.contains(role)) {
        lastError = 'Rolingiz noto\'g\'ri belgilangan ("$role").';
        return false;
      }
      profile = StaffProfile(
        u.uid,
        (s['name'] ?? data['displayName'] ?? 'Xodim').toString(),
        role,
        gyms,
      );
      gymId = gyms.first;
      gymChosen = gyms.length == 1;
      store.attach(gymId!, canEditPlans: isOwnerOrAdmin);
      return true;
    } on FirebaseException catch (e) {
      lastError = e.code == 'permission-denied'
          ? 'Ruxsat yo\'q (permission-denied). Firestore qoidalari joylanganini tekshiring.'
          : 'Bazaga ulanib bo\'lmadi (${e.code}).';
      return false;
    }
  }

  /// Xato matnini qaytaradi, muvaffaqiyatli bo'lsa null
  Future<String?> signIn(String email, String password) async {
    lastError = null;
    _signingIn = true;
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final ok = await _loadProfile(cred.user!);
      if (!ok) {
        final msg = lastError;
        await FirebaseAuth.instance.signOut();
        profile = null;
        return msg;
      }
      return null;
    } on FirebaseAuthException catch (e) {
      return _authMessage(e.code);
    } catch (e) {
      return 'Xatolik: $e';
    } finally {
      _signingIn = false;
      notifyListeners();
    }
  }

  Future<String?> resetPassword(String email) async {
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
      return null;
    } on FirebaseAuthException catch (e) {
      return _authMessage(e.code);
    } catch (e) {
      return 'Xatolik: $e';
    }
  }

  Future<void> signOut() async {
    store.detach();
    await FirebaseAuth.instance.signOut();
    profile = null;
    gymId = null;
    gymChosen = false;
    notifyListeners();
  }

  void chooseGym(String id) {
    store.attach(id, canEditPlans: isOwnerOrAdmin);
    gymId = id;
    gymChosen = true;
    notifyListeners();
  }

  String _authMessage(String code) => switch (code) {
        'invalid-credential' || 'user-not-found' || 'wrong-password' => 'Email yoki parol noto\'g\'ri',
        'invalid-email' => 'Email noto\'g\'ri yozilgan',
        'user-disabled' => 'Bu hisob o\'chirilgan',
        'too-many-requests' => 'Juda ko\'p urinish. Birozdan keyin qayta urining',
        'network-request-failed' => 'Internet yo\'q yoki ulanish uzildi',
        _ => 'Kirishda xatolik ($code)',
      };

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

final auth = AuthState();