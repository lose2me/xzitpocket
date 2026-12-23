import { CalendarEvent } from './Plan';

export function alarmIdentity(item: CalendarEvent): string {
  return JSON.stringify([item.kind, item.time.toString(), item.title, item.body, item.target]);
}

// The timer consumes the list in chronological order. Identical entries
// must not take up the limited system slots or trigger a second notification.
export function futureAlarms(items: CalendarEvent[], now: number): CalendarEvent[] {
  const seen = new Set<string>();
  const result: CalendarEvent[] = [];
  for (const item of items) {
    if (!Number.isFinite(item.time) || item.time <= now || (item.end !== undefined && item.end <= item.time)) {
      continue;
    }
    const key = alarmIdentity(item);
    if (seen.has(key)) continue;
    seen.add(key);
    result.push(item);
  }
  return result.sort((a: CalendarEvent, b: CalendarEvent) => a.time - b.time);
}

export function canDeliver(item: CalendarEvent, now: number): boolean {
  return item.time <= now && now - item.time <= 120000 && (item.end === undefined || item.end > now);
}
