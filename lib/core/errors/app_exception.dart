class AppException implements Exception {
  const AppException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

class ValidationException extends AppException {
  const ValidationException(super.message);
}

class DuplicateOperationException extends AppException {
  const DuplicateOperationException(super.message);
}

class BackupException extends AppException {
  const BackupException(super.message, [super.cause]);
}
