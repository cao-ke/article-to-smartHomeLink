import { DeviceId, Field, Rule, SceneScript, Snapshot, cloneRule } from '../core/Model';
import { createSnapshot } from '../core/Defaults';
import { ReplayComparison, ReplayResult, compareScriptRules, replayScript } from '../core/Replay';
import { TrialResult, trialRule } from '../core/RuleTrial';
import { session } from '../platform/Session';
import { Overview } from '../ui/Overview';
import { DevicePanel } from '../ui/DevicePanel';
import { SimulationPanel } from '../ui/SimulationPanel';
import { ScenariosPanel } from '../ui/ScenariosPanel';
import { RulesPanel } from '../ui/RulesPanel';
import { RuleEditor, emptyDraft } from '../ui/RuleEditor';
import { LogPanel } from '../ui/LogPanel';
import { ACCENT, BG, CARD, DARK, DANGER, INK, MUTED, SOFT_DANGER, SOFT } from '../ui/Theme';

@Extend(Button)
function quietButton() {
  .backgroundColor(SOFT).fontColor(INK).fontSize(13).borderRadius(12).height(38)
}

const NAV: string[] = ['总览', '设备', '规则', '仿真', '日志'];
const HEADINGS: string[] = ['场景总览', '设备管理', '规则管理', '环境仿真', '日志中心'];

@Entry
@Component
struct Index {
  @State data: Snapshot = createSnapshot();
  @State storageError: string = '';
  @State loadError: string = '';
  @State resetConfirm: boolean = false;
  @State active: number = 0;
  @State editing: boolean = false;
  @State scenarios: boolean = false;
  private initial: Rule = emptyDraft();
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    session.subscribe(() => this.refresh());
    this.refresh();
  }

  aboutToDisappear(): void {
    session.unsubscribe();
  }

  onBackPress(): boolean {
    if (this.editing) {
      this.editing = false;
      this.scroller.scrollEdge(Edge.Top);
      return true;
    }
    if (this.scenarios) {
      this.go(3);
      return true;
    }
    return false;
  }

  private refresh(): void {
    const state = session.dormitory.state;
    this.data = JSON.parse(JSON.stringify(state)) as Snapshot;
    this.storageError = session.saveError;
    this.loadError = session.loadError;
  }

  private go(index: number): void {
    this.active = index;
    this.editing = false;
    this.scenarios = false;
    this.scroller.scrollEdge(Edge.Top);
  }

  private edit(rule: Rule): void {
    this.initial = cloneRule(rule);
    this.editing = true;
    this.scroller.scrollEdge(Edge.Top);
  }

  @Builder
  content() {
    if (this.loadError) {
      Column({ space: 10 }) {
        Text(this.loadError).fontColor(DANGER).fontSize(15)
        if (this.resetConfirm) {
          Text('重新开始将用初始配置替换无法读取的存档。').fontColor(INK)
          Row({ space: 8 }) {
            Button('取消').quietButton().onClick(() => this.resetConfirm = false)
            Button('确认重新开始').quietButton().fontColor(DANGER).onClick(() => {
              this.resetConfirm = false;
              session.resetUnreadable();
            })
          }
        } else {
          Button('重新开始').quietButton().onClick(() => this.resetConfirm = true)
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(16).backgroundColor(SOFT_DANGER).borderRadius(14)
    } else if (this.editing) {
      RuleEditor({
        initial: this.initial,
        onCancel: () => this.go(2),
        onTrial: (rule: Rule, preset: number): TrialResult => trialRule(session.dormitory.state, rule, preset),
        onSave: (rule: Rule): string => {
          const error = session.dormitory.saveRule(rule);
          if (!error) {
            session.commit();
            this.go(2);
          }
          return error;
        }
      })
    } else if (this.scenarios) {
      ScenariosPanel({
        scripts: this.data.scripts,
        onBack: () => this.go(3),
        onReplay: (script: SceneScript): ReplayResult => {
          const result = replayScript(script, session.dormitory.state.rules);
          if (!result.error) this.scroller.scrollEdge(Edge.Top);
          return result;
        },
        onBaseline: (id: string): string => {
          const error = session.dormitory.saveBaseline(id);
          if (!error) session.commit();
          return error;
        },
        onCompare: (script: SceneScript): ReplayComparison => {
          const result = compareScriptRules(script, session.dormitory.state.rules);
          if (!result.error) this.scroller.scrollEdge(Edge.Top);
          return result;
        },
        onSave: (script: SceneScript): string => {
          const error = session.dormitory.saveScript(script);
          if (!error) session.commit();
          return error;
        },
        onDelete: (id: string): void => {
          session.dormitory.deleteScript(id);
          session.commit();
        }
      })
    } else if (this.active === 0) {
      Overview({ data: this.data, onSimulator: () => this.go(3), onLogs: () => this.go(4) })
    } else if (this.active === 1) {
      DevicePanel({
        data: this.data,
        onToggle: (id: DeviceId): void => {
          session.dormitory.toggleDevice(id);
          session.commit();
        },
        onLock: (id: DeviceId): void => {
          session.dormitory.toggleLock(id);
          session.commit();
        }
      })
    } else if (this.active === 2) {
      RulesPanel({
        data: this.data, onNew: () => this.edit(emptyDraft()), onEdit: (rule: Rule) => this.edit(rule),
        onCopy: (id: string): void => {
          session.dormitory.copyRule(id);
          session.commit();
        },
        onToggle: (id: string): void => {
          session.dormitory.toggleRule(id);
          session.commit();
        },
        onDelete: (id: string): void => {
          session.dormitory.deleteRule(id);
          session.commit();
        }
      })
    } else if (this.active === 3) {
      SimulationPanel({
        data: this.data,
        onScenarios: (): void => {
          this.scenarios = true;
          this.scroller.scrollEdge(Edge.Top);
        },
        onPreset: (index: number): void => {
          session.dormitory.applyPreset(index);
          session.commit();
        },
        onStep: (minutes: number): void => {
          session.dormitory.step(minutes);
          session.commit();
        },
        onField: (id: Field, value: number): void => {
          session.dormitory.editEnvironment(id, value);
          session.commit();
        },
        onSetting: (on: boolean): void => {
          session.dormitory.setAutomatic(on);
          session.commit();
        }
      })
    } else {
      LogPanel({
        data: this.data,
        onClear: (): void => {
          session.dormitory.clearLogs();
          session.commit();
        }
      })
    }
  }

  build() {
    Column() {
      Column({ space: 4 }) {
        Text('智舍联动').fontSize(14).fontWeight(FontWeight.Medium).fontColor(DARK)
        Text(this.editing ? (this.initial.id ? '编辑规则' : '新建规则') :
          (this.scenarios ? '场景脚本' : HEADINGS[this.active]))
          .fontSize(30).fontWeight(FontWeight.Bold).fontColor(INK)
      }.width('100%').constraintSize({ maxWidth: 650 }).alignItems(HorizontalAlign.Start)
        .padding({ top: 14, left: 18, right: 18, bottom: 12 })
      if (this.storageError) {
        Row({ space: 8 }) {
          Text(this.storageError).fontColor(DANGER).fontSize(13).layoutWeight(1).maxLines(3)
          Button('重试保存').quietButton().onClick(() => session.commit())
        }.width('100%').constraintSize({ maxWidth: 650 }).padding(10).backgroundColor(SOFT_DANGER)
      }
      Scroll(this.scroller) {
        Column() {
          this.content()
        }.alignItems(HorizontalAlign.Start).width('100%').constraintSize({ maxWidth: 650 })
          .padding({ left: 18, right: 18, bottom: 20 })
      }.layoutWeight(1).width('100%').scrollBar(BarState.Off).align(Alignment.Top)
      if (!this.editing && !this.loadError) {
        Row({ space: 5 }) {
          ForEach(NAV, (title: string, index: number) => {
            Button(title).layoutWeight(1).height(43).padding({ left: 0, right: 0 }).borderRadius(12).fontSize(14)
              .fontColor(this.active === index ? INK : MUTED).backgroundColor(this.active === index ? ACCENT : CARD)
              .onClick(() => this.go(index))
          }, (title: string) => title)
        }.width('100%').constraintSize({ maxWidth: 650 }).padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .backgroundColor(CARD)
      }
    }.width('100%').height('100%').backgroundColor(BG)
  }
}
