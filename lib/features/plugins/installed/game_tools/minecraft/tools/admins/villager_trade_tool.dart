import 'package:flutter/material.dart';

import '../../../../../../../l10n/app_localizations.dart';
import '../../../../../../../theme/luma_theme.dart';
import '../../data/mc_dyes.dart';
import '../../data/mc_registries_data.dart';
import '../../data/villager_command.dart';
import '../../mc_tool_host.dart';
import '../../ui/mc_style.dart';

/// The longest command a command block holds.
const _commandBlockLimit = 32500;

const _unlimitedUses = 999999;

/// Builds the `/summon` command for a villager with its own name, look and
/// trades.
class VillagerTradeTool extends StatefulWidget {
  const VillagerTradeTool({super.key, required this.host});

  final McToolHost host;

  @override
  State<VillagerTradeTool> createState() => _VillagerTradeToolState();
}

class _VillagerTradeToolState extends State<VillagerTradeTool> {
  final McVillagerSpec _spec = McVillagerSpec(
    offers: [
      McVillagerOffer(
        buyCount: 10,
        buyB: 'diamond_sword',
        sell: 'diamond_sword',
        sellName: 'Excalibur',
        enchantments: {'sharpness': 5, 'unbreaking': 3},
      ),
    ],
  );
  McCommandEra _era = McCommandEra.current;
  int _open = 0;

  /// Bumped when trades move, so their text fields start afresh.
  int _generation = 0;

  Widget _row(String label, Widget child) => Row(
    children: [
      SizedBox(
        width: 110,
        child: Text(
          label,
          style: TextStyle(color: context.luma.textSecondary, fontSize: 12.5),
        ),
      ),
      Expanded(child: child),
    ],
  );

  Widget _stepper(int value, ValueChanged<int> set, {int min = 1, int max = 64}) => Align(
    alignment: Alignment.centerLeft,
    child: McStepper(
      value: value,
      min: min,
      max: max,
      onChanged: (v) => setState(() => set(v)),
    ),
  );

  Widget _note(String text) => Text(
    text,
    style: TextStyle(color: context.luma.textMuted, fontSize: 12, height: 1.35),
  );

  Widget _add(String label, VoidCallback onTap) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.add_rounded, size: 16),
      label: Text(label),
    ),
  );

  String _level(L t, int level) => switch (level) {
    1 => t.mcVillNovice,
    2 => t.mcVillApprentice,
    3 => t.mcVillJourneyman,
    4 => t.mcVillExpert,
    5 => t.mcVillMaster,
    _ => t.mcTradeNoLevel,
  };

  Widget _villager(L t) => McPanel(
    title: t.mcTradeVillager,
    icon: Icons.person_rounded,
    child: McFormColumn(
      gap: 10,
      children: [
        _row(
          t.mcCmdName,
          McTextField(
            hint: t.mcCmdOptional,
            onChanged: (v) => setState(() => _spec.name = v),
          ),
        ),
        _row(
          t.mcTradeProfession,
          McDropdown<String>(
            values: kMcProfessions,
            value: _spec.profession,
            label: (p) => p == 'none' ? t.mcTradeUnemployed : mcPretty(p),
            onChanged: (v) => setState(() => _spec.profession = v),
          ),
        ),
        _row(
          t.mcTradeBiome,
          McDropdown<String>(
            values: kMcVillagerTypes,
            value: _spec.type,
            label: mcPretty,
            onChanged: (v) => setState(() => _spec.type = v),
          ),
        ),
        _row(
          t.mcCmdLevel,
          McDropdown<int>(
            values: const [kMcLevelLocked, 1, 2, 3, 4, 5],
            value: _spec.level,
            label: (l) => _level(t, l),
            onChanged: (v) => setState(() => _spec.level = v),
          ),
        ),
        _note(_spec.level < 5 ? t.mcTradeLevelNote : t.mcTradeLockedNote),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final (label, value, set) in [
              (t.mcCmdNoAi, _spec.noAi, (bool v) => _spec.noAi = v),
              (t.mcCmdSilent, _spec.silent, (bool v) => _spec.silent = v),
              (t.mcCmdInvulnerable, _spec.invulnerable, (bool v) => _spec.invulnerable = v),
              (t.mcCmdPersistent, _spec.persistent, (bool v) => _spec.persistent = v),
            ])
              FilterChip(
                label: Text(label),
                selected: value,
                onSelected: (v) => setState(() => set(v)),
              ),
          ],
        ),
        _row(
          t.mcCmdPosition,
          McTextField(
            initialValue: _spec.position,
            monospace: true,
            onChanged: (v) => setState(
              () => _spec.position = v.trim().isEmpty ? '~ ~ ~' : v.trim(),
            ),
          ),
        ),
        _row(
          t.mcTradeFacing,
          McDropdown<int>(
            values: const [-1, 180, 270, 0, 90],
            value: _spec.yaw ?? -1,
            label: (v) => switch (v) {
              180 => t.mcPixNorth,
              270 => t.mcPixEast,
              0 => t.mcPixSouth,
              90 => t.mcPixWest,
              _ => t.mcTradeAnyway,
            },
            onChanged: (v) => setState(() => _spec.yaw = v < 0 ? null : v),
          ),
        ),
      ],
    ),
  );

  bool _hasEffect(String id) => _spec.effects.any((e) => e.id == id);

  Widget _effect(L t, McVillagerEffect e) => McFormColumn(
    gap: 6,
    children: [
      Row(
        children: [
          Expanded(
            child: McDropdown<String>(
              // The game keeps only one of each effect.
              values: [
                for (final id in kMcEffects)
                  if (id == e.id || !_hasEffect(id)) id,
              ],
              value: e.id,
              label: mcPretty,
              onChanged: (v) => setState(() => e.id = v),
            ),
          ),
          McIconButton(
            icon: Icons.close_rounded,
            tooltip: t.mcRemove,
            onTap: () => setState(() => _spec.effects.remove(e)),
          ),
        ],
      ),
      _row(t.mcCmdLevel, _stepper(e.level, (v) => e.level = v, max: 255)),
      McSlider(
        label: t.mcCmdSeconds,
        value: e.seconds.toDouble(),
        min: 0,
        max: 1800,
        format: (v) => v < 1 ? t.mcPotInfinite : '${v.round()} s',
        onChanged: (v) => setState(() => e.seconds = v.round()),
      ),
      McSwitch(
        label: t.mcCmdHideParticles,
        value: !e.particles,
        onChanged: (v) => setState(() => e.particles = !v),
      ),
    ],
  );

  Widget _effects(L t) => McPanel(
    title: t.mcTradeEffects,
    icon: Icons.auto_awesome_rounded,
    child: _era == McCommandEra.tags
        ? _note(t.mcTradeEffectsOld)
        : McFormColumn(
            children: [
              for (final e in _spec.effects) _effect(t, e),
              _add(t.mcTradeAddEffect, () {
                final next = kMcEffects.where((id) => !_hasEffect(id)).firstOrNull;
                if (next == null) return;
                setState(() => _spec.effects.add(McVillagerEffect(next)));
              }),
            ],
          ),
  );

  String _summary(McVillagerOffer o) {
    String part(int n, String id) => '$n× ${id.isEmpty ? '?' : mcPretty(id)}';
    return '${part(o.buyCount, o.buy)}'
        '${o.buyB.isEmpty ? '' : ' + ${part(o.buyBCount, o.buyB)}'}'
        ' → ${part(o.sellCount, o.sell)}';
  }

  Widget _item(
    String label,
    String value,
    ValueChanged<String> set,
    int count,
    ValueChanged<int> setCount,
  ) => McField(
    label: label,
    child: Row(
      children: [
        Expanded(
          child: McIdField(
            options: kMcItems,
            value: value,
            onChanged: (v) => setState(
              () => set(
                v.toLowerCase().replaceFirst('minecraft:', '').replaceAll(' ', '_'),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        McStepper(
          value: count,
          min: 1,
          max: 64,
          onChanged: (v) => setState(() => setCount(v)),
        ),
      ],
    ),
  );

  Widget _colours(L t, McVillagerOffer o) => McField(
    label: t.mcSkinColour,
    child: McDyePicker(
      selected: McDye.values.where((d) => d.rgb == o.sellColor).firstOrNull,
      onSelect: (d) => setState(
        () => o.sellColor = o.sellColor == d.rgb ? null : d.rgb,
      ),
    ),
  );

  Widget _enchantments(L t, McVillagerOffer o) => McField(
    label: t.mcCmdEnchantments,
    child: Column(
      children: [
        for (final e in o.enchantments.entries.toList())
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: McDropdown<String>(
                    values: [
                      for (final id in kMcEnchantments)
                        if (id == e.key || !o.enchantments.containsKey(id)) id,
                    ],
                    value: e.key,
                    label: mcPretty,
                    onChanged: (v) => setState(() {
                      final level = o.enchantments.remove(e.key)!;
                      o.enchantments[v] = level;
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                McStepper(
                  value: e.value,
                  min: 1,
                  max: 255,
                  onChanged: (v) => setState(() => o.enchantments[e.key] = v),
                ),
                McIconButton(
                  icon: Icons.close_rounded,
                  tooltip: t.mcRemove,
                  onTap: () => setState(() => o.enchantments.remove(e.key)),
                ),
              ],
            ),
          ),
        _add(t.mcCmdAddEnchantment, () {
          final next = kMcEnchantments
              .where((id) => !o.enchantments.containsKey(id))
              .firstOrNull;
          if (next != null) setState(() => o.enchantments[next] = 1);
        }),
      ],
    ),
  );

  List<Widget> _details(L t, McVillagerOffer o) => [
    _item(t.mcTradeWants, o.buy, (v) => o.buy = v, o.buyCount, (v) => o.buyCount = v),
    _item(t.mcTradeAlso, o.buyB, (v) => o.buyB = v, o.buyBCount, (v) => o.buyBCount = v),
    _item(t.mcTradeGives, o.sell, (v) => o.sell = v, o.sellCount, (v) => o.sellCount = v),
    _row(
      t.mcCmdCustomName,
      McTextField(
        initialValue: o.sellName,
        hint: t.mcCmdOptional,
        onChanged: (v) => setState(() => o.sellName = v),
      ),
    ),
    _row(
      t.mcCmdLore,
      McTextField(
        initialValue: o.sellLore,
        hint: t.mcTradeLoreHint,
        maxLines: 3,
        onChanged: (v) => setState(() => o.sellLore = v),
      ),
    ),
    if (_dyeable(o.sell)) _colours(t, o),
    _enchantments(t, o),
    McSwitch(
      label: t.mcTradeUnlimited,
      value: o.maxUses == _unlimitedUses,
      onChanged: (v) => setState(() => o.maxUses = v ? _unlimitedUses : 12),
    ),
    if (o.maxUses != _unlimitedUses)
      _row(t.mcTradeMaxUses, _stepper(o.maxUses, (v) => o.maxUses = v, max: 9999)),
    McSwitch(
      label: t.mcTradeReward,
      value: o.rewardXp,
      onChanged: (v) => setState(() => o.rewardXp = v),
    ),
    _row(t.mcTradeXp, _stepper(o.xp, (v) => o.xp = v, min: 0, max: 100)),
    _row(
      t.mcTradeSpecial,
      _stepper(o.specialPrice, (v) => o.specialPrice = v, min: -64),
    ),
    _row(t.mcTradeDemand, _stepper(o.demand, (v) => o.demand = v, min: -100, max: 100)),
    _row(
      t.mcTradeMultiplier,
      McDropdown<double>(
        values: const [0, 0.05, 0.1, 0.15, 0.2],
        value: o.priceMultiplier,
        label: (v) => '$v',
        onChanged: (v) => setState(() => o.priceMultiplier = v),
      ),
    ),
    _note(t.mcTradePriceNote),
  ];

  static bool _dyeable(String item) =>
      const {
        'leather_helmet', 'leather_chestplate', 'leather_leggings',
        'leather_boots', 'leather_horse_armor', 'wolf_armor',
      }.contains(item);

  Widget _offer(L t, int i) {
    final luma = context.luma;
    final o = _spec.offers[i];
    final open = _open == i;
    return McPanel(
      key: ValueKey('trade-$_generation-$i'),
      padding: const EdgeInsets.all(12),
      child: McFormColumn(
        gap: 12,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _open = open ? -1 : i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(
                          open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                          color: luma.textMuted,
                          size: 20,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _summary(o),
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              McIconButton(
                icon: Icons.arrow_upward_rounded,
                tooltip: t.mcTradeUp,
                onTap: i == 0
                    ? null
                    : () => setState(() {
                        _spec.offers.insert(i - 1, _spec.offers.removeAt(i));
                        _open = -1;
                        _generation++;
                      }),
              ),
              McIconButton(
                icon: Icons.copy_rounded,
                tooltip: t.mcTradeDuplicate,
                onTap: () => setState(() {
                  _spec.offers.insert(i + 1, o.copy());
                  _open = i + 1;
                  _generation++;
                }),
              ),
              McIconButton(
                icon: Icons.delete_outline_rounded,
                tooltip: t.mcRemove,
                onTap: () => setState(() {
                  _spec.offers.removeAt(i);
                  _open = -1;
                  _generation++;
                }),
              ),
            ],
          ),
          if (open) ..._details(t, o),
        ],
      ),
    );
  }

  Widget _result(L t) {
    final luma = context.luma;
    final incomplete =
        _spec.offers.isEmpty || _spec.offers.any((o) => o.buy.isEmpty || o.sell.isEmpty);
    final command = incomplete ? '' : mcVillagerCommand(_spec, _era);
    return McFormColumn(
      children: [
        McField(
          label: t.mcTradeVersion,
          child: McChoice<McCommandEra>(
            values: McCommandEra.values,
            selected: _era,
            label: (e) => e.label,
            onSelect: (e) => setState(() => _era = e),
          ),
        ),
        if (incomplete)
          _note(t.mcTradeIncomplete)
        else ...[
          McCodeBox(code: command, title: t.mcCommand),
          Text(
            command.length > _commandBlockLimit
                ? t.mcTradeTooLong(command.length, _commandBlockLimit)
                : t.mcCmdLength(command.length),
            style: TextStyle(
              color: command.length > 256 ? luma.warning : luma.textMuted,
              fontSize: 12,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return widget.host.frame(
      context,
      child: McSplit(
        controlsWidth: 480,
        controls: McFormColumn(
          children: [
            _villager(t),
            for (var i = 0; i < _spec.offers.length; i++) _offer(t, i),
            _add(
              t.mcTradeAdd,
              () => setState(() {
                _spec.offers.add(McVillagerOffer());
                _open = _spec.offers.length - 1;
              }),
            ),
            _effects(t),
          ],
        ),
        result: _result(t),
      ),
    );
  }
}
