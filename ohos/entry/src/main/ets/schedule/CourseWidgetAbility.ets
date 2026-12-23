import { FormExtensionAbility, formBindingData, formInfo } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { Cards } from './Cards';

export default class CourseWidgetAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const id = String(want.parameters?.[formInfo.FormParam.IDENTITY_KEY] ?? '');
    const name = String(want.parameters?.[formInfo.FormParam.NAME_KEY] ?? '');
    return Cards.add(this.context.filesDir, id, name);
  }

  onUpdateForm(id: string): void {
    Cards.update(this.context.filesDir, id).catch(() => { /* Removed while refreshing. */ });
  }

  onRemoveForm(id: string): void {
    Cards.remove(this.context.filesDir, id);
  }
}

