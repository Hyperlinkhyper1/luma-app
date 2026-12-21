import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import 'ai_benchmark.dart';

/// The line under an opened benchmark's title: what making it used in input,
/// output and cache tokens, or that nobody recorded it.
class BenchmarkTokenBar extends StatelessWidget implements PreferredSizeWidget {
  const BenchmarkTokenBar(this.use, {super.key});

  final AiBenchmarkTokenUse? use;

  @override
  Size get preferredSize => const Size.fromHeight(32);

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final use = this.use;
    final muted = TextStyle(color: luma.textMuted, fontSize: 12.5);
    Widget count(String label, int tokens) => Tooltip(
      message: t.aiTestTokenCount(tokens),
      child: Text.rich(
        TextSpan(
          text: '$label ',
          style: muted,
          children: [
            TextSpan(
              text: formatBenchmarkTokens(tokens),
              style: TextStyle(
                color: luma.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
    return SizedBox(
      height: preferredSize.height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: use == null
              ? Text(t.aiTestTokensNotRecorded, style: muted)
              : Row(
                  spacing: 18,
                  children: [
                    count(t.aiTestTokensInput, use.input),
                    count(t.aiTestTokensOutput, use.output),
                    count(t.aiTestTokensCache, use.cached),
                    if (use.estimated)
                      Text(t.aiTestTokensEstimated, style: muted),
                  ],
                ),
        ),
      ),
    );
  }
}
