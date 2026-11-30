import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'app/router.dart';
import 'app/theme.dart';
import 'data/auth.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await auth.init(); // oldingi sessiya bo'lsa, profil va rol shu yerda yuklanadi
  runApp(const GymProAdmin());
}

class GymProAdmin extends StatelessWidget {
  const GymProAdmin({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'GymPro Admin',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: router,
    );
  }
}
