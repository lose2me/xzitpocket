import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'app_context.dart';
import 'card_overlay.dart';

Future<T?> sheet<T>(
  BuildContext context,
  Widget child, {
  bool full = false,
  bool dismissible = true,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  barrierColor: Colors.black.withValues(alpha: .18),
  useSafeArea: full,
  isDismissible: dismissible,
  enableDrag: dismissible,
  constraints: BoxConstraints(maxWidth: full ? 690 : 520),
  builder: (c) {
    final inset = MediaQuery.viewInsetsOf(c).bottom;
    final bottom = MediaQuery.viewPaddingOf(c).bottom;
    return AnimatedPadding(
      padding: EdgeInsets.only(bottom: inset),
      duration: const Duration(milliseconds: 170),
      child: full
          ? child
          : Padding(
              padding: EdgeInsets.fromLTRB(12, 12, 12, math.max(12, bottom)),
              child: SoftGlass(
                radius: 38,
                blur: 9,
                refraction: 8,
                material: c.glass,
                tint: c.card.withValues(alpha: c.dark ? .85 : .82),
                child: SingleChildScrollView(
                  physics: bounce,
                  padding: const EdgeInsets.all(24),
                  child: child,
                ),
              ),
            ),
    );
  },
);

class SheetTitle extends StatelessWidget {
  const SheetTitle(this.text, {super.key, this.literal = false});
  final bool literal;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 3, bottom: 18),
    child: Text(
      literal ? text : context.tr(text),
      textAlign: TextAlign.center,
      style: heading,
    ),
  );
}

class SheetActions extends StatelessWidget {
  const SheetActions(
    this.onAccept, {
    super.key,
    this.ok = '确定',
    this.cancel = '取消',
    this.onCancel,
    this.top = 22,
    this.okColor,
  });

  final VoidCallback? onAccept, onCancel;
  final String ok, cancel;
  final double top;

  /// A foreground color uses the neutral background for destructive actions
  /// and dialogs with two equally weighted choices.
  final Color? okColor;

  @override
  Widget build(BuildContext context) {
    final haptic = context.model.prefs.flag('haptic', true);
    Widget action(String label, VoidCallback? run, Color? ink) => Expanded(
      child: NexioButton(
        context.tr(label),
        flat: true,
        primary: ink == null,
        foregroundColor: ink,
        onPressed: run == null
            ? null
            : () {
                if (haptic) HapticFeedback.selectionClick();
                run();
              },
      ),
    );
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Row(
        children: [
          action(cancel, onCancel ?? () => Navigator.pop(context), context.ink),
          const SizedBox(width: 12),
          action(ok, onAccept, okColor),
        ],
      ),
    );
  }
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String description, {
  String ok = '确定',
  bool destructive = false,
}) async =>
    await showCardOverlay<bool>(
      context,
      (c) => DialogPanel(
        title: c.tr(title),
        summary: c.tr(description),
        children: [
          SheetActions(
            () => Navigator.pop(c, true),
            ok: ok,
            top: destructive ? 16 : 30,
            okColor: destructive ? const Color(0xfff44336) : null,
          ),
        ],
      ),
      nested: true,
    ) ??
    false;

class DialogPanel extends StatelessWidget {
  const DialogPanel({
    super.key,
    required this.title,
    this.summary,
    required this.children,
  });
  final String title;
  final String? summary;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => GlassDialog(
    alignment: Alignment.bottomCenter,
    margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: resizeContent(
        context,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: heading.copyWith(fontSize: 18, color: context.ink),
            ),
            gap,
            if (summary != null)
              Text(
                summary!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.45,
                  color: context.ink.withValues(alpha: .82),
                ),
              ),
            ...children,
          ],
        ),
      ),
    ),
  );
}

InputDecoration dialogFieldDecoration(BuildContext c, String? hint) =>
    InputDecoration(
      counterText: '',
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: c.accent, width: 2),
        borderRadius: BorderRadius.circular(20),
      ),
      labelText: hint == null ? null : c.tr(hint),
      floatingLabelStyle: TextStyle(color: c.secondary),
      filled: true,
      fillColor: c.chip,
      border: OutlineInputBorder(
        borderSide: BorderSide.none,
        borderRadius: BorderRadius.circular(14),
      ),
    );

Future<String?> editText(
  BuildContext context,
  String title, {
  String value = '',
  int limit = 50,
  int lines = 1,
  String? hint,
  String? description,
  String ok = '确定',
  String? Function(String)? validate,
  TextInputType? keyboard,
  bool allowEmpty = false,
}) async {
  final field = GlobalKey<FormFieldState<String>>();
  return showCardOverlay<String>(context, (c) {
    void submit() {
      final state = field.currentState!;
      if (state.validate()) Navigator.pop(c, state.value!.trim());
    }

    return DialogPanel(
      title: c.tr(title),
      summary: description == null ? null : c.tr(description),
      children: [
        if (description != null) gap,
        TextFormField(
          key: field,
          initialValue: value,
          validator: (v) {
            final text = (v ?? '').trim();
            if (!allowEmpty && text.isEmpty) return c.tr('不能为空');
            final error = validate?.call(text);
            return error == null ? null : c.tr(error);
          },
          keyboardType: keyboard,
          autofocus: true,
          maxLength: limit,
          minLines: 1,
          maxLines: lines,
          textInputAction: TextInputAction.done,
          decoration: dialogFieldDecoration(c, hint),
          onFieldSubmitted: (_) => submit(),
        ),
        SheetActions(submit, ok: ok, top: 12),
      ],
    );
  }, nested: true);
}

Future<T?> choose<T>(
  BuildContext context,
  String title,
  Map<T, String> options, {
  T? selected,
  bool literalTitle = false,
  bool literalOptions = false,
}) => sheet<T>(
  context,
  Builder(
    builder: (c) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(title, literal: literalTitle),
        for (final e in options.entries)
          NexioTile(
            literalOptions ? e.value : c.tr(e.value),
            onTap: () => Navigator.pop(c, e.key),
            chevron: false,
            trailing: selected == e.key
                ? NexioIcon(NexioSymbol.check, color: c.accent)
                : null,
          ),
        gap,
        NexioButton(
          c.tr('取消'),
          onPressed: () => Navigator.pop(c),
          primary: false,
        ),
      ],
    ),
  ),
);
