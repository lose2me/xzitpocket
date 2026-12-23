import { abilityAccessCtrl, common, wantAgent } from '@kit.AbilityKit';
import { reminderAgentManager as agent } from '@kit.BackgroundTasksKit';
import { notificationManager as notifications } from '@kit.NotificationKit';
import { CalendarEvent } from './Plan';
import { alarmIdentity, canDeliver, futureAlarms } from './AlarmQueue';

/// Only builds signed with the restricted ACL can use system reminders.
/// All other builds keep a single timer and re-evaluate it when resumed.
export class Reminders {
  private context: common.UIAbilityContext;
  private timer: number = -1;
  private delivered: Map<string, number> = new Map<string, number>();
  private generation: number = 0;
  private nextId: number = 1200;
  private scheduled: string = '';

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  hasAgent(): boolean {
    try {
      return abilityAccessCtrl.createAtManager().checkAccessTokenSync(this.context.applicationInfo.accessTokenId,
        'ohos.permission.PUBLISH_AGENT_REMINDER') === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch {
      return false;
    }
  }

  private async show(item: CalendarEvent): Promise<void> {
    const info: wantAgent.WantAgentInfo = {
      wants: [{ bundleName: this.context.abilityInfo.bundleName, abilityName: 'EntryAbility',
        parameters: { 'target': item.target } }],
      operationType: wantAgent.OperationType.START_ABILITY,
      requestCode: this.nextId,
      wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    };
    const request: notifications.NotificationRequest = {
      id: this.nextId++,
      wantAgent: await wantAgent.getWantAgent(info),
      content: {
        notificationContentType: notifications.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: { title: item.title, text: item.body }
      }
    };
    await notifications.publish(request);
  }

  async test(title: string, body: string): Promise<void> {
    await this.show({ kind: 'test', time: Date.now(), title: title, body: body, target: 'today' });
  }

  stop(): void {
    ++this.generation;
    if (this.timer !== -1) clearTimeout(this.timer);
    this.timer = -1;
  }

  async apply(items: CalendarEvent[]): Promise<void> {
    this.stop();
    const generation = this.generation;
    const enabled = items.length > 0 && await notifications.isNotificationEnabled();
    if (generation !== this.generation) return;
    const now = Date.now();
    const upcoming = enabled ? futureAlarms(items, now) : [];
    if (this.hasAgent()) {
      const batch = upcoming.slice(0, 24);
      const signature = JSON.stringify(batch);
      if (this.scheduled !== signature) {
        this.scheduled = '';
        await agent.cancelAllReminders();
        for (let i = 0; i < batch.length; i++) {
          if (generation !== this.generation) return;
          const item = batch[i];
          const day = new Date(item.time);
          const request: agent.ReminderRequestCalendar = {
            reminderType: agent.ReminderType.REMINDER_TYPE_CALENDAR,
            dateTime: { year: day.getFullYear(), month: day.getMonth() + 1, day: day.getDate(),
              hour: day.getHours(), minute: day.getMinutes(), second: day.getSeconds() },
            notificationId: 2200 + i, ringDuration: 0, tapDismissed: true,
            title: item.title, content: item.body,
            wantAgent: { pkgName: this.context.abilityInfo.bundleName, abilityName: 'EntryAbility',
              parameters: { 'target': item.target } }
          };
          await agent.publishReminder(request);
        }
        this.scheduled = signature;
      }
      upcoming.splice(0, batch.length);
    }
    this.arm(upcoming, 0, generation);
  }

  private arm(items: CalendarEvent[], index: number, generation: number): void {
    if (generation !== this.generation || index >= items.length) return;
    const delay = Math.max(0, items[index].time - Date.now());
    this.timer = setTimeout(() => {
      if (generation !== this.generation) return;
      const now = Date.now();
      this.delivered.forEach((time: number, key: string) => {
        if (time < now - 120000) this.delivered.delete(key);
      });
      let position = index;
      while (position < items.length && items[position].time <= now) {
        const item = items[position++];
        const key = alarmIdentity(item);
        if (!canDeliver(item, now) || this.delivered.has(key)) {
          continue;
        }
        this.delivered.set(key, now);
        this.show(item).catch(() => { /* The user can revoke notification access at any time. */ });
      }
      this.arm(items, position, generation);
    }, Math.min(86400000, delay));
  }
}

