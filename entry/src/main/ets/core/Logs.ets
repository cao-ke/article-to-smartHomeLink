import { LogKind, Snapshot } from './Model';

export function writeLog(state: Snapshot, kind: LogKind, title: string, detail: string): void {
  state.logs.unshift({
    id: state.nextLog++, kind: kind, minute: state.environment.minute,
    elapsed: state.elapsed, title: title, detail: detail
  });
  if (state.logs.length > 150) state.logs.length = 150;
}
