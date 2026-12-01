import { Rule, Snapshot, createSafetyRule, deviceStateText } from '../core/Model';
import { createSnapshot } from '../core/Defaults';
import { describeCondition } from '../core/RuleEngine';
import { MUTED, CARD, DARK, DANGER, INK, SOFT_DANGER, SOFT } from './Theme';

@Extend(Button)
function mainButton() {
  .backgroundColor(DARK).fontColor(Color.White).fontSize(14).borderRadius(12).height(42)
}

@Extend(Button)
function quietButton() {
  .backgroundColor(SOFT).fontColor(INK).fontSize(13).borderRadius(12).height(38)
}

@Extend(Text)
function detailText() {
  .fontSize(13).fontColor(MUTED).lineHeight(20)
}

@Component
export struct RulesPanel {
  @Prop data: Snapshot = createSnapshot();
  @State pendingDelete: string = '';
  onNew: () => void = () => {};
  onEdit: (rule: Rule) => void = () => {};
  onCopy: (id: string) => void = () => {};
  onToggle: (id: string) => void = () => {};
  onDelete: (id: string) => void = () => {};

  private conditionSummary(rule: Rule): string {
    return rule.conditions.map(item => describeCondition(item)).join(rule.combination === 'AND' ? ' 且 ' : ' 或 ');
  }

  private actionSummary(rule: Rule): string {
    return rule.actions.map(action => {
      const name = this.data.devices.find(device => device.id === action.deviceId)?.name ?? action.deviceId;
      return name + ' ' + deviceStateText(action.deviceId, action.on);
    }).join(' · ');
  }

  @Builder
  safety() {
    Column({ space: 7 }) {
      Text('烟雾安全联动').fontColor(DANGER).fontWeight(FontWeight.Bold).fontSize(17)
      Text(this.conditionSummary(createSafetyRule())).detailText()
      Text(this.actionSummary(createSafetyRule())).detailText()
      Text('始终启用 · 最高优先级 · ≤ 40 ppm 解除保护').detailText()
    }.width('100%').alignItems(HorizontalAlign.Start).padding(15).backgroundColor(SOFT_DANGER).borderRadius(15)
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text(this.data.rules.filter(rule => rule.enabled).length + ' 条普通规则启用').detailText()
        Blank()
        Button('新建规则').mainButton().onClick(() => this.onNew())
      }.width('100%')
      this.safety()
      ForEach(this.data.rules, (rule: Rule) => {
        Column({ space: 9 }) {
          Row({ space: 8 }) {
            Text(rule.name).fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
            Text(rule.enabled ? '已启用' : '已停用').detailText()
            Toggle({ type: ToggleType.Switch, isOn: rule.enabled }).selectedColor(DARK)
              .accessibilityText(rule.name + '启停').onChange((on: boolean) => {
                if (on !== rule.enabled) this.onToggle(rule.id);
              })
          }.width('100%')
          Text('优先级 ' + rule.priority + ' · 冷却 ' + rule.cooldown + ' 分钟').detailText()
          Text('条件｜' + this.conditionSummary(rule)).detailText()
          Text('动作｜' + this.actionSummary(rule)).detailText()
          if (this.pendingDelete === rule.id) {
            Row({ space: 6 }) {
              Text('确认删除？').fontSize(13).fontColor(DANGER).layoutWeight(1)
              Button('取消').quietButton().onClick(() => this.pendingDelete = '')
              Button('确认删除').quietButton().fontColor(DANGER).onClick(() => {
                this.pendingDelete = '';
                this.onDelete(rule.id);
              })
            }.width('100%')
          } else {
            Row({ space: 6 }) {
              Button('编辑').quietButton().onClick(() => this.onEdit(rule))
              Button('复制').quietButton().onClick(() => this.onCopy(rule.id))
              Button('删除').quietButton().fontColor(DANGER).onClick(() => this.pendingDelete = rule.id)
            }
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding(15).backgroundColor(CARD).borderRadius(15)
      }, (rule: Rule) => rule.id + JSON.stringify(rule))
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
