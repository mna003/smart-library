import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/book_provider.dart';
import 'providers/borrowing_provider.dart';
import 'providers/theme_preference_provider.dart';
import 'services/library_report_service.dart';
import 'screens/auth/auth_gate.dart';
import 'utils/app_theme.dart';
import 'widgets/brand_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (error) {
    runApp(_FirebaseStartupError(error: error));
    return;
  }
  final themePreference = ThemePreferenceController();
  await themePreference.load();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => BookProvider()),
        ChangeNotifierProvider(create: (_) => BorrowingProvider()),
        ChangeNotifierProvider.value(value: themePreference),
      ],
      child: const SmartLibraryApp(),
    ),
  );
}

class SmartLibraryApp extends StatelessWidget {
  const SmartLibraryApp({super.key, this.reportRepository});

  final LibraryReportRepository? reportRepository;

  @override
  Widget build(BuildContext context) {
    final themePreference = context.watch<ThemePreferenceController>();
    return MaterialApp(
      title: 'Smart Library',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themePreference.themeMode,
      themeAnimationDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.theme,
      themeAnimationCurve: Curves.easeInOutCubic,
      home: AuthGate(reportRepository: reportRepository),
    );
  }
}

class _FirebaseStartupError extends StatelessWidget {
  const _FirebaseStartupError({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart Library',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SmartLibraryBrand(
                    layout: BrandLockupLayout.centered,
                    symbolWidth: 70,
                  ),
                  const SizedBox(height: 24),
                  Icon(
                    Icons.cloud_off_outlined,
                    size: 52,
                    color: AppTheme.errorFor(context),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Smart Library could not start',
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Check the Firebase Android configuration and restart the app.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    error.toString(),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
