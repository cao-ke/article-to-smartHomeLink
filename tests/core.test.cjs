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
