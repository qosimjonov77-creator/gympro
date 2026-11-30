import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../app/theme.dart';
import '../../data/auth.dart';

/// D-14: eshikdagi ekran. Har 30 soniyada yangi token gyms/{zal}/entrance/current ga yoziladi,
/// oldingi token yana 10 soniya amal qiladi.
class EntranceScreen extends StatefulWidget {
  const EntranceScreen({super.key});
  @override
  State<EntranceScreen> createState() => _EntranceScreenState();
}

class _EntranceScreenState extends State<EntranceScreen> {
  static const _chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final _rnd = Random();
  String token = '';
  DateTime expiresAt = DateTime.now();
  int left = 30;
  String? error;
  Timer? _timer;

  String get gym => auth.gymId ?? 'main';
  String get link => 'gympro://in?g=$gym&t=$token';

  String _newToken() => List.generate(16, (_) => _chars[_rnd.nextInt(_chars.length)]).join();

  Future<void> _publish() async {
    final now = DateTime.now();
    final old = token;
    final oldExpires = expiresAt;
    final t = _newToken();
    final exp = now.add(const Duration(seconds: 30));
    setState(() {
      token = t;
      expiresAt = exp;
      left = 30;
    });
    try {
      await FirebaseFirestore.instance
          .collection('gyms')
          .doc(gym)
          .collection('entrance')
          .doc('current')
          .set({
        'token': t,
        'expiresAt': Timestamp.fromDate(exp),
        'prevToken': old.isEmpty ? null : old,
        'prevExpiresAt': old.isEmpty ? null : Timestamp.fromDate(oldExpires.add(const Duration(seconds: 10))),
        'radiusM': 150,
      }, SetOptions(merge: true));
      if (mounted && error != null) setState(() => error = null);
    } catch (e) {
      if (mounted) setState(() => error = 'Token yozilmadi: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    _publish();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final l = expiresAt.difference(DateTime.now()).inSeconds;
      if (l <= 0) {
        _publish();
      } else {
        setState(() => left = l);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.ink,
        body: Stack(children: [
          Positioned(
            top: 16,
            left: 16,
            child: IconButton(
              color: Colors.white54,
              onPressed: () => context.go('/visits'),
              icon: const Icon(Icons.close),
            ),
          ),
          Center(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(
                width: 380,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('Xush kelibsiz!',
                      style: TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800)),
                  SizedBox(height: 8),
                  Text('Telefoningiz bilan skaner qiling',
                      style: TextStyle(color: AppColors.lime, fontSize: 22, fontWeight: FontWeight.w600)),
                  SizedBox(height: 20),
                  Text('GymPro Member ilovasida "QR\'ni skaner qilish" tugmasini bosing.',
                      style: TextStyle(color: Colors.white60, fontSize: 15)),
                ]),
              ),
              const SizedBox(width: 60),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                  child: token.isEmpty ? const SizedBox(width: 260, height: 260) : QrImageView(data: link, size: 260),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: 296,
                  child: LinearProgressIndicator(
                    value: left / 30,
                    color: AppColors.lime,
                    backgroundColor: Colors.white24,
                  ),
                ),
                const SizedBox(height: 6),
                Text('$left s ichida yangilanadi', style: const TextStyle(color: Colors.white54)),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SizedBox(
                      width: 296,
                      child: Text(error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
                    ),
                  ),
                const SizedBox(height: 10),
                SizedBox(
                  width: 296,
                  child: SelectableText(
                    'Test uchun (kamerasiz): $link',
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                  ),
                ),
              ]),
            ]),
          ),
        ]),
      );
}
