import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../../l10n/app_localizations.dart';
import '../../settings/settings_controller.dart';
import '../../theme/luma_theme.dart';
import 'password_crypto.dart';

/// Runs instead of the app when the password key file exists but can't be
/// used. Starting anyway would mean a throwaway key, so saved passwords
/// would look empty and anything saved would be lost at the next restart.
class PasswordKeyErrorApp extends StatelessWidget {
  const PasswordKeyErrorApp({
    super.key,
    required this.settings,
    required this.error,
  });

  final SettingsController settings;
  final PasswordKeyException error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'luma',
      debugShowCheckedModeBanner: false,
      theme: LumaTheme.from(Brightness.light, settings.accentSeed),
      darkTheme: LumaTheme.from(Brightness.dark, settings.accentSeed),
      themeMode: settings.themeMode,
      locale: localeForLanguage(settings.appLanguage),
      supportedLocales: L.supportedLocales,
      localizationsDelegates: const [
        L.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: PasswordKeyErrorPage(path: error.path),
    );
  }
}

class PasswordKeyErrorPage extends StatelessWidget {
  const PasswordKeyErrorPage({super.key, required this.path, this.onClose});

  final String path;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.key_off_rounded,
                    size: 40, color: theme.colorScheme.error),
                const SizedBox(height: 16),
                Text(l.passwordKeyErrorTitle,
                    style: theme.textTheme.headlineSmall),
                const SizedBox(height: 12),
                SelectableText(l.passwordKeyErrorBody(path),
                    style: theme.textTheme.bodyMedium),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: onClose ?? () => exit(1),
                  child: Text(l.passwordKeyErrorClose),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
