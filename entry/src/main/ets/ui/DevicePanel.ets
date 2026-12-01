import { Device, DeviceId, Snapshot, deviceStateText, isSafetyDevice } from '../core/Model';
import { createSnapshot } from '../core/Defaults';
import { MUTED, CARD, DARK, DANGER, INK, SOFT } from './Theme';

@Extend(Button)
function quietButton() {
  .backgroundColor(SOFT).fontColor(INK).fontSize(13).borderRadius(12).height(38)
}

@Extend(Text)
function sectionTitle() {
  .fontSize(20).fontWeight(FontWeight.Bold).fontColor(INK)
}

@Extend(Text)
function detailText() {
  .fontSize(13).fontColor(MUTED).lineHeight(20)
}

@Component
export struct DevicePanel {
  @Prop data: Snapshot = createSnapshot();
  onToggle: (id: DeviceId) => void = () => {};
  onLock: (id: DeviceId) => void = () => {};

  private sensorValue(id: number): string {
    const env = this.data.environment;
    if (id === 0) return env.temperature + ' °C · ' + env.humidity + '% RH';
    if (id === 1) return env.light + ' lx · ' + (env.occupied ? '有人' : '无人');
    return env.smoke + ' ppm';
  }

  @Builder
  sensor(name: string, id: number) {
    Column({ space: 5 }) {
      Text(name).fontSize(15).fontWeight(FontWeight.Medium).fontColor(INK)
      Text(this.sensorValue(id)).detailText()
    }.width('100%').alignItems(HorizontalAlign.Start).padding(13).backgroundColor(CARD).borderRadius(13)
  }

  build() {
    Column({ space: 12 }) {
      Text('传感器').sectionTitle()
      this.sensor('温湿度传感器', 0)
      this.sensor('光照与人体传感器', 1)
      this.sensor('烟雾传感器', 2)
      Text('执行器').sectionTitle().margin({ top: 8 })
      Text('手动锁定会阻止普通规则操作设备。烟雾保护始终有效。').detailText()
      ForEach(this.data.devices, (device: Device) => {
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            Column({ space: 3 }) {
              Text(device.name).fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK)
              Text(this.data.smokeActive && isSafetyDevice(device.id) ? '烟雾保护中' : deviceStateText(device.id, device.on))
                .fontSize(13).fontColor(this.data.smokeActive && isSafetyDevice(device.id) ? DANGER : DARK)
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Button(deviceStateText(device.id, !device.on)).quietButton().onClick(() => this.onToggle(device.id))
          }.width('100%')
          Button(device.locked ? '解除锁定' : '手动锁定').quietButton().onClick(() => this.onLock(device.id))
        }.width('100%').alignItems(HorizontalAlign.Start).padding(14).backgroundColor(CARD).borderRadius(15)
      }, (device: Device) => device.id + device.on + device.locked + this.data.smokeActive)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
