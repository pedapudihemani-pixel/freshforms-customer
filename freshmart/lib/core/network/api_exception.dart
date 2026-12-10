import 'package:dio/dio.dart';

/// Normalised error thrown by the API layer.
class ApiException implements Exception {
  final String message;
  final int? statusCode;

  /// Field-level validation errors returned by the backend, if any.
  final Map<String, List<String>> fieldErrors;

  const ApiException(
    this.message, {
    this.statusCode,
    this.fieldErrors = const {},
  });

  bool get isUnauthorized => statusCode == 401;
  bool get isNetworkError => statusCode == null;

  factory ApiException.fromDio(DioException e) {
    if (e.error is ApiException) return e.error as ApiException;

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const ApiException(
            'The server is taking too long to respond. Please try again.');
      case DioExceptionType.connectionError:
        return const ApiException(
            'Unable to connect to the server. Check your internet connection.');
      case DioExceptionType.cancel:
        return const ApiException('Request was cancelled.');
      default:
        break;
    }

    final res = e.response;
    final status = res?.statusCode;
    final data = res?.data;

    String? message;
    final fieldErrors = <String, List<String>>{};

    if (data is Map) {
      final raw = data['message'];
      if (raw is String && raw.trim().isNotEmpty) {
        message = raw;
      } else if (raw is List && raw.isNotEmpty) {
        // e.g. NestJS class-validator: "message": ["email must be an email"]
        message = raw.map((m) => m.toString()).join('\n');
      }

      final errors = data['errors'];
      if (errors is Map) {
        errors.forEach((k, v) {
          fieldErrors[k.toString()] =
              v is List ? v.map((x) => x.toString()).toList() : [v.toString()];
        });
      } else if (errors is List) {
        for (final err in errors) {
          if (err is Map) {
            final field = (err['field'] ?? err['property'] ?? '').toString();
            final msg = (err['message'] ?? err['msg'] ?? '').toString();
            if (msg.isNotEmpty) {
              fieldErrors.putIfAbsent(field, () => []).add(msg);
            }
          } else if (err != null && err.toString().trim().isNotEmpty) {
            // e.g. "errors": ["token should not be empty", ...]
            fieldErrors.putIfAbsent('', () => []).add(err.toString());
          }
        }
      }

      if ((message == null || message == 'Validation failed') &&
          fieldErrors.isNotEmpty) {
        message = fieldErrors.values.expand((v) => v).join('\n');
      }
    }

    message ??= _defaultMessageFor(status);
    return ApiException(message, statusCode: status, fieldErrors: fieldErrors);
  }

  static String _defaultMessageFor(int? status) {
    switch (status) {
      case 400:
        return 'Invalid request. Please check your details.';
      case 401:
        return 'Your session has expired. Please sign in again.';
      case 403:
        return 'You do not have permission to perform this action.';
      case 404:
        return 'Requested resource was not found.';
      case 409:
        return 'An account with these details already exists.';
      case 422:
        return 'Please check the details you entered.';
      case 429:
        return 'Too many attempts. Please wait a moment and try again.';
      default:
        if (status != null && status >= 500) {
          return 'Server error. Please try again later.';
        }
        return 'Something went wrong. Please try again.';
    }
  }

  @override
  String toString() => message;
}
