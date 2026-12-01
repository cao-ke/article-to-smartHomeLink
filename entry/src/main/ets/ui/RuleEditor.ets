import { Action, Condition, Device, FIELDS, Field, OPERATORS, Rule, cloneRule, createDevices } from '../core/Model';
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

export function emptyDraft(): Rule {
  return {
    id: '', name: '', enabled: true, combination: 'AND', priority: 50, cooldown: 0,
    conditions: [{ field: 'temperature', operator: 'ge', value: 30 }],
    actions: [{ deviceId: 'light', on: true }]
  };
}

@Component
export struct RuleEditor {
  @Prop initial: Rule = emptyDraft();
  @State draft: Rule = emptyDraft();
  @State inputs: string[] = [];
  @State priority: string = '';
  @State cooldown: string = '';
  @State error: string = '';
  private devices: Device[] = createDevices();
  onCancel: () => void = () => {};
  onSave: (rule: Rule) => string = () => '';

  aboutToAppear(): void {
    this.draft = cloneRule(this.initial);
    this.inputs = this.draft.conditions.map(item => item.value.toString());
    this.priority = this.draft.priority.toString();
    this.cooldown = this.draft.cooldown.toString();
  }

  private updateField(index: number, field: Field): void {
    const next = cloneRule(this.draft);
    const info = FIELDS.find(item => item.id === field);
    if (!info) return;
    next.conditions[index] = { field: field, operator: field === 'occupied' ? 'eq' : 'ge', value: info.min };
    this.inputs[index] = info.min.toString();
    this.draft = next;
  }

  private addCondition(): void {
    const draft = cloneRule(this.draft);
    draft.conditions.push({ field: 'temperature', operator: 'ge', value: 30 });
    this.inputs = this.inputs.concat('30');
    this.draft = draft;
  }

  private dropCondition(index: number): void {
    const draft = cloneRule(this.draft);
    draft.conditions.splice(index, 1);
    this.inputs = this.inputs.filter((item: string, position: number) => position !== index);
    this.draft = draft;
  }

  private addAction(): void {
    const available = this.devices.find(device => !this.draft.actions.some(action => action.deviceId === device.id));
    if (!available) return;
    const draft = cloneRule(this.draft);
    draft.actions.push({ deviceId: available.id, on: true });
    this.draft = draft;
  }

  private availableDevices(action: Action): Device[] {
    return this.devices.filter(device => device.id === action.deviceId ||
      !this.draft.actions.some(item => item.deviceId === device.id));
  }

  private save(): void {
    const next = cloneRule(this.draft);
    if (!/^\d+$/.test(this.priority.trim()) || !/^\d+$/.test(this.cooldown.trim())) {
      this.error = '请输入整数优先级和冷却时间';
      return;
    }
    next.priority = Number(this.priority);
    next.cooldown = Number(this.cooldown);
    for (let index = 0; index < next.conditions.length; index++) {
      if (!/^\d+(\.\d+)?$/.test(this.inputs[index]?.trim() ?? '')) {
        this.error = '条件 ' + (index + 1) + ' 需要有效阈值';
        return;
      }
      next.conditions[index].value = Number(this.inputs[index]);
    }
    this.error = this.onSave(next);
  }

  @Builder
  conditionRow(condition: Condition, index: number) {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Select(FIELDS.map((item): SelectOption => ({ value: item.label })))
          .value(FIELDS.find(item => item.id === condition.field)?.label ?? '')
          .font({ size: 14 }).layoutWeight(1).onSelect(position => this.updateField(index, FIELDS[position].id))
        Select(OPERATORS.filter(item => condition.field !== 'occupied' || item.id === 'eq' || item.id === 'ne')
          .map((item): SelectOption => ({ value: item.label })))
          .value(OPERATORS.find(item => item.id === condition.operator)?.label ?? '')
          .onSelect(position => {
            const choices = OPERATORS.filter(item => condition.field !== 'occupied' || item.id === 'eq' || item.id === 'ne');
            const draft = cloneRule(this.draft);
            draft.conditions[index].operator = choices[position].id;
            this.draft = draft;
          })
        if (this.draft.conditions.length > 1) {
          Button('移除').quietButton().onClick(() => this.dropCondition(index))
        }
      }.width('100%')
      if (condition.field === 'occupied') {
        Select([{ value: '无人' }, { value: '有人' }]).value(this.inputs[index] === '1' ? '有人' : '无人')
          .onSelect(position => {
            const inputs = this.inputs.slice();
            inputs[index] = position.toString();
            this.inputs = inputs;
          })
      } else {
        TextInput({ text: this.inputs[index], placeholder: '阈值' }).height(40).backgroundColor(SOFT)
          .onChange(value => this.inputs[index] = value)
        Text(condition.field === 'minute' ? '从午夜起的分钟数，例如 21:00 填 1260' :
          '单位 ' + (FIELDS.find(item => item.id === condition.field)?.unit ?? '')).detailText()
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(12).backgroundColor(CARD).borderRadius(12)
  }

  @Builder
  actionRow(action: Action, index: number) {
    Row({ space: 6 }) {
      Select(this.availableDevices(action).map((item): SelectOption => ({ value: item.name })))
        .value(this.devices.find(item => item.id === action.deviceId)?.name ?? '')
        .font({ size: 14 }).layoutWeight(1).onSelect(position => {
          const next = cloneRule(this.draft);
          next.actions[index].deviceId = this.availableDevices(action)[position].id;
          this.draft = next;
        })
      Select([{ value: action.deviceId === 'curtain' ? '收拢' : '关闭' },
        { value: action.deviceId === 'curtain' ? '展开' : '开启' }])
        .value(action.deviceId === 'curtain' ? (action.on ? '展开' : '收拢') : (action.on ? '开启' : '关闭'))
        .onSelect(position => {
          const next = cloneRule(this.draft);
          next.actions[index].on = position === 1;
          this.draft = next;
        })
      if (this.draft.actions.length > 1) {
        Button('移除').quietButton().onClick(() => {
          const next = cloneRule(this.draft);
          next.actions.splice(index, 1);
          this.draft = next;
        })
      }
    }.width('100%').padding(10).backgroundColor(CARD).borderRadius(12)
  }

  build() {
    Column({ space: 12 }) {
      if (this.error) {
        Text(this.error).fontSize(14).fontColor(DANGER)
      }
      Column({ space: 9 }) {
        Text('规则名称').detailText()
        TextInput({ text: this.draft.name, placeholder: '例如 晚间通风' }).height(42).backgroundColor(SOFT)
          .maxLength(30).onChange(value => this.draft.name = value)
        Row({ space: 10 }) {
          Column({ space: 5 }) {
            Text('优先级 0–99').detailText()
            TextInput({ text: this.priority }).height(40).backgroundColor(SOFT)
              .type(InputType.Number).onChange(value => this.priority = value)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          Column({ space: 5 }) {
            Text('冷却分钟 0–1440').detailText()
            TextInput({ text: this.cooldown }).height(40).backgroundColor(SOFT)
              .type(InputType.Number).onChange(value => this.cooldown = value)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%')
        Row() {
          Text('保存后启用').fontColor(INK)
          Blank()
          Toggle({ type: ToggleType.Switch, isOn: this.draft.enabled }).selectedColor(DARK)
            .accessibilityText('保存后启用').onChange((on: boolean) => this.draft.enabled = on)
        }.width('100%')
      }.width('100%').alignItems(HorizontalAlign.Start).padding(14).backgroundColor(CARD).borderRadius(14)
      Row() {
        Text('触发条件').sectionTitle()
        Blank()
        Select([{ value: 'AND 全部满足' }, { value: 'OR 任一满足' }])
          .value(this.draft.combination === 'AND' ? 'AND 全部满足' : 'OR 任一满足')
          .onSelect(position => this.draft.combination = position === 0 ? 'AND' : 'OR')
      }.width('100%')
      ForEach(this.draft.conditions, (item: Condition, index: number) => {
        this.conditionRow(item, index)
      }, (item: Condition, index: number) => index + ':' + item.field + ':' + item.operator)
      if (this.draft.conditions.length < 8) {
        Button('添加条件').quietButton().onClick(() => this.addCondition())
      }
      Text('执行动作').sectionTitle()
      ForEach(this.draft.actions, (item: Action, index: number) => {
        this.actionRow(item, index)
      }, (item: Action, index: number) => index + ':' + item.deviceId + ':' + JSON.stringify(this.draft.actions))
      if (this.draft.actions.length < this.devices.length) {
        Button('添加动作').quietButton().onClick(() => this.addAction())
      }
      if (this.error) {
        Text(this.error).fontSize(14).fontColor(DANGER)
      }
      Row({ space: 8 }) {
        Button('取消').quietButton().layoutWeight(1).onClick(() => this.onCancel())
        Button('保存规则').mainButton().layoutWeight(1).onClick(() => this.save())
      }.width('100%').margin({ top: 8 })
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
