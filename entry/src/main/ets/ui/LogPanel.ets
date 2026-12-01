import { LogEntry, Snapshot, clock } from '../core/Model';
import { createSnapshot } from '../core/Defaults';
import { ACCENT, CARD, DARK, INK, MUTED, SOFT } from './Theme';

@Extend(Button)
function quietButton() {
  .backgroundColor(SOFT).fontColor(INK).fontSize(13).borderRadius(12).height(38)
}

@Extend(Text)
function detailText() {
  .fontSize(13).fontColor(MUTED).lineHeight(20)
}

const FILTERS: string[] = ['全部', '规则', '手动', '环境', '配置'];

function category(entry: LogEntry): string {
  switch (entry.kind) {
    case 'rule': return '规则';
    case 'manual': return '手动';
    case 'environment': return '环境';
    case 'config': return '配置';
  }
}

@Component
export struct LogPanel {
  @Prop data: Snapshot = createSnapshot();
  @State filter: string = '全部';
  @State confirm: boolean = false;
  onClear: () => void = () => {};

  private visibleLogs(): LogEntry[] {
    return this.data.logs.filter((entry: LogEntry) => this.filter === '全部' || category(entry) === this.filter);
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text('已记录 ' + this.data.logs.length + ' 条').detailText()
        Blank()
        if (this.data.logs.length > 0 && !this.confirm) {
          Button('清空日志').quietButton().onClick(() => this.confirm = true)
        }
      }.width('100%')
      if (this.confirm) {
        Row({ space: 7 }) {
          Text('清空所有日志？').fontSize(14).fontColor(INK).layoutWeight(1)
          Button('取消').quietButton().onClick(() => this.confirm = false)
          Button('确认清空').quietButton().onClick(() => {
            this.confirm = false;
            this.onClear();
          })
        }.width('100%')
      }
      Row({ space: 4 }) {
        ForEach(FILTERS, (label: string) => {
          Button(label).fontSize(13).height(36).padding({ left: 0, right: 0 })
            .layoutWeight(1).borderRadius(10).fontColor(INK)
            .backgroundColor(this.filter === label ? ACCENT : CARD).onClick(() => this.filter = label)
        }, (label: string) => label)
      }.width('100%')
      if (this.visibleLogs().length === 0) {
        Text('此筛选暂无记录').detailText()
      }
      ForEach(this.visibleLogs(), (entry: LogEntry) => {
        Column({ space: 7 }) {
          Row() {
            Text(category(entry)).fontColor(DARK).fontSize(13).fontWeight(FontWeight.Medium)
            Blank()
            Text(clock(entry.minute) + ' · 第 ' + entry.elapsed + ' 分钟').fontSize(12).fontColor(MUTED)
          }.width('100%')
          Text(entry.title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK)
          Text(entry.detail).detailText()
        }.alignItems(HorizontalAlign.Start).width('100%').padding(14).backgroundColor(CARD).borderRadius(14)
      }, (entry: LogEntry) => entry.id.toString())
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
