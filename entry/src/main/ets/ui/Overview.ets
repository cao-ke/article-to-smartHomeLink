import { Device, FIELDS, Field, Snapshot, clock, fieldValue, formatValue } from '../core/Model';
import { createSnapshot } from '../core/Defaults';
import { ACCENT, CARD, DARK, DANGER, INK, MUTED, SOFT_DANGER } from './Theme';

@Extend(Text)
function sectionTitle() {
  .fontSize(20).fontWeight(FontWeight.Bold).fontColor(INK)
}

@Extend(Text)
function detailText() {
  .fontSize(13).fontColor(MUTED).lineHeight(20)
}

@Component
export struct Overview {
  @Prop data: Snapshot = createSnapshot();
  onSimulator: () => void = () => {};
  onLogs: () => void = () => {};

  @Builder
  metric(field: Field) {
    Column({ space: 7 }) {
      Text(FIELDS.find(item => item.id === field)?.label ?? '').detailText()
      Text(formatValue(field, fieldValue(this.data.environment, field))).fontSize(23).fontWeight(FontWeight.Bold).fontColor(INK)
    }
    .alignItems(HorizontalAlign.Start).layoutWeight(1).padding(14)
    .backgroundColor(CARD).borderRadius(15)
  }

  build() {
    Column({ space: 14 }) {
      Column({ space: 10 }) {
        Row() {
          Text('智能宿舍').fontSize(15).fontColor(ACCENT)
          Blank()
          Text(this.data.settings.autoAdvance ? '自动推进中' : '手动推进').fontSize(12).fontColor(ACCENT)
        }.width('100%')
        Text(clock(this.data.environment.minute)).fontSize(50).fontWeight(FontWeight.Bold).fontColor(Color.White)
        Text(this.data.environment.occupied ? '当前有人' : '当前无人').fontSize(16).fontColor('#DEE9DF')
        Button('打开环境仿真').height(40).borderRadius(12).fontSize(14)
          .backgroundColor(ACCENT).fontColor(DARK).margin({ top: 6 }).onClick(() => this.onSimulator())
      }.width('100%').alignItems(HorizontalAlign.Start).padding(20).backgroundColor(DARK).borderRadius(22)

      if (this.data.smokeActive) {
        Column({ space: 4 }) {
          Text('烟雾保护开启').fontSize(17).fontWeight(FontWeight.Bold).fontColor(DANGER)
          Text('烟雾 ' + this.data.environment.smoke + ' ppm · 报警和排烟运行中').detailText()
        }.width('100%').alignItems(HorizontalAlign.Start).padding(14).backgroundColor(SOFT_DANGER).borderRadius(14)
      }

      Text('实时读数').sectionTitle()
      Row({ space: 10 }) {
        this.metric('temperature')
        this.metric('humidity')
      }.width('100%')
      Row({ space: 10 }) {
        this.metric('light')
        this.metric('smoke')
      }.width('100%')

      Text('运行设备').sectionTitle()
      Column({ space: 8 }) {
        ForEach(this.data.devices.filter((device: Device) => device.on), (device: Device) => {
          Text(device.name).fontSize(15).fontColor(INK)
        }, (device: Device) => device.id + device.on)
        if (!this.data.devices.some((device: Device) => device.on)) {
          Text('当前没有运行中的执行器').detailText()
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(15).backgroundColor(CARD).borderRadius(15)

      Row() {
        Text('最近记录').sectionTitle()
        Blank()
        Button('查看日志').height(36).fontSize(13).backgroundColor('transparent').fontColor(DARK)
          .onClick(() => this.onLogs())
      }.width('100%')
      Column({ space: 6 }) {
        Text(this.data.logs[0]?.title ?? '等待操作或场景触发').fontSize(15).fontColor(MUTED)
        if (this.data.logs.length > 0) {
          Text(this.data.logs[0].detail).detailText()
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(15).backgroundColor(CARD).borderRadius(15)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
