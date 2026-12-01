import { UIAbility, ConfigurationConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { session } from '../platform/Session';

export default class EntryAbility extends UIAbility {
  onCreate(): void {
    this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    session.open(this.context.filesDir);
  }

  onWindowStageCreate(stage: window.WindowStage): void {
    stage.loadContent('pages/Index', (error) => {
      if (error.code) hilog.error(0, 'Zhishese', 'loadContent failed: %{public}s', JSON.stringify(error));
    });
  }

  onForeground(): void {
    session.foreground();
  }

  onBackground(): void {
    session.background();
  }

  onDestroy(): void {
    session.background();
  }
}
