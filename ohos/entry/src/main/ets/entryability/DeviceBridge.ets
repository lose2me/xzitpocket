import { MethodChannel, MethodCall, MethodCallHandler, MethodResult } from '@ohos/flutter_ohos';
import { bundleManager, common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { chineseRanks } from './ChineseRanks';
import { BackupFolder } from './BackupFolder';
import { IncomingSchedule } from './IncomingSchedule';
import { BACKUP_LIMIT, readDocument, writeDocument } from './DocumentIO';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { notificationManager } from '@kit.NotificationKit';
import { relationalStore } from '@kit.ArkData';
import { shareCard } from './ShareCard';
import { aiEnvelope, readSecret, writeSecret } from './ServiceSecurity';

import { SystemCalendar } from '../schedule/SystemCalendar';
import { WeatherLocation } from './WeatherLocation';
import { Plan } from '../schedule/Plan';
import { Cards } from '../schedule/Cards';
import { Reminders } from '../schedule/Reminders';

export class DeviceBridge implements MethodCallHandler {
  private context: common.UIAbilityContext;
  private database: Promise<relationalStore.RdbStore>;

  private channel: MethodChannel;
  private reminders: Reminders;
  private initial?: string;
  private ready: boolean = false;
  private backupFolder: BackupFolder;
  private incoming: IncomingSchedule;
  private weather: WeatherLocation = new WeatherLocation();

  constructor(context: common.UIAbilityContext, channel: MethodChannel, files: IncomingSchedule, page?: string) {
    this.incoming = files;
    this.channel = channel;
    this.initial = page;
    this.reminders = new Reminders(context);
    this.context = context;
    this.backupFolder = new BackupFolder(context);
    this.database = this.open();
  }

  openPage(page: string): void {
    if (this.ready) this.channel.invokeMethod('openPage', page);
    else this.initial = page;
  }

  close(): void {
    this.reminders.stop();
    this.channel.setMethodCallHandler(null);
  }

  private async refresh(value: string): Promise<void> {
    const plan = JSON.parse(value) as Plan;
    await Promise.all([Cards.refresh(this.context.filesDir, plan, this.context.config), this.reminders.apply(plan.alarms)]);
  }

  private async open(): Promise<relationalStore.RdbStore> {
    const config: relationalStore.StoreConfig = {
      name: 'nexio.db', securityLevel: relationalStore.SecurityLevel.S1
    };
    const db = await relationalStore.getRdbStore(this.context, config);
    await db.executeSql('CREATE TABLE IF NOT EXISTS snapshot (id INTEGER PRIMARY KEY, body TEXT NOT NULL)');
    return db;
  }

  private async load(previous: boolean): Promise<string|null> {
    const db = await this.database;
    // Bound each cursor window even for a large restored library. SQLite
    // substr counts Unicode code points and cannot split a surrogate pair.
    const size = 131072;
    const chunks: string[] = [];
    let pos = 1;
    while (true) {
      const rows = await db.querySql(
        'SELECT substr(body, ?, ?), length(body) FROM snapshot ORDER BY id DESC LIMIT 1 OFFSET ?',
        [pos, size, previous ? 1 : 0]);
      try {
        if (!rows.goToFirstRow()) return null;
        chunks.push(rows.getString(0));
        pos += size;
        if (pos > rows.getLong(1)) return chunks.join('');
      } finally {
        rows.close();
      }
    }
  }

  private async save(value: string): Promise<void> {
    const db = await this.database;
    db.beginTransaction();
    try {
      await db.executeSql('INSERT INTO snapshot(body) VALUES(?)', [value]);
      await db.executeSql('DELETE FROM snapshot WHERE id NOT IN (SELECT id FROM snapshot ORDER BY id DESC LIMIT 2)');
      db.commit();
    } catch (err) {
      db.rollBack();
      throw err as Error;
    }
  }

  private async readText(): Promise<string|null> {
    const files = await new picker.DocumentViewPicker(this.context).select({maxSelectNumber: 1});
    if (!files.length) return null;
    const data = await readDocument(files[0], BACKUP_LIMIT);
    return util.TextDecoder.create('utf-8', {fatal: true}).decodeToString(data);
  }

  private async pickImage(fromFiles: boolean): Promise<Uint8Array|null> {
    let images: string[];
    if (fromFiles) {
      images = await new picker.DocumentViewPicker(this.context).select({maxSelectNumber: 1});
    } else {
      const options = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = 1;
      images = (await new photoAccessHelper.PhotoViewPicker().select(options)).photoUris;
    }
    if (!images.length) return null;
    return readDocument(images[0], 24 * 1024 * 1024);
  }

  private async exportFile(name: string, data: Uint8Array): Promise<boolean> {
    const paths = await new picker.DocumentViewPicker(this.context).save({newFileNames: [name]});
    if (!paths.length) return false;
    await writeDocument(paths[0], data);
    return true;
  }

  async onMethodCall(call: MethodCall, result: MethodResult): Promise<void> {
    try {
      switch (call.method) {
        case 'readSecret': result.success(await readSecret(call.args as string)); break;
        case 'writeSecret':
          await writeSecret(call.argument('name') as string, call.argument('value') as string|null);
          result.success(null);
          break;
        case 'sealAi':
        case 'openAi': result.success(await aiEnvelope(call)); break;
        case 'updateInfo': {
          const info = await bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
          const release: Record<string, string | boolean> = { 'version': info.versionName, 'store': true };
          result.success(release);
          break;
        }
        case 'updateStore': {
          const info = await bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
          await this.context.startAbility({
            action: 'ohos.want.action.viewData',
            uri: 'store://appgallery.huawei.com/app/detail?id=' + encodeURIComponent(info.name)
          });
          result.success(true);
          break;
        }
        case 'profile': {
          const app = await bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
          const profile: Record<string, string | number> = {
            'platform': 'harmony', 'brand': 'HarmonyOS', 'manufacturer': deviceInfo.manufacture,
            'device_model': deviceInfo.productModel, 'os_version': deviceInfo.osFullName,
            'sdk_level': 0, 'app_version': app.versionName, 'build': app.versionCode
          };
          result.success(profile);
          break;
        }
        case 'toast': {
          const host = await window.getLastWindow(this.context);
          host.getUIContext().getPromptAction().showToast({
            message: call.argument('message') as string,
            duration: call.argument('longDuration') ? 3500 : 2000
          });
          result.success(null);
          break;
        }
        case 'openLink': {
          const link = call.args as string;
          if (!/^https:\/\/[\w.-]+(\/|$)/.test(link)) { result.success(false); break; }
          await this.context.openLink(link);
          result.success(true);
          break;
        }
        case 'chineseRanks': result.success(chineseRanks(call.args as string[])); break;
        case 'files': result.success(this.context.filesDir); break;
        case 'load': result.success(await this.load(call.args as boolean)); break;
        case 'save': await this.save(call.args as string); result.success(null); break;
        case 'initialPage':
          this.ready = true;
          result.success(this.initial ?? null);
          this.initial = undefined;
          break;
        case 'takeScheduleDocument':
          result.success(await this.incoming.take(this.context.applicationInfo.name));
          break;
        case 'status':
          const status: Record<string, boolean> = {
            'notifications': await notificationManager.isNotificationEnabled(),
            'agent': this.reminders.hasAgent()
          };
          result.success(status);
          break;
        case 'testReminder':
          await this.reminders.test(call.argument('title') as string, call.argument('body') as string);
          result.success(null);
          break;
        case 'permission':
          await notificationManager.openNotificationSettings(this.context);
          result.success(null);
          break;
        case 'refresh': await this.refresh(call.args as string); result.success(null); break;
        case 'weatherLocation': await this.weather.request(this.context, result); break;
        case 'calendarPermission': result.success(await SystemCalendar.request(this.context)); break;
        case 'calendarSync': result.success(await SystemCalendar.replace(this.context, call.args as string)); break;
        case 'notifications':
          if (!await notificationManager.isNotificationEnabled()) {
            await notificationManager.requestEnableNotification(this.context);
          }
          result.success(await notificationManager.isNotificationEnabled());
          break;
        case 'backupFolder': result.success(await this.backupFolder.handle(call)); break;
        case 'pickImage': result.success(await this.pickImage(call.args === true)); break;
        case 'readText': result.success(await this.readText()); break;
        case 'exportFile':
          result.success(await this.exportFile(call.argument('name') as string, call.argument('bytes') as Uint8Array));
          break;
        case 'shareLog':
          await shareCard(this.context, '', call.args as Uint8Array, true);
          result.success(null);
          break;
        case 'share':
          await shareCard(this.context, call.argument('text') as string, call.argument('image') as Uint8Array);
          result.success(null);
          break;
        default: result.notImplemented();
      }
    } catch (e) {
      result.error('DEVICE', (e as Error).message, null);
    }
  }
}
