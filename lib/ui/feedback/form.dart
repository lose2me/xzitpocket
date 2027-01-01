import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import '../../data/feedback.dart';
import '../bundled_animation.dart';
import '../kit.dart';
import 'filter.dart';
import 'history.dart';

/// Match the API's UTF-16 limit without splitting user-perceived characters.
class _FieldLimit extends TextInputFormatter {
  _FieldLimit(this.limit);
  final int limit;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue value,
  ) {
    if (value.text.length <= limit || !value.composing.isCollapsed) {
      return value;
    }
    int length = 0;
    for (final cluster in value.text.characters) {
      if (length + cluster.length > limit) break;
      length += cluster.length;
    }
    return value.replaced(TextRange(start: length, end: value.text.length), '');
  }
}

class FeedbackForm extends StatefulWidget {
  const FeedbackForm({super.key, required this.client});
  final FeedbackClient client;
  @override
  State<FeedbackForm> createState() => _FeedbackFormState();
}

class _FeedbackFormState extends State<FeedbackForm> {
  final title = TextEditingController();
  final text = TextEditingController();
  final email = TextEditingController();
  FeedbackKind kind = FeedbackKind.bug;
  String? submitted;
  bool busy = false;
  bool invalid = false;
  late final profile = widget.client.session.profile();

  @override
  void dispose() {
    title.dispose();
    text.dispose();
    email.dispose();
    super.dispose();
  }

  void history({bool roadmap = false}) =>
      context.push(FeedbackHistory(client: widget.client, roadmap: roadmap));

  Future<void> send() async {
    if (busy) return;
    if (!FeedbackClient.validEmail(email.text)) {
      setState(() => invalid = true);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => busy = true);
    try {
      final id = await widget.client.submit(
        kind: kind,
        title: title.text,
        content: text.text,
        email: email.text,
        locale: locales[Strings.of(context)].toLanguageTag(),
      );
      if (!mounted) return;
      setState(() => submitted = id.isEmpty ? '—' : id);
    } on Exception {
      if (mounted) context.toast('提交失败，请重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void reset() {
    title.clear();
    text.clear();
    email.clear();
    setState(() {
      invalid = false;
      submitted = null;
    });
  }

  Widget field(
    String hint,
    TextEditingController controller,
    int limit, {
    bool body = false,
    bool mail = false,
  }) {
    final error = mail && invalid;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.ink.withValues(alpha: context.dark ? .10 : .032),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(20),
          side: error ? const BorderSide(color: Colors.red) : BorderSide.none,
        ),
      ),
      child: TextField(
        readOnly: busy,
        controller: controller,
        minLines: body ? 6 : 1,
        maxLines: body ? 10 : 1,
        style: TextStyle(color: context.ink, fontSize: 17, height: 1.36),
        keyboardType: body
            ? TextInputType.multiline
            : mail
            ? TextInputType.emailAddress
            : TextInputType.text,
        textInputAction: body
            ? TextInputAction.newline
            : mail
            ? TextInputAction.done
            : TextInputAction.next,
        onChanged: mail
            ? (v) {
                if (invalid && FeedbackClient.validEmail(v)) {
                  setState(() => invalid = false);
                }
              }
            : null,
        inputFormatters: [_FieldLimit(limit)],
        decoration: InputDecoration(
          hintText: context.tr(hint),
          hintMaxLines: body ? 10 : 2,
          hintStyle: TextStyle(color: context.actionColor),
          isDense: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: body ? 16 : 17,
          ),
          errorText: error ? context.tr('邮箱格式看起来不对') : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final id = submitted;
    if (id != null) {
      return PageShell(
        '应用内反馈',
        children: [
          NexioCard(
            padding: const EdgeInsets.all(12),
            children: [
              Center(
                child: LottieBuilder(
                  lottie: BundledAnimation('feedback_success'),
                  width: 120,
                  height: 120,
                  delegates: LottieDelegates(
                    values: [
                      ValueDelegate.color(const ['**'], value: context.accent),
                      ValueDelegate.strokeColor(const [
                        '**',
                      ], value: context.accent),
                      ValueDelegate.strokeColor(const [
                        'check contornos',
                        '**',
                      ], value: Theme.of(context).colorScheme.onPrimary),
                    ],
                  ),
                  repeat: false,
                  frameRate: FrameRate.max,
                  controller: MediaQuery.disableAnimationsOf(context)
                      ? kAlwaysCompleteAnimation
                      : null,
                ),
              ),
              Text(
                context.tr('已收到你的反馈'),
                style: barTitle,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                context.tr('处理进展会同步到开发进度页'),
                style: TextStyle(fontSize: 14, color: context.summaryColor),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                context.fmt('单号 %s', [id]),
                style: TextStyle(fontSize: 14, color: context.summaryColor),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: NexioButton(
                      context.tr('查看我的反馈'),
                      flat: true,
                      onPressed: () => history(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: NexioButton(
                      context.tr('查看开发进度'),
                      flat: true,
                      onPressed: () => history(roadmap: true),
                    ),
                  ),
                ],
              ),
              gap,
              NexioButton(
                context.tr('再写一条'),
                primary: false,
                flat: true,
                onPressed: context.withHaptic(Haptic.tap, reset),
              ),
            ],
          ),
        ],
      );
    }
    return PageShell(
      '应用内反馈',
      pinnedSliver: FeedbackFilter(
        [for (final k in FeedbackKind.values) k.label],
        kind.index,
        (i) {
          if (!busy) setState(() => kind = FeedbackKind.values[i]);
        },
      ),
      contentTop: 26,
      floatingBottom: true,
      bottom: ValueListenableBuilder(
        valueListenable: text,
        builder: (c, v, _) => NexioButton(
          c.tr(busy ? '提交中…' : '提交'),
          color: v.text.trim().length < 5 || busy
              ? Color.lerp(c.accent, c.bg, .14)
              : null,
          foregroundColor: Theme.of(c).colorScheme.onPrimary,
          onPressed: c.withHaptic(
            Haptic.tap,
            v.text.trim().length >= 5 && !busy ? send : null,
          ),
        ),
      ),
      children: [
        field('标题（可选）', title, FeedbackClient.maxTitle),
        const SizedBox(height: 10),
        field(
          '请详细描述您遇到的问题：\n1. 打开了某个页面或功能\n2. 执行某个操作遇到了什么问题\n3. 其他附加描述',
          text,
          FeedbackClient.maxContent,
          body: true,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8, right: 8),
          child: ValueListenableBuilder(
            valueListenable: text,
            builder: (c, v, _) => Text(
              c.fmt('%d / %d', [v.text.length, FeedbackClient.maxContent]),
              style: TextStyle(
                color: c.summaryColor,
                fontSize: 12,
                height: 1.05,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ),
        gap,
        field('邮箱（可选）', email, FeedbackClient.maxEmail, mail: true),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: NexioPress(
            onTap: busy ? null : () => history(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                '${context.tr('查看我的反馈')} ›',
                style: TextStyle(color: context.accent, fontSize: 13),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(left: 8),
          child: FutureBuilder<Json>(
            future: profile,
            builder: (c, s) {
              final v = s.data;
              if (v == null) {
                return s.hasError
                    ? Text(c.tr('无法获取设备标识'))
                    : const SizedBox.shrink();
              }
              final platform = switch (v.str('platform')) {
                'android' => 'Android',
                'ios' => 'iOS',
                _ => '',
              };
              return Text(
                [
                  'v${v.str('app_version')}',
                  platform,
                  v.str('os_version'),
                  v.str('device_model'),
                ].where((s) => s.isNotEmpty).join(' '),
                style: TextStyle(color: c.summaryColor, fontSize: 12),
              );
            },
          ),
        ),
        const SizedBox(height: 36),
      ],
    );
  }
}
