import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { geoLocationManager } from '@kit.LocationKit';
import { MethodResult } from '@ohos/flutter_ohos';

export class WeatherLocation {
  private waiting: boolean = false;

  async request(context: common.UIAbilityContext, result: MethodResult): Promise<void> {
    if (this.waiting) {
      result.error('BUSY', '', null);
      return;
    }
    this.waiting = true;
    try {
      const permission: Permissions = 'ohos.permission.APPROXIMATELY_LOCATION';
      const access = abilityAccessCtrl.createAtManager();
      const token = context.applicationInfo.accessTokenId;
      if (access.checkAccessTokenSync(token, permission) !== abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
        await access.requestPermissionsFromUser(context, [permission]);
      }
      if (access.checkAccessTokenSync(token, permission) !== abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
        result.error('DENIED', '', null);
        return;
      }
      if (!geoLocationManager.isLocationEnabled()) {
        result.error('DISABLED', '', null);
        return;
      }
      const request: geoLocationManager.SingleLocationRequest = {
        locatingPriority: geoLocationManager.LocatingPriority.PRIORITY_LOCATING_SPEED,
        locatingTimeoutMs: 12000,
        needPoi: false
      };
      const fix = await geoLocationManager.getCurrentLocation(request);
      if (!Number.isFinite(fix.latitude) || !Number.isFinite(fix.longitude) ||
        Math.abs(fix.latitude) > 90 || Math.abs(fix.longitude) > 180) {
        result.error('UNAVAILABLE', '', null);
        return;
      }
      result.success([Math.round(fix.latitude * 10) / 10, Math.round(fix.longitude * 10) / 10]);
    } catch (_) {
      result.error('UNAVAILABLE', '', null);
    } finally {
      this.waiting = false;
    }
  }
}
