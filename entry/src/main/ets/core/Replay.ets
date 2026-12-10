import {
  DeviceId, LogEntry, OPERATORS, Rule, SceneCheck, SceneFault, SceneScript, SMOKE_TRIGGER, Snapshot, cloneRule, isSafetyDevice
} from './Model';
import { Dormitory } from './Dormitory';
import { copyScript, sceneTargetName, sceneTargetValue, validateScript } from './Scenarios';
import { advanceEnvironment } from './Simulator';
import { compareValue, evaluateRules } from './RuleEngine';
import { writeLog } from './Logs';
import { EnergySummary, emptyEnergy, recordEnergyMinute } from './Energy';

export interface ReplayDevice {
  id: DeviceId;
  on: boolean;
  offline: boolean;
}

export interface CheckResult {
  minute: number;
  target: string;
  expected: string;
  actual: string;
  passed: boolean;
}

export interface ReplaySample {
  elapsed: number;
  temperature: number;
  humidity: number;
  smoke: number;
  events: LogEntry[];
  devices: ReplayDevice[];
}

export interface ReplayResult {
  name: string;
  error: string;
  samples: ReplaySample[];
  checks: CheckResult[];
  energy: EnergySummary;
}

export function replayScript(script: SceneScript, rules: Rule[]): ReplayResult {
  const result: ReplayResult = { name: script.name, error: validateScript(script), samples: [], checks: [],
    energy: emptyEnergy() };
  if (result.error) return result;

  const ordered = copyScript(script);
  const simulation = new Dormitory();
  const state = simulation.state;
  state.rules = rules.map((rule: Rule) => cloneRule(rule));
  let nextEvent = 0;
  const faults = ordered.faults ?? [];
  let nextFault = 0;
  for (let minute = 0; minute <= ordered.duration; minute++) {
    if (minute > 0) {
      // 刚结束的一分钟使用上个采样点执行规则后的设备状态。
      recordEnergyMinute(result.energy, state.devices);
      advanceEnvironment(state.environment, state.devices);
    }
    state.elapsed = minute;
    const firstLogId = state.nextLog;
    while (faults[nextFault]?.at === minute) {
      applyFault(state, faults[nextFault]);
      nextFault++;
    }
    if (ordered.events[nextEvent]?.at === minute) {
      simulation.applyPreset(ordered.events[nextEvent].preset);
      nextEvent++;
    } else {
      evaluateRules(state);
    }
    result.samples.push({
      elapsed: minute,
      temperature: state.environment.temperature,
      humidity: state.environment.humidity,
      smoke: state.environment.smoke,
      events: state.logs.filter((entry: LogEntry) => entry.id >= firstLogId).reverse(),
      devices: state.devices.map((device): ReplayDevice =>
        ({ id: device.id, on: device.on, offline: device.offline ?? false }))
    });
  }
  result.checks = (ordered.checks ?? []).map(check => verifyCheck(check, result.samples[check.at]));
  return result;
}

function applyFault(state: Snapshot, fault: SceneFault): void {
  const device = state.devices.find(item => item.id === fault.deviceId);
  if (!device) return;
  const wasOn = device.on;
  device.offline = fault.offline;
  if (fault.offline) {
    device.on = false;
    let detail = wasOn ? '设备停止运行。' : '设备无法接收启动指令。';
    if (state.smokeActive && isSafetyDevice(device.id)) detail += '烟雾保护仍在运行，开启失败，设备离线。';
    writeLog(state, 'environment', device.name + '离线', detail);
  } else {
    writeLog(state, 'environment', device.name + '恢复在线', '设备可重新接收指令');
  }
}

function verifyCheck(check: SceneCheck, sample: ReplaySample): CheckResult {
  const target = check.target;
  const reading = target === 'temperature' || target === 'humidity' || target === 'smoke';
  const device = sample.devices.find(item => item.id === target);
  let value = device?.on ? 1 : 0;
  if (target === 'temperature') value = sample.temperature;
  if (target === 'humidity') value = sample.humidity;
  if (target === 'smoke') value = sample.smoke;
  const operator = OPERATORS.find(item => item.id === check.operator)?.label ?? '';
  return {
    minute: check.at, target: sceneTargetName(target),
    expected: (reading ? operator + ' ' : '') + sceneTargetValue(target, check.value),
    actual: sceneTargetValue(target, value) + (device?.offline ? '（离线）' : ''),
    passed: compareValue(value, check.operator, check.value)
  };
}

export interface ComparisonRow {
  label: string;
  baseline: string;
  current: string;
}

export interface ReplayComparison {
  error: string;
  current: ReplayResult;
  rows: ComparisonRow[];
  baselineEnergy?: EnergySummary;
}

export function compareScriptRules(script: SceneScript, rules: Rule[]): ReplayComparison {
  const current = replayScript(script, rules);
  const result: ReplayComparison = { error: current.error, current: current, rows: [] };
  if (result.error) return result;
  if (!script.baselineRules) {
    result.error = '请先保存规则基线';
    return result;
  }
  const baseline = replayScript(script, script.baselineRules);
  result.baselineEnergy = baseline.energy;
  result.rows = [
    {
      label: '验收通过', baseline: passedChecks(baseline), current: passedChecks(current)
    },
    {
      label: '空调运行',
      baseline: countMinutes(baseline, point => deviceRunning(point, 'ac')),
      current: countMinutes(current, point => deviceRunning(point, 'ac'))
    },
    {
      label: '烟雾 ≥ 80 ppm',
      baseline: countMinutes(baseline, point => point.smoke >= SMOKE_TRIGGER),
      current: countMinutes(current, point => point.smoke >= SMOKE_TRIGGER)
    },
    {
      label: '首次开启空调', baseline: firstOn(baseline, 'ac'), current: firstOn(current, 'ac')
    },
    {
      label: '首次开启报警器', baseline: firstOn(baseline, 'alarm'), current: firstOn(current, 'alarm')
    }
  ];
  for (let index = 0; index < current.checks.length; index++) {
    const previous = baseline.checks[index];
    const latest = current.checks[index];
    result.rows.push({
      label: '第 ' + latest.minute + ' 分 · ' + latest.target + ' · ' + latest.expected,
      baseline: checkOutcome(previous), current: checkOutcome(latest)
    });
  }
  return result;
}

function checkOutcome(result: CheckResult): string {
  return (result.passed ? '通过' : '失败') + ' · ' + result.actual;
}

function deviceRunning(sample: ReplaySample, id: DeviceId): boolean {
  return sample.devices.some(item => item.id === id && item.on);
}

function countMinutes(result: ReplayResult, matches: (point: ReplaySample) => boolean): string {
  return result.samples.slice(0, -1).filter(matches).length + ' 分钟';
}

function firstOn(result: ReplayResult, id: DeviceId): string {
  const sample = result.samples.find(item => deviceRunning(item, id));
  return sample ? '第 ' + sample.elapsed + ' 分钟' : '未开启';
}

function passedChecks(result: ReplayResult): string {
  return result.checks.length ? result.checks.filter(item => item.passed).length + ' / ' + result.checks.length : '未配置';
}
