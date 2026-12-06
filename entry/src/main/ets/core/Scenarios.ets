import {
  FIELDS, OPERATORS, SceneCheck, SceneEvent, SceneFault, SceneScript, SceneTarget, createDevices, formatValue
} from './Model';
import { PRESETS } from './Simulator';

export const MAX_SCRIPTS: number = 12;
export const MAX_SCENE_EVENTS: number = 12;
export const MAX_SCENE_DURATION: number = 120;
export const MAX_SCENE_EXTRAS: number = 12;
export const SCENE_DEVICES = createDevices();
export const SCENE_READINGS = FIELDS.filter(item => item.id === 'temperature' || item.id === 'humidity' || item.id === 'smoke');

export function demoScript(): SceneScript {
  return {
    id: '', name: '高温 → 无人 → 烟雾异常', duration: 18,
    events: [{ at: 0, preset: 3 }, { at: 5, preset: 2 }, { at: 8, preset: 5 }],
    checks: [
      { at: 0, target: 'ac', operator: 'eq', value: 1 },
      { at: 5, target: 'ac', operator: 'eq', value: 0 },
      { at: 8, target: 'fan', operator: 'eq', value: 1 },
      { at: 8, target: 'alarm', operator: 'eq', value: 1 },
      { at: 17, target: 'smoke', operator: 'le', value: 40 },
      { at: 17, target: 'alarm', operator: 'eq', value: 0 }
    ]
  };
}

export function faultDemoScript(): SceneScript {
  return {
    id: '', name: '排风扇离线演练', duration: 15,
    events: [{ at: 0, preset: 5 }],
    faults: [{ at: 0, deviceId: 'fan', offline: true }, { at: 4, deviceId: 'fan', offline: false }],
    checks: [
      { at: 0, target: 'alarm', operator: 'eq', value: 1 },
      { at: 0, target: 'fan', operator: 'eq', value: 1 },
      { at: 4, target: 'fan', operator: 'eq', value: 1 },
      { at: 13, target: 'smoke', operator: 'le', value: 40 }
    ]
  };
}

export function copyScript(script: SceneScript): SceneScript {
  return {
    id: script.id, name: script.name.trim(), duration: script.duration,
    events: script.events.map((item: SceneEvent): SceneEvent => ({ at: item.at, preset: item.preset }))
      .sort((left: SceneEvent, right: SceneEvent) => left.at - right.at),
    checks: (script.checks ?? []).map((item: SceneCheck): SceneCheck =>
      ({ at: item.at, target: item.target, operator: item.operator, value: item.value }))
      .sort((left: SceneCheck, right: SceneCheck) => left.at - right.at),
    faults: (script.faults ?? []).map((item: SceneFault): SceneFault =>
      ({ at: item.at, deviceId: item.deviceId, offline: item.offline }))
      .sort((left: SceneFault, right: SceneFault) => left.at - right.at)
  };
}

export function validateScript(script: SceneScript): string {
  if (typeof script.name !== 'string' || script.name.trim().length < 1 || script.name.trim().length > 30) {
    return '脚本名称须为 1–30 个字符';
  }
  if (!Number.isInteger(script.duration) || script.duration < 1 || script.duration > MAX_SCENE_DURATION) {
    return '重放时长须为 1–120 分钟';
  }
  if (!Array.isArray(script.events) || script.events.length < 1 || script.events.length > MAX_SCENE_EVENTS) {
    return '请添加 1–12 项预设事件';
  }
  const minutes: number[] = [];
  for (const event of script.events) {
    if (!event || !isMinute(event.at, script.duration)) {
      return '事件分钟须为 0 到重放结束时间之间的整数';
    }
    if (minutes.includes(event.at)) return '每个模拟分钟仅可设置一个预设事件';
    if (!Number.isInteger(event.preset) || !PRESETS[event.preset]) return '预设无效';
    minutes.push(event.at);
  }
  return validateChecks(script) || validateFaults(script);
}

function isMinute(value: number, duration: number): boolean {
  return Number.isInteger(value) && value >= 0 && value <= duration;
}

function validateChecks(script: SceneScript): string {
  if (script.checks === undefined) return '';
  if (!Array.isArray(script.checks) || script.checks.length > MAX_SCENE_EXTRAS) return '最多添加 12 个验收点';
  for (const check of script.checks) {
    if (!check || !isMinute(check.at, script.duration)) return '验收分钟须在脚本时长内';
    const reading = SCENE_READINGS.find(item => item.id === check.target);
    if (reading) {
      if (!OPERATORS.some(item => item.id === check.operator) || !Number.isFinite(check.value) ||
        check.value < reading.min || check.value > reading.max) return reading.label + '的比较方式或数值无效';
      continue;
    }
    if (!SCENE_DEVICES.some(item => item.id === check.target) || check.operator !== 'eq' ||
      (check.value !== 0 && check.value !== 1)) return '设备验收须选择开启或关闭';
  }
  return '';
}

function validateFaults(script: SceneScript): string {
  if (script.faults === undefined) return '';
  if (!Array.isArray(script.faults) || script.faults.length > MAX_SCENE_EXTRAS) return '最多添加 12 个故障事件';
  const seen: string[] = [];
  for (const fault of script.faults) {
    if (!fault || !isMinute(fault.at, script.duration) ||
      !SCENE_DEVICES.some(item => item.id === fault.deviceId) || typeof fault.offline !== 'boolean') {
      return '故障事件的分钟、设备或状态无效';
    }
    const key = fault.at + ':' + fault.deviceId;
    if (seen.includes(key)) return '同一设备在同一分钟只能有一个故障事件';
    seen.push(key);
  }
  return '';
}

export function sceneTargetName(target: SceneTarget): string {
  return SCENE_READINGS.find(item => item.id === target)?.label ??
    SCENE_DEVICES.find(item => item.id === target)?.name ?? target;
}

export function sceneTargetValue(target: SceneTarget, value: number): string {
  if (target === 'temperature' || target === 'humidity' || target === 'smoke') return formatValue(target, value);
  if (target === 'curtain') return value === 1 ? '展开' : '收拢';
  return value === 1 ? '开启' : '关闭';
}
