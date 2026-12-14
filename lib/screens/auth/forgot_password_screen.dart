import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../utils/input_validators.dart';
import '../../widgets/auth_page_layout.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/message_banner.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _sent = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _sendReset() async {
    if (!_formKey.currentState!.validate()) return;
    final success = await context.read<AuthProvider>().sendPasswordReset(
      _emailController.text,
    );
    if (success && mounted) setState(() => _sent = true);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return AuthPageLayout(
      title: 'Reset your password',
      subtitle: 'We will email you a link to choose a new password.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (auth.errorMessage != null) ...[
              MessageBanner(message: auth.errorMessage!),
              const SizedBox(height: 16),
            ],
            if (_sent) ...[
              const MessageBanner(
                message: 'If an account exists for this email, a reset link is on its way.',
                isError: false,
              ),
              const SizedBox(height: 16),
            ],
            CustomTextField(
              label: 'Email address',
              controller: _emailController,
              prefixIcon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              validator: InputValidators.email,
            ),
            const SizedBox(height: 22),
            CustomButton(
              label: 'Send reset link',
              isLoading: auth.isBusy,
              onPressed: _sendReset,
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: auth.isBusy ? null : () => Navigator.maybePop(context),
              child: const Text('Back to sign in'),
            ),
          ],
        ),
      ),
    );
  }
}
