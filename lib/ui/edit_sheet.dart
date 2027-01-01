import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'kit.dart';

class EditSheet extends StatelessWidget {
  const EditSheet(
    this.title, {
    required this.onSave,
    required this.child,
    super.key,
  });

  final String title;
  final VoidCallback? onSave;
  final Widget child;

  @override
  Widget build(BuildContext context) => SheetFrame(
    title,
    trailing: PageAction(
      NexioSymbol.ok,
      '保存',
      context.withHaptic(Haptic.confirm, onSave),
      size: 25,
    ),
    child: child,
  );
}

/// Full-width sheet with fixed controls above the scrollable content.
class SheetFrame extends StatelessWidget {
  const SheetFrame(this.title, {required this.child, this.trailing, super.key});

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final dark = context.dark;
    final material = context.glass;
    // A sheet blurs the page without a refracting rim. Flutter samples
    // through the modal scrim, so lift the light surface to compensate.
    final surface = material == GlassMaterial.solid
        ? (dark ? const Color(0xff1e1e1e) : const Color(0xfff2f2f2))
        : (dark ? const Color(0xcc1e1e1e) : const Color(0xc7ffffff));
    return SoftGlass(
      radius: 36,
      roundBottom: false,
      blur: 24,
      refraction: 0,
      rim: false,
      trackPointer: false,
      shadow: false,
      material: material,
      tint: surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
            height: 4,
            width: 46,
            decoration: BoxDecoration(
              color: context.ink.withValues(alpha: .22),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: SizedBox(
              height: 52,
              child: Row(
                children: [
                  if (trailing != null)
                    PageAction(
                      NexioSymbol.close,
                      '取消',
                      () => Navigator.maybePop(context),
                    ),
                  Expanded(
                    child: Text(
                      context.tr(title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: heading,
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          ),
          Flexible(child: child),
        ],
      ),
    );
  }
}

class EditForm extends StatelessWidget {
  const EditForm({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    dragStartBehavior: DragStartBehavior.down,
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    physics: MiuixBounce.fromDown,
    padding: EdgeInsets.fromLTRB(
      16,
      6,
      16,
      MediaQuery.paddingOf(context).bottom + 6,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class DeleteAction extends StatelessWidget {
  const DeleteAction(this.title, this.message, this.onConfirm, {super.key});
  final String title, message;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: DeleteButton('删除', () async {
        if (await confirm(
              context,
              title,
              message,
              ok: '删除',
              destructive: true,
            ) &&
            context.mounted) {
          onConfirm();
        }
      }),
    );
  }
}

class DeleteButton extends StatelessWidget {
  const DeleteButton(this.label, this.onTap, {super.key, this.background});
  final Color? background;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const danger = Color(0xfff44336);
    return NexioPress(
      onTap: context.withHaptic(Haptic.confirm, onTap),
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        decoration: ShapeDecoration(
          color: background ?? context.ink.withValues(alpha: .04),
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const NexioIcon(NexioSymbol.delete, color: danger, size: 20),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                context.tr(label),
                style: heading.copyWith(
                  color: danger,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
