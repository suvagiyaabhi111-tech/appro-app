import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../logic/format.dart';
import '../models/models.dart';
import 'scope.dart';
import 'theme.dart';

/// Rust header with the gold line under it, as in the APPRO logo.
class AppHeader extends StatelessWidget implements PreferredSizeWidget {
  const AppHeader({super.key, this.title, this.subtitle, this.trailingText, this.brand = false, this.actions = const [], this.bottom});

  final String? title;
  final String? subtitle;

  /// Small text on the right, e.g. "3 materials".
  final String? trailingText;

  /// Shows the APPRO wordmark instead of a title.
  final bool brand;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;

  static const double _barHeight = 72;

  @override
  Size get preferredSize => Size.fromHeight(_barHeight + 4 + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final titleStyle = Theme.of(context).textTheme.titleLarge!.copyWith(color: Colors.white);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: headerOverlayStyle,
      child: Material(
        color: AppColors.rust,
        child: SafeArea(
          bottom: false,
          child: Container(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.gold, width: 4)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: _barHeight,
                  child: Row(
                    children: [
                      if (canPop)
                        IconButton(
                          tooltip: context.t.back,
                          color: Colors.white,
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.chevron_left, size: 30),
                        )
                      else
                        const SizedBox(width: 20),
                      Expanded(
                        child: brand
                            ? Semantics(
                                header: true,
                                label: 'APPRO',
                                child: const ExcludeSemantics(child: Text('APPRO', style: wordmarkStyle)),
                              )
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Semantics(
                                    header: true,
                                    child: Text(title ?? '', style: titleStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ),
                                  if (subtitle != null)
                                    Text(
                                      subtitle!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: AppColors.goldSoft, fontSize: 14, height: 1.3),
                                    ),
                                ],
                              ),
                      ),
                      if (trailingText != null)
                        Flexible(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Text(
                              trailingText!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: AppColors.goldSoft, fontSize: 15),
                            ),
                          ),
                        ),
                      ...actions,
                      SizedBox(width: actions.isEmpty ? 20 : 4),
                    ],
                  ),
                ),
                ?bottom,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// White text button for the header, e.g. the language switch.
class HeaderTextButton extends StatelessWidget {
  const HeaderTextButton({super.key, required this.label, required this.onPressed, this.tooltip});

  final String label;
  final VoidCallback onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = TextButton(
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Color(0x99FFFFFF)),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(48, 40),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      onPressed: onPressed,
      child: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(0, 20, 0, 8)});

  final String text;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A white card with the light brand border.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.color = Colors.white,
    this.borderColor = AppColors.line,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.all(Radius.circular(12)),
      side: BorderSide(color: borderColor),
    );
    return Material(
      color: color,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
    );
  }
}

/// Rows inside one card, with lines between them.
class CardList extends StatelessWidget {
  const CardList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        side: BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16), children[i]],
        ],
      ),
    );
  }
}

/// One row in a [CardList]: title and subtitle on the left, a value on the right.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.valueColor,
    this.leading,
    this.onTap,
    this.chevron = false,
    this.below,
  });

  final String title;
  final String? subtitle;
  final String? value;
  final Color? valueColor;
  final Widget? leading;
  final VoidCallback? onTap;
  final bool chevron;

  /// Extra content under the row, e.g. a warning.
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: textTheme.titleSmall),
                    if (subtitle != null) Text(subtitle!, style: textTheme.bodySmall),
                  ],
                ),
              ),
              if (value != null)
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(value!, style: textTheme.titleSmall!.copyWith(fontSize: 17, color: valueColor ?? AppColors.ink)),
                ),
              if (chevron)
                const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: Icon(Icons.chevron_right, color: AppColors.muted),
                ),
            ],
          ),
          if (below != null) Padding(padding: const EdgeInsets.only(top: 8), child: below),
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(onTap: onTap, child: row);
  }
}

enum NoteTone { info, warning, success, gold, lock }

/// A coloured box with an icon and a short text.
class NoteBox extends StatelessWidget {
  const NoteBox({super.key, required this.text, this.tone = NoteTone.info, this.title, this.child});

  final String text;
  final String? title;
  final NoteTone tone;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, IconData icon) = switch (tone) {
      NoteTone.info => (AppColors.note, AppColors.rustDark, Icons.info_outline),
      NoteTone.warning => (AppColors.redSoft, AppColors.red, Icons.warning_amber_rounded),
      NoteTone.success => (AppColors.greenSoft, AppColors.green, Icons.check_circle_outline),
      NoteTone.gold => (AppColors.goldSoft, AppColors.rustDark, Icons.inbox_outlined),
      NoteTone.lock => (AppColors.note, AppColors.rustDark, Icons.lock_outline),
    };
    return Container(
      decoration: BoxDecoration(color: bg, borderRadius: const BorderRadius.all(Radius.circular(12))),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 20, color: fg),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(
                    title!,
                    style: TextStyle(fontWeight: FontWeight.w700, color: fg == AppColors.rustDark ? AppColors.ink : fg, fontSize: 16),
                  ),
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 15,
                    color: tone == NoteTone.warning || tone == NoteTone.success ? fg : AppColors.ink,
                    height: 1.4,
                  ),
                ),
                ?child,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The sticky area at the bottom of a screen with its main buttons.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cream,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Row(
            children: [
              for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: children[i])],
            ],
          ),
        ),
      ),
    );
  }
}

/// A full-width button that shows a spinner while its action runs.
class ActionButton extends StatefulWidget {
  const ActionButton({super.key, required this.label, required this.onPressed, this.outlined = false, this.icon});

  final String label;

  /// Null disables the button.
  final Future<void> Function()? onPressed;
  final bool outlined;
  final IconData? icon;

  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy || widget.onPressed == null) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !_busy;
    final child = _busy
        ? SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: widget.outlined ? AppColors.rust : Colors.white),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[Icon(widget.icon, size: 20), const SizedBox(width: 8)],
              Flexible(child: Text(widget.label, textAlign: TextAlign.center)),
            ],
          );
    if (widget.outlined) {
      return OutlinedButton(onPressed: enabled ? _run : null, child: child);
    }
    return FilledButton(
      onPressed: enabled ? _run : null,
      style: _busy ? FilledButton.styleFrom(disabledBackgroundColor: AppColors.rust) : null,
      child: child,
    );
  }
}

/// A small coloured label, e.g. "Waiting" or "Confirmed".
class StatusChip extends StatelessWidget {
  const StatusChip(this.text, {super.key, this.color = AppColors.muted, this.background = AppColors.chip});

  factory StatusChip.forHandIn(BuildContext context, HandInStatus status) {
    final t = context.t;
    return switch (status) {
      HandInStatus.waiting => StatusChip(t.statusWaiting, color: AppColors.amber, background: AppColors.amberSoft),
      HandInStatus.confirmed => StatusChip(t.statusConfirmed, color: AppColors.green, background: AppColors.greenSoft),
      HandInStatus.rejected => StatusChip(t.statusRejected, color: AppColors.red, background: AppColors.redSoft),
    };
  }

  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: background, borderRadius: const BorderRadius.all(Radius.circular(999))),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700, height: 1.3),
      ),
    );
  }
}

/// Issued / Returned / Pending side by side.
class StatRow extends StatelessWidget {
  const StatRow({super.key, required this.items});

  /// Label, value, and whether the value is the one to look at.
  final List<(String, String, bool)> items;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              decoration: BoxDecoration(
                color: items[i].$3 ? AppColors.goldSoft : AppColors.chip,
                borderRadius: const BorderRadius.all(Radius.circular(10)),
              ),
              child: Column(
                children: [
                  Text(
                    items[i].$1,
                    style: const TextStyle(fontSize: 14, color: AppColors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    items[i].$2,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: items[i].$3 ? AppColors.rust : AppColors.ink),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A big number with its unit, e.g. "190 pcs".
class BigNumber extends StatelessWidget {
  const BigNumber(this.value, this.unit, {super.key, this.color = AppColors.rust, this.size = 34});

  final String value;
  final String unit;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: value,
            style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: color, height: 1.15),
          ),
          TextSpan(
            text: ' $unit',
            style: TextStyle(fontSize: size * 0.5, fontWeight: FontWeight.w600, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

/// "before → after" with an arrow icon (the font has no arrow glyph).
class ChangeLine extends StatelessWidget {
  const ChangeLine({super.key, required this.label, required this.before, required this.after, this.afterColor});

  final String label;
  final String before;
  final String after;
  final Color? afterColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),
          const SizedBox(width: 12),
          Text(before, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Icon(Icons.arrow_forward, size: 16, color: AppColors.muted),
          ),
          Text(
            after,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: afterColor ?? AppColors.ink),
          ),
        ],
      ),
    );
  }
}

/// A label above a field.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.help});

  final String text;
  final String? help;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: Theme.of(context).textTheme.labelMedium),
          if (help != null) Text(help!, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// Grey chip used as a prefix (₹) or suffix (kg, pcs) inside a text field.
class _FieldChip extends StatelessWidget {
  const _FieldChip(this.text, {required this.leading});

  final String text;
  final bool leading;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.only(right: leading ? 10 : 0, left: leading ? 0 : 10),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.chip,
        border: Border(
          right: leading ? const BorderSide(color: AppColors.line) : BorderSide.none,
          left: leading ? BorderSide.none : const BorderSide(color: AppColors.line),
        ),
        borderRadius: leading
            ? const BorderRadius.horizontal(left: Radius.circular(9))
            : const BorderRadius.horizontal(right: Radius.circular(9)),
      ),
      child: Center(
        widthFactor: 1,
        child: Text(
          text,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.muted),
        ),
      ),
    );
  }
}

/// Text field for an amount in rupees.
class MoneyField extends StatelessWidget {
  const MoneyField({super.key, required this.controller, this.hint, this.onChanged, this.autofocus = false, this.semanticLabel});

  final TextEditingController controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      onChanged: onChanged,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      decoration: InputDecoration(
        hintText: hint,
        labelText: semanticLabel,
        floatingLabelBehavior: FloatingLabelBehavior.never,
        prefixIcon: const _FieldChip('₹', leading: true),
        prefixIconConstraints: const BoxConstraints(minHeight: 48, minWidth: 0),
      ),
    );
  }
}

/// Text field for a quantity with its unit after it.
class QuantityField extends StatelessWidget {
  const QuantityField({
    super.key,
    required this.controller,
    required this.unit,
    this.decimal = true,
    this.onChanged,
    this.hint,
    this.autofocus = false,
    this.semanticLabel,
  });

  final TextEditingController controller;
  final String unit;
  final bool decimal;
  final ValueChanged<String>? onChanged;
  final String? hint;
  final bool autofocus;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      onChanged: onChanged,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [FilteringTextInputFormatter.allow(decimal ? RegExp(r'[0-9.]') : RegExp(r'[0-9]'))],
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      decoration: InputDecoration(
        hintText: hint,
        labelText: semanticLabel,
        floatingLabelBehavior: FloatingLabelBehavior.never,
        suffixIcon: _FieldChip(unit, leading: false),
        suffixIconConstraints: const BoxConstraints(minHeight: 48, minWidth: 0),
      ),
    );
  }
}

/// A number with − and + buttons, and the number typed in the middle.
class StepperField extends StatefulWidget {
  const StepperField({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max,
    this.step = 1,
    this.decimal = false,
    this.label,
    this.suffix,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double? max;
  final double step;
  final bool decimal;

  /// Read by screen readers for the field.
  final String? label;

  /// Unit shown after the field, e.g. "pcs".
  final String? suffix;

  @override
  State<StepperField> createState() => _StepperFieldState();
}

class _StepperFieldState extends State<StepperField> {
  late final TextEditingController _controller = TextEditingController(text: _text(widget.value));

  String _text(double v) => widget.decimal ? trimNumber(v).replaceAll(',', '') : v.round().toString();

  double _clamp(double v) {
    var r = v < widget.min ? widget.min : v;
    if (widget.max != null && r > widget.max!) r = widget.max!;
    return r;
  }

  @override
  void didUpdateWidget(StepperField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final typed = widget.decimal ? parseDecimal(_controller.text) : parseCount(_controller.text)?.toDouble();
    if (typed == null || (typed - widget.value).abs() > 1e-9) {
      if (!(typed == null && widget.value == 0 && _controller.text.isEmpty)) {
        _controller.value = TextEditingValue(
          text: _text(widget.value),
          selection: TextSelection.collapsed(offset: _text(widget.value).length),
        );
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _bump(double delta) {
    final next = _clamp(((widget.value + delta) * 1000).roundToDouble() / 1000);
    widget.onChanged(next);
  }

  void _typed(String text) {
    final parsed = widget.decimal ? parseDecimal(text) : parseCount(text)?.toDouble();
    final value = _clamp(parsed ?? 0);
    if (parsed != null && value != parsed) {
      final fixed = _text(value);
      _controller.value = TextEditingValue(
        text: fixed,
        selection: TextSelection.collapsed(offset: fixed.length),
      );
    }
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final canDown = widget.value > widget.min;
    final canUp = widget.max == null || widget.value < widget.max!;
    return Row(
      children: [
        _StepButton(icon: Icons.remove, tooltip: t.decrease, onPressed: canDown ? () => _bump(-widget.step) : null),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: _controller,
            onChanged: _typed,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
            inputFormatters: [FilteringTextInputFormatter.allow(widget.decimal ? RegExp(r'[0-9.]') : RegExp(r'[0-9]'))],
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
              labelText: widget.label,
              floatingLabelBehavior: FloatingLabelBehavior.never,
              suffixText: widget.suffix,
              suffixStyle: const TextStyle(fontSize: 15, color: AppColors.muted, fontWeight: FontWeight.w600),
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _StepButton(icon: Icons.add, tooltip: t.increase, onPressed: canUp ? () => _bump(widget.step) : null),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      height: 52,
      child: IconButton.outlined(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          foregroundColor: AppColors.rust,
          backgroundColor: Colors.white,
          disabledForegroundColor: AppColors.line,
          side: BorderSide(color: onPressed == null ? AppColors.line : AppColors.rust, width: 2),
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
        ),
        icon: Icon(icon, size: 26),
      ),
    );
  }
}

/// A field that shows a date and opens the date picker.
class DateField extends StatelessWidget {
  const DateField({super.key, required this.value, required this.onChanged, required this.label});

  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    return Semantics(
      button: true,
      label: '$label, ${fullDate(value, lang)}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        onTap: () async {
          final now = DateTime.now();
          final picked = await showDatePicker(
            context: context,
            initialDate: value,
            firstDate: DateTime(now.year - 3),
            lastDate: DateTime(now.year, now.month, now.day).add(const Duration(days: 1)),
          );
          if (picked != null) onChanged(picked);
        },
        child: InputDecorator(
          decoration: const InputDecoration(suffixIcon: Icon(Icons.calendar_today_outlined, size: 20, color: AppColors.muted)),
          child: Text(fullDate(value, lang), style: const TextStyle(fontSize: 17), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }
}

/// A round letter for a person.
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 44});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: AppColors.goldSoft, shape: BoxShape.circle),
        child: Text(
          letter,
          style: TextStyle(fontSize: size * 0.45, fontWeight: FontWeight.w700, color: AppColors.rust),
        ),
      ),
    );
  }
}

/// Two choices as big tappable boxes, e.g. ગુજરાતી / English.
class ChoiceBoxes<T> extends StatelessWidget {
  const ChoiceBoxes({super.key, required this.options, required this.value, required this.onChanged});

  final List<(T, String)> options;
  final T value;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: _choice(context, options[i]))],
      ],
    );
  }

  Widget _choice(BuildContext context, (T, String) option) {
    final selected = option.$1 == value;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(10)),
          side: BorderSide(color: selected ? AppColors.rust : AppColors.border, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: const BorderRadius.all(Radius.circular(10)),
          onTap: onChanged == null ? null : () => onChanged!(option.$1),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    color: selected ? AppColors.rust : AppColors.border,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(option.$2, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Muted text for an empty list.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Text(text, style: const TextStyle(color: AppColors.muted, fontSize: 15)),
    );
  }
}

/// Page padding used by every screen's list.
const EdgeInsets pagePadding = EdgeInsets.fromLTRB(20, 8, 20, 24);

/// A spinner with "Loading…", for detail that is still arriving.
class LoadingBody extends StatelessWidget {
  const LoadingBody({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(context.t.loadingData, style: const TextStyle(fontSize: 16, color: AppColors.muted)),
        ],
      ),
    );
  }
}

/// The logo on rust with a spinner, like the phone's start-up screen. Shown
/// while a saved sign-in is checked and the first data arrives.
class StartScreen extends StatelessWidget {
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: headerOverlayStyle,
      child: Scaffold(
        backgroundColor: AppColors.rust,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                label: 'APPRO',
                image: true,
                child: Image.asset('assets/images/appro_logo.png', width: 230, excludeFromSemantics: true),
              ),
              const SizedBox(height: 32),
              Semantics(
                label: context.t.loadingData,
                child: const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: AppColors.gold, strokeWidth: 3)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks a yes/no question. Returns true when the person says yes.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String yes,
  bool danger = false,
}) async {
  final t = context.t;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(t.cancel)),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: AppColors.red) : null,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return result ?? false;
}
