interface CardItem {
  name: string;
  detail: string;
  accent: string;
}

const storage: LocalStorage = new LocalStorage();

@Entry(storage)
@Component
struct ScheduleCard {
  @LocalStorageProp('twoDays') twoDays: boolean = false;
  @LocalStorageProp('advance') advance: boolean = false;
  @LocalStorageProp('compact') compact: boolean = false;
  @LocalStorageProp('today') today: string = '今日';
  @LocalStorageProp('tomorrow') tomorrow: string = '明日';
  @LocalStorageProp('empty') empty: string = '暂无安排';
  @LocalStorageProp('first') first: CardItem[] = [];
  @LocalStorageProp('firstTotal') firstTotal: number = 0;
  @LocalStorageProp('second') second: CardItem[] = [];
  @LocalStorageProp('secondTotal') secondTotal: number = 0;
  @LocalStorageProp('theme') theme: number = 0;
  @LocalStorageProp('scale') fontScale: number = 1;
  @LocalStorageProp('image') photo: string = '';
  @LocalStorageProp('ink') ink: string = '';
  @LocalStorageProp('hiddenPhoto') hiddenPhoto: boolean = false;
  @LocalStorageProp('alpha') alpha: number = 0.95;
  @LocalStorageProp('ohos.extra.param.key.form_dimension') dimension: number = 0;

  private textColor(): ResourceColor {
    if (this.ink.length > 0) return this.ink;
    return this.theme === 0 ? $r('app.color.card_foreground') : this.theme === 1 ? '#1D1D1F' : '#FFFFFF';
  }

  private cardBackground(): ResourceColor {
    if (this.hiddenPhoto) return '#000000';
    return this.theme === 0 ? $r('app.color.card_background') : this.theme === 1 ? '#FFFFFF' : '#1C1D20';
  }

  private visibleRows(): number {
    return this.compact ? 1 : this.dimension === 4 ? 5 : 2;
  }

  @Builder
  day(isNext: boolean) {
    Column({ space: 6 }) {
      Row({ space: 4 }) {
        Text(isNext ? this.tomorrow : this.today).fontWeight(FontWeight.Bold).fontColor(this.textColor())
          .minFontSize(10).maxFontSize(14).maxLines(1).layoutWeight(1)
        if ((isNext ? this.secondTotal : this.firstTotal) > this.visibleRows()) {
          Text('+' + ((isNext ? this.secondTotal : this.firstTotal) - this.visibleRows()))
            .fontSize(12).fontColor(this.textColor()).maxLines(1)
        }
      }.width('100%')
      if ((isNext ? this.second : this.first).length === 0) {
        Text(this.empty).fontSize(13).fontColor(this.textColor()).opacity(0.6).layoutWeight(1)
      }
      ForEach((isNext ? this.second : this.first).slice(0, this.visibleRows()), (item: CardItem) => {
        Row({ space: 6 }) {
          Column().width(3).height('80%').backgroundColor(item.accent).borderRadius(3)
          Column({ space: 2 }) {
            Text(item.name).width('100%').fontColor(this.textColor()).fontWeight(FontWeight.Medium)
              .maxLines(1).minFontSize(12).maxFontSize(15 * this.fontScale)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(item.detail).width('100%').fontColor(this.textColor()).opacity(0.68)
              .fontSize(11 * this.fontScale).maxLines(this.compact ? 3 : 1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }.layoutWeight(1)
        }.backgroundColor(this.alpha === 0 ? '#00000000' : '#11868686').borderRadius(10).padding(5).width('100%').layoutWeight(1)
      })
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

