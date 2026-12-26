import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/error_handler.dart';
import '../../core/utils/validators.dart';
import '../../models/admin_student.dart';
import '../../models/course.dart';
import '../../models/study_year.dart';
import '../../providers/api_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/student_admin_provider.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';

class ManageStudentsScreen extends ConsumerStatefulWidget {
  const ManageStudentsScreen({super.key});

  @override
  ConsumerState<ManageStudentsScreen> createState() =>
      _ManageStudentsScreenState();
}

class _ManageStudentsScreenState extends ConsumerState<ManageStudentsScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isUploading = false;
  bool _isDownloadingTemplate = false;
  String? _actionError;
  BulkImportResult? _lastImportResult;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refreshStudents() {
    ref.invalidate(hostelStudentsProvider(_searchQuery));
    if (_searchQuery.isNotEmpty) {
      ref.invalidate(hostelStudentsProvider(''));
    }
  }

  Future<void> _downloadTemplate() async {
    if (_isDownloadingTemplate) return;
    setState(() {
      _isDownloadingTemplate = true;
      _actionError = null;
    });
    try {
      final bytes =
          await ref.read(studentAdminServiceProvider).downloadTemplateBytes();
      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'Save FReduce Student Excel Template',
        fileName: 'freduce_students_template.xlsx',
        type: FileType.custom,
        allowedExtensions: const ['xlsx'],
        bytes: bytes,
      );
      if (!mounted) return;
      if (savedPath != null && savedPath.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sample Excel template saved successfully.'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _actionError = ErrorHandler.getFriendlyErrorMessage(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isDownloadingTemplate = false;
        });
      }
    }
  }

  Future<void> _pickAndUploadExcel() async {
    if (_isUploading) return;
    setState(() {
      _actionError = null;
    });

    try {
      final picked = await FilePicker.pickFiles(
        dialogTitle: 'Select Student Accounts Excel File (.xlsx)',
        type: FileType.custom,
        allowedExtensions: const ['xlsx'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;

      final file = picked.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        if (!mounted) return;
        setState(() {
          _actionError =
              'Could not read the selected file. Please choose a valid .xlsx Excel file.';
        });
        return;
      }

      if (!mounted) return;
      setState(() {
        _isUploading = true;
        _lastImportResult = null;
      });

      final result =
          await ref.read(studentAdminServiceProvider).importStudentsExcel(
                bytes: bytes,
                filename: file.name,
              );

      if (!mounted) return;
      setState(() {
        _lastImportResult = result;
      });
      _refreshStudents();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.failedCount == 0
                ? 'Created ${result.createdCount} student account(s).'
                : 'Created ${result.createdCount} account(s); ${result.failedCount} row(s) need attention.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _actionError = ErrorHandler.getFriendlyErrorMessage(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  Future<void> _openAddStudentSheet() async {
    final created = await showModalBottomSheet<AdminStudent>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _AddStudentSheet(),
    );

    if (created != null && mounted) {
      _refreshStudents();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Created login for ${created.fullName} (${created.rollNumber ?? created.email}).',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final studentsAsync = ref.watch(hostelStudentsProvider(_searchQuery));
    final profile = ref.watch(currentProfileProvider).asData?.value;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Students'),
        actions: [
          IconButton(
            tooltip: 'Add Student',
            icon: const Icon(Icons.person_add_alt_1_rounded),
            onPressed: _openAddStudentSheet,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddStudentSheet,
        backgroundColor: AppTheme.forestGreen,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text(
          'Add Student',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async => _refreshStudents(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            // Policy banner
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.softSage,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppTheme.sageGreen.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.verified_user_outlined,
                    color: AppTheme.forestGreen,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      profile?.hostelName != null
                          ? 'Student self-signup is disabled. Accounts you create or import here belong strictly to ${profile!.hostelName}.'
                          : 'Student self-signup is disabled. Only accounts created or imported here can log in to your hostel.',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppTheme.inkPrimary,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Bulk Excel Upload Card
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.amberSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.table_view_rounded,
                            color: Color(0xFF9A6F1E),
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bulk Upload from Excel (.xlsx)',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.inkPrimary,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Create many hostel student logins at once',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: AppTheme.inkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.warmCream,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE4E0D5)),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Required columns in Row 1:',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.inkPrimary,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'full_name, email, password, roll_number, course_code, study_year',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.forestGreen,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Optional: barcode_value (defaults to roll_number). Max 5 MB / 2,000 rows.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.inkSecondary,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isDownloadingTemplate || _isUploading
                                ? null
                                : _downloadTemplate,
                            icon: _isDownloadingTemplate
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.download_rounded, size: 19),
                            label: const Text(
                              'Sample Excel',
                              style: TextStyle(fontSize: 14),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _isUploading ? null : _pickAndUploadExcel,
                            icon: _isUploading
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.upload_file_rounded, size: 19),
                            label: Text(
                              _isUploading ? 'Uploading...' : 'Upload .xlsx',
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            if (_actionError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.terracottaSoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.terracotta),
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
                        _actionError!,
                        style: const TextStyle(
                          color: Color(0xFF7D341B),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_lastImportResult != null) ...[
              const SizedBox(height: 12),
              _buildImportSummaryCard(_lastImportResult!),
            ],

            const SizedBox(height: 22),

            // Student list header + search
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Hostel Student Accounts',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                ),
                studentsAsync.when(
                  data: (list) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.softSage,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${list.length} shown',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.forestGreen,
                      ),
                    ),
                  ),
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search by name, roll number, or email',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value.trim();
                });
              },
            ),
            const SizedBox(height: 12),

            studentsAsync.when(
              data: (students) {
                if (students.isEmpty) {
                  return Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Icon(
                            Icons.person_search_outlined,
                            size: 42,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _searchQuery.isNotEmpty
                                ? 'No students matched "$_searchQuery".'
                                : 'No student accounts yet. Add one or upload an Excel file above.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14.5,
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return Column(
                  children: students.map(_buildStudentCard).toList(),
                );
              },
              loading: () =>
                  const LoadingView(message: 'Loading hostel students...'),
              error: (e, _) => ErrorView(
                message: ErrorHandler.getFriendlyErrorMessage(e),
                onRetry: _refreshStudents,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImportSummaryCard(BulkImportResult res) {
    final allGood = res.failedCount == 0;
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: allGood
              ? AppTheme.sageGreen.withValues(alpha: 0.6)
              : AppTheme.amberGold.withValues(alpha: 0.7),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  allGood
                      ? Icons.check_circle_rounded
                      : Icons.info_outline_rounded,
                  color: allGood
                      ? AppTheme.forestGreen
                      : const Color(0xFF9A6F1E),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Excel Import Summary',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => setState(() => _lastImportResult = null),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _statPill('Rows Read', '${res.totalRows}', AppTheme.inkPrimary,
                    AppTheme.warmCream),
                const SizedBox(width: 8),
                _statPill('Created', '${res.createdCount}',
                    AppTheme.forestGreen, AppTheme.softSage),
                const SizedBox(width: 8),
                _statPill(
                    'Failed',
                    '${res.failedCount}',
                    res.failedCount > 0
                        ? AppTheme.terracotta
                        : AppTheme.inkSecondary,
                    res.failedCount > 0
                        ? AppTheme.terracottaSoft
                        : AppTheme.warmCream),
              ],
            ),
            if (res.errors.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Rows that could not be imported:',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.terracotta,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                constraints: const BoxConstraints(maxHeight: 200),
                decoration: BoxDecoration(
                  color: AppTheme.terracottaSoft.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.terracotta.withValues(alpha: 0.35),
                  ),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(10),
                  itemCount: res.errors.length,
                  separatorBuilder: (_, _) => const Divider(height: 12),
                  itemBuilder: (_, idx) {
                    final err = res.errors[idx];
                    final identifier = [
                      if (err.rollNumber != null) err.rollNumber!,
                      if (err.email != null) err.email!,
                    ].join(' • ');
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          identifier.isNotEmpty
                              ? 'Row ${err.rowNumber} ($identifier)'
                              : 'Row ${err.rowNumber}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF7D341B),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          err.message,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.inkPrimary,
                            height: 1.35,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statPill(String label, String value, Color fg, Color bg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w900,
                color: fg,
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStudentCard(AdminStudent s) {
    final badgeParts = <String>[
      if (s.courseCode != null && s.courseCode!.isNotEmpty) s.courseCode!,
      if (s.studyYearLabel != null && s.studyYearLabel!.isNotEmpty)
        s.studyYearLabel!,
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: AppTheme.softSage,
          child: const Icon(
            Icons.school_outlined,
            color: AppTheme.forestGreen,
          ),
        ),
        title: Text(
          s.fullName,
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            color: AppTheme.inkPrimary,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${s.rollNumber ?? "No Roll"}${s.barcodeValue != null && s.barcodeValue != s.rollNumber ? " • Barcode: ${s.barcodeValue}" : ""}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.forestGreen,
                ),
              ),
              if (s.email != null)
                Text(
                  s.email!,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.inkSecondary,
                  ),
                ),
            ],
          ),
        ),
        trailing: badgeParts.isNotEmpty
            ? Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: AppTheme.warmCream,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFE4E0D5)),
                ),
                child: Text(
                  badgeParts.join('\n'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.inkPrimary,
                    height: 1.2,
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

class _AddStudentSheet extends ConsumerStatefulWidget {
  const _AddStudentSheet();

  @override
  ConsumerState<_AddStudentSheet> createState() => _AddStudentSheetState();
}

class _AddStudentSheetState extends ConsumerState<_AddStudentSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _rollCtrl = TextEditingController();
  final _barcodeCtrl = TextEditingController();

  Course? _selectedCourse;
  StudyYear? _selectedYear;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _rollCtrl.dispose();
    _barcodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCourse == null || _selectedYear == null) {
      setState(() {
        _error = 'Please select both a course and a study year.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final student = await ref.read(studentAdminServiceProvider).createStudent(
            fullName: _nameCtrl.text,
            email: _emailCtrl.text,
            password: _passwordCtrl.text,
            rollNumber: _rollCtrl.text,
            courseId: _selectedCourse!.id,
            studyYearId: _selectedYear!.id,
            barcodeValue: _barcodeCtrl.text,
          );
      if (mounted) {
        Navigator.pop(context, student);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = ErrorHandler.getFriendlyErrorMessage(e);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final coursesAsync = ref.watch(coursesListProvider);
    final yearsAsync = ref.watch(studyYearsListProvider);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Add Student Account',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.inkPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Text(
                'This student will be assigned to your hostel block automatically.',
                style: TextStyle(fontSize: 13.5, color: AppTheme.inkSecondary),
              ),
              const SizedBox(height: 14),
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.terracottaSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: Color(0xFF7D341B),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (v) {
                  if (v == null || v.trim().length < 2) {
                    return 'Enter the student full name.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'College Email Address',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: Validators.validateEmail,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _passwordCtrl,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: 'Initial Password (min 6 chars)',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () {
                      setState(() => _obscurePassword = !_obscurePassword);
                    },
                  ),
                ),
                validator: Validators.validatePassword,
              ),
              const SizedBox(height: 12),
              coursesAsync.when(
                data: (courses) {
                  _selectedCourse ??= courses.isNotEmpty ? courses.first : null;
                  return DropdownButtonFormField<Course>(
                    initialValue: _selectedCourse,
                    decoration: const InputDecoration(
                      labelText: 'Course / Department',
                      prefixIcon: Icon(Icons.school_outlined),
                    ),
                    items: courses
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text('${c.code} - ${c.name}'),
                          ),
                        )
                        .toList(),
                    onChanged: (val) => setState(() => _selectedCourse = val),
                  );
                },
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text('Failed to load courses: $e'),
              ),
              const SizedBox(height: 12),
              yearsAsync.when(
                data: (years) {
                  _selectedYear ??= years.isNotEmpty ? years.first : null;
                  return DropdownButtonFormField<StudyYear>(
                    initialValue: _selectedYear,
                    decoration: const InputDecoration(
                      labelText: 'Study Year',
                      prefixIcon: Icon(Icons.calendar_today_outlined),
                    ),
                    items: years
                        .map(
                          (y) => DropdownMenuItem(
                            value: y,
                            child: Text(y.label),
                          ),
                        )
                        .toList(),
                    onChanged: (val) => setState(() => _selectedYear = val),
                  );
                },
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text('Failed to load study years: $e'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _rollCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Roll Number',
                  hintText: _selectedCourse != null
                      ? '25${_selectedCourse!.code.toUpperCase()}539'
                      : '25CSE539',
                  prefixIcon: const Icon(Icons.badge_outlined),
                ),
                validator: (v) {
                  final raw = (v ?? '').trim().toUpperCase();
                  final code = _selectedCourse?.code.toUpperCase();
                  if (raw.isEmpty) return 'Enter a roll number.';
                  if (code != null &&
                      !RegExp('^\\d{2}${RegExp.escape(code)}\\d{3}\$')
                          .hasMatch(raw)) {
                    return 'Format: 2 digits + $code + 3 digits (e.g. 25${code}539).';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _barcodeCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'ID Barcode (Optional)',
                  hintText: 'Leave blank to use roll number',
                  prefixIcon: Icon(Icons.barcode_reader),
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: _submitting ? null : _submit,
                icon: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(
                  _submitting ? 'Creating Account...' : 'Create Student Login',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
