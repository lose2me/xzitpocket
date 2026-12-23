import 'dart:math' as math;
import 'app_context.dart';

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
    this.top = 22,
    this.destructive = false,
  });
  final VoidCallback? onAccept;
  final String ok;
  final double top;
  final bool destructive;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top),
    child: Row(
      children: [
        Expanded(
          child: NexioButton(
            context.tr('取消'),
            flat: true,
            onPressed: () => Navigator.pop(context),
            primary: false,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: NexioButton(
            context.tr(ok),
            flat: true,
            onPressed: onAccept,
            color: destructive ? Colors.red : null,
          ),
        ),
      ],
    ),
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String description, {
  String ok = '确定',
  bool destructive = false,
}) async =>
    await sheet<bool>(
      context,
      Builder(
        builder: (c) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetTitle(title),
            Text(
              c.tr(description),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, height: 1.45),
            ),
            SheetActions(
              () => Navigator.pop(c, true),
              ok: ok,
              destructive: destructive,
            ),
          ],
        ),
      ),
    ) ??
    false;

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
  return sheet<String>(
    context,
    Builder(
      builder: (c) {
        void submit() {
          final state = field.currentState!;
          if (state.validate()) Navigator.pop(c, state.value!.trim());
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetTitle(title),
            if (description != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  c.tr(description),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, height: 1.45),
                ),
              ),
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
              decoration: InputDecoration(
                counterText: '',
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: c.accent, width: 2),
                  borderRadius: BorderRadius.circular(20),
                ),
                hintText: hint == null ? null : c.tr(hint),
                filled: true,
                fillColor: c.chip,
                border: OutlineInputBorder(
                  borderSide: BorderSide.none,
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onFieldSubmitted: (_) => submit(),
            ),
            SheetActions(submit, ok: ok),
          ],
        );
      },
    ),
  );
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
                ? Icon(Icons.check_rounded, color: c.accent)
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
