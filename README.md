# GymPro

Trenajyor zallari uchun tizim. Ikki Flutter ilova:

- apps/gympro_admin   - xodimlar uchun admin panel (Web, Windows)
- apps/gympro_member  - zal a'zolari uchun mobil ilova (Android, iOS)
- packages/           - umumiy paket (gympro_core) keyinroq

## Birinchi ishga tushirish

Admin:

    cd apps/gympro_admin
    flutter create --platforms=web,windows .
    flutter pub get
    flutter analyze
    flutter test
    flutter run -d chrome

Mobil:

    cd apps/gympro_member
    flutter create --platforms=android,ios,web .
    flutter pub get
    flutter analyze
    flutter test
    flutter run -d chrome

Hozir ma'lumotlar xotirada (Firebase hali ulanmagan).
