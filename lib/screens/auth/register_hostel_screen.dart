import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/error_handler.dart';
import '../../core/utils/validators.dart';
import '../../providers/auth_provider.dart';
import '../../providers/profile_provider.dart';

class RegisterHostelScreen extends ConsumerStatefulWidget {
  const RegisterHostelScreen({super.key});

  @override
  ConsumerState<RegisterHostelScreen> createState() =>
      _RegisterHostelScreenState();
}

class _RegisterHostelScreenState extends ConsumerState<RegisterHostelScreen> {
  static final RegExp _hostelCodeRegex = RegExp(r'^[A-Z0-9][A-Z0-9_-]{1,19}$');

  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();

  final _collegeNameController = TextEditingController();
  final _hostelNameController = TextEditingController();
  final _hostelCodeController = TextEditingController();
  final _enrolledStudentsController = TextEditingController(text: '500');
  final _safetyMarginController = TextEditingController(text: '5');

  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _scrollController.dispose();
    _collegeNameController.dispose();
    _hostelNameController.dispose();
    _hostelCodeController.dispose();
    _enrolledStudentsController.dispose();
    _safetyMarginController.dispose();
    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _showError(String message) {
    setState(() {
      _errorMessage = message;
    });
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/login');
    }
  }

  String? _validateRequiredText(String? value, String label) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter $label';
    }
    if (value.trim().length < 2) {
      return '$label must be at least 2 characters';
    }
    return null;
  }

  String? _validateHostelCode(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter a short hostel code (e.g. BLK-C)';
    }
    final normalized = value.trim().toUpperCase();
    if (!_hostelCodeRegex.hasMatch(normalized)) {
      return 'Use 2-20 letters, numbers, hyphens, or underscores (e.g. BLK-C)';
    }
    return null;
  }

  String? _validateEnrolledStudents(String? value) {
    final parsed = int.tryParse((value ?? '').trim());
    if (parsed == null) {
      return 'Please enter a valid number of students';
    }
    if (parsed < 10 || parsed > 10000) {
      return 'Enter a number between 10 and 10,000';
    }
    return null;
  }

  String? _validateSafetyMargin(String? value) {
    final parsed = double.tryParse((value ?? '').trim());
    if (parsed == null) {
      return 'Please enter a valid percentage (e.g. 5)';
    }
    if (parsed < 0 || parsed > 50) {
      return 'Safety margin must be between 0% and 50%';
    }
    return null;
  }

  Future<void> _handleRegisterHostel() async {
    if (!_formKey.currentState!.validate()) return;

    final totalStudents = int.parse(_enrolledStudentsController.text.trim());
    final safetyMarginPercent =
        double.parse(_safetyMarginController.text.trim());

    setState(() {
      _errorMessage = null;
    });

    try {
      await ref.read(authNotifierProvider.notifier).registerHostel(
            collegeName: _collegeNameController.text.trim(),
            hostelName: _hostelNameController.text.trim(),
            hostelCode: _hostelCodeController.text.trim().toUpperCase(),
            totalEnrolledStudents: totalStudents,
            defaultSafetyMarginPct: safetyMarginPercent / 100.0,
            fullName: _fullNameController.text.trim(),
            email: _emailController.text.trim(),
            password: _passwordController.text,
          );

      ref.invalidate(hostelsListProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Hostel account created! Welcome to FReduce.'),
          ),
        );
      }
      // Navigation to /admin is automatically handled by GoRouter auth redirect
    } catch (e) {
      if (!mounted) return;
      _showError(ErrorHandler.getFriendlyErrorMessage(e));
    }
  }

  Widget _buildSectionHeader(IconData icon, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: AppTheme.softSage,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 19, color: AppTheme.forestGreen),
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: AppTheme.forestGreen,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final isLoading = authState.isLoading;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Hostel Account'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back to login',
          onPressed: _goBack,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 18.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Plain-English Explanation Card
                    Container(
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: AppTheme.amberSoft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppTheme.amberGold.withValues(alpha: 0.45),
                        ),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.apartment_rounded,
                            color: Color(0xFF9A6F1E),
                            size: 23,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'One Account Per Hostel',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.inkPrimary,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Each hostel account acts as the admin account for that hostel. One college can create multiple hostel accounts (for example, Block A and Block B), each with its own menus, students, scans, and forecasts.',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: AppTheme.inkPrimary,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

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
                      const SizedBox(height: 18),
                    ],

                    // Section 1: Hostel Details
                    _buildSectionHeader(Icons.domain_rounded, 'Hostel Details'),

                    TextFormField(
                      controller: _collegeNameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: AppTheme.inkPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'College Name',
                        labelStyle: TextStyle(fontSize: 15),
                        hintText: 'e.g. National Institute of Technology',
                        prefixIcon: Icon(Icons.school_outlined),
                      ),
                      validator: (val) =>
                          _validateRequiredText(val, 'the college name'),
                    ),
                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _hostelNameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: AppTheme.inkPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Hostel Name',
                        labelStyle: TextStyle(fontSize: 15),
                        hintText: 'e.g. Block C - Senior Hostel',
                        prefixIcon: Icon(Icons.apartment_outlined),
                      ),
                      validator: (val) =>
                          _validateRequiredText(val, 'the hostel name'),
                    ),
                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _hostelCodeController,
                      textCapitalization: TextCapitalization.characters,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: AppTheme.inkPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Hostel Code (Unique)',
                        labelStyle: TextStyle(fontSize: 15),
                        hintText: 'e.g. BLK-C',
                        helperText:
                            'Short code students will see when picking their hostel',
                        helperStyle: TextStyle(
                          fontSize: 13.5,
                          color: AppTheme.inkSecondary,
                        ),
                        prefixIcon: Icon(Icons.tag_rounded),
                      ),
                      validator: _validateHostelCode,
                    ),
                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _enrolledStudentsController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: AppTheme.inkPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Total Enrolled Students',
                        labelStyle: TextStyle(fontSize: 15),
                        hintText: '500',
                        helperText: 'Typical hostels range from 400 to 800 students',
                        helperStyle: TextStyle(
                          fontSize: 13.5,
                          color: AppTheme.inkSecondary,
                        ),
                        prefixIcon: Icon(Icons.groups_outlined),
                      ),
                      validator: _validateEnrolledStudents,
                    ),
                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _safetyMarginController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                      ],
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: AppTheme.inkPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Safety Margin (%)',
                        labelStyle: TextStyle(fontSize: 15),
                        hintText: '5',
                        suffixText: '%',
                        helperText:
                            'Extra food cushion to avoid running short (e.g. 5 = 5% extra)',
                        helperStyle: TextStyle(
                          fontSize: 13.5,
                          color: AppTheme.inkSecondary,
                        ),
                        prefixIcon: Icon(Icons.shield_outlined),
                      ),
                      validator: _validateSafetyMargin,
                    ),
                    const SizedBox(height: 24),

                    // Section 2: Admin Account Details
                    _buildSectionHeader(
                      Icons.admin_panel_settings_outlined,
                      'Admin Account Details',
                    ),

                    TextFormField(
                      controller: _fullNameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: AppTheme.inkPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Admin Full Name',
                        labelStyle: TextStyle(fontSize: 15),
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      validator: Validators.validateFullName,
                    ),
                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: AppTheme.inkPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Admin Email Address',
                        labelStyle: TextStyle(fontSize: 15),
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: Validators.validateEmail,
                    ),
                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: AppTheme.inkPrimary,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        labelStyle: const TextStyle(fontSize: 15),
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
                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _confirmPasswordController,
                      obscureText: _obscureConfirmPassword,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _handleRegisterHostel(),
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: AppTheme.inkPrimary,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Confirm Password',
                        labelStyle: const TextStyle(fontSize: 15),
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirmPassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          tooltip: _obscureConfirmPassword
                              ? 'Show password'
                              : 'Hide password',
                          onPressed: () {
                            setState(() {
                              _obscureConfirmPassword =
                                  !_obscureConfirmPassword;
                            });
                          },
                        ),
                      ),
                      validator: (val) => Validators.validateConfirmPassword(
                        val,
                        _passwordController.text,
                      ),
                    ),
                    const SizedBox(height: 26),

                    ElevatedButton.icon(
                      onPressed: isLoading ? null : _handleRegisterHostel,
                      icon: isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.apartment_rounded, size: 20),
                      label: Text(
                        isLoading
                            ? 'Creating Hostel Account...'
                            : 'Create Hostel Account',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Already have a hostel account?',
                          style: TextStyle(
                            fontSize: 14.5,
                            color: AppTheme.inkSecondary,
                          ),
                        ),
                        TextButton(
                          onPressed: () => context.go('/login'),
                          child: const Text(
                            'Login',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.forestGreen,
                            ),
                          ),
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
    );
  }
}
