export type Field = 'minute' | 'temperature' | 'humidity' | 'light' | 'smoke' | 'occupied';
export type Operator = 'eq' | 'ne' | 'lt' | 'le' | 'gt' | 'ge';
export type DeviceId = 'light' | 'ac' | 'curtain' | 'humidifier' | 'fan' | 'alarm';
export type LogKind = 'manual' | 'rule' | 'environment' | 'config';

export interface Environment {
  minute: number;
  temperature: number;
  humidity: number;
  light: number;
  smoke: number;
  occupied: boolean;
}

export interface Device {
  id: DeviceId;
  name: string;
  on: boolean;
  locked: boolean;
  offline?: boolean;
}

export interface Condition {
  field: Field;
  operator: Operator;
  value: number;
}

export interface Action {
  deviceId: DeviceId;
  on: boolean;
}

export interface Rule {
  id: string;
  name: string;
  enabled: boolean;
  combination: 'AND' | 'OR';
  conditions: Condition[];
  actions: Action[];
  priority: number;
  cooldown: number;
}

export interface RuleMemory {
  ruleId: string;
  handled: boolean;
  lastAt: number;
}

export interface LogEntry {
  id: number;
  kind: LogKind;
  minute: number;
  elapsed: number;
  title: string;
  detail: string;
}

export interface Settings {
  autoAdvance: boolean;
}

export interface SceneEvent {
  at: number;
  preset: number;
}

export type SceneTarget = DeviceId | 'temperature' | 'humidity' | 'smoke';

export interface SceneCheck {
  at: number;
  target: SceneTarget;
  operator: Operator;
  value: number;
}

export interface SceneFault {
  at: number;
  deviceId: DeviceId;
  offline: boolean;
}

export interface SceneScript {
  id: string;
  name: string;
  duration: number;
  events: SceneEvent[];
  checks?: SceneCheck[];
  faults?: SceneFault[];
  baselineRules?: Rule[];
}

export interface Snapshot {
  version: number;
  environment: Environment;
  devices: Device[];
  rules: Rule[];
  memory: RuleMemory[];
  logs: LogEntry[];
  settings: Settings;
  elapsed: number;
  nextRule: number;
  nextLog: number;
  smokeActive: boolean;
  scripts: SceneScript[];
  nextScript: number;
}

export interface FieldInfo {
  id: Field;
  label: string;
  unit: string;
  min: number;
  max: number;
  step: number;
}

export const FIELDS: FieldInfo[] = [
  { id: 'minute', label: '模拟时间', unit: '', min: 0, max: 1439, step: 1 },
  { id: 'temperature', label: '温度', unit: '°C', min: 5, max: 45, step: 0.1 },
  { id: 'humidity', label: '湿度', unit: '%', min: 0, max: 100, step: 0.1 },
  { id: 'light', label: '照度', unit: 'lx', min: 0, max: 1000, step: 1 },
  { id: 'smoke', label: '烟雾', unit: 'ppm', min: 0, max: 300, step: 1 },
  { id: 'occupied', label: '宿舍占用', unit: '', min: 0, max: 1, step: 1 }
];

export interface OperatorInfo {
  id: Operator;
  label: string;
}

export const OPERATORS: OperatorInfo[] = [
  { id: 'ge', label: '≥' }, { id: 'gt', label: '>' }, { id: 'le', label: '≤' },
  { id: 'lt', label: '<' }, { id: 'eq', label: '=' }, { id: 'ne', label: '≠' }
];

export const SMOKE_TRIGGER: number = 80;
export const SMOKE_CLEAR: number = 40;
export const SAFETY_ID: string = 'safety';

export function createDevices(): Device[] {
  return [
    { id: 'light', name: '智能照明', on: false, locked: false },
    { id: 'ac', name: '智能空调', on: false, locked: false },
    { id: 'curtain', name: '智能窗帘', on: false, locked: false },
    { id: 'humidifier', name: '加湿器', on: false, locked: false },
    { id: 'fan', name: '排风扇', on: false, locked: false },
    { id: 'alarm', name: '报警器', on: false, locked: false }
  ];
}

export function createSafetyRule(): Rule {
  return {
    id: SAFETY_ID, name: '烟雾安全联动', enabled: true, combination: 'AND', priority: 1000, cooldown: 0,
    conditions: [{ field: 'smoke', operator: 'ge', value: SMOKE_TRIGGER }],
    actions: [{ deviceId: 'alarm', on: true }, { deviceId: 'fan', on: true }]
  };
}

export function fieldValue(environment: Environment, field: Field): number {
  switch (field) {
    case 'minute': return environment.minute;
    case 'temperature': return environment.temperature;
    case 'humidity': return environment.humidity;
    case 'light': return environment.light;
    case 'smoke': return environment.smoke;
    case 'occupied': return environment.occupied ? 1 : 0;
  }
}

export function clock(value: number): string {
  const hour = Math.floor(value / 60).toString().padStart(2, '0');
  return hour + ':' + (value % 60).toString().padStart(2, '0');
}

export function formatValue(field: Field, value: number): string {
  if (field === 'occupied') return value === 1 ? '有人' : '无人';
  if (field === 'minute') return clock(value);
  const info = FIELDS.find((item: FieldInfo) => item.id === field);
  return value.toString() + ' ' + (info?.unit ?? '');
}

export function isSafetyDevice(id: DeviceId): boolean {
  return id === 'fan' || id === 'alarm';
}

export function deviceStateText(id: DeviceId, on: boolean): string {
  if (id === 'curtain') return on ? '展开窗帘' : '收拢窗帘';
  return on ? '开启' : '关闭';
}

export function cloneRule(rule: Rule): Rule {
  return {
    id: rule.id, name: rule.name, enabled: rule.enabled, combination: rule.combination,
    conditions: rule.conditions.map((item: Condition): Condition =>
      ({ field: item.field, operator: item.operator, value: item.value })),
    actions: rule.actions.map((item: Action): Action => ({ deviceId: item.deviceId, on: item.on })),
    priority: rule.priority, cooldown: rule.cooldown
  };
}

export function validateRule(rule: Rule, devices: Device[]): string {
  if (rule.name.trim().length < 1 || rule.name.trim().length > 30) return '规则名称须为 1–30 个字符';
  if (rule.conditions.length < 1 || rule.conditions.length > 8) return '请添加 1–8 个条件';
  if (rule.actions.length < 1 || rule.actions.length > devices.length) return '请选择至少一个设备动作';
  if (rule.combination !== 'AND' && rule.combination !== 'OR') return '条件组合无效';
  if (!Number.isInteger(rule.priority) || rule.priority < 0 || rule.priority > 99) return '优先级须为 0–99 的整数';
  if (!Number.isInteger(rule.cooldown) || rule.cooldown < 0 || rule.cooldown > 1440) return '冷却须为 0–1440 分钟';
  for (const condition of rule.conditions) {
    const field = FIELDS.find((item: FieldInfo) => item.id === condition.field);
    if (!field || !OPERATORS.some((item: OperatorInfo) => item.id === condition.operator) ||
      !Number.isFinite(condition.value) || condition.value < field.min || condition.value > field.max) {
      return '条件数值或比较方式无效';
    }
    if (field.step === 1 && !Number.isInteger(condition.value)) return field.label + '的阈值须为整数';
    if (condition.field === 'occupied' && condition.operator !== 'eq' && condition.operator !== 'ne') {
      return '占用条件只支持等于或不等于';
    }
  }
  const seen: DeviceId[] = [];
  for (const action of rule.actions) {
    if (seen.includes(action.deviceId) || !devices.some((item: Device) => item.id === action.deviceId) ||
      typeof action.on !== 'boolean') return '每个设备只允许配置一个动作';
    seen.push(action.deviceId);
  }
  return '';
}
