import { DeviceEnergy, EnergySummary, emptyEnergy, estimatedCost, kilowattHours, parseTariff } from '../core/Energy';
import { CARD, DARK, DANGER, INK, MUTED, SOFT } from './Theme';

function usageText(wattMinutes: number): string {
  return Number(kilowattHours(wattMinutes).toFixed(6)).toString() + ' kWh';
}

@Component
export struct ReplayEnergyPanel {
  @Prop name: string = '';
  @Prop energy: EnergySummary = emptyEnergy();
  @Prop baselineWattMinutes: number | undefined = undefined;
  @Link tariff: string;
  @State showDevices: boolean = false;

  private costText(wattMinutes: number): string {
    const rate = parseTariff(this.tariff);
    if (rate === undefined) return '—';
    const cost = estimatedCost(wattMinutes, rate);
    if (cost > 0 && cost < 0.0001) return '不足 0.0001 元';
    return cost.toFixed(4) + ' 元';
  }

  private differenceText(baseline: number): string {
    const difference = this.energy.wattMinutes - baseline;
    if (difference === 0) return '两套规则估算用电相同';
    const less = difference < 0;
    const magnitude = Math.abs(difference);
    const usage = '当前规则比基线' + (less ? '少用 ' : '多用 ') + usageText(magnitude);
    const rate = parseTariff(this.tariff);
    if (rate === undefined) return usage;
    if (rate === 0) return usage + '，电费差额为 0 元';
    return usage + '，电费' + (less ? '少 ' : '多 ') + this.costText(magnitude);
  }

  @Builder
  deviceList() {
    Column({ space: 9 }) {
      ForEach(this.energy.devices.filter(item => item.watts > 0), (item: DeviceEnergy) => {
        Row({ space: 8 }) {
          Column({ space: 2 }) {
            Text(item.name).fontSize(14).fontColor(INK)
            Text(item.watts + ' W × ' + item.minutes + ' 分钟').fontSize(12).fontColor(MUTED)
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Text(usageText(item.wattMinutes)).fontSize(14).fontColor(INK)
        }.width('100%')
      }, (item: DeviceEnergy) => item.id + ':' + item.minutes)
      Text('智能窗帘只记录展开或收拢状态，未计入电机动作耗电。')
        .fontSize(12).fontColor(MUTED)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: 10 }) {
      Text('回放用电估算').fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK)
      Text(this.name).fontSize(13).fontColor(MUTED)
      Column({ space: 4 }) {
        Text((this.baselineWattMinutes === undefined ? '合计' : '当前规则') + '  ' + usageText(this.energy.wattMinutes))
          .fontSize(21).fontWeight(FontWeight.Bold).fontColor(DARK)
        Text('预计电费  ' + this.costText(this.energy.wattMinutes)).fontSize(14).fontColor(INK)
        if (this.baselineWattMinutes !== undefined) {
          Text('基线规则  ' + usageText(this.baselineWattMinutes) + ' · ' + this.costText(this.baselineWattMinutes))
            .fontSize(14).fontColor(INK)
          Text(this.differenceText(this.baselineWattMinutes))
            .fontSize(14).fontWeight(FontWeight.Medium).fontColor(DARK)
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(12).backgroundColor(SOFT).borderRadius(10)
      Row({ space: 7 }) {
        Text('模拟电价').fontSize(14).fontColor(INK)
        TextInput({ text: this.tariff, placeholder: '0.60' })
          .type(InputType.NUMBER_DECIMAL).layoutWeight(1).height(38).backgroundColor(SOFT)
          .accessibilityText('模拟电价，每千瓦时多少元')
          .onChange((value: string) => this.tariff = value)
        Text('元/kWh').fontSize(13).fontColor(MUTED)
      }.width('100%')
      if (parseTariff(this.tariff) === undefined) {
        Text('请输入 0 至 10 的电价，最多 4 位小数。').fontSize(12).fontColor(DANGER)
      }
      Text('按设备的参考功率和在线运行分钟估算。修改电价会同步换算本页费用。')
        .fontSize(12).fontColor(MUTED)
      Button(this.showDevices ? '收起设备明细' : '查看设备明细').height(34).fontSize(13)
        .borderRadius(10).fontColor(INK).backgroundColor(SOFT).onClick(() => this.showDevices = !this.showDevices)
      if (this.showDevices) {
        this.deviceList()
      }
    }.width('100%').padding(14).alignItems(HorizontalAlign.Start).backgroundColor(CARD).borderRadius(15)
  }
}
