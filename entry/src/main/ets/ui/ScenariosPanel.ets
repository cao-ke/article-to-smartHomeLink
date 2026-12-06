import { SceneEvent, SceneScript } from '../core/Model';
import { MAX_SCENE_EVENTS, demoScript } from '../core/Scenarios';
import { PRESETS } from '../core/Simulator';
import { ReplayResult } from '../core/Replay';
import { ReplayChart } from './ReplayChart';
import { ACCENT, CARD, DARK, DANGER, INK, MUTED, SOFT } from './Theme';

interface EventDraft {
  key: number;
  minute: string;
  preset: number;
}

@Extend(Button)
function quietButton() {
  .height(36).fontSize(13).borderRadius(10).fontColor(INK).backgroundColor(SOFT)
}

@Extend(Button)
function mainButton() {
  .height(39).fontSize(14).borderRadius(12).fontColor(Color.White).backgroundColor(DARK)
}

@Component
export struct ScenariosPanel {
  @Prop scripts: SceneScript[] = [];
  @State editing: boolean = false;
  @State name: string = '';
  @State duration: string = '';
  @State events: EventDraft[] = [];
  @State error: string = '';
  @State pendingDelete: string = '';
  @State result: ReplayResult = { name: '', error: '', samples: [] };
  private editingId: string = '';
  private nextKey: number = 0;
  onBack: () => void = () => {};
  onSave: (script: SceneScript) => string = () => '保存不可用';
  onDelete: (id: string) => void = () => {};
  onReplay: (script: SceneScript) => ReplayResult =
    () => ({ name: '', error: '重放不可用', samples: [] });

  private edit(script?: SceneScript): void {
    this.editingId = script?.id ?? '';
    this.name = script?.name ?? '';
    this.duration = script?.duration.toString() ?? '18';
    this.events = script?.events.map((item: SceneEvent): EventDraft =>
      ({ key: this.nextKey++, minute: item.at.toString(), preset: item.preset })) ??
      [{ key: this.nextKey++, minute: '0', preset: 0 }];
    this.error = '';
    this.editing = true;
  }

  private changeEvent(key: number, minute: string, preset: number): void {
    this.events = this.events.map((item: EventDraft): EventDraft =>
      item.key === key ? { key: key, minute: minute, preset: preset } : item);
  }

  private changeMinute(key: number, minute: string): void {
    const item = this.events.find(option => option.key === key);
    if (item) this.changeEvent(key, minute, item.preset);
  }

  private changePreset(key: number, preset: number): void {
    const item = this.events.find(option => option.key === key);
    if (item) this.changeEvent(key, item.minute, preset);
  }

  private save(): void {
    if (!/^\d+$/.test(this.duration.trim()) || this.events.some(item => !/^\d+$/.test(item.minute.trim()))) {
      this.error = '请输入整数分钟，包括重放时长和每项事件时间';
      return;
    }
    const script: SceneScript = {
      id: this.editingId, name: this.name, duration: Number(this.duration),
      events: this.events.map((item: EventDraft): SceneEvent => ({ at: Number(item.minute), preset: item.preset }))
    };
    this.error = this.onSave(script);
    if (!this.error) this.editing = false;
  }

  private replay(script: SceneScript): void {
    this.result = this.onReplay(script);
    this.error = this.result.error;
  }

  @Builder
  editor() {
    Column({ space: 10 }) {
      Text(this.editingId ? '编辑脚本' : '新建脚本').fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK)
      TextInput({ text: this.name, placeholder: '脚本名称' }).height(42).backgroundColor(SOFT)
        .maxLength(30).onChange((value: string) => this.name = value)
      Row({ space: 8 }) {
        Text('重放时长（1–120 分钟）').fontSize(13).fontColor(MUTED).layoutWeight(1)
        TextInput({ text: this.duration }).type(InputType.Number).width(90).height(36)
          .backgroundColor(SOFT).onChange((value: string) => this.duration = value)
      }.width('100%')
      Text('第 0 分钟为起点。每分钟可应用一个预设。').fontSize(12).fontColor(MUTED)
      ForEach(this.events, (item: EventDraft) => {
        Row({ space: 6 }) {
          TextInput({ text: item.minute, placeholder: '分钟' }).type(InputType.Number)
            .width(65).height(38).backgroundColor(SOFT).accessibilityText('事件分钟')
            .onChange((value: string) => this.changeMinute(item.key, value))
          Select(PRESETS.map((preset): SelectOption => ({ value: preset.name })))
            .value(PRESETS[item.preset].name).layoutWeight(1)
            .onSelect((index: number) => this.changePreset(item.key, index))
          if (this.events.length > 1) {
            Button('移除').quietButton().onClick(() => {
              this.events = this.events.filter(event => event.key !== item.key);
            })
          }
        }.width('100%')
      }, (item: EventDraft) => item.key + ':' + item.preset + ':' + this.events.length)
      if (this.events.length < MAX_SCENE_EVENTS) {
        Button('添加预设事件').quietButton().onClick(() => {
          const item: EventDraft = { key: this.nextKey++, minute: '', preset: 0 };
          this.events = this.events.concat(item);
        })
      }
      if (this.error) {
        Text(this.error).fontSize(13).fontColor(DANGER)
      }
      Row({ space: 8 }) {
        Button('取消').quietButton().layoutWeight(1).onClick(() => {
          this.editing = false;
          this.error = '';
        })
        Button('保存脚本').mainButton().layoutWeight(1).onClick(() => this.save())
      }.width('100%')
    }.width('100%').padding(14).alignItems(HorizontalAlign.Start).backgroundColor(CARD).borderRadius(15)
  }

  private describe(script: SceneScript): string {
    return script.events.map(event => event.at + ' 分 ' + PRESETS[event.preset].name).join(' · ');
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Button('返回仿真').quietButton().onClick(() => this.onBack())
        Blank()
        if (!this.editing) {
          Button('新建脚本').mainButton().onClick(() => this.edit())
        }
      }.width('100%')
      if (this.editing) {
        this.editor()
      } else {
        Column({ space: 8 }) {
          Text('高温 → 无人 → 烟雾异常').fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK)
          Text('重放从初始设备状态开始，使用当前已保存的规则。').fontSize(13).fontColor(MUTED)
          Row({ space: 8 }) {
            Button('重放示例').height(36).fontSize(13).borderRadius(10).fontColor(INK)
              .backgroundColor(ACCENT).onClick(() => this.replay(demoScript()))
            Button('用作模板').quietButton().onClick(() => this.edit(demoScript()))
          }.width('100%')
        }.width('100%').padding(14).alignItems(HorizontalAlign.Start).backgroundColor(CARD).borderRadius(15)
        if (this.error) {
          Text(this.error).fontSize(13).fontColor(DANGER)
        }
        if (this.result.samples.length > 0) {
          ReplayChart({ result: this.result })
        }
        if (this.scripts.length > 0) {
          Text('已保存脚本').fontSize(19).fontWeight(FontWeight.Bold).fontColor(INK)
        }
        ForEach(this.scripts, (script: SceneScript) => {
          Column({ space: 8 }) {
            Text(script.name).fontSize(17).fontWeight(FontWeight.Medium).fontColor(INK)
            Text(this.describe(script) + ' · 共 ' + script.duration + ' 分钟').fontSize(13).fontColor(MUTED)
            if (this.pendingDelete === script.id) {
              Row({ space: 7 }) {
                Text('删除此脚本？').fontSize(13).fontColor(DANGER).layoutWeight(1)
                Button('取消').quietButton().onClick(() => this.pendingDelete = '')
                Button('确认删除').quietButton().fontColor(DANGER).onClick(() => {
                  this.onDelete(script.id);
                  this.pendingDelete = '';
                })
              }.width('100%')
            } else {
              Row({ space: 7 }) {
                Button('重放').mainButton().onClick(() => this.replay(script))
                Button('编辑').quietButton().onClick(() => this.edit(script))
                Button('删除').quietButton().onClick(() => this.pendingDelete = script.id)
              }.width('100%')
            }
          }.width('100%').padding(14).alignItems(HorizontalAlign.Start).backgroundColor(CARD).borderRadius(15)
        }, (script: SceneScript) => script.id + JSON.stringify(script))
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
