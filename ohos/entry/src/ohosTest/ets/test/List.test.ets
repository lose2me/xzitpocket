import { describe, expect, it } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { Want } from '@kit.AbilityKit';
import { IncomingSchedule, externalSchedule } from '../../../main/ets/entryability/IncomingSchedule';
import { cardData } from '../../../main/ets/entryability/ShareCard';
import { CalendarEvent, DisplayData, Lesson } from '../../../main/ets/schedule/Plan';
import { projectCard, Tile } from '../../../main/ets/schedule/CardModel';
import { alarmIdentity, canDeliver, futureAlarms } from '../../../main/ets/schedule/AlarmQueue';

function at(day: number, hour: number, minute: number = 0): number {
  return new Date(2026, 11, day, hour, minute).getTime();
}

function lesson(title: string, day: number, hour: number, agenda: boolean = false): Lesson {
  return {
    compactTitle: title, compactRoom: ' A102 ', teacher: 'Lin', date: '',
    color: 0xFF3482FF, start: '09:00', finish: '09:50',
    begin: at(day, hour), end: at(day, hour, 50), agenda: agenda, course: !agenda
  };
}

function alarm(title: string, time: number): CalendarEvent {
  return { kind: 'next', time: time, title: title, body: 'A102', target: 'today' };
}

export default function testsuite(): void {
  describe('ScheduleFiles', () => {
    it('acceptsOnlyGrantedExternalScheduleFiles', 0, async () => {
      const files = new IncomingSchedule();
      const local = 'test.schedule';
      const view: Want = {
        action: 'ohos.want.action.viewData', uri: 'file://test.schedule/data/storage/el2/base/files/a.json',
        type: 'general.json', flags: 0
      };
      expect(files.offer(view)).assertFalse();
      view.flags = 1;
      expect(files.offer(view)).assertTrue();
      expect((await files.take(local)) === null).assertTrue();
      expect((await files.take(local)) === null).assertTrue();
      view.action = 'ohos.want.action.editData';
      expect(files.offer(view)).assertFalse();
    });

    it('recognizesExtensionlessProvidersAndFileOpenTypesWithoutConvertingToPaths', 0, () => {
      const local = 'test.schedule';
      expect(externalSchedule('file://docs/storage/Users/currentUser/Download/a.ICS', '', local)).assertTrue();
      expect(externalSchedule('file://docs/storage/42', 'general.ics', local)).assertTrue();
      expect(externalSchedule('file://other.app/data/storage/el2/base/files/b', 'application/json', local)).assertTrue();
      expect(externalSchedule('file:///data/storage/el2/base/files/x.json', 'general.json', local)).assertFalse();
      expect(externalSchedule('file://test.schedule/s.json', 'general.json', local)).assertFalse();
      expect(externalSchedule('file://docs/fake.json', 'image/png', local)).assertFalse();
      expect(externalSchedule('https://server.invalid/c.ics', 'text/calendar', local)).assertFalse();
    });
  });
  describe('ScheduleCards', () => {
    it('weekTitlesUseTheDisplayedDayWithoutRequiringLessons', 0, () => {
      const data: DisplayData = {
        events: [],
        widget: {
          tomorrowAt: [at(31, 21)],
          weekTitles: { '2026-12-31': '第2周', '2027-01-01': '放假中' }
        }
      };
      expect(projectCard(data, 'ScheduleWidget', new Date(at(31, 20))).content.week).assertEqual('第2周');
      expect(projectCard(data, 'ScheduleWidget', new Date(at(31, 21))).content.week).assertEqual('放假中');
      expect(projectCard(data, 'TodayTomorrowWidget', new Date(at(31, 20))).content.week).assertEqual('');
    });

    it('headingsAndEmptyStatesUseTheDisplayedDate', 0, () => {
      const data: DisplayData = {
        events: [], widget: {
          weekdays: ['M', 'T', 'W', 'Th', 'F', 'Sa', 'Su'],
          labels: { today: 'Today', nextDay: 'Tomorrow', emptyToday: 'Free', done: 'Done' },
          emptyDays: { '2026-12-28': 'Holiday' }, tomorrowAt: [at(27, 21)]
        }
      };
      const sunday = new Date(at(27, 20));
      const pair = projectCard(data, 'TodayTomorrowWidget', sunday).content;
      expect(pair.today).assertEqual('Today / Su');
      expect(pair.tomorrow).assertEqual('Tomorrow / M');
      expect(pair.empty).assertEqual('Free');
      expect(pair.emptyTomorrow).assertEqual('Holiday');
      expect(projectCard(data, 'CompactWidget', sunday).content.today).assertEqual('Su');
      const later = projectCard(data, 'TodayWidget', new Date(at(27, 21))).content;
      expect(later.today).assertEqual('Tomorrow');
      expect(later.empty).assertEqual('Holiday');
      data.events.push(lesson('Course', 27, 14));
      expect(projectCard(data, 'TodayWidget', sunday).content.empty).assertEqual('Done');
    });

    it('overviewExcludesTheActiveDotAndWideRowsKeepTheirPeriod', 0, () => {
      const first = lesson('English', 22, 9);
      first.section = 'P1';
      const second = lesson('Math', 22, 10);
      second.color = 0xFF00AA11;
      const data: DisplayData = {
        events: [second, first], widget: { labels: { more: '%d more', noMore: 'Last', ends: 'End' } }
      };
      const now = new Date(at(22, 9));
      const before = projectCard(data, 'TodayWidget', new Date(at(22, 8))).content;
      expect(before.dots.length).assertEqual(2);
      const current = projectCard(data, 'TodayWidget', now).content;
      expect(current.dots.length).assertEqual(1);
      expect(current.dots[0]).assertEqual('#ff00aa11');
      expect(current.remaining).assertEqual('1 more');
      expect(current.first[0].info).assertEqual('A102');
      const row = projectCard(data, 'ScheduleWidget', now).content.first[0];
      expect(row.info).assertEqual('P1｜A102｜Lin');
      expect(row.status).assertEqual('09:50 End');
      expect(projectCard(data, 'CompactWidget', now).content.first[0].info).assertEqual('A102｜Lin');
      const end = projectCard(data, 'TodayWidget', new Date(at(22, 10))).content;
      expect(end.remaining).assertEqual('Last');
      expect(end.dots.length).assertEqual(0);
    });

    it('diagnosticSharesOnlyATextFile', 0, async () => {
      const cache = abilityDelegatorRegistry.getAbilityDelegator().getAppContext().cacheDir;
      const records = (await cardData(cache, '', new Uint8Array([49, 50]), true)).getRecords();
      expect(records.length).assertEqual(1);
      const path = new fileUri.FileUri(records[0].uri as string).path;
      try {
        expect(records[0].utd).assertEqual('general.plain-text');
        expect(path.startsWith(cache + '/diagnostic-')).assertTrue();
        expect(path.endsWith('.txt')).assertTrue();
        expect((await fs.stat(path)).size).assertEqual(2);
      } finally {
        await fs.unlink(path);
      }
    });

    it('shareUsesAnImageUriAndCaptionWithoutOpeningATarget', 0, async () => {
      const cache = abilityDelegatorRegistry.getAbilityDelegator().getAppContext().cacheDir;
      const records = (await cardData(cache, 'Code 123456', new Uint8Array([1, 2, 3]))).getRecords();
      expect(records.length).assertEqual(1);
      const one = records[0];
      const path = new fileUri.FileUri(one.uri as string).path;
      try {
        expect(one.utd).assertEqual('general.png');
        expect(one.description).assertEqual('Code 123456');
        expect(path.startsWith(cache + '/schedule-card-')).assertTrue();
        expect((await fs.stat(path)).size).assertEqual(3);
      } finally {
        await fs.unlink(path);
      }
    });

    it('summaryMovesOnlyRegularAndUpcomingCards', 0, () => {
      const data: DisplayData = {
        events: [lesson('Today', 31, 8), lesson('Tomorrow', 32, 9)],
        widget: { hideFinished: false, tomorrowAt: [at(30, 21), at(31, 21)] }
      };
      const now = new Date(at(31, 21));
      const small = projectCard(data, 'CompactWidget', now).content;
      const pair = projectCard(data, 'TodayTomorrowWidget', now).content;
      expect(small.advance).assertFalse();
      expect(small.first[0].name).assertEqual('Today');
      expect(pair.today).assertEqual('今日 12/31');
      expect(pair.tomorrow).assertEqual('明日 1/1');
      expect(pair.first[0].name).assertEqual('Today');
      expect(pair.second[0].name).assertEqual('Tomorrow');
      expect(projectCard(data, 'ScheduleWidget', now).content.advance).assertTrue();
      expect(projectCard(data, 'TodayWidget', now).content.first[0].name).assertEqual('Tomorrow');
      expect(projectCard(data, 'ScheduleWidget', new Date(at(32, 0))).content.advance).assertFalse();
    });

    it('midnightKeepsOnlyTheActiveOvernightItem', 0, () => {
      const night = lesson('Night', 31, 23, true);
      night.end = at(32, 0, 15);
      const data: DisplayData = { events: [night, lesson('Old', 31, 13)], widget: { hideFinished: false, agenda: true } };
      const active = projectCard(data, 'ScheduleWidget', new Date(at(32, 0, 3)));
      expect(active.content.first.length).assertEqual(1);
      expect(active.content.first[0].name).assertEqual('Night');
      expect(active.refreshMinutes).assertEqual(12);
      expect(projectCard(data, 'ScheduleWidget', new Date(night.end)).content.first.length).assertEqual(0);
    });

    it('upcomingSortsAndHonoursBothPrivacyOptions', 0, () => {
      const data: DisplayData = {
        events: [lesson('Later', 22, 14), lesson('Test', 22, 8, true),
          lesson('Course', 22, 9), lesson('Finished', 22, 7)],
        widget: { teacher: false, agenda: false, hideFinished: false }
      };
      const card = projectCard(data, 'TodayWidget', new Date(at(22, 8))).content;
      expect(card.first.length).assertEqual(1);
      expect(card.first[0].name).assertEqual('Course');
      expect(card.first[0].start).assertEqual('09:00');
      expect(card.first[0].finish).assertEqual('09:50');
      expect(card.first[0].info).assertEqual('A102');
      expect(JSON.stringify(card).includes('Lin')).assertFalse();
      expect(card.first[0].accent).assertEqual('#ff3482ff');
      expect(data.events[0].compactTitle).assertEqual('Later');
    });

    it('activeCourseAndHiddenRowsFollowStartAndEnd', 0, () => {
      const data: DisplayData = {
        events: [lesson('Class', 22, 9), lesson('Exam', 22, 10, true), lesson('Lab', 22, 14)],
        widget: { hideFinished: false, labels: { inClass: 'Live' } }
      };
      const regular = projectCard(data, 'TodayWidget', new Date(at(22, 9, 50)));
      expect(regular.content.first[0].name).assertEqual('Lab');
      data.widget.agenda = true;
      const before = projectCard(data, 'ScheduleWidget', new Date(at(22, 8, 45)));
      expect(before.refreshMinutes).assertEqual(15);
      expect(before.content.first[0].status).assertEqual('');
      const active = projectCard(data, 'TodayWidget', new Date(at(22, 9)));
      expect(active.content.first[0].status).assertEqual('09:50 下课');
      expect(active.content.first.length).assertEqual(1);
      expect(active.content.remaining).assertEqual('还有2节课');
      expect(active.content.dots.length).assertEqual(2);
      expect(active.refreshMinutes).assertEqual(50);
      const ended = projectCard(data, 'TodayWidget', new Date(at(22, 9, 50)));
      expect(ended.content.first[0].name).assertEqual('Exam');
      expect(ended.content.remaining).assertEqual('还有1节课');
      expect(ended.content.dots.length).assertEqual(2);
      const duringExam = projectCard(data, 'ScheduleWidget', new Date(at(22, 10, 3)));
      expect(duringExam.content.first.some((item: Tile) => item.status.length > 0)).assertFalse();
    });

    it('refreshFollowsSummaryAndSystemMinimum', 0, () => {
      const data: DisplayData = { events: [], widget: { tomorrowAt: [at(22, 21)] } };
      expect(projectCard(data, 'ScheduleWidget', new Date(at(22, 20, 46))).refreshMinutes).assertEqual(14);
      expect(projectCard(data, 'ScheduleWidget', new Date(at(22, 20, 59))).refreshMinutes).assertEqual(5);
      expect(projectCard(data, 'CompactWidget', new Date(at(22, 20, 59))).refreshMinutes).assertEqual(181);
      expect(projectCard(data, 'TodayTomorrowWidget', new Date(at(22, 23, 53))).refreshMinutes).assertEqual(7);
    });

    it('perFaceAppearanceStaysOnItsOwnCard', 0, () => {
      const data: DisplayData = {
        events: [], widget: { scale: 1, faces: { 'compact': { scale: 1.2, opacity: 0, theme: 2, image: 'photo' } } }
      };
      const small = projectCard(data, 'CompactWidget', new Date(at(22, 8))).content;
      expect(small.image).assertEqual('photo');
      expect(small.alpha).assertEqual(0);
      expect(small.theme).assertEqual(2);
      expect(small.scale).assertEqual(1.2);
      const other = projectCard(data, 'TodayTomorrowWidget', new Date(at(22, 8))).content;
      expect(other.image).assertEqual('');
      expect(other.scale).assertEqual(1);
    });

    it('hidingThePhotoAtNightPreservesTheDaytimeTintAndOtherCards', 0, () => {
      const now = new Date(at(22, 8));
      const data: DisplayData = {
        events: [], widget: { faces: {
          'compact': { theme: 1, image: 'photo', hideDarkPhoto: true, ink: 0x80112233 },
          'pair': { image: 'other', ink: 0xff3288ee }
        } }
      };
      const night = projectCard(data, 'CompactWidget', now, true).content;
      expect(night.image).assertEqual('');
      expect(night.hiddenPhoto).assertTrue();
      expect(night.ink).assertEqual('#FFFFFF');
      const pair = projectCard(data, 'TodayTomorrowWidget', now, true).content;
      expect(pair.image).assertEqual('other');
      expect(pair.ink).assertEqual('#ff3288ee');
      const day = projectCard(data, 'CompactWidget', now).content;
      expect(day.image).assertEqual('photo');
      expect(day.hiddenPhoto).assertFalse();
      expect(day.ink).assertEqual('#80112233');
    });

    it('preferencesStayBoundedAndEmptyLabelsAreLocal', 0, () => {
      const data: DisplayData = {
        events: [], widget: { opacity: -0.5, scale: 4, labels: { today: 'Today', empty: 'Free' } }
      };
      const card = projectCard(data, 'ScheduleWidget', new Date(at(22, 8))).content;
      expect(card.today).assertEqual('Today 12/22');
      expect(card.empty).assertEqual('Free');
      expect(card.first.length).assertEqual(0);
      expect(card.alpha).assertEqual(0);
      expect(card.scale).assertEqual(1.5);
    });
  });

  describe('ReminderQueue', () => {
    it('expiredAndDuplicatedAlarmsDoNotConsumeSlots', 0, () => {
      const due = alarm('Due', 70);
      const invalid = alarm('Ended', 120);
      invalid.end = 109;
      const list = [alarm('Last', 150), due, alarm('Due', 70), invalid, alarm('Past', 50), alarm('Same time', 70)];
      const result = futureAlarms(list, 50);
      expect(result.length).assertEqual(3);
      expect(result[0].time).assertEqual(70);
      expect(result[2].title).assertEqual('Last');
      expect(list.length).assertEqual(6);
    });

    it('timerChecksTheInclusiveGracePeriodAndExclusiveEnd', 0, () => {
      const item = alarm('A', 10000);
      expect(canDeliver(item, 9999)).assertFalse();
      expect(canDeliver(item, 10000)).assertTrue();
      expect(canDeliver(item, 130000)).assertTrue();
      expect(canDeliver(item, 130001)).assertFalse();
      item.end = 30000;
      expect(canDeliver(item, 29999)).assertTrue();
      expect(canDeliver(item, 30000)).assertFalse();
    });

    it('titlesAndRoomsCannotCollideAtPunctuation', 0, () => {
      const first = alarm('A:B', 1000);
      const second = alarm('A', 1000);
      second.body = 'B:A102';
      expect(alarmIdentity(first) === alarmIdentity(second)).assertFalse();
    });
  });
}
