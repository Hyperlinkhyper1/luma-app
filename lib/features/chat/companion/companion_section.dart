import 'package:flutter/material.dart';

import '../../../app/widgets.dart';
import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../account/assistant_panels.dart';
import '../agent/assistant_agent.dart';
import '../providers/ai_providers.dart';

/// Where a private conversation goes and where it doesn't, in full.
String companionPrivacyText(L t, String providerId) =>
    providerId == AiProviderId.local.name
    ? t.companionPrivacyBodyLocal
    : t.companionPrivacyBody(aiProviderById(providerId).displayName);

/// What luma wants to know, what it still means to ask, and what happens to
/// the conversations, in the agent's settings.
class CompanionSection extends StatelessWidget {
  const CompanionSection({super.key, required this.agent});

  final AssistantAgent agent;

  Future<void> _deleteAll(BuildContext context) async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final luma = context.luma;
        return AlertDialog(
          backgroundColor: luma.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: luma.border),
          ),
          title: Text(
            t.companionDeleteTitle,
            style: TextStyle(color: luma.textPrimary),
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              t.companionDeleteBody,
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 14,
                height: 1.5,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                t.commonCancel,
                style: TextStyle(color: luma.textSecondary),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                t.assistantDelete,
                style: TextStyle(color: luma.danger),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    await agent.deleteConversations();
    messenger?.showSnackBar(SnackBar(content: Text(t.companionDeleted)));
  }

  @override
  Widget build(BuildContext context) {
    final companion = agent.companion;
    if (companion == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([companion, agent.settings]),
      builder: (context, _) {
        final luma = context.luma;
        final t = L.of(context);
        final detail = TextStyle(
          color: luma.textSecondary,
          fontSize: 13,
          height: 1.4,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MergeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.companionEnable,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          companion.memoryOn
                              ? t.companionEnableDetail
                              : t.companionMemoryOff,
                          style: detail,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Switch(
                    value: companion.enabled && companion.memoryOn,
                    onChanged: companion.memoryOn ? companion.setEnabled : null,
                    activeThumbColor: luma.onAccent,
                    activeTrackColor: luma.accent,
                    inactiveThumbColor: luma.textSecondary,
                    inactiveTrackColor: luma.surfaceHover,
                  ),
                ],
              ),
            ),
            if (companion.checkIns.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                t.companionCheckIns,
                style: TextStyle(color: luma.textPrimary, fontSize: 14),
              ),
              for (final checkIn in companion.checkIns)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${MaterialLocalizations.of(context).formatShortMonthDay(checkIn.due)}'
                        ' · ${checkIn.question}',
                        style: detail,
                      ),
                    ),
                    IconButton(
                      tooltip: t.commonRemove,
                      onPressed: () => companion.removeCheckIn(checkIn.id),
                      color: luma.textMuted,
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.lock_outline_rounded, size: 16, color: luma.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t.companionPrivacyHeading,
                    style: TextStyle(color: luma.textPrimary, fontSize: 14),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              companionPrivacyText(t, agent.settings.aiProviderId),
              style: detail,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                LumaGhostButton(
                  label: t.companionOpenMemory,
                  icon: Icons.psychology_outlined,
                  onTap: () =>
                      showAssistantPanel(context, AssistantPanel.memory),
                ),
                LumaGhostButton(
                  label: t.companionDeleteAll,
                  icon: Icons.delete_outline_rounded,
                  onTap: () => _deleteAll(context),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
