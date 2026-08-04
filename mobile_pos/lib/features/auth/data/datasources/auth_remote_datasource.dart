import 'package:dio/dio.dart';
import '../../../../core/errors/failures.dart' as app_errors;
import '../../../../core/constants/api_constants.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/storage/storage_service.dart';
import '../models/user_model.dart';

/// Auth remote data source interface
abstract class AuthRemoteDataSource {
  Future<AuthResponseModel> login(String email, String password);
  Future<AuthResponseModel> register(
      String name, String email, String password, String? phone);
  Future<UserModel> getCurrentUser();
  Future<AuthTokensModel> refreshToken(String refreshToken);
  Future<void> logout();
  Future<UserModel> updateProfile({String? name, String? phone, String? password, String? currentPassword});
}

/// REST API implementation of auth remote data source
class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  AuthRemoteDataSourceImpl(this._client, this._secureStorage);

  final Dio _client;
  final SecureStorageService _secureStorage;

  @override
  Future<AuthResponseModel> login(String email, String password) async {
    try {
      print('Resolved baseUrl: ${_client.options.baseUrl}');
      print('Before POST ${ApiConstants.loginEndpoint}');

      final response = await _client.post(
        ApiConstants.loginEndpoint,
        data: {
          'email': email,
          'password': password,
        },
      );

      final data = response.data as Map<String, dynamic>?;
      if (data == null) {
        throw app_errors.ServerException('Login failed: No data returned');
      }

      return AuthResponseModel.fromJson(data);
    } on app_errors.ServerException {
      rethrow;
    } on app_errors.AuthException {
      rethrow;
    } catch (e) {
      throw _handleDioException(e);
    }
  }

  @override
  Future<AuthResponseModel> register(
    String name,
    String email,
    String password,
    String? phone,
  ) async {
    try {
      final response = await _client.post(
        ApiConstants.registerEndpoint,
        data: {
          'name': name,
          'email': email,
          'password': password,
          if (phone != null) 'phone': phone,
        },
      );

      final data = response.data as Map<String, dynamic>?;
      if (data == null) {
        throw app_errors.ServerException(
            'Registration failed: No data returned');
      }

      return AuthResponseModel.fromJson(data);
    } on app_errors.ServerException {
      rethrow;
    } on app_errors.ValidationException {
      rethrow;
    } on DioException catch (e) {
      throw _handleDioException(e);
    }
  }

  @override
  Future<UserModel> getCurrentUser() async {
    try {
      final response = await _client.get(ApiConstants.getCurrentUserEndpoint);

      final data = response.data as Map<String, dynamic>?;
      if (data == null) {
        throw app_errors.ServerException('Failed to get current user');
      }

      return UserModel.fromJson(data);
    } on app_errors.ServerException {
      rethrow;
    } on DioException catch (e) {
      throw _handleDioException(e);
    }
  }

  @override
  Future<AuthTokensModel> refreshToken(String refreshToken) async {
    throw app_errors.AuthException(
      'Refresh token endpoint is not available in the current backend.',
    );
  }

  @override
  Future<void> logout() async {
    await _secureStorage.delete(AppConstants.authTokenKey);
    await _secureStorage.delete(AppConstants.refreshTokenKey);
    await _secureStorage.delete(AppConstants.userRoleKey);
    await _secureStorage.delete(AppConstants.companyIdKey);
    await _secureStorage.delete(AppConstants.userDataKey);
  }

  @override
  Future<UserModel> updateProfile({String? name, String? phone, String? password, String? currentPassword}) async {
    try {
      final response = await _client.put(
        '/auth/profile',
        data: {
          if (name != null) 'name': name,
          if (phone != null) 'phone': phone,
          if (password != null && password.isNotEmpty) 'password': password,
          if (currentPassword != null && currentPassword.isNotEmpty) 'currentPassword': currentPassword,
        },
      );

      final data = response.data as Map<String, dynamic>?;
      if (data == null) {
        throw app_errors.ServerException('Failed to update profile');
      }

      return UserModel.fromJson(data);
    } on app_errors.ServerException {
      rethrow;
    } on DioException catch (e) {
      throw _handleDioException(e);
    }
  }

  /// Convert DioException or any web exception to appropriate failure
  Never _handleDioException(dynamic e) {
    if (e is app_errors.ServerException ||
        e is app_errors.AuthException ||
        e is app_errors.ValidationException ||
        e is app_errors.NetworkException) {
      throw e;
    }

    if (e is DioException) {
      final status = e.response?.statusCode;
      final data = e.response?.data;

      String parseMsg(dynamic raw, String fallback) {
        if (raw == null) return fallback;
        if (raw is String) return raw;
        if (raw is List) return raw.map((item) => item.toString()).join('\n');
        return raw.toString();
      }

      final rawMsg = data is Map ? data['message'] : null;

      if (status == 401) {
        throw app_errors.AuthException(
          parseMsg(rawMsg, 'Invalid email or password'),
        );
      }
      if (status == 400) {
        throw app_errors.ValidationException(
          parseMsg(rawMsg, 'Validation error'),
        );
      }
      if (status == 404) {
        throw app_errors.ServerException(
          parseMsg(rawMsg, 'Not found'),
        );
      }
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout) {
        throw app_errors.NetworkException(
          'Connection timeout. Please check your internet connection.',
        );
      }
      if (e.type == DioExceptionType.connectionError ||
          e.error?.toString().contains('SocketException') == true) {
        throw app_errors.NetworkException(
          'No internet connection. Please check your network.',
        );
      }
    }

    final errStr = e.toString();
    if (errStr.contains('401')) {
      throw app_errors.AuthException('Invalid email or password');
    }

    throw app_errors.ServerException(
      'Login failed. Please check your credentials.',
    );
  }
}
