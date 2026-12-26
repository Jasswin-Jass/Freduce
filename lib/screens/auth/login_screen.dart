import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/error_handler.dart';
import '../../core/utils/validators.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/freduce_logo.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static const String _roleStudent = 'student';
  static const String _roleAdmin = 'staff_admin';

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  String _selectedRole = _roleStudent;
  bool _obscurePassword = true;
  String? _errorMessage;

  bool get _isAdminMode => _selectedRole == _roleAdmin;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _errorMessage = null;
    });

    try {
      await ref.read(authNotifierProvider.notifier).signIn(
            email: _emailController.text.trim(),
            password: _passwordController.text,
            expectedRole: _selectedRole,
          );
      // Navigation is automatically handled by GoRouter auth redirect
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = ErrorHandler.getFriendlyErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final isLoading = authState.isLoading;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Brand Icon & Header
                  Center(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.forestGreen.withValues(alpha: 0.22),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const FReduceLogo(size: 92),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'FReduce',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.forestGreen,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Predict. Prepare. Reduce.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.amberGold,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Hostel Food Waste Reduction & Demand Forecasting',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14.5,
                      color: AppTheme.inkSecondary,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 26),

                  // Login Card
                  Card(
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: const BorderSide(color: Color(0xFFE4E0D5)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(18.0),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Account Type Toggle
                            SegmentedButton<String>(
                              showSelectedIcon: false,
                              style: ButtonStyle(
                                padding: const WidgetStatePropertyAll(
                                  EdgeInsets.symmetric(horizontal: 6, vertical: 13),
                                ),
                                textStyle: const WidgetStatePropertyAll(
                                  TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                shape: WidgetStatePropertyAll(
                                  RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                backgroundColor:
                                    WidgetStateProperty.resolveWith((states) {
                                  if (states.contains(WidgetState.selected)) {
                                    return AppTheme.forestGreen;
                                  }
                                  return AppTheme.warmCream;
                                }),
                                foregroundColor:
                                    WidgetStateProperty.resolveWith((states) {
                                  if (states.contains(WidgetState.selected)) {
                                    return Colors.white;
                                  }
                                  return AppTheme.inkPrimary;
                                }),
                                side: const WidgetStatePropertyAll(
                                  BorderSide(color: Color(0xFFD5D0C3)),
                                ),
                              ),
                              segments: const [
                                ButtonSegment<String>(
                                  value: _roleStudent,
                                  icon: Icon(Icons.school_outlined, size: 18),
                                  label: Text(
                                    'Student Login',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                ButtonSegment<String>(
                                  value: _roleAdmin,
                                  icon: Icon(Icons.apartment_outlined, size: 18),
                                  label: Text(
                                    'Hostel / Admin',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                              selected: {_selectedRole},
                              onSelectionChanged: (selection) {
                                if (selection.isEmpty) return;
                                setState(() {
                                  _selectedRole = selection.first;
                                  _errorMessage = null;
                                });
                              },
                            ),
                            const SizedBox(height: 14),

                            // Helper Copy Banner for Selected Login Mode
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: _isAdminMode
                                    ? AppTheme.amberSoft
                                    : AppTheme.softSage,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: _isAdminMode
                                      ? AppTheme.amberGold.withValues(alpha: 0.45)
                                      : AppTheme.sageGreen.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    _isAdminMode
                                        ? Icons.admin_panel_settings_outlined
                                        : Icons.info_outline_rounded,
                                    size: 20,
                                    color: _isAdminMode
                                        ? const Color(0xFF9A6F1E)
                                        : AppTheme.forestGreen,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _isAdminMode
                                          ? 'Sign in with your hostel admin account to manage menus, scan student IDs, log food waste, and view forecasts for your hostel.'
                                          : 'Sign in with your college email to see your hostel menu, confirm meals ahead of time, and view your meal barcode ID.',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: AppTheme.inkPrimary,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),

                            // Error Message Banner
                            if (_errorMessage != null) ...[
                              Container(
                                padding: const EdgeInsets.all(13),
                                decoration: BoxDecoration(
                                  color: AppTheme.terracottaSoft,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppTheme.terracotta.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.error_outline_rounded,
                                      color: AppTheme.terracotta,
                                      size: 21,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        _errorMessage!,
                                        style: const TextStyle(
                                          color: Color(0xFF7D341B),
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                          height: 1.35,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],

                            // Email Field
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              textInputAction: TextInputAction.next,
                              style: const TextStyle(
                                fontSize: 15.5,
                                color: AppTheme.inkPrimary,
                              ),
                              decoration: InputDecoration(
                                labelText: _isAdminMode
                                    ? 'Admin Email Address'
                                    : 'College Email Address',
                                labelStyle: const TextStyle(
                                  fontSize: 15,
                                  color: AppTheme.inkSecondary,
                                ),
                                prefixIcon: const Icon(Icons.email_outlined),
                              ),
                              validator: Validators.validateEmail,
                            ),
                            const SizedBox(height: 16),

                            // Password Field
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _handleLogin(),
                              style: const TextStyle(
                                fontSize: 15.5,
                                color: AppTheme.inkPrimary,
                              ),
                              decoration: InputDecoration(
                                labelText: 'Password',
                                labelStyle: const TextStyle(
                                  fontSize: 15,
                                  color: AppTheme.inkSecondary,
                                ),
                                prefixIcon: const Icon(Icons.lock_outline_rounded),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                  tooltip: _obscurePassword
                                      ? 'Show password'
                                      : 'Hide password',
                                  onPressed: () {
                                    setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    });
                                  },
                                ),
                              ),
                              validator: Validators.validatePassword,
                            ),
                            const SizedBox(height: 22),

                            // Login Button
                            ElevatedButton.icon(
                              onPressed: isLoading ? null : _handleLogin,
                              icon: isLoading
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Icon(
                                      _isAdminMode
                                          ? Icons.login_rounded
                                          : Icons.arrow_forward_rounded,
                                      size: 20,
                                    ),
                              label: Text(
                                isLoading
                                    ? 'Signing In...'
                                    : _isAdminMode
                                        ? 'Login as Hostel Admin'
                                        : 'Login as Student',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Hostel Account Creation + Student Provisioning Notice
                  Row(
                    children: [
                      const Expanded(child: Divider(color: Color(0xFFD5D0C3))),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'New Hostel Block?',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.inkSecondary,
                          ),
                        ),
                      ),
                      const Expanded(child: Divider(color: Color(0xFFD5D0C3))),
                    ],
                  ),
                  const SizedBox(height: 14),

                  OutlinedButton.icon(
                    onPressed: isLoading
                        ? null
                        : () => context.push('/register-hostel'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF8C6317),
                      side: const BorderSide(
                        color: AppTheme.amberGold,
                        width: 1.5,
                      ),
                      backgroundColor: AppTheme.amberSoft.withValues(alpha: 0.6),
                    ),
                    icon: const Icon(Icons.apartment_rounded, size: 20),
                    label: const Text(
                      'Create Hostel Account',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.softSage.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.sageGreen.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.lock_person_outlined,
                          size: 20,
                          color: AppTheme.forestGreen,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Student logins are created only by your hostel admin. Ask your warden or mess supervisor if you need an account.',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: AppTheme.inkPrimary,
                              height: 1.38,
                            ),
                          ),
                        ),
                      ],
                    ),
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
