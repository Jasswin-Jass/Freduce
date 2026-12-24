import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/error_handler.dart';
import '../../core/utils/validators.dart';
import '../../models/course.dart';
import '../../models/hostel.dart';
import '../../models/study_year.dart';
import '../../providers/auth_provider.dart';
import '../../providers/profile_provider.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();
  final _fullNameController = TextEditingController();
  final _rollNumberController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  Hostel? _selectedHostel;
  Course? _selectedCourse;
  StudyYear? _selectedStudyYear;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _scrollController.dispose();
    _fullNameController.dispose();
    _rollNumberController.dispose();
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

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;

    final hostels = ref.read(hostelsListProvider).asData?.value ?? const [];
    final selectedHostel = (_selectedHostel != null &&
            hostels.contains(_selectedHostel))
        ? _selectedHostel
        : (hostels.isNotEmpty ? hostels.first : _selectedHostel);

    if (selectedHostel == null) {
      _showError('Please select your hostel.');
      return;
    }

    if (_selectedCourse == null) {
      _showError('Please select a course.');
      return;
    }

    if (_selectedStudyYear == null) {
      _showError('Please select your year of study.');
      return;
    }

    final courseMatchError = Validators.validateCourseMatch(
      rollNumber: _rollNumberController.text,
      selectedCourseCode: _selectedCourse?.code,
    );
    if (courseMatchError != null) {
      _showError(courseMatchError);
      return;
    }

    setState(() {
      _errorMessage = null;
    });

    try {
      await ref.read(authNotifierProvider.notifier).signUpStudent(
            email: _emailController.text.trim(),
            password: _passwordController.text,
            fullName: _fullNameController.text.trim(),
            rollNumber: _rollNumberController.text.trim().toUpperCase(),
            courseId: _selectedCourse!.id,
            studyYearId: _selectedStudyYear!.id,
            hostelId: selectedHostel.id,
          );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Account created! Welcome to FReduce.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showError(ErrorHandler.getFriendlyErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final hostelsAsync = ref.watch(hostelsListProvider);
    final coursesAsync = ref.watch(coursesListProvider);
    final studyYearsAsync = ref.watch(studyYearsListProvider);
    final isLoading = authState.isLoading;

    ref.listen<AsyncValue<List<Hostel>>>(hostelsListProvider, (_, next) {
      final list = next.asData?.value;
      if (list != null && list.isNotEmpty) {
        if (_selectedHostel == null || !list.contains(_selectedHostel)) {
          setState(() {
            _selectedHostel = list.first;
          });
        }
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Student Account'),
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
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Friendly intro card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.softSage,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppTheme.sageGreen.withValues(alpha: 0.4),
                        ),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.school_outlined,
                            color: AppTheme.forestGreen,
                            size: 22,
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Join your hostel to see daily menus, confirm your meals ahead of time, and help reduce food waste.',
                              style: TextStyle(
                                fontSize: 14.5,
                                color: AppTheme.inkPrimary,
                                height: 1.4,
                              ),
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
                      const SizedBox(height: 16),
                    ],

                    // Select Hostel Dropdown
                    hostelsAsync.when(
                      data: (hostels) {
                        if (hostels.isEmpty) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              InputDecorator(
                                decoration: InputDecoration(
                                  labelText: 'Select Hostel',
                                  labelStyle: const TextStyle(fontSize: 15),
                                  prefixIcon:
                                      const Icon(Icons.apartment_outlined),
                                  suffixIcon: IconButton(
                                    icon: const Icon(Icons.refresh_rounded),
                                    tooltip: 'Retry loading hostels',
                                    onPressed: () =>
                                        ref.invalidate(hostelsListProvider),
                                  ),
                                ),
                                child: const Text(
                                  'No hostels found yet. Ask your hostel admin to register first.',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: AppTheme.inkSecondary,
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton.icon(
                                  onPressed: () =>
                                      context.push('/register-hostel'),
                                  icon: const Icon(
                                    Icons.add_business_outlined,
                                    size: 18,
                                  ),
                                  label: const Text(
                                    'Create Hostel Account',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        }

                        final resolvedHostel = (_selectedHostel != null &&
                                hostels.contains(_selectedHostel))
                            ? _selectedHostel!
                            : hostels.first;

                        return DropdownButtonFormField<Hostel>(
                          key: ValueKey('hostel-${resolvedHostel.id}'),
                          initialValue: resolvedHostel,
                          isExpanded: true,
                          itemHeight: null,
                          style: const TextStyle(
                            fontSize: 15,
                            color: AppTheme.inkPrimary,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Select Hostel',
                            labelStyle: TextStyle(fontSize: 15),
                            prefixIcon: Icon(Icons.apartment_outlined),
                            helperText:
                                'Choose the hostel or block where you stay',
                            helperStyle: TextStyle(
                              fontSize: 13.5,
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                          selectedItemBuilder: (context) => hostels
                              .map(
                                (hostel) => Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    hostel.displayLabel,
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      color: AppTheme.inkPrimary,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                          items: hostels.map((hostel) {
                            return DropdownMenuItem<Hostel>(
                              value: hostel,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      hostel.displayLabel,
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.inkPrimary,
                                      ),
                                    ),
                                    if (hostel.collegeName.isNotEmpty)
                                      Text(
                                        hostel.collegeName,
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: AppTheme.inkSecondary,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: (hostel) {
                            setState(() {
                              _selectedHostel = hostel;
                            });
                          },
                          validator: (value) =>
                              value == null ? 'Please select your hostel' : null,
                        );
                      },
                      loading: () => const InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Select Hostel',
                          labelStyle: TextStyle(fontSize: 15),
                          prefixIcon: Icon(Icons.apartment_outlined),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 10),
                            Text(
                              'Loading hostels...',
                              style: TextStyle(fontSize: 14.5),
                            ),
                          ],
                        ),
                      ),
                      error: (err, _) => InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Select Hostel',
                          labelStyle: const TextStyle(fontSize: 15),
                          prefixIcon: const Icon(Icons.apartment_outlined),
                          suffixIcon: IconButton(
                            icon: const Icon(
                              Icons.refresh_rounded,
                              color: AppTheme.terracotta,
                            ),
                            tooltip: 'Retry loading hostels',
                            onPressed: () =>
                                ref.invalidate(hostelsListProvider),
                          ),
                        ),
                        child: Text(
                          'Could not load hostels: ${ErrorHandler.getFriendlyErrorMessage(err)}',
                          style: const TextStyle(
                            color: AppTheme.terracotta,
                            fontSize: 14,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Full Name
                    TextFormField(
                      controller: _fullNameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: AppTheme.inkPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Full Name',
                        labelStyle: TextStyle(fontSize: 15),
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      validator: Validators.validateFullName,
                    ),
                    const SizedBox(height: 16),

                    // Roll Number
                    TextFormField(
                      controller: _rollNumberController,
                      textCapitalization: TextCapitalization.characters,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: AppTheme.inkPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Roll Number (e.g. 25BCM539)',
                        labelStyle: TextStyle(fontSize: 15),
                        prefixIcon: Icon(Icons.badge_outlined),
                        hintText: '25BCM539',
                      ),
                      validator: Validators.validateRollNumber,
                    ),
                    const SizedBox(height: 16),

                    // Course Dropdown
                    coursesAsync.when(
                      data: (courses) {
                        if (courses.isEmpty) {
                          return InputDecorator(
                            decoration: InputDecoration(
                              labelText: 'Course',
                              labelStyle: const TextStyle(fontSize: 15),
                              prefixIcon: const Icon(Icons.school_outlined),
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.refresh_rounded),
                                tooltip: 'Retry',
                                onPressed: () =>
                                    ref.invalidate(coursesListProvider),
                              ),
                            ),
                            child: const Text(
                              'No courses found in database',
                              style: TextStyle(fontSize: 14.5),
                            ),
                          );
                        }
                        return DropdownButtonFormField<Course>(
                          initialValue: _selectedCourse,
                          isExpanded: true,
                          style: const TextStyle(
                            fontSize: 15,
                            color: AppTheme.inkPrimary,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Course',
                            labelStyle: TextStyle(fontSize: 15),
                            prefixIcon: Icon(Icons.school_outlined),
                          ),
                          hint: const Text(
                            'Select Course',
                            style: TextStyle(fontSize: 15),
                          ),
                          items: courses.map((course) {
                            return DropdownMenuItem<Course>(
                              value: course,
                              child: Text(
                                '${course.code} - ${course.name}',
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            );
                          }).toList(),
                          onChanged: (course) {
                            setState(() {
                              _selectedCourse = course;
                            });
                          },
                          validator: (value) =>
                              value == null ? 'Please select a course' : null,
                        );
                      },
                      loading: () => const InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Course',
                          labelStyle: TextStyle(fontSize: 15),
                          prefixIcon: Icon(Icons.school_outlined),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 10),
                            Text(
                              'Loading courses...',
                              style: TextStyle(fontSize: 14.5),
                            ),
                          ],
                        ),
                      ),
                      error: (err, _) => InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Course',
                          labelStyle: const TextStyle(fontSize: 15),
                          prefixIcon: const Icon(Icons.school_outlined),
                          suffixIcon: IconButton(
                            icon: const Icon(
                              Icons.refresh_rounded,
                              color: AppTheme.terracotta,
                            ),
                            tooltip: 'Retry',
                            onPressed: () =>
                                ref.invalidate(coursesListProvider),
                          ),
                        ),
                        child: Text(
                          'Failed: ${ErrorHandler.getFriendlyErrorMessage(err)}',
                          style: const TextStyle(
                            color: AppTheme.terracotta,
                            fontSize: 14,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Year of Study Dropdown
                    studyYearsAsync.when(
                      data: (years) {
                        if (years.isEmpty) {
                          return InputDecorator(
                            decoration: InputDecoration(
                              labelText: 'Year of Study',
                              labelStyle: const TextStyle(fontSize: 15),
                              prefixIcon:
                                  const Icon(Icons.calendar_today_outlined),
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.refresh_rounded),
                                tooltip: 'Retry',
                                onPressed: () =>
                                    ref.invalidate(studyYearsListProvider),
                              ),
                            ),
                            child: const Text(
                              'No study years found in database',
                              style: TextStyle(fontSize: 14.5),
                            ),
                          );
                        }
                        return DropdownButtonFormField<StudyYear>(
                          initialValue: _selectedStudyYear,
                          isExpanded: true,
                          style: const TextStyle(
                            fontSize: 15,
                            color: AppTheme.inkPrimary,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Year of Study',
                            labelStyle: TextStyle(fontSize: 15),
                            prefixIcon: Icon(Icons.calendar_today_outlined),
                          ),
                          hint: const Text(
                            'Select Year',
                            style: TextStyle(fontSize: 15),
                          ),
                          items: years.map((year) {
                            return DropdownMenuItem<StudyYear>(
                              value: year,
                              child: Text(
                                year.label,
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            );
                          }).toList(),
                          onChanged: (year) {
                            setState(() {
                              _selectedStudyYear = year;
                            });
                          },
                          validator: (value) => value == null
                              ? 'Please select your study year'
                              : null,
                        );
                      },
                      loading: () => const InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Year of Study',
                          labelStyle: TextStyle(fontSize: 15),
                          prefixIcon: Icon(Icons.calendar_today_outlined),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 10),
                            Text(
                              'Loading study years...',
                              style: TextStyle(fontSize: 14.5),
                            ),
                          ],
                        ),
                      ),
                      error: (err, _) => InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Year of Study',
                          labelStyle: const TextStyle(fontSize: 15),
                          prefixIcon: const Icon(Icons.calendar_today_outlined),
                          suffixIcon: IconButton(
                            icon: const Icon(
                              Icons.refresh_rounded,
                              color: AppTheme.terracotta,
                            ),
                            tooltip: 'Retry',
                            onPressed: () =>
                                ref.invalidate(studyYearsListProvider),
                          ),
                        ),
                        child: Text(
                          'Failed: ${ErrorHandler.getFriendlyErrorMessage(err)}',
                          style: const TextStyle(
                            color: AppTheme.terracotta,
                            fontSize: 14,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Email Address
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
                        labelText: 'College Email Address',
                        labelStyle: TextStyle(fontSize: 15),
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: Validators.validateEmail,
                    ),
                    const SizedBox(height: 16),

                    // Password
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

                    // Confirm Password
                    TextFormField(
                      controller: _confirmPasswordController,
                      obscureText: _obscureConfirmPassword,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _handleRegister(),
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

                    // Create Account Button
                    ElevatedButton.icon(
                      onPressed: isLoading ? null : _handleRegister,
                      icon: isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.person_add_alt_1_rounded, size: 20),
                      label: Text(
                        isLoading ? 'Creating Account...' : 'Create Account',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Already have account
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Already have an account?',
                          style: TextStyle(
                            fontSize: 14.5,
                            color: AppTheme.inkSecondary,
                          ),
                        ),
                        TextButton(
                          onPressed: _goBack,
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
