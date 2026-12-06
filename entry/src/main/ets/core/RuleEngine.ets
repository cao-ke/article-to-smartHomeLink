import {
  Condition, Device, DeviceId, Environment, FIELDS, OPERATORS, Operator, Rule, RuleMemory, Snapshot,
  SMOKE_CLEAR, SMOKE_TRIGGER, createSafetyRule, deviceStateText, fieldValue, formatValue, isSafetyDevice
} from './Model';
import { writeLog } from './Logs';

export function compare(actual: number, condition: Condition): boolean {
  return compareValue(actual, condition.operator, condition.value);
}

export function compareValue(actual: number, operator: Operator, expected: number): boolean {
  switch (operator) {
    case 'eq': return actual === expected;
    case 'ne': return actual !== expected;
    case 'lt': return actual < expected;
    case 'le': return actual <= expected;
    case 'gt': return actual > expected;
    case 'ge': return actual >= expected;
  }
}

export function matches(rule: Rule, environment: Environment): boolean {
  if (rule.conditions.length === 0) return false;
  const check = (condition: Condition): boolean => compare(fieldValue(environment, condition.field), condition);
  return rule.combination === 'AND' ? rule.conditions.every(check) : rule.conditions.some(check);
}

export function describeCondition(condition: Condition, environment?: Environment): string {
  const field = FIELDS.find(item => item.id === condition.field);
  const operator = OPERATORS.find(item => item.id === condition.operator);
  const target = formatValue(condition.field, condition.value);
  let text = (field?.label ?? condition.field) + ' ' + (operator?.label ?? condition.operator) + ' ' + target;
  if (environment) {
    const actual = fieldValue(environment, condition.field);
    text += '（实际 ' + formatValue(condition.field, actual) + '，' + (compare(actual, condition) ? '满足' : '不满足') + '）';
  }
  return text;
}

function memoryFor(state: Snapshot, rule: Rule): RuleMemory {
  let item = state.memory.find(entry => entry.ruleId === rule.id);
  if (!item) {
    item = { ruleId: rule.id, handled: false, lastAt: -1 };
    state.memory.push(item);
  }
  return item;
}

function updateSafety(state: Snapshot): boolean {
  const released = state.smokeActive && state.environment.smoke <= SMOKE_CLEAR;
  if (released) {
    state.smokeActive = false;
    const alarm = state.devices.find(device => device.id === 'alarm');
    if (alarm) alarm.on = false;
    writeLog(state, 'rule', '烟雾保护解除',
      '实际烟雾 ' + state.environment.smoke + ' ppm ≤ ' + SMOKE_CLEAR + ' ppm，报警器关闭，排风扇可继续排烟。');
  }
  if (!state.smokeActive && state.environment.smoke < SMOKE_TRIGGER) return released;

  const starting = !state.smokeActive;
  state.smokeActive = true;
  const rule = createSafetyRule();
  const results: string[] = [];
  for (const device of state.devices) {
    if (!isSafetyDevice(device.id)) continue;
    if (device.offline) {
      if (starting) results.push(device.name + '：开启失败，设备离线');
      continue;
    }
    const changed = !device.on;
    device.on = true;
    if (starting || changed) {
      results.push(device.name + (changed ? '开启成功' : '已开启') + (device.locked ? '，安全保护覆盖手动锁定' : ''));
    }
  }
  if (results.length > 0) {
    const reason = starting ? describeCondition(rule.conditions[0], state.environment) :
      '恢复保护中的设备，实际烟雾 ' + state.environment.smoke + ' ppm';
    writeLog(state, 'rule', rule.name, reason + '\n' + results.join('；'));
  }
  return released;
}

interface Claim {
  deviceId: DeviceId;
  ruleName: string;
}

export interface RuleTrace {
  ruleId: string;
  status: string;
  actions: string[];
}

export function evaluateRules(state: Snapshot, trace?: RuleTrace): void {
  const released = updateSafety(state);
  const claims: Claim[] = [];
  if (state.smokeActive) claims.push({ deviceId: 'fan', ruleName: '烟雾安全联动' });
  if (state.smokeActive || released) claims.push({ deviceId: 'alarm', ruleName: '烟雾安全联动' });

  const sorted = state.rules.slice().sort((left: Rule, right: Rule) => right.priority - left.priority);
  for (const rule of sorted) {
    const memory = memoryFor(state, rule);
    const report = trace?.ruleId === rule.id ? trace : undefined;
    if (!rule.enabled || !matches(rule, state.environment)) {
      memory.handled = false;
      if (report) report.status = rule.enabled ? '条件未满足' : '规则已停用';
      continue;
    }
    const remaining = memory.lastAt < 0 ? 0 : rule.cooldown - (state.elapsed - memory.lastAt);
    if (!memory.handled && remaining > 0) {
      if (report) report.status = '冷却中，还需 ' + remaining + ' 个模拟分钟';
      continue;
    }

    const results: string[] = [];
    for (const action of rule.actions) {
      const device = state.devices.find((item: Device) => item.id === action.deviceId);
      if (!device) {
        results.push(action.deviceId + '：失败，找不到设备');
        continue;
      }
      const existing = claims.find(claim => claim.deviceId === action.deviceId);
      if (existing) {
        results.push(device.name + '：跳过，由「' + existing.ruleName + '」优先控制');
        continue;
      }
      claims.push({ deviceId: action.deviceId, ruleName: rule.name });
      if (memory.handled) continue;
      const operation = deviceStateText(device.id, action.on);
      if (device.offline) {
        results.push(device.name + '：' + operation + '失败，设备离线');
      } else if (device.locked) {
        results.push(device.name + '：' + operation + '失败，设备已手动锁定');
      } else if (device.on === action.on) {
        results.push(device.name + '：' + operation + '目标已满足');
      } else {
        device.on = action.on;
        results.push(device.name + '：' + operation + '成功');
      }
    }
    if (report) {
      report.status = memory.handled ? '本轮条件已命中，等待条件恢复' : '条件满足，已评估动作';
      if (!memory.handled) report.actions = results;
    }
    if (!memory.handled) {
      memory.handled = true;
      memory.lastAt = state.elapsed;
      const reason = rule.conditions.map(condition => describeCondition(condition, state.environment)).join(' · ');
      writeLog(state, 'rule', rule.name, rule.combination + '｜' + reason + '\n' + results.join('；'));
    }
  }
}
