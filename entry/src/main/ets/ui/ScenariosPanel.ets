import { SceneCheck, SceneEvent, SceneFault, SceneScript } from '../core/Model';
import { MAX_SCENE_EVENTS, demoScript, faultDemoScript } from '../core/Scenarios';
import { PRESETS } from '../core/Simulator';
import { ComparisonRow, ReplayComparison, ReplayResult } from '../core/Replay';
import { DEFAULT_TARIFF, emptyEnergy } from '../core/Energy';
import { ReplayChart } from './ReplayChart';
import { ReplayEnergyPanel } from './ReplayEnergyPanel';
import { CheckDraft, FaultDraft, SceneExtrasEditor } from './SceneExtrasEditor';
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
  @State checks: CheckDraft[] = [];
  @State faults: FaultDraft[] = [];
  @State error: string = '';
  @State pendingDelete: string = '';
  @State result: ReplayResult = { name: '', error: '', samples: [], checks: [], energy: emptyEnergy() };
  @State comparison: ComparisonRow[] = [];
  @State baselineWattMinutes: number | undefined = undefined;
  @State tariff: string = DEFAULT_TARIFF.toFixed(2);
  private editingId: string = '';
  private nextKey: number = 0;
  onBack: () => void = () => {};
  onSave: (script: SceneScript) => string = () => '保存不可用';
  onDelete: (id: string) => void = () => {};
  onReplay: (script: SceneScript) => ReplayResult =
    () => ({ name: '', error: '重放不可用', samples: [], checks: [], energy: emptyEnergy() });
  onBaseline: (id: string) => string = () => '保存基线不可用';
  onCompare: (script: SceneScript) => ReplayComparison =
    () => ({ error: '规则对比不可用', current: { name: '', error: '', samples: [], checks: [], energy: emptyEnergy() }, rows: [] });

  private edit(script?: SceneScript): void {
    this.editingId = script?.id ?? '';
    this.name = script?.name ?? '';
    this.duration = script?.duration.toString() ?? '18';
    this.events = script?.events.map((item: SceneEvent): EventDraft =>
      ({ key: this.nextKey++, minute: item.at.toString(), preset: item.preset })) ??
      [{ key: this.nextKey++, minute: '0', preset: 0 }];
    this.checks = (script?.checks ?? []).map((item: SceneCheck): CheckDraft =>
      ({ minute: item.at.toString(), target: item.target, operator: item.operator, value: item.value.toString() }));
    this.faults = (script?.faults ?? []).map((item: SceneFault): FaultDraft =>
      ({ minute: item.at.toString(), deviceId: item.deviceId, offline: item.offline }));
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
    if (!/^\d+$/.test(this.duration.trim()) || this.events.some(item => !/^\d+$/.test(item.minute.trim())) ||
      this.checks.some(item => !/^\d+$/.test(item.minute.trim())) ||
      this.faults.some(item => !/^\d+$/.test(item.minute.trim()))) {
      this.error = '请输入整数分钟，包括时长、预设事件、验收点和故障事件';
      return;
    }
    if (this.checks.some(item => !/^\d+(\.\d+)?$/.test(item.value.trim()))) {
      this.error = '请填写验收点的预期读数';
      return;
    }
    const script: SceneScript = {
      id: this.editingId, name: this.name, duration: Number(this.duration),
      events: this.events.map((item: EventDraft): SceneEvent => ({ at: Number(item.minute), preset: item.preset })),
      checks: this.checks.map((item: CheckDraft): SceneCheck =>
        ({ at: Number(item.minute), target: item.target, operator: item.operator, value: Number(item.value) })),
      faults: this.faults.map((item: FaultDraft): SceneFault =>
        ({ at: Number(item.minute), deviceId: item.deviceId, offline: item.offline }))
    };
    this.error = this.onSave(script);
    if (!this.error) this.editing = false;
  }

  private replay(script: SceneScript): void {
    this.result = this.onReplay(script);
    this.error = this.result.error;
    this.comparison = [];
    this.baselineWattMinutes = undefined;
  }

  private compare(script: SceneScript): void {
    const compared = this.onCompare(script);
    this.error = compared.error;
    this.result = compared.current;
    this.comparison = compared.rows;
    this.baselineWattMinutes = compared.baselineEnergy?.wattMinutes;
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
      SceneExtrasEditor({
        checks: this.checks, faults: this.faults,
        onChecks: (checks: CheckDraft[]) => this.checks = checks,
        onFaults: (faults: FaultDraft[]) => this.faults = faults
      })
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

  @Builder
  comparisonTable() {
    Column({ space: 9 }) {
      Text('规则对比 · ' + this.result.name).fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK)
      Text('两套规则重放同一脚本。下方曲线使用当前规则。').fontSize(12).fontColor(MUTED)
      Row({ space: 6 }) {
        Text('指标').layoutWeight(2).fontSize(12).fontColor(MUTED)
        Text('基线规则').layoutWeight(1).fontSize(12).fontColor(MUTED)
        Text('当前规则').layoutWeight(1).fontSize(12).fontColor(MUTED)
      }.width('100%')
      ForEach(this.comparison, (row: ComparisonRow) => {
        Row({ space: 6 }) {
          Text(row.label).layoutWeight(2).fontSize(13).fontColor(INK)
          Text(row.baseline).layoutWeight(1).fontSize(13).fontColor(INK)
          Text(row.current).layoutWeight(1).fontSize(13).fontColor(INK)
        }.width('100%')
      }, (row: ComparisonRow, index: number) => index + ':' + row.label + row.baseline + row.current)
    }.width('100%').padding(14).alignItems(HorizontalAlign.Start).backgroundColor(CARD).borderRadius(15)
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        if (!this.editing && this.result.samples.length > 0) {
          Button('返回脚本列表').quietButton().onClick(() => {
            this.result = { name: '', error: '', samples: [], checks: [], energy: emptyEnergy() };
            this.comparison = [];
            this.baselineWattMinutes = undefined;
            this.error = '';
          })
        } else {
          Button('返回仿真').quietButton().onClick(() => this.onBack())
        }
        Blank()
        if (!this.editing && this.result.samples.length === 0) {
          Button('新建脚本').mainButton().onClick(() => this.edit())
        }
      }.width('100%')
      if (this.editing) {
        this.editor()
      } else if (this.result.samples.length > 0) {
        if (this.error) {
          Text(this.error).fontSize(13).fontColor(DANGER)
        }
        ReplayEnergyPanel({
          name: this.result.name, energy: this.result.energy, baselineWattMinutes: this.baselineWattMinutes,
          tariff: $tariff
        })
        if (this.comparison.length > 0) {
          this.comparisonTable()
        }
        ReplayChart({ result: this.result })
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
        Column({ space: 8 }) {
          Text('排风扇离线演练').fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK)
          Text('烟雾触发时排风扇离线，第 4 分钟恢复。第 0 分钟的排风验收预期会失败。')
            .fontSize(13).fontColor(MUTED)
          Row({ space: 8 }) {
            Button('重放故障').mainButton().onClick(() => this.replay(faultDemoScript()))
            Button('用作模板').quietButton().onClick(() => this.edit(faultDemoScript()))
          }.width('100%')
        }.width('100%').padding(14).alignItems(HorizontalAlign.Start).backgroundColor(CARD).borderRadius(15)
        if (this.error) {
          Text(this.error).fontSize(13).fontColor(DANGER)
        }
        if (this.scripts.length > 0) {
          Text('已保存脚本').fontSize(19).fontWeight(FontWeight.Bold).fontColor(INK)
        }
        ForEach(this.scripts, (script: SceneScript) => {
          Column({ space: 8 }) {
            Text(script.name).fontSize(17).fontWeight(FontWeight.Medium).fontColor(INK)
            Text(this.describe(script) + ' · 共 ' + script.duration + ' 分钟').fontSize(13).fontColor(MUTED)
            Text((script.checks?.length ?? 0) + ' 项验收 · ' + (script.faults?.length ?? 0) + ' 项故障事件')
              .fontSize(12).fontColor(MUTED)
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
              Row({ space: 7 }) {
                Button(script.baselineRules ? '更新基线' : '保存规则基线').quietButton()
                  .onClick(() => this.error = this.onBaseline(script.id))
                if (script.baselineRules) {
                  Button('对比基线与当前规则').quietButton().onClick(() => this.compare(script))
                }
              }.width('100%')
            }
          }.width('100%').padding(14).alignItems(HorizontalAlign.Start).backgroundColor(CARD).borderRadius(15)
        }, (script: SceneScript) => script.id + JSON.stringify(script))
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
