import '../network/api_client.dart';

class ErrorHandler {
  static String getFriendlyErrorMessage(dynamic error) {
    if (error is ApiException) {
      return error.message;
    }

    final message = error.toString().toLowerCase();
    if (message.contains('socketexception') ||
        message.contains('connection refused') ||
        message.contains('failed host lookup') ||
        message.contains('clientexception') ||
        message.contains('xmlhttprequest')) {
      return 'Cannot reach FReduce server. Make sure the FastAPI backend is running and check API_BASE_URL.';
    }
    if (message.contains('timeoutexception')) {
      return 'Request timed out. Please check your connection and try again.';
    }

    if (error is Exception) {
      final str = error.toString();
      if (str.startsWith('Exception: ')) {
        return str.substring('Exception: '.length);
      }
    }

    return 'An unexpected error occurred: ${error.toString()}';
  }
}
