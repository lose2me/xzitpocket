import '../domain/special.dart';
import 'card_overlay.dart';
import 'clock_wheel.dart';
import 'kit.dart';
import 'special_band.dart';

Future<Json?> editSpecialBlock(
  BuildContext context,
  Json? block,
  Span initial,
) => showCardOverlay<Json>(context, (_) => _SpecialEditor(block, initial));

class _SpecialEditor extends StatefulWidget {
  const _SpecialEditor(this.block, this.initial);
  final Json? block;
  final Span initial;

  @override
  State<_SpecialEditor> createState() => _SpecialEditorState();
}

class _SpecialEditorState extends State<_SpecialEditor> {
  late final start = ClockWheel(widget.initial.start, step: 5);
  late final end = ClockWheel(widget.initial.end, step: 5);
  late final name = TextEditingController(text: widget.block?.str('name'));
  late List<Json> items = objects(widget.block?['items']);
  bool invalid = false;

  @override
  void dispose() {
    start.dispose();
    end.dispose();
    name.dispose();
    super.dispose();
  }

  void save() {
    if (start.value == end.value) {
      setState(() => invalid = true);
      return;
    }
    Navigator.pop(context, {
      'id': widget.block?['id'] ?? DateTime.now().microsecondsSinceEpoch,
      'name': name.text.trim(),
      'startTime': hm(start.value),
      'endTime': hm(end.value),
      'items': items,
    });
  }

  Future<void> remove() async {
    if (await confirm(
          context,
          '删除特殊课程',
          '确定要删除这条特殊课程吗？\n此操作不可撤销。',
          ok: '删除',
          destructive: true,
        ) &&
        mounted) {
      Navigator.pop(context, <String, dynamic>{});
    }
  }

  Future<void> edit(Json? item) async {
    final changes = await editArrangement(context, items, item);
    if (mounted && changes != null) setState(() => items = changes);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.block != null;
    return GlassDialog.bottom(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: editing ? 40 : 0,
                    vertical: 9,
                  ),
                  child: Text(
                    context.tr(editing ? '编辑特殊课程' : '添加特殊课程'),
                    style: heading.copyWith(fontSize: 18),
                    textAlign: TextAlign.center,
                  ),
                ),
                if (editing)
                  PositionedDirectional(
                    end: 0,
                    child: NexioPress(
                      label: context.tr('删除'),
                      onTap: remove,
                      child: const SizedBox.square(
                        dimension: 40,
                        child: Center(
                          child: NexioIcon(
                            NexioSymbol.delete,
                            size: 23,
                            color: Color(0xfff44336),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            NexioTextField(
              controller: name,
              label: context.tr('特殊课程'),
              inDialog: true,
              textInputAction: TextInputAction.done,
            ),
            const SizedBox(height: 12),
            ClockRangeFields(
              start,
              end,
              agenda: true,
              haptics: context.model.prefs.flag('haptic', true),
            ),
            if (invalid)
              Text(
                context.tr('开始与结束时间不能相同'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red),
              ),
            if (editing) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                child: Text(
                  context.tr('按星期的安排'),
                  style: const TextStyle(fontSize: 15),
                ),
              ),
              NexioButton(
                context.tr(items.isEmpty ? '还没有安排，点这里添加' : '添加安排'),
                primary: false,
                flat: true,
                onPressed: items.expand(blockDays).toSet().length == 7
                    ? null
                    : () => edit(null),
              ),
              for (final item in items)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  decoration: BoxDecoration(
                    color: context.ink.withValues(alpha: .04),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: NexioTile(
                    item.str('name').trim().isEmpty
                        ? context.tr('未命名')
                        : item.str('name'),
                    subtitle: describeDays(context, blockDays(item)),
                    verticalPadding: 10,
                    trailing: const NexioIcon(NexioSymbol.edit, size: 21),
                    onTap: () => edit(item),
                    chevron: false,
                  ),
                ),
            ],
            SheetActions(save, ok: '保存', top: 16),
          ],
        ),
      ),
    );
  }
}
