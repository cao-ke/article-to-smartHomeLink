import {
  DeviceId, Environment, FIELDS, Field, Rule, Snapshot, cloneRule, deviceStateText, fieldValue, formatValue, isSafetyDevice,
  SceneScript, validateRule
} from './Model';
import { createSnapshot } from './Defaults';
import { PRESETS, advanceEnvironment, copyEnvironment } from './Simulator';
import { evaluateRules } from './RuleEngine';
import { writeLog } from './Logs';
import { MAX_SCRIPTS, copyScript, validateScript } from './Scenarios';

export class Dormitory {
  readonly state: Snapshot;

  constructor(snapshot: Snapshot = createSnapshot()) {
    this.state = snapshot;
  }

  editEnvironment(field: Field, value: number): void {
    const info = FIELDS.find(item => item.id === field);
    if (!info || !Number.isFinite(value) || value < info.min || value > info.max) return;
    const normalized = info.step === 1 ? Math.round(value) : Math.round(value * 10) / 10;
    const environment = this.state.environment;
    switch (field) {
      case 'minute': environment.minute = normalized; break;
      case 'temperature': environment.temperature = normalized; break;
      case 'humidity': environment.humidity = normalized; break;
      case 'light': environment.light = normalized; break;
      case 'smoke': environment.smoke = normalized; break;
      case 'occupied': environment.occupied = normalized === 1; break;
    }
    writeLog(this.state, 'environment', info.label + '已调整', formatValue(field, normalized));
    evaluateRules(this.state);
  }

  applyPreset(index: number): void {
    const preset = PRESETS[index];
    if (!preset) return;
    const environment: Environment = copyEnvironment(preset.environment);
    this.state.environment = environment;
    writeLog(this.state, 'environment', '应用预设 · ' + preset.name,
      FIELDS.map(info => info.label + ' ' + formatValue(info.id, fieldValue(environment, info.id))).join(' · '));
    evaluateRules(this.state);
  }

  step(minutes: number): void {
    for (let count = 0; count < minutes; count++) {
      advanceEnvironment(this.state.environment, this.state.devices);
      this.state.elapsed++;
      evaluateRules(this.state);
    }
  }

  setAutomatic(on: boolean): void {
    this.state.settings.autoAdvance = on;
    writeLog(this.state, 'config', '自动推进', on ? '已开启，每 2 秒推进 1 个模拟分钟' : '已暂停');
  }

  toggleDevice(id: DeviceId): void {
    const device = this.state.devices.find(item => item.id === id);
    if (!device) return;
    const operation = deviceStateText(id, !device.on);
    if (device.offline) {
      writeLog(this.state, 'manual', device.name + ' · ' + operation + '失败', '设备离线');
      return;
    }
    if (this.state.smokeActive && isSafetyDevice(id) && device.on) {
      writeLog(this.state, 'manual', device.name + ' · ' + operation + '失败',
        '烟雾保护生效，实际烟雾 ' + this.state.environment.smoke + ' ppm');
      return;
    }
    device.on = !device.on;
    writeLog(this.state, 'manual', device.name + ' · ' + operation, '手动操作成功');
  }

  toggleLock(id: DeviceId): void {
    const device = this.state.devices.find(item => item.id === id);
    if (!device) return;
    device.locked = !device.locked;
    writeLog(this.state, 'manual', device.name + (device.locked ? '已锁定' : '已解锁'),
      '手动锁定限制普通规则，烟雾保护始终有效');
  }

  saveRule(draft: Rule): string {
    const error = validateRule(draft, this.state.devices);
    if (error) return error;
    const existing = this.state.rules.findIndex(item => item.id === draft.id);
    if (draft.id.length > 0 && existing < 0) return '找不到要编辑的规则';
    const rule = cloneRule(draft);
    rule.name = rule.name.trim();
    if (existing < 0) {
      rule.id = 'rule-' + this.state.nextRule++;
      this.state.rules.push(rule);
    } else {
      this.state.rules[existing] = rule;
      this.state.memory = this.state.memory.filter(item => item.ruleId !== rule.id);
    }
    writeLog(this.state, 'config', (existing < 0 ? '新建规则 · ' : '编辑规则 · ') + rule.name,
      rule.enabled ? '立即评估启用规则' : '规则已保存为停用');
    evaluateRules(this.state);
    return '';
  }

  copyRule(id: string): void {
    const original = this.state.rules.find(item => item.id === id);
    if (!original) return;
    const draft = cloneRule(original);
    draft.id = '';
    draft.name = draft.name.slice(0, 26) + '（副本）';
    draft.enabled = false;
    this.saveRule(draft);
  }

  toggleRule(id: string): void {
    const rule = this.state.rules.find(item => item.id === id);
    if (!rule) return;
    rule.enabled = !rule.enabled;
    writeLog(this.state, 'config', rule.name + (rule.enabled ? '已启用' : '已停用'),
      rule.enabled ? '已重新评估环境条件' : '现有设备状态保留');
    evaluateRules(this.state);
  }

  deleteRule(id: string): void {
    const rule = this.state.rules.find(item => item.id === id);
    if (!rule) return;
    this.state.rules = this.state.rules.filter(item => item.id !== id);
    this.state.memory = this.state.memory.filter(item => item.ruleId !== id);
    writeLog(this.state, 'config', '删除规则 · ' + rule.name, '规则及触发记录已移除');
    evaluateRules(this.state);
  }

  clearLogs(): void {
    this.state.logs = [];
  }

  saveScript(draft: SceneScript): string {
    const error = validateScript(draft);
    if (error) return error;
    const index = this.state.scripts.findIndex(item => item.id === draft.id);
    if (draft.id && index < 0) return '找不到要编辑的脚本';
    const script = copyScript(draft);
    if (index < 0) {
      if (this.state.scripts.length >= MAX_SCRIPTS) return '最多保存 12 个场景脚本';
      script.id = 'script-' + this.state.nextScript++;
      this.state.scripts.push(script);
    } else {
      const baseline = this.state.scripts[index].baselineRules;
      if (baseline) script.baselineRules = baseline;
      this.state.scripts[index] = script;
    }
    writeLog(this.state, 'config', '保存场景脚本 · ' + script.name, '共 ' + script.events.length + ' 项预设事件');
    return '';
  }

  saveBaseline(id: string): string {
    const script = this.state.scripts.find(item => item.id === id);
    if (!script) return '找不到要保存基线的脚本';
    script.baselineRules = this.state.rules.map((rule: Rule) => cloneRule(rule));
    writeLog(this.state, 'config', '保存对比基线 · ' + script.name, '已复制当前规则及启停状态');
    return '';
  }

  deleteScript(id: string): void {
    const script = this.state.scripts.find(item => item.id === id);
    if (!script) return;
    this.state.scripts = this.state.scripts.filter(item => item.id !== id);
    writeLog(this.state, 'config', '删除场景脚本 · ' + script.name, '已移除保存的脚本');
  }
}
