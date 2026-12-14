import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../utils/input_validators.dart';
import '../../widgets/auth_page_layout.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/message_banner.dart';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key, this.completingProfile = false});

  final bool completingProfile;

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _registrationController = TextEditingController();
  final _departmentController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().authUser;
    _emailController.text = user?.email ?? '';
    _nameController.text = user?.displayName ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _registrationController.dispose();
    _departmentController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    final completing = widget.completingProfile || auth.profileMissing;
    final success = completing
        ? await auth.completeStudentProfile(
            name: _nameController.text,
            registrationNumber: _registrationController.text,
            department: _departmentController.text,
          )
        : await auth.registerStudent(
            name: _nameController.text,
            registrationNumber: _registrationController.text,
            department: _departmentController.text,
            email: _emailController.text,
            password: _passwordController.text,
          );
    if (success && mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  Future<void> _signInWithGoogle() async {
    final success = await context.read<AuthProvider>().signInWithGoogle();
    if (success && mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final completing = widget.completingProfile || auth.profileMissing;
    return AuthPageLayout(
      title: completing ? 'Complete your profile' : 'Create your account',
      subtitle: completing
          ? 'Add your student details to finish setting up Smart Library.'
          : 'Register as a student to get started with Smart Library.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (auth.errorMessage != null) ...[
              MessageBanner(message: auth.errorMessage!),
              const SizedBox(height: 16),
            ],
            CustomTextField(
              label: 'Full name',
              controller: _nameController,
              prefixIcon: Icons.person_outline_rounded,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              validator: (value) => InputValidators.requiredText(
                value,
                label: 'Full name',
                minLength: 2,
                maxLength: 100,
              ),
            ),
            if (completing) ...[
              const SizedBox(height: 14),
              CustomTextField(
                label: 'Email address',
                controller: _emailController,
                prefixIcon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                readOnly: true,
                validator: InputValidators.email,
              ),
            ],
            const SizedBox(height: 14),
            CustomTextField(
              label: 'Registration number',
              controller: _registrationController,
              prefixIcon: Icons.badge_outlined,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.next,
              validator: (value) => InputValidators.requiredText(
                value,
                label: 'Registration number',
                minLength: 2,
                maxLength: 40,
              ),
            ),
            const SizedBox(height: 14),
            CustomTextField(
              label: 'Department',
              controller: _departmentController,
              prefixIcon: Icons.account_balance_outlined,
              textCapitalization: TextCapitalization.words,
              textInputAction: completing
                  ? TextInputAction.done
                  : TextInputAction.next,
              validator: (value) => InputValidators.requiredText(
                value,
                label: 'Department',
                minLength: 2,
                maxLength: 100,
              ),
            ),
            if (!completing) ...[
              const SizedBox(height: 14),
              CustomTextField(
                label: 'Email address',
                controller: _emailController,
                prefixIcon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validator: InputValidators.email,
              ),
              const SizedBox(height: 14),
              CustomTextField(
                label: 'Password',
                controller: _passwordController,
                prefixIcon: Icons.lock_outline_rounded,
                obscureText: true,
                textInputAction: TextInputAction.next,
                validator: InputValidators.password,
              ),
              const SizedBox(height: 14),
              CustomTextField(
                label: 'Confirm password',
                controller: _confirmPasswordController,
                prefixIcon: Icons.lock_reset_rounded,
                obscureText: true,
                textInputAction: TextInputAction.done,
                validator: (value) {
                  if (value != _passwordController.text) {
                    return 'Passwords do not match.';
                  }
                  return InputValidators.password(value);
                },
              ),
            ],
            const SizedBox(height: 22),
            CustomButton(
              label: completing ? 'Save student profile' : 'Create account',
              isLoading: auth.isBusy,
              onPressed: _submit,
            ),
            if (!completing) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Text(
                      'OR',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                  const Expanded(child: Divider()),
                ],
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: auth.isBusy ? null : _signInWithGoogle,
                icon: Image.asset(
                  'assets/images/google_g.png',
                  width: 20,
                  height: 20,
                ),
                label: const Text('Continue with Google'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (!completing)
              TextButton(
                onPressed: auth.isBusy
                    ? null
                    : () => Navigator.maybePop(context),
                child: const Text('Already have an account? Sign in'),
              )
            else
              TextButton(
                onPressed: auth.isBusy ? null : () => auth.signOut(),
                child: const Text('Sign out'),
              ),
          ],
        ),
      ),
    );
  }
}
