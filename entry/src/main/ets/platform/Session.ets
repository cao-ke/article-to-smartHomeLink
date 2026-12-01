import { createSnapshot } from '../core/Defaults';
import { Dormitory } from '../core/Dormitory';
import { SMOKE_TRIGGER } from '../core/Model';
import { evaluateRules } from '../core/RuleEngine';
import { SnapshotStore } from '../core/SnapshotStore';
import { LocalFileStorage } from './LocalFileStorage';

class Session {
  dormitory: Dormitory = new Dormitory();
  loadError: string = '';
  saveError: string = '';
  private store?: SnapshotStore;
  private running: boolean = false;
  private timer: number = -1;
  private listener?: () => void;

  open(directory: string): void {
    this.loadError = '';
    this.saveError = '';
    this.store = new SnapshotStore(new LocalFileStorage(directory));
    try {
      this.dormitory = new Dormitory(this.store.load());
      if (this.dormitory.state.smokeActive || this.dormitory.state.environment.smoke >= SMOKE_TRIGGER) {
        evaluateRules(this.dormitory.state);
      }
    } catch (error) {
      this.loadError = '无法读取存档。' + String(error);
    }
  }

  subscribe(listener: () => void): void {
    this.listener = listener;
  }

  unsubscribe(): void {
    this.listener = undefined;
  }

  foreground(): void {
    this.running = true;
    this.syncTimer();
  }

  background(): void {
    this.running = false;
    this.syncTimer();
  }

  commit(): void {
    if (this.loadError) return;
    try {
      this.store?.save(this.dormitory.state);
      this.saveError = '';
    } catch (error) {
      this.saveError = '保存失败，请重试。' + String(error);
    }
    this.syncTimer();
    this.listener?.();
  }

  resetUnreadable(): void {
    this.dormitory = new Dormitory(createSnapshot());
    this.loadError = '';
    this.commit();
  }

  private syncTimer(): void {
    const shouldAdvance = this.running && !this.loadError && !this.saveError && this.dormitory.state.settings.autoAdvance;
    if (shouldAdvance && this.timer === -1) {
      this.timer = setInterval(() => {
        this.dormitory.step(1);
        this.commit();
      }, 2000);
    } else if (!shouldAdvance && this.timer !== -1) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }
}

export const session: Session = new Session();
