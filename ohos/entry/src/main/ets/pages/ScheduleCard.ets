interface CardItem {
  name: string;
  start: string;
  finish: string;
  info: string;
  status: string;
  accent: string;
}

const storage: LocalStorage = new LocalStorage();

@Entry(storage)
@Component
struct ScheduleCard {
  @LocalStorageProp('twoDays') twoDays: boolean = false;
  @LocalStorageProp('advance') advance: boolean = false;
  @LocalStorageProp('overview') overview: boolean = false;
  @LocalStorageProp('narrow') narrow: boolean = false;
  @LocalStorageProp('today') today: string = '今日';
  @LocalStorageProp('tomorrow') tomorrow: string = '明日';
  @LocalStorageProp('week') week: string = '';
  @LocalStorageProp('empty') empty: string = '暂无安排';
  @LocalStorageProp('emptyTomorrow') emptyTomorrow: string = '明日无课';
  @LocalStorageProp('first') first: CardItem[] = [];
  @LocalStorageProp('second') second: CardItem[] = [];
  @LocalStorageProp('remaining') remaining: string = '';
  @LocalStorageProp('dots') dots: string[] = [];
  @LocalStorageProp('theme') theme: number = 0;
  @LocalStorageProp('scale') fontScale: number = 1;
  @LocalStorageProp('image') photo: string = '';
  @LocalStorageProp('ink') ink: string = '';
  @LocalStorageProp('hiddenPhoto') hiddenPhoto: boolean = false;
  @LocalStorageProp('alpha') alpha: number = 1;
  @LocalStorageProp('ohos.extra.param.key.form_dimension') dimension: number = 0;

  private textColor(): ResourceColor {
    if (this.ink.length > 0) return this.ink;
    return this.theme === 0 ? $r('app.color.card_foreground') : this.theme === 1 ? '#1A1A1A' : '#EEEEEE';
  }

  private tone(alpha: number): number {
    return this.ink.length > 0 || this.alpha < 0.5 ? 1 : alpha;
  }

  private cardBackground(): ResourceColor {
    if (this.hiddenPhoto) return '#000000';
    if (this.overview) {
      return this.theme === 0 ? $r('app.color.card_overview') : this.theme === 1 ? '#FFFFFF' : '#1A1A1A';
    }
    return this.theme === 0 ? $r('app.color.card_background') : this.theme === 1 ? '#F7F7F7' : '#1A1A1A';
  }

  private rowColor(active: boolean): ResourceColor {
    if (this.hiddenPhoto) return active ? '#253B4C' : '#262626';
    if (active) {
      if (this.photo.length === 0) return '#2196F3';
      return this.theme === 0 ? $r('app.color.card_active') : this.theme === 1 ? '#D6ECFD' : '#253B4C';
    }
    return this.theme === 0 ? $r('app.color.card_row') : this.theme === 1 ? '#FFFFFF' : '#262626';
  }

  private visibleRows(): number {
    if (this.dimension === 4) return this.fontScale > 1.2 ? 4 : 5;
    return this.fontScale > 1.2 ? 1 : 2;
  }

  @Builder
  detail(icon: Resource, text: string) {
    Row({ space: 6 }) {
      Image(icon).width(12).height(12)
      Text(text).minFontSize(10).maxFontSize(14 * this.fontScale).maxLines(1)
        .fontColor(this.textColor()).opacity(this.tone(0.48)).layoutWeight(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width('100%').layoutWeight(1)
  }

  @Builder
  upcoming(item: CardItem) {
    Column({ space: 2 }) {
      Text(item.name).width('100%').fontWeight(FontWeight.Medium).fontColor(this.textColor())
        .minFontSize(12).maxFontSize(17 * this.fontScale).maxLines(1).layoutWeight(1.5)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      this.detail($r('app.media.widget_clock'), item.start + '-' + item.finish)
      if (item.info.length > 0) {
        this.detail($r('app.media.widget_location'), item.info)
      }
      Row({ space: 4 }) {
        Text(this.remaining).fontColor(this.textColor()).opacity(this.tone(0.48))
          .minFontSize(9).maxFontSize(12 * this.fontScale).maxLines(1)
        ForEach(this.dots, (color: string) => {
          Column().width(7).height(7).borderRadius(4).backgroundColor(color)
        })
      }.width('100%').layoutWeight(1).margin({ top: 6 })
    }.width('100%').layoutWeight(1).padding({ left: 4, right: 4 })
  }

  @Builder
  lesson(item: CardItem) {
    Stack() {
      Column().width('100%').height('100%').borderRadius(this.narrow ? 14 : 12)
        .backgroundColor(this.rowColor(item.status.length > 0))
        .opacity(this.alpha * (this.photo.length > 0 ? 0.6 : item.status.length > 0 ? 0.1 : 1))
      Row({ space: 8 }) {
        if (!this.narrow) {
          Column({ space: 1 }) {
            Text(item.start).fontSize(12 * this.fontScale).fontColor(this.textColor()).opacity(this.tone(0.55))
            Text(item.finish).fontSize(12 * this.fontScale).fontColor(this.textColor()).opacity(this.tone(0.4))
          }
        }
        Column().width(4).height('70%').backgroundColor(item.accent).borderRadius(2)
        Column() {
          Text(item.name).width('100%').fontColor(this.textColor()).fontWeight(FontWeight.Medium)
            .maxLines(1).minFontSize(10).maxFontSize(14 * this.fontScale).layoutWeight(1.25)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.narrow) {
            Text(item.start + '-' + item.finish).width('100%').fontColor(this.textColor())
              .opacity(this.tone(0.55)).maxLines(1).minFontSize(9).maxFontSize(12 * this.fontScale).layoutWeight(1)
          }
          if (item.info.length > 0) {
            Text(item.info).width('100%').fontColor(this.textColor()).opacity(this.tone(0.4))
              .maxLines(1).minFontSize(9).maxFontSize(12 * this.fontScale).layoutWeight(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.layoutWeight(1).height('100%')
          .constraintSize({ maxHeight: (this.narrow ? 50 : 38) * this.fontScale })
        if (!this.narrow && item.status.length > 0) {
          Text(item.status).fontColor(this.ink.length > 0 ? this.ink : '#2196F3')
            .fontWeight(FontWeight.Bold).minFontSize(10).maxFontSize(14 * this.fontScale).maxLines(1)
        }
      }.height('100%').width('100%').padding({ left: 8, right: 8, top: 2, bottom: 2 })
    }.width('100%').layoutWeight(1)
  }

  @Builder
  day(isNext: boolean) {
    Column({ space: 6 }) {
      Row({ space: 4 }) {
        Text(isNext ? this.tomorrow : this.today).fontWeight(FontWeight.Bold).fontColor(this.textColor())
          .minFontSize(10).maxFontSize(14 * this.fontScale).maxLines(1).layoutWeight(1)
        if (this.week.length > 0) {
          Text(this.week).fontWeight(FontWeight.Bold).fontColor(this.textColor())
            .minFontSize(10).maxFontSize(14 * this.fontScale).maxLines(1)
        }
      }.width('100%').padding({ left: 4, right: 4 }).opacity(this.tone(0.5))
      if ((isNext ? this.second : this.first).length === 0) {
        Text(isNext ? this.emptyTomorrow : this.empty).fontSize(14).fontColor(this.textColor())
          .opacity(this.tone(0.6)).layoutWeight(1).textAlign(TextAlign.Center)
      } else if (this.overview) {
        this.upcoming(this.first[0])
      } else {
        ForEach((isNext ? this.second : this.first).slice(0, this.visibleRows()), (item: CardItem) => {
          this.lesson(item)
        })
      }
    }.height('100%').layoutWeight(1).onClick(() => {
      postCardAction(this, {
        action: 'router', abilityName: 'EntryAbility',
        params: { target: isNext || this.advance ? 'tomorrow' : 'today' }
      });
    })
  }

  build() {
    Stack() {
      if (this.photo.length > 0) {
        Image('memory://' + this.photo).width('100%').height('100%').objectFit(ImageFit.Cover).opacity(this.alpha)
      }
      Column().width('100%').height('100%').backgroundColor(this.cardBackground())
        .opacity(this.photo.length > 0 ? this.alpha * 0.4 : this.alpha)
      Row({ space: 8 }) {
        this.day(false)
        if (this.twoDays) {
          this.day(true)
        }
      }.width('100%').height('100%').padding(10)
    }.width('100%').height('100%')
  }
}
