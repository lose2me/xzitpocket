import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { calendarManager as calendars } from '@kit.CalendarKit';
import { util } from '@kit.ArkTS';

interface Rule {
  unit: number;
  interval: number;
  expire?: number;
  count?: number;
  days?: number[];
  ordinal?: number;
  months?: number[];
  monthDays?: number[];
}

interface CalendarEntry {
  uid: string;
  title: string;
  location: string;
  teacher?: string;
  description?: string;
  rule?: Rule;
  begin: number;
  end: number;
}

interface CalendarPlan {
  alarm: number | null;
  kind?: string;
  events: CalendarEntry[];
}

export class SystemCalendar {
  static async request(context: common.UIAbilityContext): Promise<boolean> {
    const permissions: Permissions[] = ['ohos.permission.READ_CALENDAR', 'ohos.permission.WRITE_CALENDAR'];
    const access = abilityAccessCtrl.createAtManager();
    await access.requestPermissionsFromUser(context, permissions);
    return permissions.every((p: Permissions) =>
      access.checkAccessTokenSync(context.applicationInfo.accessTokenId, p) === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED);
  }

  private static async target(context: common.UIAbilityContext): Promise<calendars.Calendar> {
    const manager = calendars.getCalendarManager(context);
    const name = context.abilityInfo.bundleName + '.schedule';
    const list = await manager.getAllCalendars();
    const found = list.find((c: calendars.Calendar) => c.getAccount().name === name);
    if (found) return found;
    const account: calendars.CalendarAccount = {
      name: name, type: calendars.CalendarType.LOCAL, displayName: context.resourceManager.getStringSync($r('app.string.EntryAbility_label').id)
    };
    return manager.createCalendar(account);
  }

  private static async marked(calendar: calendars.Calendar, prefix: string): Promise<number[]> {
    // An explicit filter is required on some CalendarKit releases to pass a
    // field projection. Read only our identifiers, not titles or meeting data.
    const filter = calendars.EventFilter.filterByTime(0, 7289654400000);
    const events = await calendar.getEvents(filter, ['id', 'identifier']);
    const ids: number[] = [];
    events.forEach((e: calendars.Event) => {
      if (e.id !== undefined && e.identifier?.startsWith(prefix)) ids.push(e.id);
    });
    return ids;
  }

  private static recurrence(rule: Rule): calendars.RecurrenceRule {
    let unit: calendars.RecurrenceFrequency;
    switch (rule.unit) {
      case 1: unit = calendars.RecurrenceFrequency.DAILY; break;
      case 2: unit = calendars.RecurrenceFrequency.WEEKLY; break;
      case 3:
      case 4: unit = calendars.RecurrenceFrequency.MONTHLY; break;
      case 5: unit = calendars.RecurrenceFrequency.YEARLY; break;
      default: throw new Error('Invalid recurrence');
    }
    const result: calendars.RecurrenceRule = {recurrenceFrequency: unit, interval: rule.interval};
    if (rule.expire !== undefined) result.expire = rule.expire;
    if (rule.count !== undefined) result.count = rule.count;
    if (rule.days) {
      result.daysOfWeek = rule.days;
      if (rule.unit === 4) result.weeksOfMonth = rule.days.map((): number => rule.ordinal ?? 1);
    }
    if (rule.unit === 3) result.daysOfMonth = rule.monthDays;
    if (rule.unit === 5) {
      const months: number[] = [];
      const days: number[] = [];
      for (let month of rule.months ?? []) {
        for (let day of rule.monthDays ?? []) {
          months.push(month);
          days.push(day);
        }
      }
      result.monthsOfYear = months;
      result.daysOfMonth = days;
    }
    return result;
  }

  static async replace(context: common.UIAbilityContext, raw: string): Promise<number> {
    const plan = JSON.parse(raw) as CalendarPlan;
    const agenda = plan.kind === 'agenda';
    if ((!agenda && plan.events.length < 1) || plan.events.length > 30000) throw new Error('Invalid event count');
    const calendar = await SystemCalendar.target(context);
    const owner = agenda ? 'nexio-schedule://agenda/' : 'nexio-schedule://class/';
    const previous = await SystemCalendar.marked(calendar, owner);
    const prefix = owner + util.generateRandomUUID() + '/';
    const events = plan.events.map((item: CalendarEntry): calendars.Event => {
      if (item.end <= item.begin) throw new Error('Invalid event interval');
      const location: calendars.Location = {location: item.location};
      const event: calendars.Event = {
        title: item.title, type: calendars.EventType.NORMAL, location: location,
        description: agenda ? item.description : item.teacher, identifier: prefix + item.uid,
        startTime: item.begin, endTime: item.end
      };
      if (agenda && item.rule) event.recurrenceRule = SystemCalendar.recurrence(item.rule);
      event.reminderTime = !agenda && plan.alarm !== null ? [plan.alarm] : [];
      return event;
    });
    try {
      for (let i = 0; i < events.length; i += 100) {
        await calendar.addEvents(events.slice(i, i + 100));
      }
      const written = await SystemCalendar.marked(calendar, prefix);
      if (written.length !== events.length) throw new Error('Incomplete calendar write');
    } catch (err) {
      const staged = await SystemCalendar.marked(calendar, prefix);
      if (staged.length > 0) await calendar.deleteEvents(staged);
      throw err as Error;
    }
    if (previous.length > 0) await calendar.deleteEvents(previous);
    return events.length;
  }
}
