import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart' as legacy_provider;

import 'core/app_colors.dart';
import 'core/app_router.dart';
import 'core/ble_provider.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: PsycopiaApp()));
}

class PsycopiaApp extends ConsumerWidget {
  const PsycopiaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    return legacy_provider.MultiProvider(
      providers: [
        legacy_provider.ChangeNotifierProvider(create: (_) => BleProvider()),
      ],
      child: MaterialApp.router(
        title: 'Psycopia',
        debugShowCheckedModeBanner: false,
        routerConfig: router,
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: AppColors.greyBg,
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.navy,
            primary: AppColors.navy,
            secondary: AppColors.teal,
          ),
          textTheme: GoogleFonts.interTextTheme(),
        ),
      ),
    );
  }
}
