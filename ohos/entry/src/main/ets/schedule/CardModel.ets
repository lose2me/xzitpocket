import { DisplayData, DisplayOptions, Lesson } from './Plan';

export interface Tile {
  name: string;
  start: string;
  finish: string;
  info: string;
  status: string;
  accent: string;
}

export interface CardData {
  twoDays: boolean;
  overview: boolean;
  narrow: boolean;
  advance: boolean;
  today: string;
  tomorrow: string;
  empty: string;
  first: Tile[];
  remaining: string;
  dots: string[];
  week: string;
  emptyTomorrow: string;
  second: Tile[];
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

function dayKey(date: Date): string {
  return date.getFullYear() + '-' + String(date.getMonth()+1).padStart(2, '0') +
    '-' + String(date.getDate()).padStart(2, '0');
}

function heading(date: Date, options: DisplayOptions, face: string, tomorrow: boolean): string {
  const labels = options.labels;
  const next = labels?.nextDay ?? labels?.tomorrow ?? '明天';
  const today = labels?.today ?? '今日';
  const day = options.weekdays?.[(date.getDay() + 6) % 7];
  if (!day) {
    const prefix = tomorrow ? labels?.tomorrow ?? '明日' : today;
    return prefix + ' ' + (date.getMonth() + 1) + '/' + date.getDate();
  }
  if (face === 'compact') return day;
  if (face === 'upcoming') return tomorrow ? next : day;
  const future = face === 'schedule' ? labels?.tomorrowTitle ?? next : next;
  return (tomorrow ? future : today) + ' / ' + day;
}

interface DayItems {
  rows: Tile[];
  total: number;
  dots: string[];
  finished: boolean;
}

function dayCards(events: Lesson[], options: DisplayOptions, now: number, face: string): DayItems {
  const items: DayItems = { rows: [], total: 0, dots: [], finished: false };
  const overview = face === 'upcoming';
  const capacity = overview ? 1 : 5;
  for (const event of events) {
    if (event.end <= now && (overview || options.hideFinished !== false)) {
      if (event.course) items.finished = true;
      continue;
    }
    items.total++;
    const active = event.course === true && event.begin <= now && now < event.end;
    const color = '#' + (event.color >>> 0).toString(16).padStart(8, '0');
    if (overview && items.dots.length < 8 && !(items.total === 1 && active)) items.dots.push(color);
    if (items.rows.length >= capacity) continue;
    const fields = [face === 'schedule' ? event.section ?? '' : '', event.compactRoom.trim(),
      (options.teacher === false || overview) ? '' : event.teacher.trim()];
    items.rows.push({
      name: event.compactTitle,
      start: event.start,
      finish: event.finish,
      info: fields.filter((s: string) => s.length > 0).join('｜'),
      status: active ? event.finish + ' ' + (options.labels?.ends ?? '下课') : '',
      accent: color
    });
  }
  return items;
}

// Keep the dates local so the next day can be 23 or 25 hours away.
// Only the regular list and single upcoming event advance after the summary.
export function projectCard(data: DisplayData, name: string, now: Date, dark: boolean = false): CardProjection {
  const options = data.widget;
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

  const afterNext = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 2).getTime();
  const events = data.events.filter((e: Lesson) => e.begin < afterNext &&
    (e.begin >= midnight || e.end > nowMs) && (!e.agenda || options.agenda === true))
    .sort((a: Lesson, b: Lesson) => a.begin - b.begin);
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
  const tomorrow = next.getTime();
  const first = dayCards(events.filter((e: Lesson) => advance ? e.begin >= tomorrow : e.begin < tomorrow),
    options, nowMs, face);
  const second = pair ? dayCards(events.filter((e: Lesson) => e.begin >= tomorrow), options, nowMs, face) : null;
  const target = advance ? next : now;
  const key = dayKey(target);
  const labels = options.labels;
  const emptyNext = options.emptyDays?.[dayKey(next)] ?? labels?.emptyTomorrow ?? labels?.empty ?? '明日无课';
  const emptyToday = first.finished ? labels?.done ?? '今日课程已上完' : labels?.emptyToday ?? labels?.empty ?? '今日无课';
  const result: CardData = {
    twoDays: pair, overview: nextOnly, narrow: pair || face === 'compact', advance: advance,
    today: heading(target, options, face, advance),
    tomorrow: heading(next, options, face, true),
    week: pair ? '' : options.weekTitles?.[key] ?? '',
    empty: advance ? emptyNext : options.emptyDays?.[key] ?? emptyToday,
    emptyTomorrow: emptyNext,
    first: first.rows, second: second?.rows ?? [],
    remaining: first.total > 1 ? (labels?.more ?? '还有%d节课').replace('%d', String(first.total - 1)) :
      labels?.noMore ?? '没有其他课程',
    dots: first.dots,
    theme: style?.theme ?? options.theme ?? 0,
    image: hidden ? '' : photo,
    hiddenPhoto: hidden,
    ink: hidden ? '#FFFFFF' : ink === 0 ? '' : '#' + (ink >>> 0).toString(16).padStart(8, '0'),
    scale: Math.max(0.8, Math.min(1.5, style?.scale ?? options.scale ?? 1)),
    alpha: Math.max(0, Math.min(1, style?.opacity ?? options.opacity ?? 1))
  };
  return { content: result, refreshMinutes: Math.max(5, Math.ceil((boundary - nowMs) / 60000)) };
}
