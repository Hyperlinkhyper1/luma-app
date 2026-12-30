import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';

/// The appliances a kitchen can have. The ids are saved and are what the
/// server knows them by (`kMealChefAppliances`), so never rename one.
const kKitchenAppliances = <String, IconData>{
  'hob': Icons.local_fire_department_rounded,
  'oven': Icons.countertops_rounded,
  'microwave': Icons.microwave_rounded,
  'airfryer': Icons.air_rounded,
  'grill': Icons.outdoor_grill_rounded,
  'slowCooker': Icons.soup_kitchen_rounded,
  'pressureCooker': Icons.speed_rounded,
  'riceCooker': Icons.rice_bowl_rounded,
  'steamer': Icons.hot_tub_rounded,
  'sandwichMaker': Icons.lunch_dining_rounded,
  'blender': Icons.blender_rounded,
  'handBlender': Icons.electric_bolt_rounded,
  'foodProcessor': Icons.kitchen_rounded,
  'mixer': Icons.cyclone_rounded,
};

/// What the picker starts with for someone who never filled it in.
const kUsualAppliances = {'hob', 'oven'};

String kitchenApplianceName(L t, String id) => switch (id) {
      'hob' => t.kitchenHob,
      'oven' => t.kitchenOven,
      'microwave' => t.kitchenMicrowave,
      'airfryer' => t.kitchenAirfryer,
      'grill' => t.kitchenGrill,
      'slowCooker' => t.kitchenSlowCooker,
      'pressureCooker' => t.kitchenPressureCooker,
      'riceCooker' => t.kitchenRiceCooker,
      'steamer' => t.kitchenSteamer,
      'sandwichMaker' => t.kitchenSandwichMaker,
      'blender' => t.kitchenBlender,
      'handBlender' => t.kitchenHandBlender,
      'foodProcessor' => t.kitchenFoodProcessor,
      'mixer' => t.kitchenMixer,
      _ => id,
    };

/// Tiles to tick off what stands in the kitchen.
class KitchenPicker extends StatelessWidget {
  const KitchenPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return LayoutBuilder(builder: (context, box) {
      const gap = 8.0;
      final columns = (box.maxWidth / 128).floor().clamp(2, 5);
      final width = (box.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final MapEntry(key: id, value: icon)
              in kKitchenAppliances.entries)
            SizedBox(
              width: width,
              child: _ApplianceTile(
                icon: icon,
                label: kitchenApplianceName(t, id),
                selected: selected.contains(id),
                onTap: () => onChanged(selected.contains(id)
                    ? ({...selected}..remove(id))
                    : {...selected, id}),
              ),
            ),
        ],
      );
    });
  }
}

class _ApplianceTile extends StatelessWidget {
  const _ApplianceTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final radius = BorderRadius.circular(14);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? luma.accentSubtle : luma.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: selected ? luma.accent : luma.border),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: SizedBox(
            height: 82,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                    child: Column(
                      children: [
                        Icon(icon,
                            size: 24,
                            color:
                                selected ? luma.accent : luma.textSecondary),
                        const SizedBox(height: 6),
                        Expanded(
                          child: Text(label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: selected
                                      ? luma.textPrimary
                                      : luma.textSecondary,
                                  fontSize: 12,
                                  height: 1.2,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                ),
                if (selected)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Icon(Icons.check_circle_rounded,
                        size: 16, color: luma.accent),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Changes the saved kitchen at any time. Returns the new set, or null when
/// it was closed.
Future<Set<String>?> showKitchenDialog(
    BuildContext context, Set<String> current) {
  return showDialog<Set<String>>(
    context: context,
    builder: (_) => _KitchenDialog(current: current),
  );
}

class _KitchenDialog extends StatefulWidget {
  const _KitchenDialog({required this.current});
  final Set<String> current;

  @override
  State<_KitchenDialog> createState() => _KitchenDialogState();
}

class _KitchenDialogState extends State<_KitchenDialog> {
  late Set<String> _selected = widget.current;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Dialog(
      backgroundColor: luma.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: luma.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.kitchenTitle,
                  style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(t.kitchenSubtitle,
                  style: TextStyle(color: luma.textSecondary, fontSize: 13)),
              const SizedBox(height: 16),
              KitchenPicker(
                selected: _selected,
                onChanged: (s) => setState(() => _selected = s),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  LumaGhostButton(
                      label: t.commonCancel,
                      onTap: () => Navigator.pop(context)),
                  const SizedBox(width: 10),
                  LumaPrimaryButton(
                      label: t.commonSave,
                      onTap: () => Navigator.pop(context, _selected)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
