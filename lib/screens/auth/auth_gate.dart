import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/library_report_service.dart';
import '../../widgets/brand_widgets.dart';
import '../../widgets/empty_state_widget.dart';
import '../admin/admin_dashboard_screen.dart';
import '../student/student_dashboard_screen.dart';
import 'login_screen.dart';
import 'registration_screen.dart';
import 'splash_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key, this.reportRepository});

  final LibraryReportRepository? reportRepository;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.isInitializing) {
      return const KeyedSubtree(
        key: ValueKey('auth-gate-initializing'),
        child: SplashScreen(),
      );
    }
    if (auth.authUser == null) {
      return const LoginScreen(key: ValueKey('auth-gate-login'));
    }
    if (auth.isLoadingProfile) {
      return const KeyedSubtree(
        key: ValueKey('auth-gate-profile-loading'),
        child: SplashScreen(),
      );
    }
    if (auth.errorMessage != null &&
        auth.profile == null &&
        !auth.profileMissing) {
      return _AccountIssueScreen(
        message: auth.errorMessage!,
        onRetry: () => context.read<AuthProvider>().refreshProfile(),
        onSignOut: () => context.read<AuthProvider>().signOut(),
      );
    }
    if (auth.profileMissing) {
      return const RegistrationScreen(
        key: ValueKey('auth-gate-profile-missing'),
        completingProfile: true,
      );
    }
    final profile = auth.profile;
    if (profile == null) return const SplashScreen();
    if (!profile.isActive) return const _DisabledAccountScreen();
    if (profile.isAdmin) {
      return AdminDashboardScreen(
        key: const ValueKey('admin-dashboard'),
        profile: profile,
        reportRepository: reportRepository,
      );
    }
    if (profile.role == 'student') {
      return StudentDashboardScreen(
        key: const ValueKey('student-dashboard'),
        profile: profile,
      );
    }
    return _AccountIssueScreen(
      message: 'This account has an unsupported role. Contact your librarian.',
      onSignOut: () => context.read<AuthProvider>().signOut(),
    );
  }
}

class _AccountIssueScreen extends StatelessWidget {
  const _AccountIssueScreen({
    required this.message,
    this.onRetry,
    this.onSignOut,
  });

  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: AppHeader(eyebrow: 'YOUR CAMPUS LIBRARY'),
            ),
            const Expanded(
              child: EmptyStateWidget(
                title: 'We could not load your account',
                message: 'Your account data is temporarily unavailable.',
                icon: Icons.cloud_off_outlined,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                children: [
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  if (onRetry != null)
                    FilledButton(
                      onPressed: onRetry,
                      child: const Text('Try again'),
                    ),
                  TextButton(
                    onPressed: onSignOut,
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DisabledAccountScreen extends StatelessWidget {
  const _DisabledAccountScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: AppHeader(eyebrow: 'YOUR CAMPUS LIBRARY'),
            ),
            const Expanded(
              child: EmptyStateWidget(
                title: 'Account access paused',
                message: 'This account is currently inactive. Contact the library to restore access.',
                icon: Icons.lock_outline_rounded,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: TextButton(
                onPressed: () => context.read<AuthProvider>().signOut(),
                child: const Text('Sign out'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
