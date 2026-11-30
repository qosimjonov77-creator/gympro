import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'app/router.dart';
import 'app/theme.dart';
import 'data/store.dart';
import 'firebase_options.dart';
import 'services/notifier.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await Hive.initFlutter();
  await Notifier.init();
  await store.load(); // Hive keshidan oxirgi holat (my_status)
  runApp(const GymProMember());
}

class GymProMember extends StatelessWidget {
  const GymProMember({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'GymPro Member',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        routerConfig: router,
      );
}