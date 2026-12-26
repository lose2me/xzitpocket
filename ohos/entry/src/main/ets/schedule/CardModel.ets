import { DisplayData, DisplayOptions, Lesson } from './Plan';

export interface Tile {
  name: string;
  detail: string;
  accent: string;
}

export interface CardData {
  twoDays: boolean;
  compact: boolean;
  advance: boolean;
  today: string;
  tomorrow: string;
  empty: string;
  first: Tile[];
  firstTotal: number;
  second: Tile[];
  secondTotal: number;
  theme: number;
  scale: number;
  alpha: number;
  image: string;
  hiddenPhoto: boolean;
  ink: string;
  formImages?: Record<string, number>;
}

export interface CardProjection {
  content: CardData;
  refreshMinutes: number;
}

function dateLabel(d: Date): string {
  return (d.getMonth() + 1) + '/' + d.getDate();
}

interface DayItems {
  rows: Tile[];
  total: number;
}

function dayCards(events: Lesson[], options: DisplayOptions, date: Date, now: number,
  today: boolean, nextOnly: boolean): DayItems {
  const items: DayItems = { rows: [], total: 0 };
  const capacity = nextOnly ? 1 : 5;
  const day = date.toDateString();
  for (const event of events) {
    if (event.end <= now && (nextOnly || options.hideFinished !== false)) continue;
    const same = new Date(event.begin).toDateString() === day;
    if (!same && !(today && event.begin <= now && event.end > now)) continue;
    items.total++;
    if (items.rows.length >= capacity) continue;
    const active = event.course === true && event.begin <= now && now < event.end;
    const teacher = options.teacher === false ? '' : event.teacher;
    const fields = [active ? (options.labels?.inClass ?? '正在上课') : '',
      event.start + '–' + event.finish, event.compactRoom.trim(), teacher.trim()];
    items.rows.push({
      name: event.compactTitle,
      detail: fields.filter((s: string) => s.length > 0).join(' '),
      accent: '#' + (event.color >>> 0).toString(16).padStart(8, '0')
    });
  }
  return items;
}

// Keep the dates local so the next day can be 23 or 25 hours away.
// Only the regular list and single upcoming event advance after the summary.
export function projectCard(data: DisplayData, name: string, now: Date, dark: boolean = false): CardProjection {
  const options = data.widget;
  const events = data.events.filter((e: Lesson) => !e.agenda || options.agenda !== false)
    .sort((a: Lesson, b: Lesson) => a.begin - b.begin);
  const next = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1);
  const midnight = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
  const nextOnly = name === 'TodayWidget';
  const pair = name === 'TodayTomorrowWidget';
  const face = pair ? 'pair' : nextOnly ? 'upcoming' : name === 'CompactWidget' ? 'compact' : 'schedule';
  const style = options.faces?.[face];
  const photo = style?.image ?? '';
  const hidden = dark && photo.length > 0 && style?.hideDarkPhoto === true;
  const ink = style?.ink ?? 0;
  const nowMs = now.getTime();
  const changes: number[] = nextOnly || name === 'ScheduleWidget' ? (options.tomorrowAt ?? []) : [];
  const advance = changes.some((at: number) => at >= midnight && at <= nowMs);

  let boundary = next.getTime();
  for (const time of changes) {
    if (time > nowMs) boundary = Math.min(boundary, time);
  }
  for (const event of events) {
    if (event.course === true && event.begin > nowMs) boundary = Math.min(boundary, event.begin);
    if (event.end > nowMs && (nextOnly || options.hideFinished !== false || event.begin < midnight || event.course === true)) {
      boundary = Math.min(boundary, event.end);
    }
  }
  const tomorrow = (options.labels?.tomorrow ?? '明日') + ' ' + dateLabel(next);
  const first = dayCards(events, options, advance ? next : now, nowMs, !advance, nextOnly);
  const second: DayItems = pair ? dayCards(events, options, next, nowMs, false, false) : { rows: [], total: 0 };
  const target = advance ? next : now;
  const key = target.getFullYear() + '-' + String(target.getMonth()+1).padStart(2, '0') +
    '-' + String(target.getDate()).padStart(2, '0');
  const week = pair ? '' : options.weekTitles?.[key] ?? '';
  const result: CardData = {
    twoDays: pair, compact: nextOnly, advance: advance,
    today: (advance ? tomorrow : (options.labels?.today ?? '今日') + ' ' + dateLabel(now)) + (week ? ' ' + week : ''),
    tomorrow: tomorrow, empty: options.labels?.empty ?? '暂无安排',
    first: first.rows, firstTotal: first.total, second: second.rows, secondTotal: second.total,
    theme: style?.theme ?? options.theme ?? 0,
    image: hidden ? '' : photo,
    hiddenPhoto: hidden,
    ink: hidden ? '#FFFFFF' : ink === 0 ? '' : '#' + (ink >>> 0).toString(16).padStart(8, '0'),
    scale: Math.max(0.8, Math.min(1.5, style?.scale ?? options.scale ?? 1)),
    alpha: Math.max(0, Math.min(1, style?.opacity ?? options.opacity ?? 0.95))
  };
  return { content: result, refreshMinutes: Math.max(5, Math.ceil((boundary - nowMs) / 60000)) };
}
