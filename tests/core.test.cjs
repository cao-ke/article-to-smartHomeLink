const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const { spawnSync } = require('node:child_process');
const { Dormitory } = require('./Dormitory');
const { SnapshotStore } = require('./SnapshotStore');
const { createSnapshot } = require('./Defaults');
const { compare, matches } = require('./RuleEngine');
const { trialRule } = require('./RuleTrial');
const { compareScriptRules, replayScript } = require('./Replay');
const { demoScript, faultDemoScript } = require('./Scenarios');
const { DEFAULT_TARIFF, estimatedCost, kilowattHours, parseTariff } = require('./Energy');

function device(app, id) {
  return app.state.devices.find((item) => item.id === id);
}

function ruleLogs(app, title) {
  return app.state.logs.filter((item) => item.kind === 'rule' && item.title === title);
}

function draft(overrides = {}) {
  return {
    id: '', name: '测试规则', enabled: true, combination: 'AND', priority: 80, cooldown: 0,
    conditions: [{ field: 'temperature', operator: 'ge', value: 28 }],
    actions: [{ deviceId: 'curtain', on: true }],
    ...overrides
  };
}

test('规则试跑展示实际条件及手动锁定，正式状态保持一致', () => {
  const app = new Dormitory();
  app.toggleLock('curtain');
  const before = structuredClone(app.state);
  const unmatched = trialRule(app.state, draft());
  assert.match(unmatched.status, /条件未满足/);
  assert.match(unmatched.conditions[0], /实际 24 °C，不满足/);
  const matched = trialRule(app.state, draft(), 3);
  assert.match(matched.conditions[0], /实际 33 °C，满足/);
  assert.match(matched.actions[0], /设备已手动锁定/);
  assert.deepEqual(app.state, before);
});

test('规则试跑复用普通优先级和烟雾保护冲突处理', () => {
  const app = new Dormitory();
  const awayTrial = trialRule(app.state, draft({
    conditions: [{ field: 'occupied', operator: 'eq', value: 0 }],
    actions: [{ deviceId: 'light', on: true }]
  }), 2);
  assert.match(awayTrial.actions[0], /无人节能.*优先控制/);
  const smokeTrial = trialRule(app.state, draft({
    priority: 99, conditions: [{ field: 'smoke', operator: 'ge', value: 80 }],
    actions: [{ deviceId: 'fan', on: false }]
  }), 5);
  assert.equal(smokeTrial.smokeActive, true);
  assert.match(smokeTrial.actions[0], /烟雾安全联动.*优先控制/);
  assert.equal(device(app, 'fan').on, false);
});

test('已有规则试跑沿用命中和冷却记录', () => {
  const app = new Dormitory();
  app.saveRule(draft({ cooldown: 3 }));
  app.applyPreset(3);
  const saved = app.state.rules.find((item) => item.name === '测试规则');
  assert.match(trialRule(app.state, saved).status, /本轮条件已命中/);
  app.applyPreset(0);
  assert.match(trialRule(app.state, saved, 3).status, /冷却中，还需 3 个模拟分钟/);
  assert.match(trialRule(app.state, { ...saved, enabled: false }, 3).status, /规则已停用/);
  assert.equal(app.state.rules.find((item) => item.id === saved.id).enabled, true);
});

test('场景重放可重复生成读数和事件，也能用改动后的规则比较', () => {
  const app = new Dormitory();
  const original = structuredClone(app.state);
  const result = replayScript(demoScript(), app.state.rules);
  assert.equal(result.error, '');
  assert.equal(result.samples.length, 19);
  assert.equal(result.samples[4].temperature, 31.4);
  assert.ok(result.samples[0].events.some((item) => item.title === '高温制冷'));
  assert.ok(result.samples[5].events.some((item) => item.title === '无人节能'));
  assert.equal(result.samples[8].smoke, 108);
  assert.ok(result.samples[8].events.some((item) => item.title === '烟雾安全联动'));
  assert.equal(result.samples[17].smoke, 36);
  assert.ok(result.samples[17].events.some((item) => item.title === '烟雾保护解除'));
  assert.deepEqual(replayScript(demoScript(), app.state.rules), result);
  assert.deepEqual(app.state, original);
  const noCooling = app.state.rules.filter((item) => item.id !== 'cool');
  assert.equal(replayScript(demoScript(), noCooling).samples[4].temperature, 33);
});

test('首分钟的状态产生电量，结束时刚开启的设备尚未耗电', () => {
  const rules = createSnapshot().rules;
  const script = { id: '', name: '边界', duration: 1, events: [{ at: 0, preset: 3 }] };
  const first = replayScript(script, rules);
  assert.equal(first.energy.wattMinutes, 900);
  const last = replayScript({ ...script, events: [{ at: 1, preset: 3 }] }, rules);
  assert.equal(last.samples[1].devices.find(item => item.id === 'ac').on, true);
  assert.equal(last.energy.wattMinutes, 0);
});

test('一小时内五种执行器按教学功率耗电，窗帘保持展开不累计', () => {
  const watts = { ac: 900, light: 12, humidifier: 30, fan: 40, alarm: 6, curtain: 0 };
  const app = new Dormitory();
  assert.equal(app.saveRule(draft({
    conditions: [{ field: 'occupied', operator: 'eq', value: 1 }],
    actions: Object.keys(watts).map(deviceId => ({ deviceId, on: true }))
  })), '');
  const script = { id: '', name: '满载', duration: 60, events: [{ at: 0, preset: 0 }] };
  const { energy, samples } = replayScript(script, app.state.rules);
  assert.ok(samples[60].devices.every(item => item.on));
  assert.equal(energy.devices.length, 6);
  for (const [id, power] of Object.entries(watts)) {
    const row = energy.devices.find(item => item.id === id);
    assert.equal(row.watts, power, id);
    assert.equal(row.minutes, id === 'curtain' ? 0 : 60, id);
    assert.equal(row.wattMinutes, power * 60, id);
  }
  assert.equal(energy.wattMinutes, 59280);
  assert.equal(kilowattHours(energy.wattMinutes), 0.988);
});

test('烟雾保护中的故障设备离线时停计，恢复运行后续计', () => {
  const { energy } = replayScript(faultDemoScript(), createSnapshot().rules);
  const fan = energy.devices.find(item => item.id === 'fan');
  const alarm = energy.devices.find(item => item.id === 'alarm');
  assert.equal(fan.minutes, 11);
  assert.equal(fan.wattMinutes, 440);
  assert.equal(alarm.minutes, 13);
  assert.equal(alarm.wattMinutes, 78);
  // 烟雾预设还会开启 12 W 的照明，持续整个 15 分钟。
  assert.equal(energy.wattMinutes, 698);
});

test('比较停用制冷前后的电量和验收结果，重放保留现场与基线', () => {
  const app = new Dormitory();
  assert.equal(app.saveScript(demoScript()), '');
  const script = app.state.scripts[0];
  assert.equal(app.saveBaseline(script.id), '');
  app.toggleRule('cool');
  const before = structuredClone(app.state);
  const compared = compareScriptRules(script, app.state.rules);
  assert.equal(compared.error, '');
  const baseline = compared.baselineEnergy.wattMinutes;
  const current = compared.current.energy.wattMinutes;
  assert.equal(baseline, 5074);
  assert.equal(current, 574);
  assert.equal(kilowattHours(current - baseline), -0.075);
  const check = compared.rows.find(item => item.label === '验收通过');
  assert.equal(check.baseline, '6 / 6');
  assert.equal(check.current, '5 / 6');
  assert.deepEqual(app.state, before);
});

test('电价只改变费用换算，支持零价并保留小额电费精度', () => {
  assert.equal(DEFAULT_TARIFF, 0.6);
  assert.equal(parseTariff('0'), 0);
  assert.equal(parseTariff(' 0.1234 '), 0.1234);
  assert.equal(parseTariff('10.0000'), 10);
  for (const invalid of ['', ' ', 'NaN', '0.12345', '1e0', '-0.1', '10.01', '六毛']) {
    assert.equal(parseTariff(invalid), undefined, invalid);
  }
  assert.equal(estimatedCost(12, 0), 0);
  assert.ok(Math.abs(estimatedCost(12, DEFAULT_TARIFF) - 0.00012) < 1e-12);
  assert.equal(estimatedCost(60000, 1.25), 1.25);
});

test('场景脚本拒绝同分钟事件和越界时间，支持编辑、删除和跨版本恢复', () => {
  const app = new Dormitory();
  let raw;
  const store = new SnapshotStore({ read: () => raw, write: (content) => raw = content });
  const script = demoScript();
  assert.match(app.saveScript({ ...script, events: [{ at: 0, preset: 1 }, { at: 0, preset: 3 }] }), /仅可/);
  assert.match(app.saveScript({ ...script, duration: 2 }), /事件分钟/);
  assert.equal(app.saveScript({ ...script, events: script.events.slice().reverse() }), '');
  assert.deepEqual(app.state.scripts[0].events, script.events);
  assert.equal(app.saveScript({ ...app.state.scripts[0], name: '自定义脚本' }), '');
  store.save(app.state);
  const restored = new Dormitory(store.load());
  assert.deepEqual(restored.state.scripts, app.state.scripts);
  restored.deleteScript(restored.state.scripts[0].id);
  assert.equal(restored.state.scripts.length, 0);

  const older = structuredClone(app.state);
  delete older.scripts;
  delete older.nextScript;
  raw = JSON.stringify(older);
  const migrated = store.load();
  assert.deepEqual(migrated.environment, older.environment);
  assert.deepEqual(migrated.logs, older.logs);
  assert.deepEqual(migrated.scripts, []);
  assert.equal(migrated.nextScript, 1);
});

test('验收点记录设备状态、读数和失败位置', () => {
  const app = new Dormitory();
  const demo = demoScript();
  const result = replayScript(demo, app.state.rules);
  assert.equal(result.checks.length, 6);
  assert.ok(result.checks.every((check) => check.passed));
  assert.ok(result.checks.some((check) => check.expected === '≤ 40 ppm' && check.actual === '36 ppm'));
  app.toggleRule('cool');
  const failed = replayScript(demo, app.state.rules).checks.filter((check) => !check.passed);
  assert.deepEqual(failed, [{ minute: 0, target: '智能空调', expected: '开启', actual: '关闭', passed: false }]);
});

test('排风扇离线时报警继续运行，恢复后排烟并解除保护', () => {
  const app = new Dormitory();
  const before = structuredClone(app.state);
  const { samples, checks } = replayScript(faultDemoScript(), app.state.rules);
  const fan = (minute) => samples[minute].devices.find((item) => item.id === 'fan');
  assert.equal(fan(0).on, false);
  assert.equal(fan(0).offline, true);
  assert.equal(samples[0].devices.find((item) => item.id === 'alarm').on, true);
  assert.match(samples[0].events.find((event) => event.title === '烟雾安全联动').detail, /排风扇：开启失败，设备离线/);
  assert.equal(samples[3].smoke, 108);
  assert.equal(samples[4].smoke, 108);
  assert.equal(fan(4).on, true);
  assert.equal(fan(4).offline, false);
  assert.equal(samples[5].smoke, 100);
  assert.equal(samples[13].smoke, 36);
  assert.ok(samples[13].events.some((event) => event.title === '烟雾保护解除'));
  assert.equal(checks.filter((check) => !check.passed).length, 1);
  assert.equal(checks.find((check) => !check.passed).actual, '关闭（离线）');
  assert.deepEqual(app.state, before);
});

test('已运行的排风扇离线时停止反馈和避免重复错误日志', () => {
  const app = new Dormitory();
  const script = {
    ...faultDemoScript(), checks: [],
    faults: [{ at: 2, deviceId: 'fan', offline: true }, { at: 5, deviceId: 'fan', offline: false }]
  };
  const { samples } = replayScript(script, app.state.rules);
  assert.equal(samples[2].smoke, 92);
  assert.equal(samples[5].smoke, 92);
  assert.equal(samples[6].smoke, 84);
  assert.match(samples[2].events.find((event) => event.title === '排风扇离线').detail, /烟雾保护.*开启失败/);
  assert.equal(samples.slice(3, 5).flatMap((sample) => sample.events).length, 0);
});

test('同一脚本的基线和当前规则可独立对比，基线随脚本保存', () => {
  const app = new Dormitory();
  assert.equal(app.saveScript(demoScript()), '');
  const id = app.state.scripts[0].id;
  assert.match(compareScriptRules(app.state.scripts[0], app.state.rules).error, /先保存/);
  assert.equal(app.saveBaseline(id), '');
  assert.equal(app.saveScript({ ...app.state.scripts[0], name: '对比演练', baselineRules: undefined }), '');
  app.toggleRule('cool');
  let raw = null;
  const store = new SnapshotStore({ read: () => raw, write: (content) => raw = content });
  store.save(app.state);
  const restored = new Dormitory(store.load());
  const script = restored.state.scripts[0];
  assert.equal(script.baselineRules.find((rule) => rule.id === 'cool').enabled, true);
  assert.equal(restored.state.rules.find((rule) => rule.id === 'cool').enabled, false);
  const compared = compareScriptRules(script, restored.state.rules);
  assert.deepEqual(compared.rows.find((row) => row.label === '空调运行'),
    { label: '空调运行', baseline: '5 分钟', current: '0 分钟' });
  assert.deepEqual(compared.rows.find((row) => row.label === '验收通过'),
    { label: '验收通过', baseline: '6 / 6', current: '5 / 6' });
  assert.deepEqual(compared.rows.find((row) => row.label === '首次开启空调'),
    { label: '首次开启空调', baseline: '第 0 分钟', current: '未开启' });
  assert.deepEqual(compared.rows.find((row) => row.label === '第 0 分 · 智能空调 · 开启'),
    { label: '第 0 分 · 智能空调 · 开启', baseline: '通过 · 开启', current: '失败 · 关闭' });
});

test('上一版脚本可加载，拒绝无效验收条件及重复故障事件', () => {
  const app = new Dormitory();
  const original = demoScript();
  assert.match(app.saveScript({ ...original, checks: [{ at: 19, target: 'smoke', operator: 'le', value: 40 }] }), /时长/);
  assert.match(app.saveScript({ ...original, checks: [{ at: 0, target: 'fan', operator: 'lt', value: 1 }] }), /开启或关闭/);
  assert.match(app.saveScript({ ...original, faults: [
    { at: 0, deviceId: 'fan', offline: true }, { at: 0, deviceId: 'fan', offline: false }
  ] }), /同一分钟/);
  const oldState = structuredClone(app.state);
  oldState.scripts = [{ id: 'script-1', name: original.name, duration: original.duration, events: original.events }];
  oldState.nextScript = 2;
  const store = new SnapshotStore({ read: () => JSON.stringify(oldState), write() {} });
  const restored = store.load();
  const replay = replayScript(restored.scripts[0], restored.rules);
  assert.equal(replay.samples[17].smoke, 36);
  assert.deepEqual(replay.checks, []);
});

test('六种运算符及阈值边界', () => {
  const expectations = { eq: [false, true, false], ne: [true, false, true], lt: [true, false, false],
    le: [true, true, false], gt: [false, false, true], ge: [false, true, true] };
  for (const [operator, expected] of Object.entries(expectations)) {
    const condition = { field: 'temperature', operator, value: 30 };
    assert.deepEqual([29, 30, 31].map((actual) => compare(actual, condition)), expected);
  }
});

test('AND 与 OR 在部分满足和全部不满足时有不同结果', () => {
  const env = createSnapshot().environment;
  const conditions = [{ field: 'temperature', operator: 'ge', value: 30 },
    { field: 'occupied', operator: 'eq', value: 1 }];
  assert.equal(matches(draft({ conditions }), env), false);
  assert.equal(matches(draft({ conditions, combination: 'OR' }), env), true);
  env.occupied = false;
  assert.equal(matches(draft({ conditions, combination: 'OR' }), env), false);
  env.occupied = true;
  env.temperature = 30;
  assert.equal(matches(draft({ conditions }), env), true);
});

test('完整流程：高温制冷，读数按步下降，舒适停机', () => {
  const app = new Dormitory();
  app.applyPreset(3);
  assert.equal(device(app, 'ac').on, true);
  assert.equal(app.state.environment.temperature, 33);
  assert.match(ruleLogs(app, '高温制冷')[0].detail, /实际 33 °C.*智能空调：开启成功/s);
  app.step(1);
  assert.equal(app.state.environment.temperature, 32.6);
  app.step(4);
  assert.equal(app.state.environment.temperature, 31);
  assert.equal(ruleLogs(app, '高温制冷').length, 1);
  app.step(15);
  assert.equal(app.state.environment.temperature, 25);
  assert.equal(device(app, 'ac').on, false);
  assert.equal(ruleLogs(app, '舒适停机').length, 1);
});

test('完整流程：无人节能关闭三个已运行设备', () => {
  const app = new Dormitory();
  for (const id of ['ac', 'light', 'humidifier']) app.toggleDevice(id);
  app.applyPreset(2);
  assert.equal(app.state.environment.occupied, false);
  for (const id of ['ac', 'light', 'humidifier']) assert.equal(device(app, id).on, false);
  const detail = ruleLogs(app, '无人节能')[0].detail;
  assert.match(detail, /实际 无人/);
  assert.equal(detail.match(/关闭成功/g).length, 3);
});

test('完整流程：烟雾安全覆盖手动锁定和普通规则，拦截手动关闭并自动解除', () => {
  const app = new Dormitory();
  app.toggleLock('fan');
  app.toggleLock('alarm');
  assert.equal(app.saveRule(draft({
    name: '烟雾冲突', priority: 99, conditions: [{ field: 'smoke', operator: 'ge', value: 80 }],
    actions: [{ deviceId: 'fan', on: false }, { deviceId: 'alarm', on: false }]
  })), '');
  app.applyPreset(5);
  assert.equal(app.state.smokeActive, true);
  assert.equal(device(app, 'fan').on, true);
  assert.equal(device(app, 'alarm').on, true);
  assert.match(ruleLogs(app, '烟雾安全联动')[0].detail, /覆盖手动锁定/);
  assert.match(ruleLogs(app, '烟雾冲突')[0].detail, /烟雾安全联动.*优先控制/);
  app.toggleDevice('fan');
  app.toggleDevice('alarm');
  assert.equal(device(app, 'fan').on, true);
  assert.equal(device(app, 'alarm').on, true);
  assert.match(app.state.logs[0].detail, /烟雾保护生效/);
  app.step(1);
  assert.equal(app.state.environment.smoke, 100);
  app.step(7);
  assert.equal(app.state.environment.smoke, 44);
  assert.equal(app.state.smokeActive, true);
  assert.equal(ruleLogs(app, '烟雾安全联动').length, 1);
  app.step(1);
  assert.equal(app.state.environment.smoke, 36);
  assert.equal(app.state.smokeActive, false);
  assert.equal(device(app, 'alarm').on, false);
  assert.equal(device(app, 'fan').on, true);
  assert.equal(ruleLogs(app, '烟雾保护解除').length, 1);
});

test('完整流程：自定义多条件多动作、新建、编辑、复制、启停和删除', () => {
  const app = new Dormitory();
  const rule = draft({
    name: '晚间通风', combination: 'OR',
    conditions: [{ field: 'minute', operator: 'ge', value: 1260 }, { field: 'humidity', operator: 'gt', value: 70 }],
    actions: [{ deviceId: 'curtain', on: true }, { deviceId: 'fan', on: true }]
  });
  assert.equal(app.saveRule(rule), '');
  assert.equal(device(app, 'curtain').on, false);
  app.applyPreset(1);
  assert.equal(device(app, 'curtain').on, true);
  assert.equal(device(app, 'fan').on, true);
  assert.match(ruleLogs(app, '晚间通风')[0].detail, /21:00.*不满足.*展开窗帘成功.*开启成功/s);
  const custom = app.state.rules.find((item) => item.name === '晚间通风');
  assert.equal(app.saveRule({ ...custom, name: '深夜通风', enabled: false }), '');
  app.copyRule(custom.id);
  const copy = app.state.rules.find((item) => item.id !== custom.id && item.name.includes('副本'));
  assert.equal(copy.enabled, false);
  assert.deepEqual(copy.actions, custom.actions);
  app.toggleRule(copy.id);
  assert.equal(copy.enabled, true);
  app.deleteRule(copy.id);
  assert.equal(app.state.rules.some((item) => item.id === copy.id), false);
  assert.equal(app.state.memory.some((item) => item.ruleId === copy.id), false);
});

test('同设备按优先级裁决，另一设备的动作仍执行', () => {
  const app = new Dormitory();
  assert.equal(app.saveRule(draft({ name: '低优先级', priority: 10,
    actions: [{ deviceId: 'curtain', on: false }, { deviceId: 'fan', on: true }] })), '');
  assert.equal(app.saveRule(draft({ name: '高优先级', priority: 90 })), '');
  app.applyPreset(3);
  assert.equal(device(app, 'curtain').on, true);
  assert.equal(device(app, 'fan').on, true);
  assert.match(ruleLogs(app, '低优先级')[0].detail, /高优先级.*优先控制.*排风扇：开启成功/);
});

test('同优先级在同一轮沿用规则顺序', () => {
  const app = new Dormitory();
  app.saveRule(draft({ name: '先保存' }));
  app.saveRule(draft({ name: '后保存', actions: [{ deviceId: 'curtain', on: false }] }));
  app.applyPreset(3);
  assert.equal(device(app, 'curtain').on, true);
  assert.match(ruleLogs(app, '后保存')[0].detail, /先保存/);
});

test('冷却以经过的仿真分钟计时，调表不会跳过冷却', () => {
  const app = new Dormitory();
  app.saveRule(draft({ name: '冷却测试', cooldown: 3 }));
  app.editEnvironment('temperature', 29);
  app.editEnvironment('temperature', 27);
  app.editEnvironment('temperature', 29);
  app.editEnvironment('minute', 1439);
  assert.equal(ruleLogs(app, '冷却测试').length, 1);
  app.step(2);
  assert.equal(app.state.environment.minute, 1);
  assert.equal(ruleLogs(app, '冷却测试').length, 1);
  app.step(1);
  assert.equal(ruleLogs(app, '冷却测试').length, 2);
  app.step(10);
  assert.equal(ruleLogs(app, '冷却测试').length, 2);
});

test('连续命中与手动锁定失败均只记录一次，条件回落可重新布防', () => {
  const app = new Dormitory();
  app.toggleLock('curtain');
  app.saveRule(draft());
  app.editEnvironment('temperature', 29);
  app.step(3);
  assert.equal(device(app, 'curtain').on, false);
  assert.equal(ruleLogs(app, '测试规则').length, 1);
  assert.match(ruleLogs(app, '测试规则')[0].detail, /失败，设备已手动锁定/);
  app.toggleLock('curtain');
  app.editEnvironment('temperature', 27);
  app.editEnvironment('temperature', 29);
  assert.equal(ruleLogs(app, '测试规则').length, 2);
  assert.equal(device(app, 'curtain').on, true);
});

test('夜间照明、干燥加湿和无设备时的稳定读数', () => {
  const app = new Dormitory();
  app.step(2);
  assert.equal(app.state.environment.temperature, 24);
  assert.equal(app.state.environment.humidity, 48);
  app.applyPreset(1);
  assert.equal(device(app, 'light').on, true);
  app.applyPreset(4);
  assert.equal(device(app, 'humidifier').on, true);
  assert.equal(app.state.environment.humidity, 25);
  app.step(5);
  assert.equal(app.state.environment.humidity, 29);
  app.step(60);
  assert.equal(app.state.environment.humidity, 65);
  assert.equal(ruleLogs(app, '空气干燥').length, 1);
});

test('非法输入不会保存规则，安全规则不在普通编辑接口内', () => {
  const app = new Dormitory();
  const originalCount = app.state.rules.length;
  assert.match(app.saveRule(draft({ cooldown: -1 })), /冷却/);
  assert.match(app.saveRule(draft({ priority: 100 })), /优先级/);
  assert.match(app.saveRule(draft({ actions: [{ deviceId: 'fan', on: true }, { deviceId: 'fan', on: false }] })), /一个动作/);
  assert.match(app.saveRule(draft({ id: 'safety' })), /找不到/);
  app.toggleRule('safety');
  app.deleteRule('safety');
  assert.equal(app.state.rules.length, originalCount);
  app.editEnvironment('smoke', 80);
  assert.equal(app.state.smokeActive, true);
});

test('磁盘快照由独立进程恢复设备、环境、配置、日志和去重状态', (context) => {
  const folder = fs.mkdtempSync(path.join(os.tmpdir(), 'zhishese-state-'));
  context.after(() => {
    const file = path.join(folder, 'state.json');
    if (fs.existsSync(file)) fs.unlinkSync(file);
    fs.rmdirSync(folder);
  });
  const file = path.join(folder, 'state.json');
  const store = new SnapshotStore({ read: () => null, write: (content) => fs.writeFileSync(file, content) });
  const app = new Dormitory(store.load());
  app.applyPreset(1);
  app.toggleLock('light');
  app.setAutomatic(true);
  app.saveRule(draft({ name: '跨进程保存', enabled: false }));
  app.toggleRule('away');
  app.step(2);
  store.save(app.state);
  const child = spawnSync(process.execPath, ['-e', `
    const { SnapshotStore } = require('./SnapshotStore');
    const { Dormitory } = require('./Dormitory');
    const fs = require('node:fs');
    const store = new SnapshotStore({ read: () => fs.readFileSync(process.argv[1], 'utf8'), write() {} });
    const app = new Dormitory(store.load());
    const restored = JSON.stringify(app.state);
    app.step(1);
    process.stdout.write(JSON.stringify({ restored, repeated: app.state.logs.filter(log => log.title === '自动照明').length }));
  `, file], { cwd: __dirname, encoding: 'utf8' });
  assert.equal(child.status, 0, child.stderr);
  const result = JSON.parse(child.stdout);
  assert.deepEqual(JSON.parse(result.restored), app.state);
  assert.equal(result.repeated, 1);
});

test('版本错误和输入损坏能被检测，存档读取失败不会触发写入', () => {
  let writes = 0;
  for (const raw of ['{', '{"version":2}', '{"version":1,"environment":{}}']) {
    const store = new SnapshotStore({ read: () => raw, write: () => writes++ });
    assert.throws(() => store.load());
  }
  assert.equal(writes, 0);
});
