import 'package:flutter/material.dart';

import '../../../../../app/smooth_scroll.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../minecraft_launcher_repository.dart';
import '../minecraft_launcher_scope.dart';
import 'microsoft_sign_in.dart';

class AccountsTab extends StatefulWidget {
  const AccountsTab({super.key});

  @override
  State<AccountsTab> createState() => _AccountsTabState();
}

class _AccountsTabState extends State<AccountsTab> {
  @override
  Widget build(BuildContext context) {
    final repository = MinecraftLauncherScope.of(context);
    final t = L.of(context);
    return SmoothScroll(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        children: [
          LumaFitRow(
            title: Text(
              t.minecraftLauncherTabAccounts,
              style: TextStyle(
                color: context.luma.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            trailing: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                LumaGhostButton(
                  label: t.minecraftLauncherAddOfflineAccount,
                  icon: Icons.person_add_alt_rounded,
                  onTap: () => _addOfflineAccount(context, repository),
                ),
                LumaPrimaryButton(
                  label: t.minecraftLauncherSignInMicrosoft,
                  icon: Icons.window_rounded,
                  onTap: () => signInToMicrosoft(context, repository),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          StreamData(
            stream: repository.watchAccounts(),
            builder: (context, accounts) {
              if (accounts.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.only(top: 60),
                  child: LumaEmptyState(
                    icon: Icons.person_outline_rounded,
                    title: t.minecraftLauncherNoAccounts,
                    subtitle: t.minecraftLauncherNoAccountsSubtitle,
                  ),
                );
              }
              return Column(
                children: [
                  for (final account in accounts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _AccountCard(
                        account: account,
                        repository: repository,
                        onSignIn: () => signInToMicrosoft(context, repository),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _addOfflineAccount(
    BuildContext context,
    MinecraftLauncherRepository repository,
  ) async {
    final t = L.of(context);
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.minecraftLauncherAddOfflineAccount),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: t.commonUsername),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(t.commonAdd),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    try {
      await repository.addOfflineAccount(name.trim());
    } on StateError catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.account,
    required this.repository,
    required this.onSignIn,
  });
  final McAccount account;
  final MinecraftLauncherRepository repository;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final needsSignIn = MinecraftLauncherRepository.requiresSignIn(account);
    return LumaCard(
      child: LumaFitRow(
        leading: LumaIconBadge(
          icon: account.type == 'microsoft'
              ? Icons.window_rounded
              : Icons.person_rounded,
          color: luma.accent,
        ),
        leadingGap: 14,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              account.username,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              needsSignIn
                  ? t.minecraftLauncherSignInAgain
                  : account.type == 'microsoft'
                  ? t.minecraftLauncherMicrosoftAccount
                  : t.minecraftLauncherOfflineAccount,
              style: TextStyle(color: luma.textMuted, fontSize: 12),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (needsSignIn)
              TextButton(
                onPressed: onSignIn,
                child: Text(t.minecraftLauncherSignInMicrosoft),
              )
            else if (account.isActive)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: luma.accentSubtle,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  t.minecraftLauncherActive,
                  style: TextStyle(
                    color: luma.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            else
              TextButton(
                onPressed: () => repository.setActiveAccount(account.id),
                child: Text(t.minecraftLauncherUseAccount),
              ),
            IconButton(
              icon: Icon(Icons.delete_outline_rounded, color: luma.textMuted),
              onPressed: () => repository.deleteAccount(account.id),
            ),
          ],
        ),
      ),
    );
  }
}
