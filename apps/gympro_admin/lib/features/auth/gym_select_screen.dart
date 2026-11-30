import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../data/auth.dart';

/// D-03: faqat bir nechta filialga biriktirilgan xodimlarga ko'rinadi
class GymSelectScreen extends StatelessWidget {
  const GymSelectScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ids = auth.profile?.gymIds ?? const <String>[];
    return Scaffold(
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Qaysi filialda ishlaysiz?', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
          const SizedBox(height: 28),
          Wrap(spacing: 16, runSpacing: 16, children: [
            for (final id in ids)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => auth.chooseGym(id),
                child: SizedBox(
                  width: 240,
                  child: AppCard(
                    child: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                      future: FirebaseFirestore.instance.collection('gyms').doc(id).get(),
                      builder: (context, snap) {
                        final name = snap.data?.data()?['name']?.toString() ?? id;
                        return Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700));
                      },
                    ),
                  ),
                ),
              ),
          ]),
        ]),
      ),
    );
  }
}
