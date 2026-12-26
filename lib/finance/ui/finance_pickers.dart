// Icons are stored as codepoints and rebuilt dynamically, so the const-icon
// lint doesn't apply. Release builds must use `--no-tree-shake-icons`.
// ignore_for_file: non_const_argument_for_const_parameter
import 'package:flutter/material.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../data/database.dart';
import '../finance_repository.dart';
import 'lookups.dart';

/// One choice in a [FinancePickerField]: a category, a pot, or the empty
/// choice when [id] is null.
class FinancePickOption {
  const FinancePickOption({
    required this.id,
    required this.name,
    this.colorValue,
    this.iconCodepoint,
  });
  final int? id;
  final String name;
  final int? colorValue;
  final int? iconCodepoint;
}

/// A field that opens a styled list of options below it, each with its icon
/// on a tile in its own colour. [onCreate] adds a "new" row at the bottom.
class FinancePickerField extends StatefulWidget {
  const FinancePickerField({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.emptyLabel,
    required this.emptyIcon,
    this.allowEmpty = true,
    this.createLabel,
    this.onCreate,
  });

  final List<FinancePickOption> options;
  final int? value;
  final ValueChanged<int?> onChanged;
  final String emptyLabel;
  final IconData emptyIcon;
  final bool allowEmpty;
  final String? createLabel;
  final VoidCallback? onCreate;

  @override
  State<FinancePickerField> createState() => _FinancePickerFieldState();
}

class _FinancePickerFieldState extends State<FinancePickerField> {
  final _menu = MenuController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  FinancePickOption? get _selected {
    for (final o in widget.options) {
      if (o.id == widget.value) return o;
    }
    return null;
  }

  void _toggle() => _menu.isOpen ? _menu.close() : _menu.open();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 320.0;
        final menuStyle = MenuStyle(
          backgroundColor: WidgetStatePropertyAll(luma.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shadowColor: WidgetStatePropertyAll(
            Colors.black.withValues(alpha: 0.45),
          ),
          elevation: const WidgetStatePropertyAll(8),
          padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
          minimumSize: WidgetStatePropertyAll(Size(width, 0)),
          maximumSize: WidgetStatePropertyAll(Size(width, double.infinity)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: luma.border),
            ),
          ),
        );
        return MenuAnchor(
          controller: _menu,
          consumeOutsideTap: true,
          crossAxisUnconstrained: false,
          alignmentOffset: const Offset(0, 6),
          style: menuStyle,
          menuChildren: _items(context, width - 12),
          builder: (context, controller, _) => _Trigger(
            option: _selected,
            emptyLabel: widget.emptyLabel,
            emptyIcon: widget.emptyIcon,
            open: controller.isOpen,
            onTap: _toggle,
          ),
        );
      },
    );
  }

  ButtonStyle _rowStyle(LumaPalette luma, double width, {bool selected = false}) =>
      ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(width, 44)),
        maximumSize: WidgetStatePropertyAll(Size(width, 44)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 8),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        overlayColor: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.hovered) ||
                  s.contains(WidgetState.focused) ||
                  s.contains(WidgetState.pressed)
              ? luma.surfaceHover
              : null,
        ),
        backgroundColor: WidgetStatePropertyAll(
          selected ? luma.accentSubtle : null,
        ),
      );

  List<Widget> _items(BuildContext context, double width) {
    final luma = context.luma;
    MenuItemButton row(FinancePickOption? o) {
      final id = o?.id;
      final selected = id == widget.value;
      return MenuItemButton(
        style: _rowStyle(luma, width, selected: selected),
        onPressed: () => widget.onChanged(id),
        child: Row(
          children: [
            _IconTile(
              icon: o?.iconCodepoint == null
                  ? widget.emptyIcon
                  : materialIcon(o!.iconCodepoint!),
              color: o?.colorValue == null ? null : Color(o!.colorValue!),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                o?.name ?? widget.emptyLabel,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: o == null ? luma.textMuted : luma.textPrimary,
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 18, color: luma.accent),
          ],
        ),
      );
    }

    final rows = [
      if (widget.allowEmpty) row(null),
      for (final o in widget.options) row(o),
    ];
    return [
      ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width, maxHeight: 308),
        child: Scrollbar(
          controller: _scroll,
          child: SingleChildScrollView(
            controller: _scroll,
            child: Column(mainAxisSize: MainAxisSize.min, children: rows),
          ),
        ),
      ),
      if (widget.onCreate != null) ...[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: SizedBox(
            width: width,
            child: Divider(height: 1, color: luma.border),
          ),
        ),
        MenuItemButton(
          style: _rowStyle(luma, width),
          onPressed: widget.onCreate,
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: luma.accentSubtle,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.add_rounded, size: 18, color: luma.accent),
              ),
              const SizedBox(width: 10),
              Text(
                widget.createLabel ?? '',
                style: TextStyle(
                  color: luma.accent,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    ];
  }
}

class _Trigger extends StatefulWidget {
  const _Trigger({
    required this.option,
    required this.emptyLabel,
    required this.emptyIcon,
    required this.open,
    required this.onTap,
  });
  final FinancePickOption? option;
  final String emptyLabel;
  final IconData emptyIcon;
  final bool open;
  final VoidCallback onTap;

  @override
  State<_Trigger> createState() => _TriggerState();
}

class _TriggerState extends State<_Trigger> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final o = widget.option;
    final highlighted = widget.open || _hover;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.fromLTRB(8, 7, 12, 7),
          decoration: BoxDecoration(
            color: luma.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: widget.open
                  ? luma.accent
                  : highlighted
                  ? luma.textMuted
                  : luma.border,
            ),
          ),
          child: Row(
            children: [
              _IconTile(
                icon: o?.iconCodepoint == null
                    ? widget.emptyIcon
                    : materialIcon(o!.iconCodepoint!),
                color: o?.colorValue == null ? null : Color(o!.colorValue!),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  o?.name ?? widget.emptyLabel,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: o == null ? luma.textMuted : luma.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              AnimatedRotation(
                turns: widget.open ? 0.5 : 0,
                duration: const Duration(milliseconds: 150),
                child: Icon(
                  Icons.expand_more_rounded,
                  size: 20,
                  color: widget.open ? luma.accent : luma.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon, this.color});
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: color == null
            ? luma.surfaceHover
            : color!.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, size: 17, color: color ?? luma.textMuted),
    );
  }
}

/// Category picker. With [repo] set it also offers "New category", which
/// opens [showCategoryEditor] and selects what was made.
class FinanceCategoryPicker extends StatelessWidget {
  const FinanceCategoryPicker({
    super.key,
    required this.categories,
    required this.value,
    required this.onChanged,
    this.repo,
    this.onCreated,
    this.emptyLabel,
  });
  final List<Category> categories;
  final int? value;
  final ValueChanged<int?> onChanged;
  final FinanceRepository? repo;

  /// Called with the new category once it is saved; [onChanged] follows.
  final ValueChanged<Category>? onCreated;
  final String? emptyLabel;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final repo = this.repo;
    return FinancePickerField(
      options: [
        for (final c in categories)
          FinancePickOption(
            id: c.id,
            name: c.name,
            colorValue: c.colorValue,
            iconCodepoint: c.iconCodepoint,
          ),
      ],
      value: value,
      onChanged: onChanged,
      emptyLabel: emptyLabel ?? t.financeNoCategory,
      emptyIcon: Icons.label_off_outlined,
      createLabel: t.financeNewCategory,
      onCreate: repo == null
          ? null
          : () async {
              final created = await showCategoryEditor(context, repo);
              if (created == null) return;
              onCreated?.call(created);
              onChanged(created.id);
            },
    );
  }
}

/// Pot picker; the empty choice is the main balance, labelled [emptyLabel].
class FinancePotPicker extends StatelessWidget {
  const FinancePotPicker({
    super.key,
    required this.pots,
    required this.value,
    required this.onChanged,
    required this.emptyLabel,
    this.allowEmpty = true,
  });
  final List<Pot> pots;
  final int? value;
  final ValueChanged<int?> onChanged;
  final String emptyLabel;
  final bool allowEmpty;

  @override
  Widget build(BuildContext context) => FinancePickerField(
    options: [
      for (final p in pots)
        FinancePickOption(
          id: p.id,
          name: p.name,
          colorValue: p.colorValue,
          iconCodepoint: p.iconCodepoint,
        ),
    ],
    value: value,
    onChanged: onChanged,
    emptyLabel: emptyLabel,
    emptyIcon: Icons.account_balance_wallet_outlined,
    allowEmpty: allowEmpty,
  );
}

final kCategoryColors = <int>[
  0xFF4CAF50,
  0xFF2196F3,
  0xFFFF9800,
  0xFFE91E63,
  0xFF009688,
  0xFFFFC107,
  0xFF9C27B0,
  0xFF00BCD4,
  0xFFF44336,
  0xFF3F51B5,
  0xFF8BC34A,
  0xFF607D8B,
];

final kCategoryIcons = <int>[
  Icons.category_rounded.codePoint,
  Icons.work_rounded.codePoint,
  Icons.payments_rounded.codePoint,
  Icons.savings_rounded.codePoint,
  Icons.trending_up_rounded.codePoint,
  Icons.card_giftcard_rounded.codePoint,
  Icons.shopping_cart_rounded.codePoint,
  Icons.restaurant_rounded.codePoint,
  Icons.local_cafe_rounded.codePoint,
  Icons.checkroom_rounded.codePoint,
  Icons.directions_car_rounded.codePoint,
  Icons.local_gas_station_rounded.codePoint,
  Icons.flight_takeoff_rounded.codePoint,
  Icons.home_rounded.codePoint,
  Icons.bolt_rounded.codePoint,
  Icons.subscriptions_rounded.codePoint,
  Icons.favorite_rounded.codePoint,
  Icons.medical_services_rounded.codePoint,
  Icons.fitness_center_rounded.codePoint,
  Icons.sports_esports_rounded.codePoint,
  Icons.shopping_bag_rounded.codePoint,
  Icons.school_rounded.codePoint,
  Icons.child_care_rounded.codePoint,
  Icons.pets_rounded.codePoint,
  Icons.phone_android_rounded.codePoint,
  Icons.celebration_rounded.codePoint,
  Icons.volunteer_activism_rounded.codePoint,
  Icons.receipt_long_rounded.codePoint,
];

/// Opens the "new category" dialog. Resolves to the saved category, or null
/// when the user cancels.
Future<Category?> showCategoryEditor(
  BuildContext context,
  FinanceRepository repo,
) => showDialog<Category>(
  context: context,
  builder: (_) => Dialog(
    backgroundColor: context.luma.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: _CategoryEditor(repo: repo),
    ),
  ),
);

class _CategoryEditor extends StatefulWidget {
  const _CategoryEditor({required this.repo});
  final FinanceRepository repo;

  @override
  State<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<_CategoryEditor> {
  final _name = TextEditingController();
  int _color = kCategoryColors.first;
  int _icon = kCategoryIcons.first;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _saving) return;
    setState(() => _saving = true);
    final id = await widget.repo.createCategory(
      name: name,
      colorValue: _color,
      iconCodepoint: _icon,
    );
    final all = await widget.repo.allCategories();
    final created = all.firstWhere((c) => c.id == id);
    if (mounted) Navigator.of(context).pop(created);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final name = _name.text.trim();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t.financeNewCategory,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Color(_color).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  materialIcon(_icon),
                  size: 24,
                  color: Color(_color),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _name,
                  autofocus: true,
                  maxLength: 60,
                  style: TextStyle(color: luma.textPrimary),
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    isDense: true,
                    counterText: '',
                    hintText: t.financeCategoryNameHint,
                    hintStyle: TextStyle(color: luma.textMuted),
                    filled: true,
                    fillColor: luma.background,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 13,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: luma.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: luma.accent),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            t.financePotsColor,
            style: TextStyle(color: luma.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final c in kCategoryColors)
                GestureDetector(
                  onTap: () => setState(() => _color = c),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _color == c
                            ? luma.textPrimary
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            t.financePotsIcon,
            style: TextStyle(color: luma.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final ic in kCategoryIcons)
                GestureDetector(
                  onTap: () => setState(() => _icon = ic),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: _icon == ic
                          ? Color(_color).withValues(alpha: 0.18)
                          : luma.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _icon == ic ? Color(_color) : luma.border,
                      ),
                    ),
                    child: Icon(
                      materialIcon(ic),
                      size: 19,
                      color: _icon == ic ? Color(_color) : luma.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              LumaGhostButton(
                label: t.commonCancel,
                onTap: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 10),
              LumaPrimaryButton(
                label: t.commonCreate,
                icon: Icons.check_rounded,
                loading: _saving,
                onTap: name.isEmpty ? null : _save,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Searchable company/merchant picker. With [repo] set, typing a name that
/// does not match an existing company offers to add and select it.
class FinanceMerchantPicker extends StatelessWidget {
  const FinanceMerchantPicker({
    super.key,
    required this.merchants,
    required this.selected,
    required this.onPicked,
    this.repo,
    this.onCreated,
    this.emptyLabel,
    this.searchHint,
  });

  final List<Merchant> merchants;
  final Merchant? selected;
  final ValueChanged<Merchant?> onPicked;
  final FinanceRepository? repo;

  /// Called with a newly created company once it is saved; [onPicked] follows.
  final ValueChanged<Merchant>? onCreated;
  final String? emptyLabel;
  final String? searchHint;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        final result = await showDialog<({Merchant merchant, bool created})>(
          context: context,
          builder: (_) => _MerchantSearchDialog(
            merchants: merchants,
            selected: selected,
            repo: repo,
            searchHint: searchHint ?? t.financeSearchCompanies,
          ),
        );
        if (result == null) return;
        if (result.created) onCreated?.call(result.merchant);
        onPicked(result.merchant);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: luma.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: luma.border),
        ),
        child: Row(
          children: [
            Icon(Icons.storefront_rounded, size: 16, color: luma.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                selected?.name ?? emptyLabel ?? t.financePickCompany,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected == null ? luma.textMuted : luma.textPrimary,
                ),
              ),
            ),
            if (selected != null)
              GestureDetector(
                onTap: () => onPicked(null),
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: luma.textMuted,
                ),
              )
            else
              Icon(Icons.search_rounded, size: 16, color: luma.textMuted),
          ],
        ),
      ),
    );
  }
}

class _MerchantSearchDialog extends StatefulWidget {
  const _MerchantSearchDialog({
    required this.merchants,
    required this.selected,
    required this.searchHint,
    this.repo,
  });

  final List<Merchant> merchants;
  final Merchant? selected;
  final FinanceRepository? repo;
  final String searchHint;

  @override
  State<_MerchantSearchDialog> createState() => _MerchantSearchDialogState();
}

class _MerchantSearchDialogState extends State<_MerchantSearchDialog> {
  String _query = '';
  bool _saving = false;

  Future<void> _create(String name) async {
    final repo = widget.repo;
    if (repo == null || name.isEmpty || _saving) return;
    setState(() => _saving = true);
    final existedIds = {for (final m in widget.merchants) m.id};
    final id = await repo.createMerchant(name: name);
    final all = await repo.allMerchants();
    final merchant = all.firstWhere((m) => m.id == id);
    if (mounted) {
      Navigator.of(context).pop((
        merchant: merchant,
        created: !existedIds.contains(merchant.id),
      ));
    }
  }

  void _pick(Merchant merchant) =>
      Navigator.of(context).pop((merchant: merchant, created: false));

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final trimmed = _query.trim();
    final needle = trimmed.toLowerCase();
    final filtered = widget.merchants
        .where((m) => m.name.toLowerCase().contains(needle))
        .toList();
    Merchant? exactMatch;
    if (needle.isNotEmpty) {
      for (final m in widget.merchants) {
        if (m.name.toLowerCase() == needle) {
          exactMatch = m;
          break;
        }
      }
    }
    final canCreate =
        widget.repo != null && trimmed.isNotEmpty && exactMatch == null;

    OutlineInputBorder border(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: c),
    );

    return Dialog(
      backgroundColor: luma.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 520),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                autofocus: true,
                maxLength: 80,
                style: TextStyle(color: luma.textPrimary),
                decoration: InputDecoration(
                  isDense: true,
                  counterText: '',
                  hintText: widget.searchHint,
                  hintStyle: TextStyle(color: luma.textMuted),
                  filled: true,
                  fillColor: luma.background,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  enabledBorder: border(luma.border),
                  focusedBorder: border(luma.accent),
                ),
                onChanged: (v) => setState(() => _query = v),
                onSubmitted: (_) {
                  if (exactMatch != null) {
                    _pick(exactMatch);
                  } else if (filtered.isEmpty && canCreate) {
                    _create(trimmed);
                  } else if (filtered.length == 1) {
                    _pick(filtered.first);
                  }
                },
              ),
              const SizedBox(height: 12),
              if (filtered.isNotEmpty)
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final m = filtered[i];
                      final isSelected = widget.selected?.id == m.id;
                      return ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        tileColor: isSelected ? luma.accentSubtle : null,
                        title: Text(
                          m.name,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                        trailing: isSelected
                            ? Icon(
                                Icons.check_rounded,
                                size: 18,
                                color: luma.accent,
                              )
                            : null,
                        onTap: () => _pick(m),
                      );
                    },
                  ),
                ),
              if (canCreate) ...[
                if (filtered.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Divider(height: 1, color: luma.border),
                  ),
                ListTile(
                  dense: true,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  leading: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: luma.accentSubtle,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: _saving
                        ? Padding(
                            padding: const EdgeInsets.all(7),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: luma.accent,
                            ),
                          )
                        : Icon(
                            Icons.add_rounded,
                            size: 18,
                            color: luma.accent,
                          ),
                  ),
                  title: Text(
                    t.financeAddCompany(trimmed),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: luma.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: _saving ? null : () => _create(trimmed),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
