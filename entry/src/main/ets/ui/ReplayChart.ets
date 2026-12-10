import { Field, LogEntry, clock, formatValue } from '../core/Model';
import { CheckResult, ReplayResult } from '../core/Replay';
import { emptyEnergy } from '../core/Energy';
import { ACCENT, CARD, DARK, DANGER, INK, MUTED, SOFT } from './Theme';

const METRICS: Field[] = ['temperature', 'humidity', 'smoke'];
const LABELS: string[] = ['温度', '湿度', '烟雾'];
const LEFT: number = 43;
const TOP: number = 14;
const RIGHT: number = 12;
const BOTTOM: number = 24;

@Component
export struct ReplayChart {
  @Prop @Watch('resultChanged') result: ReplayResult = { name: '', error: '', samples: [], checks: [], energy: emptyEnergy() };
  @State metric: number = 0;
  @State selected: number = -1;
  private canvasReady: boolean = false;
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));

  aboutToAppear(): void {
    this.resultChanged();
  }

  private resultChanged(): void {
    this.selected = this.markers()[0] ?? -1;
    this.redraw();
  }

  private selectMetric(index: number): void {
    this.metric = index;
    this.redraw();
  }

  private selectMinute(minute: number): void {
    this.selected = minute;
    this.redraw();
  }

  private values(): number[] {
    switch (this.metric) {
      case 1: return this.result.samples.map(item => item.humidity);
      case 2: return this.result.samples.map(item => item.smoke);
      default: return this.result.samples.map(item => item.temperature);
    }
  }

  private markers(): number[] {
    return this.result.samples.filter(item =>
      item.events.length > 0 || this.result.checks.some(check => check.minute === item.elapsed))
      .map(item => item.elapsed);
  }

  private selectMarkerAt(x: number): void {
    const width = this.context.width - LEFT - RIGHT;
    if (width <= 0 || this.result.samples.length < 2) return;
    const interval = width / (this.result.samples.length - 1);
    let nearest = -1;
    let distance = 18;
    for (const minute of this.markers()) {
      const offset = Math.abs(x - LEFT - minute * interval);
      if (offset < distance) {
        nearest = minute;
        distance = offset;
      }
    }
    if (nearest >= 0) this.selectMinute(nearest);
  }

  private redraw(): void {
    if (!this.canvasReady) return;
    const ctx = this.context;
    const width = ctx.width - LEFT - RIGHT;
    const height = ctx.height - TOP - BOTTOM;
    if (width <= 0 || height <= 0) return;
    ctx.clearRect(0, 0, ctx.width, ctx.height);
    const values = this.values();
    if (values.length < 2) return;
    const minimum = Math.min(...values);
    const maximum = Math.max(minimum + 1, Math.max(...values));
    const xAt = (index: number): number => LEFT + width * index / (values.length - 1);
    const yAt = (value: number): number => TOP + height * (maximum - value) / (maximum - minimum);

    ctx.font = '11px sans-serif';
    for (let i = 0; i <= 2; i++) {
      const value = maximum - (maximum - minimum) * i / 2;
      const y = yAt(value);
      ctx.strokeStyle = SOFT;
      ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.moveTo(LEFT, y);
      ctx.lineTo(LEFT + width, y);
      ctx.stroke();
      ctx.fillStyle = MUTED;
      ctx.fillText(Number(value.toFixed(1)).toString(), 4, y + 4);
    }
    ctx.fillText('0 分', LEFT, TOP + height + 18);
    ctx.textAlign = 'right';
    ctx.fillText((values.length - 1) + ' 分', LEFT + width, TOP + height + 18);
    ctx.textAlign = 'left';

    ctx.strokeStyle = DARK;
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(xAt(0), yAt(values[0]));
    for (let i = 1; i < values.length; i++) ctx.lineTo(xAt(i), yAt(values[i]));
    ctx.stroke();

    for (const minute of this.markers()) {
      ctx.beginPath();
      ctx.arc(xAt(minute), yAt(values[minute]), minute === this.selected ? 5 : 3, 0, 2 * Math.PI);
      ctx.fillStyle = DANGER;
      ctx.fill();
    }
  }

  build() {
    Column({ space: 10 }) {
      Text('重放趋势 · ' + this.result.name).fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK)
      Row({ space: 6 }) {
        ForEach(LABELS, (label: string, index: number) => {
          Button(label).height(34).fontSize(13).layoutWeight(1).borderRadius(10).fontColor(INK)
            .backgroundColor(this.metric === index ? ACCENT : SOFT).onClick(() => this.selectMetric(index))
        }, (label: string) => label)
      }.width('100%')
      Text('红点标记日志和验收点。点红点或分钟按钮查看详情。')
        .fontSize(12).fontColor(MUTED)
      Canvas(this.context)
        .width('100%').height(158).accessibilityText('重放曲线，可通过下方分钟按钮查看事件')
        .onReady(() => {
          this.canvasReady = true;
          this.redraw();
        })
        .onAreaChange(() => this.redraw())
        .onClick((event: ClickEvent) => this.selectMarkerAt(event.x))
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.markers(), (minute: number) => {
          Button(minute + ' 分').height(31).fontSize(12).borderRadius(9).fontColor(INK)
            .backgroundColor(minute === this.selected ? ACCENT : SOFT)
            .margin({ right: 5, bottom: 5 }).onClick(() => this.selectMinute(minute))
        }, (minute: number) => minute.toString())
      }.width('100%')
      if (this.result.checks.length > 0) {
        Text('验收结果 · ' + this.result.checks.filter(check => check.passed).length + ' / ' +
          this.result.checks.length + ' 通过').fontSize(16).fontWeight(FontWeight.Bold).fontColor(INK)
        ForEach(this.result.checks, (check: CheckResult) => {
          Column({ space: 3 }) {
            Text('第 ' + check.minute + ' 分 · ' + check.target + ' · ' + (check.passed ? '通过' : '失败'))
              .fontSize(13).fontWeight(FontWeight.Medium).fontColor(check.passed ? DARK : DANGER)
            Text('预期 ' + check.expected + ' · 实际 ' + check.actual).fontSize(12).fontColor(MUTED)
          }.width('100%').alignItems(HorizontalAlign.Start).padding(9).borderRadius(8)
            .backgroundColor(this.selected === check.minute ? ACCENT : SOFT)
            .accessibilityText('定位第 ' + check.minute + ' 分钟的' + check.target + '验收')
            .onClick(() => this.selectMinute(check.minute))
        }, (check: CheckResult, index: number) =>
          index + ':' + check.minute + check.target + check.expected + check.actual)
      }
      if (this.selected >= 0 && this.result.samples[this.selected]) {
        Text('第 ' + this.selected + ' 分 · ' + formatValue(METRICS[this.metric], this.values()[this.selected]))
          .fontSize(14).fontWeight(FontWeight.Medium).fontColor(INK)
        if (this.result.samples[this.selected].events.length === 0) {
          Text('这一分钟没有新的日志。').fontSize(12).fontColor(MUTED)
        }
        ForEach(this.result.samples[this.selected].events, (event: LogEntry) => {
          Column({ space: 4 }) {
            Text(clock(event.minute) + ' · ' + event.title).fontSize(14).fontWeight(FontWeight.Medium).fontColor(INK)
            Text(event.detail).fontSize(12).fontColor(MUTED)
          }.width('100%').alignItems(HorizontalAlign.Start)
        }, (event: LogEntry) => event.id + ':' + event.title + ':' + event.detail)
      }
    }.width('100%').padding(14).alignItems(HorizontalAlign.Start).backgroundColor(CARD).borderRadius(15)
  }
}
