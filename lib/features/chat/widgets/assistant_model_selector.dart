import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../settings/settings_controller.dart';
import '../../../sync/sync_scope.dart';
import '../../../sync/sync_service.dart';
import '../../../theme/luma_theme.dart';
import '../account/assistant_panels.dart';
import '../ai_key_store.dart';
import '../assistant_auto_router.dart';
import '../local_model_store.dart';
import '../providers/ai_modes.dart';
import '../providers/ai_providers.dart';
import '../providers/ai_usage.dart';
import 'compact_menu.dart';
import 'compose_mode_menu.dart';
import 'shooting_star_arrival.dart';

/// One entry in the model menu: a user-facing name mapped to the provider
/// (and, for Luma AI, the intelligence mode) it actually selects.
class _ModelChoice {
  const _ModelChoice(
    this.label,
    this.providerId, {
    this.mode,
    this.modelId,
    this.auto = false,
    this.promo,
  });

  final String label;
  final String providerId;

  final AiMode? mode;
  final String? modelId;

  /// Luma Auto: picks a Luma AI mode, picture model or file per message.
  final bool auto;

  /// A limited-time model the server is running right now.
  final AiPromoModel? promo;

  String get usageKey =>
      auto ? kAutoModelUsageKey : modelUsageKeyFor(providerId, mode: mode);

  bool isActive(SettingsController settings) =>
      settings.aiProviderId == providerId &&
      (auto
          ? settings.aiMode == kAutoAiMode
          : promo != null
          ? settings.aiMode == promo!.mode
          : mode == null || settings.aiMode == mode!.name) &&
      (modelId == null ||
          modelId ==
              (settings.aiModelFor(providerId) ??
                  aiProviderById(providerId).defaultModel));
}

List<_ModelChoice> _lumaModelsFor(
  SettingsController settings,
  Map<String, String> modeVersions, [
  List<AiPromoModel> promos = const [],
]) => [
  _ModelChoice('Luma Auto', AiProviderId.google.name, auto: true),
  for (final mode in AiMode.values.where(
    (mode) => mode.availableForPlan(settings.selectedPlanId),
  ))
    _ModelChoice(
      'Luma ${mode.displayNameFor(modeVersions[mode.name])}',
      AiProviderId.google.name,
      mode: mode,
    ),
  for (final promo in promos)
    _ModelChoice(promo.name, AiProviderId.google.name, promo: promo),
  if (LocalModelStore.supported)
    _ModelChoice('Luma Assistant', AiProviderId.local.name),
];

const _apiKeyAction = _ModelChoice('', '');

/// Selects a Luma model or a saved model from a connected API provider.
class AssistantModelSelector extends StatefulWidget {
  const AssistantModelSelector({
    super.key,
    required this.settings,
    required this.keyStore,
    this.picture = false,
  });

  final SettingsController settings;
  final AiKeyStore keyStore;

  /// Picture mode draws with one of the two admin-picked image models
  /// whatever chat model is selected, so the pill names that instead and
  /// opens a Standard / Pro choice.
  final bool picture;

  @override
  State<AssistantModelSelector> createState() => _AssistantModelSelectorState();
}

class _AssistantModelSelectorState extends State<AssistantModelSelector> {
  SyncService? _sync;
  Map<String, String> _modeVersions = const {};
  AiServerStatus? _status;
  bool _pickerOpen = false;

  SettingsController get settings => widget.settings;

  /// Shooting Stars already greeted by a pill this run, so a second pill on
  /// screen, or one built before the setting saved, doesn't replay it.
  static final _greeted = <String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sync = SyncScope.of(context);
    if (!identical(sync, _sync)) {
      _sync = sync;
      _refreshVersions();
    } else if (TickerMode.valuesOf(context).enabled) {
      _greetNewPromos();
    }
  }

  /// A Shooting Star this device hasn't seen yet lands on the pill. Only
  /// while the pill is actually on screen: the Assistant tab stays built
  /// with tickers off when another page is open, and coming back to it
  /// turns them on again, which lands here through didChangeDependencies.
  void _greetNewPromos() {
    final status = _status;
    if (widget.picture || status == null || !mounted) return;
    if (!TickerMode.valuesOf(context).enabled) return;
    final seen = settings.seenPromoModels;
    final fresh = [
      for (final promo in status.promoModels)
        if (promo.tokensRemaining > 0 &&
            !seen.contains(promo.id) &&
            !_greeted.contains(promo.id))
          promo,
    ];
    if (fresh.isEmpty) return;
    _greeted.addAll(fresh.map((promo) => promo.id));
    settings.markPromoModelsSeen(fresh.map((promo) => promo.id));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showShootingStarArrival(
        context,
        name: fresh.map((promo) => promo.name).join(', '),
      );
    });
  }

  Future<void> _refreshVersions() async {
    final sync = _sync;
    final status = sync != null && sync.serverReady
        ? await sync.aiStatus()
        : null;
    if (!mounted || !identical(sync, _sync)) return;
    setState(() {
      _status = status;
      _modeVersions = status?.modeVersions ?? const {};
    });
    // A limited model that has ended, or that this plan no longer gets,
    // drops back to the everyday model instead of failing every message.
    if (status != null &&
        isPromoAiMode(settings.aiMode) &&
        status.promoFor(settings.aiMode) == null) {
      settings.setAiMode(AiMode.normal.name);
    }
    _greetNewPromos();
  }

  List<AiPromoModel> get _promos => _status?.promoModels ?? const [];

  /// Where a menu opened from the pill anchors: the pill's own rect,
  /// relative to the overlay.
  RelativeRect _menuPosition() {
    final button = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    return RelativeRect.fromRect(
      Rect.fromPoints(
        button.localToGlobal(Offset.zero, ancestor: overlay),
        button.localToGlobal(
          button.size.bottomRight(Offset.zero),
          ancestor: overlay,
        ),
      ),
      Offset.zero & overlay.size,
    );
  }

  /// The picture pill's menu: the operator's cheaper standard model and
  /// the pricier pro one, each with what a picture costs on this plan.
  Future<void> _openPictureMenu() async {
    await _refreshVersions();
    if (!mounted) return;
    final luma = context.luma;
    final status = _status;

    PopupMenuEntry<String> item(
      String tier,
      String label,
      double? percent,
      bool available,
    ) {
      final selected = settings.pictureTier == tier;
      final enabled = available && percent != null;
      return CompactMenuItem<String>(
        value: tier,
        enabled: enabled,
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: !enabled
                      ? luma.textMuted
                      : selected
                      ? luma.accent
                      : luma.textPrimary,
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            Text(
              enabled
                  ? '${formatPicturePercent(percent)}% weekly usage'
                  : 'Unavailable',
              style: TextStyle(color: luma.textMuted, fontSize: 10),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 15,
              child: selected
                  ? Icon(Icons.check_rounded, size: 15, color: luma.accent)
                  : null,
            ),
          ],
        ),
      );
    }

    final picked = await showMenu<String>(
      context: context,
      position: _menuPosition(),
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 270),
      menuPadding: kCompactMenuPadding,
      color: luma.surface,
      shape: compactMenuShape(luma),
      items: [
        item(
          'standard',
          _pictureLabel('standard'),
          status?.pictureWeeklyPct,
          status?.pictureConfigured ?? false,
        ),
        item(
          'pro',
          _pictureLabel('pro'),
          status?.pictureProWeeklyPct,
          status?.pictureProConfigured ?? false,
        ),
      ],
    );
    if (mounted && picked != null) settings.setPictureTier(picked);
  }

  static String _pictureLabel(String tier) =>
      tier == 'pro' ? 'Luma Picture Pro' : 'Luma Picture';

  String get _activeLabel {
    final providerId = settings.aiProviderId;
    if (isApiKeyProvider(providerId)) {
      final provider = aiProviderById(providerId);
      return settings.aiModelFor(providerId) ??
          provider.defaultModel ??
          provider.displayName;
    }
    final lumaModels = _lumaModelsFor(settings, _modeVersions, _promos);
    return lumaModels
        .firstWhere(
          (choice) => choice.isActive(settings),
          orElse: () => lumaModels.firstWhere((choice) => !choice.auto),
        )
        .label;
  }

  Future<List<AiProviderInfo>> _connectedProviders() async {
    final providers = await Future.wait(
      kApiKeyProviders.map((provider) async {
        try {
          final key = await widget.keyStore.readKey(provider.id.name);
          return key == null || key.isEmpty ? null : provider;
        } catch (_) {
          return null;
        }
      }),
    );
    return providers.whereType<AiProviderInfo>().toList();
  }

  Iterable<_ModelChoice> _apiModels(List<AiProviderInfo> providers) sync* {
    for (final provider in providers) {
      final id = provider.id.name;
      final modelIds = <String>{
        ...settings.savedAiModelsFor(id),
        if (settings.aiProviderId == id)
          ?(settings.aiModelFor(id) ?? provider.defaultModel),
      };
      for (final model in modelIds) {
        yield _ModelChoice(model, id, modelId: model);
      }
    }
  }

  Future<void> _openPicker() async {
    if (_pickerOpen) return;
    _pickerOpen = true;
    try {
      if (widget.picture) {
        await _openPictureMenu();
      } else {
        await _openMenu();
      }
    } finally {
      _pickerOpen = false;
    }
  }

  /// What hovering a model row says: a bold first line on how much of the
  /// Luma usage limit it takes, then what it is good at. An API model,
  /// whose name may be cut short in the row, leads with its full name.
  (String?, String?) _hintFor(_ModelChoice choice, L t) {
    if (choice.modelId != null) return (choice.label, t.assistantModelUsageApi);
    if (choice.auto) {
      return (t.assistantModelUsageAuto, t.assistantModelBestAuto);
    }
    if (choice.providerId == AiProviderId.local.name) {
      return (t.assistantModelUsageLocal, t.assistantModelBestLocal);
    }
    if (choice.promo case final promo?) {
      final local = MaterialLocalizations.of(context);
      final ends =
          '${local.formatMediumDate(promo.endsAt)}, '
          '${local.formatTimeOfDay(TimeOfDay.fromDateTime(promo.endsAt))}';
      return (
        t.assistantPromoUsage(_compactTokens(promo.tokensRemaining)),
        t.assistantPromoBest(ends),
      );
    }
    final mode = choice.mode;
    if (mode == null) return (null, null);
    return (
      _usageFor(mode, t),
      switch (mode) {
        AiMode.normal => t.assistantModelBestNormal,
        AiMode.smarter => t.assistantModelBestSmarter,
        AiMode.smartest => t.assistantModelBestSmartest,
      },
    );
  }

  /// How fast [mode] drains the shared allowance, as the server charges it
  /// (a multiple of Aurora). Null until the server has said, so the card
  /// never shows a rate the server doesn't actually use.
  String? _usageFor(AiMode mode, L t) {
    final weight = _status?.modeWeights[mode.name];
    if (weight == null) return null;
    if (weight == 1) return t.assistantModelUsageStandard;
    return t.assistantModelUsageWeighted(
      formatAiModeWeight(weight),
      AiMode.normal.baseName,
    );
  }

  Future<void> _openMenu() async {
    final (providers, _) = await (
      _connectedProviders(),
      _refreshVersions(),
    ).wait;
    if (!mounted) return;
    final luma = context.luma;
    final t = L.of(context);
    final counts = settings.modelUsage;
    final titleStyle = TextStyle(
      color: luma.textMuted,
      fontSize: 11,
      fontWeight: FontWeight.w600,
    );
    final captionStyle = TextStyle(color: luma.textMuted, fontSize: 10);
    final providerStyle = captionStyle.copyWith(color: luma.textSecondary);

    PopupMenuEntry<_ModelChoice> item(_ModelChoice choice) {
      final selected = choice.isActive(settings);
      final apiModel = choice.modelId != null;
      final count = counts[choice.usageKey] ?? 0;
      final promo = choice.promo;
      final usedUp = promo != null && promo.tokensRemaining <= 0;
      final label = Text(
        choice.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: selected ? luma.accent : luma.textPrimary,
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        ),
      );
      final (hintTitle, hintBody) = _hintFor(choice, t);
      return CompactMenuItem<_ModelChoice>(
        value: choice,
        enabled: !usedUp,
        rowHeight: apiModel ? 38 : 30,
        child: _ModelHint(
          title: hintTitle,
          body: hintBody,
          child: Semantics(
            selected: selected,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (promo != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(child: label),
                            const SizedBox(width: 5),
                            Icon(
                              Icons.auto_awesome_rounded,
                              size: 11,
                              color: usedUp ? luma.textMuted : luma.accent,
                            ),
                          ],
                        )
                      else
                        label,
                      if (apiModel)
                        Text(
                          aiProviderById(choice.providerId).displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: providerStyle,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (promo != null)
                  Text(
                    usedUp
                        ? t.assistantPromoUsedUp
                        : t.assistantPromoTokensLeft(
                            _compactTokens(promo.tokensRemaining),
                          ),
                    style: captionStyle,
                  )
                else if (!apiModel)
                  Text(
                    count == 0
                        ? t.assistantModelUnused
                        : t.assistantModelMessageCount(count),
                    style: captionStyle,
                  ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 15,
                  child: selected
                      ? Icon(Icons.check_rounded, size: 15, color: luma.accent)
                      : null,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final picked = await showMenu<_ModelChoice>(
      context: context,
      position: _menuPosition(),
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 270),
      menuPadding: kCompactMenuPadding,
      color: luma.surface,
      shape: compactMenuShape(luma),
      items: [
        CompactMenuLabel<_ModelChoice>(
          child: Text(t.assistantModelsHeader, style: titleStyle),
        ),
        ..._lumaModelsFor(settings, _modeVersions, _promos).map(item),
        const PopupMenuDivider(height: 9),
        CompactMenuItem<_ModelChoice>(
          value: _apiKeyAction,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  t.assistantApiKeyHeader,
                  style: titleStyle.copyWith(color: luma.textSecondary),
                ),
              ),
              Tooltip(
                message: providers.isEmpty
                    ? t.assistantApiAddKey
                    : t.assistantApiAddModel,
                child: Icon(Icons.add_rounded, size: 15, color: luma.accent),
              ),
            ],
          ),
        ),
        ..._apiModels(providers).map(item),
      ],
    );

    if (picked == null || !mounted) return;
    if (identical(picked, _apiKeyAction)) {
      await _openApiAction(providers);
    } else if (picked.modelId case final model?) {
      settings.selectAiModel(picked.providerId, model);
    } else {
      settings.setAiProviderId(picked.providerId);
      if (picked.auto) {
        settings.setAiMode(kAutoAiMode);
      } else if (picked.promo case final promo?) {
        settings.setAiMode(promo.mode);
      } else if (picked.mode case final mode?) {
        settings.setAiMode(mode.name);
      }
    }
  }

  Future<void> _openApiAction(List<AiProviderInfo> providers) async {
    if (providers.isEmpty) {
      await showAssistantPanel(context, AssistantPanel.api);
      return;
    }
    final picked = await showDialog<_ModelChoice>(
      context: context,
      builder: (context) => _AddApiModelDialog(providers: providers),
    );
    if (picked == null || !mounted) return;
    if (identical(picked, _apiKeyAction)) {
      await showAssistantPanel(context, AssistantPanel.api);
    } else if (picked.modelId case final model?) {
      settings.selectAiModel(picked.providerId, model);
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final picture = widget.picture;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => TextButton(
        onPressed: _openPicker,
        style: TextButton.styleFrom(
          foregroundColor: luma.textSecondary,
          disabledForegroundColor: luma.textSecondary,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                picture ? _pictureLabel(settings.pictureTier) : _activeLabel,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 17,
              color: luma.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

/// "184k", "1.2M": short enough for the menu row's caption.
String _compactTokens(int tokens) {
  String trim(double v) {
    final text = v.toStringAsFixed(v < 10 ? 1 : 0);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

  if (tokens < 1000) return '$tokens';
  if (tokens < 1000000) return '${trim(tokens / 1000)}k';
  return '${trim(tokens / 1000000)}M';
}

/// A model row's hover card. It opens beside the menu, the way a submenu
/// would, so it never covers the rows under the pointer.
class _ModelHint extends StatelessWidget {
  const _ModelHint({
    required this.title,
    required this.body,
    required this.child,
  });

  final String? title;
  final String? body;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    final body = this.body;
    if (title == null && body == null) return child;
    final luma = context.luma;
    return Tooltip(
      richMessage: TextSpan(
        children: [
          if (title != null)
            TextSpan(
              text: title,
              style: TextStyle(
                color: luma.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          if (title != null && body != null) const TextSpan(text: '\n'),
          if (body != null)
            TextSpan(
              text: body,
              style: TextStyle(color: luma.textSecondary),
            ),
        ],
      ),
      constraints: const BoxConstraints(maxWidth: 250),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      waitDuration: const Duration(milliseconds: 250),
      positionDelegate: _besideMenu,
      child: child,
    );
  }
}

/// Puts a row's hover card just past the menu's right edge, or its left
/// edge when the menu sits against the right of the window. On a screen
/// too narrow for either it goes above or below the row instead.
Offset _besideMenu(TooltipPositionContext context) {
  const margin = 8.0;
  const reach = kCompactMenuTextPadding + 8;
  final card = context.tooltipSize;
  final overlay = context.overlaySize;
  final halfRow = context.targetSize.width / 2;
  final top = math.max(
    margin,
    math.min(
      context.target.dy - card.height / 2,
      overlay.height - card.height - margin,
    ),
  );
  final right = context.target.dx + halfRow + reach;
  if (right + card.width <= overlay.width - margin) return Offset(right, top);
  final left = context.target.dx - halfRow - reach - card.width;
  if (left >= margin) return Offset(left, top);
  return positionDependentBox(
    size: overlay,
    childSize: card,
    target: context.target,
    verticalOffset: context.targetSize.height / 2 + 4,
    preferBelow: true,
  );
}

class _AddApiModelDialog extends StatefulWidget {
  const _AddApiModelDialog({required this.providers});

  final List<AiProviderInfo> providers;

  @override
  State<_AddApiModelDialog> createState() => _AddApiModelDialogState();
}

class _AddApiModelDialogState extends State<_AddApiModelDialog> {
  late AiProviderInfo _provider = widget.providers.first;
  String _modelId = '';

  void _add() {
    if (_modelId.isEmpty) return;
    Navigator.pop(
      context,
      _ModelChoice(_modelId, _provider.id.name, modelId: _modelId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(t.assistantApiAddModel),
      scrollable: true,
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<AiProviderInfo>(
              initialValue: _provider,
              isExpanded: true,
              decoration: InputDecoration(labelText: t.assistantApiProvider),
              items: [
                for (final provider in widget.providers)
                  DropdownMenuItem(
                    value: provider,
                    child: Text(
                      provider.displayName,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (provider) {
                if (provider != null) setState(() => _provider = provider);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: t.assistantApiModelId,
                hintText: _provider.defaultModel,
              ),
              onChanged: (value) => setState(() => _modelId = value.trim()),
              onSubmitted: (_) => _add(),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => Navigator.pop(context, _apiKeyAction),
                icon: const Icon(Icons.key_rounded, size: 16),
                label: Text(t.assistantApiManage),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        FilledButton(
          onPressed: _modelId.isEmpty ? null : _add,
          child: Text(t.commonAdd),
        ),
      ],
    );
  }
}
