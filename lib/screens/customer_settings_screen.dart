import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_controller.dart';
import '../theme/theme.dart';
import '../widgets/artisan_backdrop.dart';
import '../widgets/content_container.dart';

class CustomerSettingsScreen extends ConsumerStatefulWidget {
  const CustomerSettingsScreen({super.key});

  @override
  ConsumerState<CustomerSettingsScreen> createState() =>
      _CustomerSettingsScreenState();
}

class _CustomerSettingsScreenState
    extends ConsumerState<CustomerSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _usernameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(authControllerProvider).profile;
    _usernameController = TextEditingController(text: profile?.username ?? '');
    _phoneController = TextEditingController(text: profile?.phone ?? '');
    _addressController = TextEditingController(text: profile?.address ?? '');
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final saved = await ref.read(authControllerProvider.notifier).updateProfile(
          username: _usernameController.text,
          phone: _phoneController.text,
          address: _addressController.text,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    final auth = ref.read(authControllerProvider);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            saved
                ? 'Your settings have been saved.'
                : auth.errorMessage ?? 'We couldn’t save your settings.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back to storefront',
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          onPressed: () => context.canPop() ? context.pop() : context.go('/'),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Profile & Settings'),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/orders'),
            icon: const Icon(Icons.receipt_long_outlined, size: 18),
            label: const Text('My Orders'),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: ArtisanBackdrop(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
          child: ContentContainer(
            maxWidth: 620,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Your profile',
                          style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Keep your contact and delivery details up to date for faster checkout.',
                        style: AppText.muted,
                      ),
                      const SizedBox(height: AppSpacing.xl),
                  TextFormField(
                    initialValue: auth.user?.email ?? '',
                    readOnly: true,
                    decoration: const InputDecoration(
                      labelText: 'Email address',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _usernameController,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) {
                      if (ref
                          .read(authControllerProvider)
                          .usernameSuggestions
                          .isNotEmpty) {
                        ref.read(authControllerProvider.notifier).clearError();
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'Username',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (value) {
                      final username = value?.trim() ?? '';
                      if (username.length < 3 || username.length > 80) {
                        return 'Use between 3 and 80 characters.';
                      }
                      return null;
                    },
                  ),
                  if (auth.usernameSuggestions.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: AppColors.flashErrorBg,
                        borderRadius: AppRadius.inputAll,
                        border: Border.all(
                          color: AppColors.danger.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'That username is already taken. Try one of these:',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  color: AppColors.danger,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              for (final suggestion in auth.usernameSuggestions)
                                ActionChip(
                                  label: Text(suggestion),
                                  avatar: const Icon(
                                    Icons.add_circle_outline,
                                    size: 16,
                                  ),
                                  onPressed: () {
                                    _usernameController.value =
                                        TextEditingValue(
                                      text: suggestion,
                                      selection: TextSelection.collapsed(
                                        offset: suggestion.length,
                                      ),
                                    );
                                    ref
                                        .read(authControllerProvider.notifier)
                                        .clearError();
                                  },
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Phone number',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.length > 40) {
                        return 'Phone number must be 40 characters or fewer.';
                      }
                      if (trimmed.isNotEmpty &&
                          !AuthController.isValidMobileNumber(trimmed)) {
                        return 'Enter a valid mobile number (e.g. 0917 123 4567).';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _addressController,
                    textCapitalization: TextCapitalization.words,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Full delivery address',
                      hintText: 'House/unit, street, barangay, city, province',
                      prefixIcon: Icon(Icons.location_on_outlined),
                    ),
                    validator: (value) => (value?.trim().length ?? 0) > 255
                        ? 'Address must be 255 characters or fewer.'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(_saving ? 'Saving…' : 'Save settings'),
                  ),
                  const Divider(height: AppSpacing.xxl),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Password & Security',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Send a password reset link to your email.',
                              style: AppText.muted.copyWith(fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      OutlinedButton(
                        onPressed: () async {
                          final email = auth.user?.email;
                          if (email == null || email.isEmpty) return;
                          final sent = await ref
                              .read(authControllerProvider.notifier)
                              .sendPasswordResetEmail(email);
                          if (!context.mounted) return;
                          final msg = sent
                              ? 'Password reset link sent to $email.'
                              : ref.read(authControllerProvider).errorMessage ??
                                  'Could not send reset link.';
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(SnackBar(content: Text(msg)));
                        },
                        child: const Text('Reset password'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
      ),
    );
  }
}
