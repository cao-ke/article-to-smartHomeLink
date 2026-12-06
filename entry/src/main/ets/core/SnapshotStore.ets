import {
  Device, FIELDS, LogEntry, Rule, RuleMemory, SAFETY_ID, Snapshot, createDevices, fieldValue, validateRule
} from './Model';
import { createSnapshot } from './Defaults';
import { MAX_SCRIPTS, validateScript } from './Scenarios';

export interface SnapshotStorage {
  read(): string | null;
  write(content: string): void;
}

export class SnapshotStore {
  private readonly storage: SnapshotStorage;

  constructor(storage: SnapshotStorage) {
    this.storage = storage;
  }

  load(): Snapshot {
    const raw = this.storage.read();
    if (raw === null) return createSnapshot();
    return decodeSnapshot(raw);
  }

  save(state: Snapshot): void {
    this.storage.write(JSON.stringify(state));
  }
}

function isSequence(value: number, minimum: number): boolean {
  return Number.isSafeInteger(value) && value >= minimum;
}

function decodeSnapshot(raw: string): Snapshot {
  const state = JSON.parse(raw) as Snapshot;
  if (!state || state.version !== 1) throw new Error('存档版本不受支持');
  if (!state.environment || typeof state.environment.occupied !== 'boolean' ||
    !state.settings || typeof state.settings.autoAdvance !== 'boolean' || typeof state.smokeActive !== 'boolean' ||
    !isSequence(state.elapsed, 0) || !isSequence(state.nextRule, 1) || !isSequence(state.nextLog, 1)) {
    throw new Error('存档的环境或设置无效');
  }
  for (const field of FIELDS) {
    const value = fieldValue(state.environment, field.id);
    if (!Number.isFinite(value) || value < field.min || value > field.max ||
      (field.step === 1 && !Number.isInteger(value))) throw new Error('存档中的' + field.label + '无效');
  }
  const devices = createDevices();
  if (!Array.isArray(state.devices) || state.devices.length !== devices.length) throw new Error('设备存档无效');
  for (const device of devices) {
    const saved = state.devices.find((item: Device) => item?.id === device.id);
    if (!saved || typeof saved.on !== 'boolean' || typeof saved.locked !== 'boolean' ||
      (saved.offline !== undefined && typeof saved.offline !== 'boolean')) {
      throw new Error('设备存档无效');
    }
    if (saved.offline !== undefined) device.offline = saved.offline;
    device.on = saved.on && !device.offline;
    device.locked = saved.locked;
  }
  state.devices = devices;

  if (!Array.isArray(state.rules) || !Array.isArray(state.memory) || !Array.isArray(state.logs)) {
    throw new Error('存档缺少规则、触发记录或日志');
  }
  const ids = validateRules(state.rules, devices, state.nextRule);
  const memories: string[] = [];
  for (const item of state.memory) {
    validateMemory(item, ids, memories, state.elapsed);
    memories.push(item.ruleId);
  }
  if (state.logs.length > 150) throw new Error('日志存档超出容量');
  let previous = state.nextLog;
  for (const entry of state.logs) {
    validateLog(entry, previous, state.elapsed);
    previous = entry.id;
  }
  // Older snapshots predate scene scripts.
  if (state.scripts === undefined && state.nextScript === undefined) {
    state.scripts = [];
    state.nextScript = 1;
  }
  if (!Array.isArray(state.scripts) || state.scripts.length > MAX_SCRIPTS || !isSequence(state.nextScript, 1)) {
    throw new Error('场景脚本存档无效');
  }
  const scriptIds: string[] = [];
  for (const script of state.scripts) {
    if (!script || typeof script.id !== 'string' || !/^script-[1-9][0-9]*$/.test(script.id) ||
      scriptIds.includes(script.id) || !isSequence(state.nextScript, Number(script.id.slice(7)) + 1) ||
      validateScript(script)) throw new Error('场景脚本存档无效');
    if (script.baselineRules !== undefined) {
      if (!Array.isArray(script.baselineRules)) throw new Error('脚本规则基线无效');
      validateRules(script.baselineRules, devices, state.nextRule);
    }
    scriptIds.push(script.id);
  }
  return state;
}

function validateRules(rules: Rule[], devices: Device[], nextRule: number): string[] {
  const ids: string[] = [];
  for (const rule of rules) {
    if (!rule || typeof rule.id !== 'string' || !rule.id || rule.id === SAFETY_ID || ids.includes(rule.id) ||
      typeof rule.name !== 'string' || typeof rule.enabled !== 'boolean' ||
      !Array.isArray(rule.conditions) || !Array.isArray(rule.actions) || validateRule(rule, devices)) {
      throw new Error('规则存档无效');
    }
    if (rule.id.startsWith('rule-') && !isSequence(nextRule, Number(rule.id.slice(5)) + 1)) {
      throw new Error('规则编号无效');
    }
    ids.push(rule.id);
  }
  return ids;
}

function validateMemory(item: RuleMemory, rules: string[], seen: string[], elapsed: number): void {
  if (!item || !rules.includes(item.ruleId) || seen.includes(item.ruleId) ||
    typeof item.handled !== 'boolean' || !isSequence(item.lastAt, -1) || item.lastAt > elapsed) {
    throw new Error('触发记录存档无效');
  }
}

function validateLog(entry: LogEntry, previous: number, elapsed: number): void {
  if (!entry || !isSequence(entry.id, 1) || entry.id >= previous ||
    !isSequence(entry.minute, 0) || entry.minute > 1439 || !isSequence(entry.elapsed, 0) ||
    entry.elapsed > elapsed || typeof entry.title !== 'string' || typeof entry.detail !== 'string' ||
    !['manual', 'rule', 'environment', 'config'].includes(entry.kind)) throw new Error('日志存档无效');
}
