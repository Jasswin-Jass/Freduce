class Validators {
  /// Supports any 2-4 uppercase letter course code (dynamic courses in PostgreSQL!)
  static final RegExp _rollNumberRegex =
      RegExp(r'^[0-9]{2}[A-Z]{2,5}[0-9]{3}$');

  static final RegExp _emailRegex =
      RegExp(r'^[a-zA-Z0-9_.+-]+@[a-zA-Z0-9-]+\.[a-zA-Z0-9-.]+$');

  static String? validateFullName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your full name';
    }
    if (value.trim().length < 2) {
      return 'Name must be at least 2 characters';
    }
    return null;
  }

  static String? validateRollNumber(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your roll number';
    }
    final clean = value.trim().toUpperCase();
    if (!_rollNumberRegex.hasMatch(clean)) {
      return 'Format must be: 2 digits + Course code + 3 digits (e.g. 25BCM539, 25CSE101)';
    }
    return null;
  }

  static String? validateCourseMatch({
    required String? rollNumber,
    required String? selectedCourseCode,
  }) {
    if (rollNumber == null || rollNumber.trim().isEmpty) {
      return null;
    }
    if (selectedCourseCode == null || selectedCourseCode.trim().isEmpty) {
      return 'Please select your course';
    }

    final cleanRoll = rollNumber.trim().toUpperCase();
    if (!_rollNumberRegex.hasMatch(cleanRoll)) {
      return null;
    }

    final code = selectedCourseCode.trim().toUpperCase();
    final exactMatch = RegExp(r'^[0-9]{2}' + RegExp.escape(code) + r'[0-9]{3}$');
    if (!exactMatch.hasMatch(cleanRoll)) {
      final embedded =
          RegExp(r'^[0-9]{2}([A-Z]{2,5})[0-9]{3}$').firstMatch(cleanRoll)?.group(1);
      return 'Roll number course ($embedded) does not match selected course ($code)';
    }

    return null;
  }

  static String? validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your email address';
    }
    if (!_emailRegex.hasMatch(value.trim())) {
      return 'Please enter a valid email address';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter a password';
    }
    if (value.length < 6) {
      return 'Password must be at least 6 characters';
    }
    return null;
  }

  static String? validateConfirmPassword(String? value, String? password) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password';
    }
    if (value != password) {
      return 'Passwords do not match';
    }
    return null;
  }

  static String? validateWastePortions({
    required num? prepared,
    required num? served,
    required num? wasted,
    int? attendance,
  }) {
    if (prepared == null || prepared < 0) {
      return 'Prepared portions must be 0 or greater';
    }
    if (served == null || served < 0) {
      return 'Served portions must be 0 or greater';
    }
    if (wasted == null || wasted < 0) {
      return 'Wasted portions must be 0 or greater';
    }
    if (attendance != null && attendance < 0) {
      return 'Actual attendance must be 0 or greater';
    }
    if (served + wasted > prepared) {
      return 'Served + wasted portions cannot exceed prepared portions';
    }
    return null;
  }
}
