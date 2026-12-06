import { Rule, Snapshot, cloneRule, validateRule } from './Model';
import { RuleTrace, describeCondition, evaluateRules } from './RuleEngine';
import { PRESETS, copyEnvironment } from './Simulator';

export interface TrialResult {
  error: string;
  status: string;
  conditions: string[];
  actions: string[];
  smokeActive: boolean;
}

export function trialRule(source: Snapshot, draft: Rule, presetIndex: number = -1): TrialResult {
  const result: TrialResult = {
    error: validateRule(draft, source.devices), status: '', conditions: [], actions: [], smokeActive: false
  };
  if (result.error) return result;

  const state = JSON.parse(JSON.stringify(source)) as Snapshot;
  const preset = PRESETS[presetIndex];
  if (preset) state.environment = copyEnvironment(preset.environment);

  const rule = cloneRule(draft);
  const index = state.rules.findIndex(item => item.id === rule.id);
  if (index < 0) {
    rule.id = 'trial';
    state.rules.push(rule);
  } else {
    state.rules[index] = rule;
  }
  const trace: RuleTrace = { ruleId: rule.id, status: '', actions: [] };
  evaluateRules(state, trace);
  result.status = trace.status;
  result.conditions = rule.conditions.map(item => describeCondition(item, state.environment));
  result.actions = trace.actions;
  result.smokeActive = state.smokeActive;
  return result;
}
