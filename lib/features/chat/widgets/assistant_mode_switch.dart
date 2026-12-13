import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';

/// The top-level workspaces inside the Assistant tab.
enum AssistantMode { chat, assistant, code }

/// The Chat / Assistant / Code pill at the top of the Assistant tab.
class AssistantModeSwitch extends StatelessWidget {
  const AssistantModeSwitch({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final AssistantMode mode;
  final ValueChanged<AssistantMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final touch = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };

    Widget segment(String label, AssistantMode value) {
      final selected = mode == value;
      return Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? luma.surfaceHover : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onChanged(value),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 10,
                vertical: touch ? 9 : 5,
              ),
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: selected ? luma.textPrimary : luma.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: luma.background,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: luma.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            segment(t.assistantSwitchChat, AssistantMode.chat),
            segment(t.assistantSwitchAssistant, AssistantMode.assistant),
            segment(t.assistantSwitchCode, AssistantMode.code),
          ],
        ),
      ),
    );
  }
}
