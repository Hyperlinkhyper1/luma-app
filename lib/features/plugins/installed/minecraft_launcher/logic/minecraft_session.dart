import '../data/minecraft_launcher_database.dart';
import '../minecraft_launcher_repository.dart';
import 'microsoft_auth_client.dart';

/// Keeps a Microsoft account's game session alive. The token Minecraft's
/// services hand out lasts a day; after that the game still starts but every
/// server turns the player away until a new one is fetched with the saved
/// Microsoft refresh token.
class MinecraftSession {
  const MinecraftSession._();

  /// Renewed this long before it runs out, so a session started now does
  /// not expire during the download step.
  static const margin = Duration(minutes: 30);

  static bool needsRenewal(McAccount account, {DateTime? now}) {
    if (account.type != 'microsoft') return false;
    if (MinecraftLauncherRepository.requiresSignIn(account)) return false;
    final expires = account.accessTokenExpiresAt;
    return expires == null ||
        expires.isBefore((now ?? DateTime.now()).add(margin));
  }

  /// Whether [failure] to renew means the saved sign-in is dead: Microsoft
  /// answered and refused it, and the game token has run out as well. Without
  /// internet there is no answer, and signing in again would not help.
  static bool hasEnded(McAccount account, Object failure, {DateTime? now}) =>
      failure is MicrosoftAuthException &&
      !failure.appNotApproved &&
      !(account.accessTokenExpiresAt?.isAfter(now ?? DateTime.now()) ?? false);

  /// [account] with a token that is still good, fetching and saving a new
  /// one first when it is about to run out. Throws when the renewal fails;
  /// the old account is still usable offline then.
  static Future<McAccount> ensureFresh(
    MinecraftLauncherRepository repository,
    McAccount account, {
    MicrosoftAuthClient? client,
  }) async {
    final refreshToken = account.refreshToken;
    if (!needsRenewal(account) || refreshToken == null) return account;
    final auth = client ?? MicrosoftAuthClient();
    // A build without a client ID cannot renew, but the token it has works
    // until it really runs out.
    if (!auth.isConfigured &&
        (account.accessTokenExpiresAt?.isAfter(DateTime.now()) ?? false)) {
      return account;
    }
    final result = await auth.signInWithRefreshToken(refreshToken);
    await repository.addOrUpdateMicrosoftAccount(
      username: result.username,
      uuid: result.uuid,
      accessToken: result.mcAccessToken,
      refreshToken: result.msaRefreshToken,
      accessTokenExpiresAt: result.mcAccessTokenExpiresAt,
      avatarUrl: account.avatarUrl,
    );
    final accounts = await repository.watchAccounts().first;
    return accounts.where((a) => a.uuid == result.uuid).firstOrNull ?? account;
  }
}
