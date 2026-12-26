import { FormExtensionAbility, formBindingData, formInfo } from '@kit.FormKit';
import { Configuration, Want } from '@kit.AbilityKit';
import { Cards } from './Cards';

export default class CourseWidgetAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const id = String(want.parameters?.[formInfo.FormParam.IDENTITY_KEY] ?? '');
    const name = String(want.parameters?.[formInfo.FormParam.NAME_KEY] ?? '');
    return Cards.add(this.context.filesDir, id, name, this.context.config);
  }

  onUpdateForm(id: string): void {
    Cards.update(this.context.filesDir, id, this.context.config).catch(() => { /* Removed while refreshing. */ });
  }

  onConfigurationUpdate(config: Configuration): void {
    Cards.refreshAll(this.context.filesDir, config);
  }

  onRemoveForm(id: string): void {
    Cards.remove(this.context.filesDir, id);
  }
}

