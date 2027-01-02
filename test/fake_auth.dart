import 'package:apiary/services/auth.dart';

/// Вхід без Google (для тестів).
class FakeAuth implements AuthService {
  Object? fail;
  AppUser? _user;
  @override
  final bool configured;
  FakeAuth({bool signedIn = false, this.fail, this.configured = true}) {
    if (signedIn) _user = _pasichnyk;
  }
  static const _pasichnyk = AppUser(id: '1', email: 'pasichnyk@example.com', name: 'Пасічник');

  @override
  AppUser? get user => _user;

  @override
  Future<AppUser> signIn() async {
    final f = fail;
    if (f != null) throw f;
    return _user = _pasichnyk;
  }

  bool _guest = false;
  @override
  bool get guest => _user == null && _guest;

  @override
  Future<void> continueAsGuest() async => _guest = true;

  @override
  Future<AppUser> signInExternal(AppUser user) async => _user = user;

  @override
  Future<String?> idToken() async => null;

  @override
  Future<void> signOut() async {
    _user = null;
    _guest = false;
  }
}
