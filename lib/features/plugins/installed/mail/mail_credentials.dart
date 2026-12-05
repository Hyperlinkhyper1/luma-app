import '../../../../security/secure_secret_store.dart';

/// Where a remembered mail password lives: this device's OS secure storage
/// (DPAPI on Windows, the Keystore on Android, libsecret on Linux) and
/// nowhere else. It is never written to the mail database, never put in a
/// sync snapshot and never sent to a luma server, so a second device has to
/// sign in to the mail provider on its own.
abstract class MailCredentialStore {
  Future<String?> read(String accountId);
  Future<void> write(String accountId, String password);
  Future<void> delete(String accountId);
}

class SecureMailCredentialStore implements MailCredentialStore {
  const SecureMailCredentialStore();

  static String _name(String accountId) => 'mail.password.$accountId';

  @override
  Future<String?> read(String accountId) =>
      SecureSecretStore.instance.read(_name(accountId));

  @override
  Future<void> write(String accountId, String password) =>
      SecureSecretStore.instance.write(_name(accountId), password);

  @override
  Future<void> delete(String accountId) =>
      SecureSecretStore.instance.delete(_name(accountId));
}
