import '../domain/schedule.dart';
import 'app_theme.dart';
import 'kit.dart';

extension ScheduleItemDisplay on Occurrence {
  Color tintOf(BuildContext context) =>
      agenda?.color == 0 ? context.scheduleAccent : Color(color);

  String seatOf(BuildContext context) {
    final seat = agenda?.seat?.trim() ?? '';
    return seat.isEmpty ? '' : context.fmt('座位 %s', [seat]);
  }
}

/// Paint inside the card's existing clip, including glass and overlap cards.
class AgendaStripe extends StatelessWidget {
  const AgendaStripe({
    super.key,
    required this.color,
    required this.child,
    this.width = 3,
  });

  final Color color;
  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      child,
      Positioned(
        left: 0,
        top: 0,
        bottom: 0,
        width: width,
        child: IgnorePointer(child: ColoredBox(color: color)),
      ),
    ],
  );
}

/// Both notches and the label reveal the surface underneath the ticket.
class ExamTicket extends StatelessWidget {
  const ExamTicket({super.key, required this.tint, this.compact = false});

  final Color tint;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final paper = tint.withValues(alpha: 1);
    final contrast = MediaQuery.highContrastOf(context);
    return ClipPath(
      clipper: const _TicketShape(),
      // Limit the cutout to this small ticket, not the card below it.
      clipBehavior: contrast ? Clip.antiAlias : Clip.antiAliasWithSaveLayer,
      child: ColoredBox(
        color: paper,
        child: Container(
          height: compact ? 14 : 18,
          constraints: BoxConstraints(minWidth: compact ? 30 : 40),
          padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              context.tr('考试'),
              maxLines: 1,
              style: TextStyle(
                fontSize: compact ? 9.5 : 11,
                height: 1.15,
                color: contrast
                    ? readableCourseText(Colors.white, paper)
                    : null,
                foreground: contrast
                    ? null
                    : (Paint()..blendMode = BlendMode.dstOut),
                fontWeight: FontWeight.w800,
                letterSpacing: .5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TicketShape extends CustomClipper<Path> {
  const _TicketShape();

  @override
  Path getClip(Size size) {
    final bounds = Offset.zero & size;
    final r = size.height * .13;
    return Path.combine(
      PathOperation.difference,
      Path()..addRRect(
        RRect.fromRectAndRadius(bounds, Radius.circular(size.height * .2)),
      ),
      Path()
        ..addOval(Rect.fromCircle(center: bounds.centerLeft, radius: r))
        ..addOval(Rect.fromCircle(center: bounds.centerRight, radius: r)),
    );
  }

  @override
  bool shouldReclip(_TicketShape oldClipper) => false;
}
