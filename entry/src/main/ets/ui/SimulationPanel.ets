import { FIELDS, Field, FieldInfo, Snapshot, clock, fieldValue, formatValue } from '../core/Model';
import { createSnapshot } from '../core/Defaults';
import { PRESETS, Preset } from '../core/Simulator';
import { MUTED, CARD, DARK, DANGER, INK, SOFT } from './Theme';

@Extend(Button)
function mainButton() {
  .backgroundColor(DARK).fontColor(Color.White).fontSize(14).borderRadius(12).height(42)
}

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
export struct SimulationPanel {
  @Prop data: Snapshot = createSnapshot();
  @State timeInput: string = '';
  @State feedback: string = '';
  onPreset: (index: number) => void = () => {};
  onSetting: (on: boolean) => void = () => {};
  onField: (id: Field, value: number) => void = () => {};
  onStep: (minutes: number) => void = () => {};
  onScenarios: () => void = () => {};

  private applyTime(): void {
    const time = this.timeInput.trim();
    if (!/^([01]?\d|2[0-3]):[0-5]\d$/.test(time)) {
      this.feedback = '输入 00:00–23:59，例如 21:30';
      return;
    }
    const parts = time.split(':');
    this.onField('minute', Number(parts[0]) * 60 + Number(parts[1]));
    this.timeInput = '';
    this.feedback = '';
  }

  @Builder
  slider(info: FieldInfo) {
    Column({ space: 4 }) {
      Row() {
        Text(info.label).fontSize(15).fontWeight(FontWeight.Medium).fontColor(INK)
        Blank()
        Text(formatValue(info.id, fieldValue(this.data.environment, info.id))).fontSize(16).fontColor(DARK)
      }.width('100%')
      Slider({
        value: fieldValue(this.data.environment, info.id), min: info.min, max: info.max, step: info.step
      }).selectedColor(DARK).accessibilityText(info.label).onChange((value: number, mode: SliderChangeMode) => {
        if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) this.onField(info.id, value);
      })
    }.width('100%')
  }

  build() {
    Column({ space: 14 }) {
      Row() {
        Text('场景预设').sectionTitle()
        Blank()
        Button('场景脚本').quietButton().onClick(() => this.onScenarios())
      }.width('100%')
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(PRESETS, (item: Preset, index: number) => {
          Button(item.name).quietButton().width('30%').margin({ right: '3%', bottom: 8 })
            .onClick(() => this.onPreset(index))
        }, (item: Preset) => item.name)
      }.width('100%')
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          Column({ space: 4 }) {
            Text(clock(this.data.environment.minute)).fontSize(28).fontWeight(FontWeight.Bold).fontColor(INK)
            Text('自动推进每 2 秒走 1 模拟分钟').detailText()
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.data.settings.autoAdvance })
            .selectedColor(DARK).accessibilityText('自动推进').onChange((on: boolean) => {
              if (on !== this.data.settings.autoAdvance) this.onSetting(on);
            })
        }.width('100%')
        Row({ space: 8 }) {
          Button('推进 1 分钟').mainButton().layoutWeight(1).onClick(() => this.onStep(1))
          Button('推进 5 分钟').quietButton().layoutWeight(1).onClick(() => this.onStep(5))
        }.width('100%')
        Row({ space: 8 }) {
          TextInput({ text: this.timeInput, placeholder: '设置时间 HH:mm' }).fontSize(14)
            .height(40).backgroundColor(SOFT).layoutWeight(1).onChange(value => this.timeInput = value)
          Button('应用时间').quietButton().onClick(() => this.applyTime())
        }.width('100%')
        if (this.feedback) {
          Text(this.feedback).fontSize(13).fontColor(DANGER)
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(16).backgroundColor(CARD).borderRadius(16)

      Text('环境变量').sectionTitle()
      Column({ space: 10 }) {
        Row() {
          Text(this.data.environment.occupied ? '宿舍内有人' : '宿舍内无人').fontColor(INK)
          Blank()
          Toggle({ type: ToggleType.Switch, isOn: this.data.environment.occupied }).selectedColor(DARK)
            .accessibilityText('宿舍内有人').onChange((on: boolean) => {
              if (on !== this.data.environment.occupied) this.onField('occupied', on ? 1 : 0);
            })
        }.width('100%')
        ForEach(FIELDS.slice(1, 5), (info: FieldInfo) => {
          this.slider(info)
        }, (info: FieldInfo) => info.id)
      }.width('100%').padding(16).backgroundColor(CARD).borderRadius(16)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
