import '../kit.dart';

Color _textColor(BuildContext context) =>
    MediaQuery.highContrastOf(context) ? context.ink : context.actionColor;

class PolicyHeader extends StatelessWidget {
  const PolicyHeader(this.title, this.subtitle, {super.key});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 14, bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            context.tr(title),
            style: TextStyle(
              fontSize: 24,
              height: 1.33,
              letterSpacing: 0,
              fontWeight: FontWeight.w600,
              color: context.ink,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 13,
            height: 1.35,
            letterSpacing: 0,
            color: _textColor(context),
          ),
        ),
      ],
    ),
  );
}

class PolicySection extends StatelessWidget {
  const PolicySection(this.title, {super.key, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: NexioCard(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
      children: [
        Semantics(
          header: true,
          child: Text(
            context.tr(title),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 17,
              height: 1.3,
              letterSpacing: 0,
              color: context.ink,
            ),
          ),
        ),
        const SizedBox(height: 17),
        for (final child in children)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DefaultTextStyle(
              style: TextStyle(
                fontSize: 14,
                height: 23 / 14,
                color: _textColor(context),
              ),
              child: child,
            ),
          ),
      ],
    ),
  );
}

class PolicyNote extends StatelessWidget {
  const PolicyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    decoration: ShapeDecoration(
      shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(12)),
      color: context.accent.withValues(alpha: .08),
    ),
    padding: const EdgeInsets.all(16),
    child: Text(
      context.tr(text),
      style: const TextStyle(fontSize: 13, height: 22 / 13),
    ),
  );
}
