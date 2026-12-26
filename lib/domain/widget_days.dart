import 'schedule.dart';
import 'values.dart';

/// Decide when the native timeline or course query should switch dates.
/// The two-day widget always shows both calendar days. The small reminder
/// stays on today even after the summary has been sent.
class WidgetDays {
  WidgetDays(Json reminders, Json widget)
    : summary = reminders.flag('enabled') && reminders.flag('tomorrow')
          ? reminders.integer('summary', 1260).clamp(0, 1439)
          : null,
      showAgenda = widget.flag('agenda', true);

  final int? summary;
  final bool showAgenda;

  bool includes(Occurrence event) => showAgenda || event.agenda == null;

  /// Wait for the last visible event. If it ends on another day, keep today
  /// until midnight, then carry the overnight event into the new day.
  DateTime? tomorrowAt(DateTime date, Iterable<Occurrence> events) {
    if (summary == null) return null;
    var at = date.at(summary!);
    for (final e in events) {
      if (includes(e) && e.end.isAfter(at)) at = e.end;
    }
    return at.isBefore(date.addDays(1)) ? at : null;
  }
}
