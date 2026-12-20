import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/models.dart';
import 'theme.dart';
import 'whole_words.dart';
import '../l10n/l10n.dart';

/// Вибір типу даних параметра: плитки по три в ряд (на великому шрифті чи
/// коли слово назви не вміщується - по дві): кружечок зі значком чи прикладом
/// значення й назва під ним. Обрана - медова.
class DataTypePicker extends StatelessWidget {
  final String value;
  final ValueChanged<String>? onChanged; // null — тип змінювати не можна

  /// Які типи показати (типово - усі, крім «Кольору»).
  final List<String>? types;

  /// Обгортка плитки типу (урок: ціль - одна плитка, напр. «Ціле число»).
  final Widget Function(String type, Widget tile)? decorate;
  const DataTypePicker({super.key, required this.value, this.onChanged, this.types, this.decorate});

  static const _label = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);

  /// Що показати в кружечку: приклад значення або значок.
  static Widget glyph(String type, Color color) {
    Widget t(String s) => Text(s,
        maxLines: 1,
        softWrap: false,
        textScaler: TextScaler.noScaling,
        style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w800, height: 1));
    Widget i(IconData d) => Icon(d, size: 18, color: color);
    return switch (type) {
      DataTypes.int_ => t('123'),
      DataTypes.float_ => t('1,5'),
      DataTypes.date => i(TablerIcons.calendar),
      DataTypes.bool_ => i(TablerIcons.toggle_right),
      DataTypes.choice => i(TablerIcons.list),
      DataTypes.color => i(TablerIcons.palette),
      _ => t(tr.textTypeIcon),
    };
  }

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    final list = [for (final k in types ?? DataTypes.keys) if (types != null || k != DataTypes.color) k];
    return LayoutBuilder(builder: (context, box) {
      final big = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
      final w3 = (box.maxWidth - 16) / 3;
      final fits3 = !big &&
          list.every((k) => widestWordOf(context, DataTypes.label(k), _label) + 12 <= w3);
      final cols = fits3 ? 3 : 2;
      final w = (box.maxWidth - 8 * (cols - 1)) / cols;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final k in list)
          // плитка завжди на всю ширину клітинки: обгортка уроку (ободок) не звужує її
          SizedBox(
              width: w,
              child: (decorate ?? (_, t) => t)(
                  k, SizedBox(width: w, child: _tile(k, DataTypes.label(k), enabled)))),
      ]);
    });
  }

  Widget _tile(String key, String label, bool enabled) {
    final selected = key == value;
    final fg = selected ? Colors.white : (enabled ? AppColors.text : AppColors.textMuted);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.accent : AppColors.darkBtn,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled && !selected ? () => onChanged!(key) : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 84),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: selected ? AppColors.create : AppColors.hive.withValues(alpha: 0.25)),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: selected ? Colors.black.withValues(alpha: 0.2) : AppColors.typeBtn,
                    shape: BoxShape.circle),
                child: glyph(key, fg),
              ),
              const SizedBox(height: 6),
              Text(label,
                  textAlign: TextAlign.center,
                  style: _label.copyWith(
                      color: fg, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Варіанти для типу «Список»: плашки з хрестиком і поле «Додати варіант»
/// (Enter або «+» — додати).
class OptionsEditor extends StatefulWidget {
  final List<String> options;
  final ValueChanged<List<String>> onChanged;

  /// Поле «Додати варіант» — ззовні, щоб недописаний варіант не загубився
  /// при «Зберегти».
  final TextEditingController controller;

  /// Червона рамка поля, коли «Зберегти» натиснули без варіантів.
  final bool error;
  const OptionsEditor(
      {super.key,
      required this.options,
      required this.onChanged,
      required this.controller,
      this.error = false});
  @override
  State<OptionsEditor> createState() => _OptionsEditorState();
}

class _OptionsEditorState extends State<OptionsEditor> {
  TextEditingController get _ctrl => widget.controller;
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    final v = _ctrl.text.trim();
    if (v.isEmpty) return;
    if (!widget.options.any((o) => o.toLowerCase() == v.toLowerCase())) {
      widget.onChanged([...widget.options, v]);
    }
    _ctrl.clear();
    _focus.requestFocus(); // одразу наступний варіант
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.options.isNotEmpty)
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final o in widget.options)
            InputChip(
              label: Text(o, style: TextStyle(color: AppColors.text, fontSize: 13)),
              backgroundColor: AppColors.darkBtn,
              side: BorderSide(color: AppColors.hive.withValues(alpha: 0.4)),
              deleteIconColor: AppColors.textMuted,
              onDeleted: () => widget.onChanged([...widget.options]..remove(o)),
            ),
        ]),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _ctrl,
            focusNode: _focus,
            style: TextStyle(color: AppColors.text),
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
                isDense: true,
                hintText: tr.optionAddHint,
                enabledBorder: widget.error ? redFieldBorder() : null,
                focusedBorder: widget.error ? redFieldBorder() : null),
            onSubmitted: (_) => _add(),
          ),
        ),
        IconButton(
          tooltip: tr.optionAdd,
          icon: Icon(TablerIcons.plus, color: AppColors.create),
          onPressed: _add,
        ),
      ]),
    ]);
  }
}

/// Червона рамка поля введення - «так не можна».
OutlineInputBorder redFieldBorder() => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: AppColors.danger, width: 2.5),
    );
