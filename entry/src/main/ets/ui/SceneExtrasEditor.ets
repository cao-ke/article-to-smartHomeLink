import { DeviceId, OPERATORS, Operator, SceneTarget } from '../core/Model';
import { MAX_SCENE_EXTRAS, SCENE_DEVICES, SCENE_READINGS, sceneTargetName, sceneTargetValue } from '../core/Scenarios';
import { DARK, INK, MUTED, SOFT } from './Theme';

const READINGS: SceneTarget[] = ['temperature', 'humidity', 'smoke'];
const TARGETS: SceneTarget[] = READINGS.concat(SCENE_DEVICES.map((item): SceneTarget => item.id));

export interface CheckDraft {
  minute: string;
  target: SceneTarget;
  operator: Operator;
  value: string;
}

export interface FaultDraft {
  minute: string;
  deviceId: DeviceId;
  offline: boolean;
}

@Extend(Button)
function editButton() {
  .height(34).fontSize(13).borderRadius(10).fontColor(INK).backgroundColor(SOFT)
}

@Component
export struct SceneExtrasEditor {
  @Prop checks: CheckDraft[] = [];
  @Prop faults: FaultDraft[] = [];
  onChecks: (checks: CheckDraft[]) => void = () => {};
  onFaults: (faults: FaultDraft[]) => void = () => {};

  private updateCheck(index: number, minute?: string, target?: SceneTarget, operator?: Operator, value?: string): void {
    const checks = this.checks.slice();
    const old = checks[index];
    checks[index] = {
      minute: minute ?? old.minute, target: target ?? old.target,
      operator: operator ?? old.operator, value: value ?? old.value
    };
    this.onChecks(checks);
  }

  private updateFault(index: number, minute?: string, deviceId?: DeviceId, offline?: boolean): void {
    const faults = this.faults.slice();
    const old = faults[index];
    faults[index] = {
      minute: minute ?? old.minute, deviceId: deviceId ?? old.deviceId, offline: offline ?? old.offline
    };
    this.onFaults(faults);
  }

  private addCheck(): void {
    const check: CheckDraft = { minute: '', target: 'ac', operator: 'eq', value: '1' };
    this.onChecks(this.checks.concat(check));
  }

  private addFault(): void {
    const fault: FaultDraft = { minute: '', deviceId: 'fan', offline: true };
    this.onFaults(this.faults.concat(fault));
  }

  @Builder
  checkRow(item: CheckDraft, index: number) {
    Column({ space: 5 }) {
      Row({ space: 6 }) {
        TextInput({ text: item.minute, placeholder: '分钟' }).type(InputType.Number)
          .width(64).height(36).backgroundColor(SOFT).accessibilityText('验收分钟')
          .onChange((value: string) => this.updateCheck(index, value))
        Select(TARGETS.map((value): SelectOption => ({ value: sceneTargetName(value) })))
          .value(sceneTargetName(item.target)).layoutWeight(1).onSelect((position: number) => {
            const target = TARGETS[position];
            this.updateCheck(index, undefined, target, READINGS.includes(target) ? 'ge' : 'eq',
              READINGS.includes(target) ? '' : '1');
          })
        Button('移除').editButton().onClick(() => {
          this.onChecks(this.checks.filter((_item: CheckDraft, position: number) => position !== index));
        })
      }.width('100%')
      if (READINGS.includes(item.target)) {
        Row({ space: 6 }) {
          Select(OPERATORS.map((value): SelectOption => ({ value: value.label })))
            .value(OPERATORS.find(value => value.id === item.operator)?.label ?? '≥')
            .onSelect((position: number) => this.updateCheck(index, undefined, undefined, OPERATORS[position].id))
          TextInput({ text: item.value, placeholder: SCENE_READINGS.find(value => value.id === item.target)?.unit ?? '读数' })
            .height(36).backgroundColor(SOFT).layoutWeight(1)
            .onChange((value: string) => this.updateCheck(index, undefined, undefined, undefined, value))
        }.width('100%')
      } else {
        Select([{ value: sceneTargetValue(item.target, 1) }, { value: sceneTargetValue(item.target, 0) }])
          .value(sceneTargetValue(item.target, Number(item.value)))
          .onSelect((position: number) => this.updateCheck(index, undefined, undefined, undefined, position === 0 ? '1' : '0'))
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  faultRow(item: FaultDraft, index: number) {
    Column({ space: 5 }) {
      Row({ space: 6 }) {
        TextInput({ text: item.minute, placeholder: '分钟' }).type(InputType.Number)
          .width(64).height(36).backgroundColor(SOFT).accessibilityText('故障分钟')
          .onChange((value: string) => this.updateFault(index, value))
        Select(SCENE_DEVICES.map((value): SelectOption => ({ value: value.name })))
          .value(sceneTargetName(item.deviceId)).layoutWeight(1)
          .onSelect((position: number) => this.updateFault(index, undefined, SCENE_DEVICES[position].id))
        Button('移除').editButton().onClick(() => {
          this.onFaults(this.faults.filter((_item: FaultDraft, position: number) => position !== index));
        })
      }.width('100%')
      Select([{ value: '设为离线' }, { value: '恢复在线' }])
        .value(item.offline ? '设为离线' : '恢复在线')
        .onSelect((position: number) => this.updateFault(index, undefined, undefined, position === 0))
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: 8 }) {
      Text('验收点').fontSize(16).fontWeight(FontWeight.Medium).fontColor(DARK)
      Text('指定分钟和预期状态，重放后自动检查。').fontSize(12).fontColor(MUTED)
      ForEach(this.checks, (item: CheckDraft, index: number) => {
        this.checkRow(item, index)
      }, (item: CheckDraft, index: number) => this.checks.length + ':' + index + ':' + item.target)
      if (this.checks.length < MAX_SCENE_EXTRAS) {
        Button('添加验收点').editButton().onClick(() => this.addCheck())
      }
      Text('设备故障').fontSize(16).fontWeight(FontWeight.Medium).fontColor(DARK)
      Text('设置离线或恢复的分钟。故障仅影响重放。').fontSize(12).fontColor(MUTED)
      ForEach(this.faults, (item: FaultDraft, index: number) => {
        this.faultRow(item, index)
      }, (item: FaultDraft, index: number) => this.faults.length + ':' + index + ':' + item.deviceId)
      if (this.faults.length < MAX_SCENE_EXTRAS) {
        Button('添加故障事件').editButton().onClick(() => this.addFault())
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
