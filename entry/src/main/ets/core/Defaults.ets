import { Rule, Snapshot, createDevices } from './Model';
import { PRESETS, copyEnvironment } from './Simulator';

export function createDefaultRules(): Rule[] {
  return [
    {
      id: 'cool', name: '高温制冷', enabled: true, combination: 'AND', priority: 70, cooldown: 5,
      conditions: [{ field: 'temperature', operator: 'ge', value: 30 }, { field: 'occupied', operator: 'eq', value: 1 }],
      actions: [{ deviceId: 'ac', on: true }]
    },
    {
      id: 'away', name: '无人节能', enabled: true, combination: 'AND', priority: 95, cooldown: 0,
      conditions: [{ field: 'occupied', operator: 'eq', value: 0 }],
      actions: [{ deviceId: 'light', on: false }, { deviceId: 'ac', on: false }, { deviceId: 'humidifier', on: false }]
    },
    {
      id: 'lighting', name: '自动照明', enabled: true, combination: 'AND', priority: 60, cooldown: 0,
      conditions: [{ field: 'light', operator: 'lt', value: 100 }, { field: 'occupied', operator: 'eq', value: 1 }],
      actions: [{ deviceId: 'light', on: true }]
    },
    {
      id: 'dry', name: '空气干燥', enabled: true, combination: 'AND', priority: 65, cooldown: 5,
      conditions: [{ field: 'humidity', operator: 'lt', value: 35 }, { field: 'occupied', operator: 'eq', value: 1 }],
      actions: [{ deviceId: 'humidifier', on: true }]
    },
    {
      id: 'comfort', name: '舒适停机', enabled: true, combination: 'AND', priority: 65, cooldown: 0,
      conditions: [{ field: 'temperature', operator: 'le', value: 25 }],
      actions: [{ deviceId: 'ac', on: false }]
    }
  ];
}

export function createSnapshot(): Snapshot {
  return {
    version: 1, environment: copyEnvironment(PRESETS[0].environment), devices: createDevices(),
    rules: createDefaultRules(), memory: [], logs: [], settings: { autoAdvance: false },
    elapsed: 0, nextRule: 1, nextLog: 1, smokeActive: false, scripts: [], nextScript: 1
  };
}
