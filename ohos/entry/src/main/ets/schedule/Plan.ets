export interface Lesson {
  compactTitle: string;
  compactRoom: string;
  teacher: string;
  date: string;
  start: string;
  finish: string;
  begin: number;
  end: number;
  color: number;
  agenda?: boolean;
  course?: boolean;
  section?: string;
}

export interface DisplayLabels {
  today?: string;
  tomorrow?: string;
  empty?: string;
  inClass?: string;
  nextDay?: string;
  tomorrowTitle?: string;
  more?: string;
  noMore?: string;
  done?: string;
  emptyToday?: string;
  emptyTomorrow?: string;
  ends?: string;
}

export interface FaceAppearance {
  theme?: number;
  scale?: number;
  opacity?: number;
  image?: string;
  hideDarkPhoto?: boolean;
  ink?: number;
}

export interface DisplayOptions {
  faces?: Record<string, FaceAppearance>;
  labels?: DisplayLabels;
  tomorrowAt?: number[];
  weekTitles?: Record<string, string>;
  weekdays?: string[];
  emptyDays?: Record<string, string>;
  theme?: number;
  opacity?: number;
  scale?: number;
  hideFinished?: boolean;
  teacher?: boolean;
  agenda?: boolean;
}

export interface CalendarEvent {
  kind: string;
  time: number;
  title: string;
  body: string;
  target: string;
  end?: number;
}

export interface DisplayData {
  events: Lesson[];
  widget: DisplayOptions;
}

export interface Plan extends DisplayData {
  alarms: CalendarEvent[];
}
