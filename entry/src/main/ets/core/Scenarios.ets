import { SceneEvent, SceneScript } from './Model';
import { PRESETS } from './Simulator';

export const MAX_SCRIPTS: number = 12;
export const MAX_SCENE_EVENTS: number = 12;
export const MAX_SCENE_DURATION: number = 120;

export function demoScript(): SceneScript {
  return {
    id: '', name: '高温 → 无人 → 烟雾异常', duration: 18,
    events: [{ at: 0, preset: 3 }, { at: 5, preset: 2 }, { at: 8, preset: 5 }]
  };
}

export function copyScript(script: SceneScript): SceneScript {
  return {
    id: script.id, name: script.name.trim(), duration: script.duration,
    events: script.events.map((item: SceneEvent): SceneEvent => ({ at: item.at, preset: item.preset }))
      .sort((left: SceneEvent, right: SceneEvent) => left.at - right.at)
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
    if (!event || !Number.isInteger(event.at) || event.at < 0 || event.at > script.duration) {
      return '事件分钟须为 0 到重放结束时间之间的整数';
    }
    if (minutes.includes(event.at)) return '每个模拟分钟仅可设置一个预设事件';
    if (!Number.isInteger(event.preset) || !PRESETS[event.preset]) return '预设无效';
    minutes.push(event.at);
  }
  return '';
}
