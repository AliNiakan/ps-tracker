class Validators {
  const Validators._();

  static String? requiredField(String? value, {String label = 'This field'}) {
    if (value == null || value.trim().isEmpty) {
      return '$label is required';
    }
    return null;
  }

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Email is required';
    }
    final regex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!regex.hasMatch(value.trim())) {
      return 'Enter a valid email address';
    }
    return null;
  }

  static String? password(String? value) {
    if (value == null || value.length < 8) {
      return 'Password must be at least 8 characters';
    }
    return null;
  }

  static String? username(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Username is required';
    }
    final cleaned = value.trim();
    if (cleaned.length < 3 || cleaned.length > 32) {
      return 'Username must be 3–32 characters';
    }
    if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(cleaned)) {
      return 'Only letters, numbers, and underscores allowed';
    }
    return null;
  }

  static String? optionalUrl(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final uri = Uri.tryParse(value.trim());
    if (uri == null || !uri.hasScheme || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return 'Enter a valid http(s) URL';
    }
    return null;
  }

  static bool isValidRating(double? rating) {
    if (rating == null) return true;
    if (rating < 1.0 || rating > 10.0) return false;
    return (rating * 2) % 1 == 0;
  }
}
