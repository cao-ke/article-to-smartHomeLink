import { LogEntry, Rule, SceneScript, cloneRule } from './Model';
import { Dormitory } from './Dormitory';
import { copyScript, validateScript } from './Scenarios';
import { advanceEnvironment } from './Simulator';
import { evaluateRules } from './RuleEngine';

export interface ReplaySample {
  elapsed: number;
  temperature: number;
  humidity: number;
  smoke: number;
  events: LogEntry[];
}

export interface ReplayResult {
  name: string;
  error: string;
  samples: ReplaySample[];
}

export function replayScript(script: SceneScript, rules: Rule[]): ReplayResult {
  const result: ReplayResult = { name: script.name, error: validateScript(script), samples: [] };
  if (result.error) return result;

  const ordered = copyScript(script);
  const simulation = new Dormitory();
  const state = simulation.state;
  state.rules = rules.map((rule: Rule) => cloneRule(rule));
  let nextEvent = 0;
  for (let minute = 0; minute <= ordered.duration; minute++) {
    if (minute > 0) advanceEnvironment(state.environment, state.devices);
    state.elapsed = minute;
    const firstLogId = state.nextLog;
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
      events: state.logs.filter((entry: LogEntry) => entry.id >= firstLogId).reverse()
    });
  }
  return result;
}
