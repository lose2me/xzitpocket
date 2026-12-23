part of 'reminder_appearance.dart';

typedef _Label = ({String raw, bool course});

class _Preview extends StatefulWidget {
  const _Preview();
  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  _Label? editing;
  String typed = '', automatic = '';

  // Keep the original order, independent of locale and abbreviations.
  late final items = [
    for (final course in [true, false])
      for (final raw
          in context.read.schedule.allCourses
              .map((item) => (course ? item.name : item.room).trim())
              .where((s) => s.isNotEmpty)
              .toSet())
        (raw: raw, course: course),
  ];

  void commit() {
    final item = editing;
    if (item == null) return;
    editing = null;
    final model = context.read;
    final overrides = object(model.reminderSettings['overrides']);
    final value = typed.trim();
    if (value.isEmpty || value == automatic) {
      if (overrides.remove(item.raw) == null) return;
    } else {
      if (overrides[item.raw] == value) return;
      overrides[item.raw] = value;
    }
    model.updateReminders({'overrides': overrides});
  }

  void finish() {
    if (editing != null) setState(commit);
  }

  Future<void> dictionary() async {
    finish();
    final model = context.read;
    final settings = model.reminderSettings;
    final ai = settings.flag('useAiAliases');
    final key = ai ? 'aiAliases' : 'aliases';
    final edited = await sheet<String>(
      context,
      _Dictionary(ai: ai, value: settings.str(key)),
    );
    if (mounted && edited != null && edited != settings.str(key)) {
      model.updateReminders({key: edited});
    }
  }

  Future<void> reset() async {
    finish();
    final ok = await confirm(
      context,
      '恢复自动精简',
      '清除全部手动改写的简称？',
      destructive: true,
    );
    if (!mounted || !ok) return;
    context.read.updateReminders({'overrides': <String, String>{}});
    context.toast('已全部恢复自动精简');
  }

  @override
  Widget build(BuildContext context) {
    final labels = ShortLabel(
      context.model.reminderSettings,
      Translations.language(Strings.of(context)),
    );
    String shown(_Label item) =>
        item.course ? labels.course(item.raw) : labels.room(item.raw);
    final changes = items.where((row) => row.raw != shown(row)).length;
    final count = labels.overrides.length;

    final header = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 38),
              child: Text(
                context.tr('精简预览'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 18,
                ),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: IconButton(
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                tooltip: context.tr(labels.useAi ? '通知精简缩略语' : '自定义简称'),
                onPressed: dictionary,
                constraints: const BoxConstraints.tightFor(
                  width: 42,
                  height: 42,
                ),
                icon: NexioIcon(
                  NexioSymbol.edit,
                  color: context.secondary,
                  size: 18,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          context.tr('点右侧文本可手动改写'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            color: context.ink.withValues(alpha: .76),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(labels.useAi ? 'AI 精简' : '正则精简'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      context.tr('当前方式'),
                      style: TextStyle(fontSize: 14, color: context.secondary),
                    ),
                  ],
                ),
              ),
              Flexible(
                fit: FlexFit.tight,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$changes / ${items.length} ',
                        style: TextStyle(fontSize: 18, color: context.accent),
                      ),
                      TextSpan(
                        text: context.tr('将被改写'),
                        style: TextStyle(
                          color: context.ink.withValues(alpha: .59),
                        ),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final actions = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gap,
        if (count > 0)
          TextButton(
            onPressed: reset,
            child: Text(context.fmt('恢复自动（%d）', [count])),
          ),
        NexioButton(
          context.tr('完成'),
          flat: true,
          onPressed: () {
            commit();
            Navigator.pop(context);
          },
        ),
      ],
    );
    Widget rows() => Material(
      color: context.chip,
      shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(17)),
      clipBehavior: Clip.antiAlias,
      child: items.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Text(context.tr('课表里还没有课程或地点')),
            )
          : ListView.builder(
              primary: false,
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 3),
              itemCount: items.length,
              itemBuilder: (c, i) {
                final item = items[i];
                final text = shown(item);
                final changed = item.raw != text;
                final color = changed ? context.accent : context.ink;
                return ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 45),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.raw,
                            style: TextStyle(
                              fontSize: 14,
                              color: context.ink.withValues(alpha: .60),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: NexioIcon(
                            NexioSymbol.chevronForward,
                            size: 16,
                            color: changed ? color : context.secondary,
                          ),
                        ),
                        Expanded(
                          child: editing == item
                              ? TextFormField(
                                  key: ValueKey(item),
                                  initialValue: typed,
                                  autofocus: true,
                                  textAlign: TextAlign.end,
                                  maxLength: 30,
                                  style: TextStyle(
                                    color: context.accent,
                                    fontSize: 14,
                                  ),
                                  textInputAction: TextInputAction.done,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    counterText: '',
                                    contentPadding: EdgeInsets.zero,
                                    hintText: automatic,
                                    hintMaxLines: 1,
                                  ),
                                  onChanged: (v) => typed = v,
                                  onTapOutside: (_) => finish(),
                                  onFieldSubmitted: (_) => finish(),
                                )
                              : NexioPress(
                                  onTap: () => setState(() {
                                    commit();
                                    editing = item;
                                    typed = text;
                                    automatic = labels.automatic(
                                      item.raw,
                                      course: item.course,
                                    );
                                  }),
                                  child: Container(
                                    alignment: AlignmentDirectional.centerEnd,
                                    constraints: const BoxConstraints(
                                      minHeight: 37,
                                    ),
                                    child: Text(
                                      text,
                                      textAlign: TextAlign.end,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: color,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
    return PopScope<void>(
      onPopInvokedWithResult: (popped, _) {
        if (popped) commit();
      },
      child: GlassDialog(
        alignment: Alignment.bottomCenter,
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: LayoutBuilder(
            builder: (context, space) {
              final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
              final tight =
                  space.maxHeight < (count > 0 ? 326 : 276) * scale ||
                  space.maxWidth < 220 * scale;
              if (tight) {
                return SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      header,
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: space.maxHeight.clamp(120, 300),
                        ),
                        child: rows(),
                      ),
                      actions,
                    ],
                  ),
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  header,
                  Flexible(child: rows()),
                  actions,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
