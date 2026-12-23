import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { deviceInfo } from '@kit.BasicServicesKit';
import { preferences } from '@kit.ArkData';
import { fileIo as fs, fileShare, fileUri, picker } from '@kit.CoreFileKit';
import { MethodCall } from '@ohos/flutter_ohos';
import { BACKUP_LIMIT, readDocument, writeDocument } from './DocumentIO';

interface Grant {
  id: string;
  uri: string;
  label: string;
}

const MODERN: RegExp = /^backup_[0-9]{8}_[0-9]{6}(?:_[0-9a-z-]{1,40})?\.json$/;
const LEGACY: RegExp = /^[^./\\\x00-\x1f][^/\\\x00-\x1f]{0,199}_[0-9]{8}_[0-9]{6}\.json$/;

function recognized(name: string): boolean {
  return MODERN.test(name) || LEGACY.test(name);
}

export class BackupDirectory {
  private root: string;
  constructor(root: string) {
    this.root = root;
  }

  async perform(action: string, name?: string, bytes?: Uint8Array): Promise<string[] | Uint8Array | boolean> {
    const parent = await fs.lstat(this.root);
    if (!parent.isDirectory() || parent.isSymbolicLink()) throw new Error('目录不可用');
    if (action === 'list') {
      const result: string[] = [];
      for (const child of await fs.listFile(this.root, {recursion: false})) {
        if (!recognized(child)) continue;
        try {
          const info = await fs.lstat(this.root + '/' + child);
          if (info.isFile() && !info.isSymbolicLink()) result.push(child);
        } catch (_) {
          // A document can disappear between enumeration and stat.
        }
      }
      return result;
    }
    if (!name || !recognized(name)) throw new Error('文件名无效');
    const path = this.root + '/' + name;
    if (action === 'write') {
      if (!MODERN.test(name) || !bytes || bytes.byteLength < 1 || bytes.byteLength > BACKUP_LIMIT) {
        throw new Error('备份无效');
      }
      // A document grant permits creating a child but the phone provider
      // can deny renaming that child. Write a new, non-truncated file only.
      if ((await fs.listFile(this.root)).includes(name)) throw new Error('同名备份已存在');
      await writeDocument(path, bytes, true);
      return true;
    }
    const meta = await fs.lstat(path);
    if (!meta.isFile() || meta.isSymbolicLink()) throw new Error('文件无效');
    if (action === 'read') return readDocument(path, BACKUP_LIMIT, true);
    if (action !== 'remove') throw new Error('操作无效');
    await fs.unlink(path);
    return true;
  }
}

export class BackupFolder {
  private context: common.UIAbilityContext;
  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  private policies(uri: string): fileShare.PolicyInfo[] {
    return [{uri: uri, operationMode: fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE}];
  }

  private async release(uri: string): Promise<void> {
    const rules = this.policies(uri);
    if ((await fileShare.checkPersistentPermission(rules))[0]) {
      await fileShare.revokePermission(rules);
    }
  }

  private status(grant?: Grant): Record<string, string> {
    const info: Record<string, string> = {};
    if (grant) {
      info['id'] = grant.id;
      info['label'] = grant.label;
    }
    return info;
  }

  // A phone file manager can return multiple temporary grants even when
  // asked for one folder. Retain only the one explicitly selected by the user.
  private pending: Map<string, string> = new Map<string, string>();

  private async choose(store: preferences.Preferences, old?: Grant): Promise<Object | null> {
    this.pending.clear();
    const dialog = new picker.DocumentViewPicker(this.context);
    const options = new picker.DocumentSelectOptions();
    options.selectMode = picker.DocumentSelectMode.FOLDER;
    if (deviceInfo.sdkApiVersion >= 26) options.allowsMulFolderSelection = true;
    const chosen = await dialog.select(options);
    if (chosen.length === 0) return null;
    if (chosen.length === 1) return this.persist(store, chosen[0], old);
    const labels: Record<string, string> = {};
    for (const candidate of chosen) {
      const key = util.generateRandomUUID();
      this.pending.set(key, candidate);
      labels[key] = new fileUri.FileUri(candidate).name;
    }
    const result: Record<string, Object> = {'choices': labels};
    return result;
  }

  private async persist(store: preferences.Preferences, uri: string, old?: Grant): Promise<Record<string, string>> {
    const selected = new fileUri.FileUri(uri);
    if (selected.scheme !== 'file' || !selected.name) throw new Error('请选择文件夹');
    const next: Grant = {uri: uri, label: selected.name, id: util.generateRandomUUID()};
    await fileShare.persistPermission(this.policies(uri));
    try {
      const meta = await fs.lstat(selected.path);
      if (!meta.isDirectory() || meta.isSymbolicLink()) throw new Error('目录不可用');
      if (old && old.uri !== uri) await this.release(old.uri);
      await store.put('grant', JSON.stringify(next));
      await store.flush();
    } catch (error) {
      if (!old || old.uri !== uri) await this.release(uri);
      throw error as Error;
    }
    return this.status(next);
  }

  async handle(call: MethodCall): Promise<Object | null> {
    // The phone picker supports subfolder selection starting at API 26.
    if (deviceInfo.deviceType === 'phone' && deviceInfo.sdkApiVersion < 26) return null;
    if (!canIUse('SystemCapability.FileManagement.UserFileService.FolderSelection') ||
        !canIUse('SystemCapability.FileManagement.AppFileService.FolderAuthorization')) return null;
    const store = await preferences.getPreferences(this.context, {name: 'nexioBackupFolder'});
    const raw = await store.get('grant', '') as string;
    const grant = raw.length ? JSON.parse(raw) as Grant : undefined;
    const action = call.argument('action') as string;
    if (action === 'status') return this.status(grant);
    if (action === 'choose') return this.choose(store, grant);
    if (action === 'confirm') {
      const uri = this.pending.get(call.argument('choice') as string);
      this.pending.clear();
      return uri ? this.persist(store, uri, grant) : null;
    }
    if (!grant || grant.id !== call.argument('id')) throw new Error('请重新选择备份文件夹');
    if (action === 'forget') {
      await this.release(grant.uri);
      await store.delete('grant');
      await store.flush();
      return true;
    }
    const rules = this.policies(grant.uri);
    await fileShare.activatePermission(rules);
    try {
      const dir = new BackupDirectory(new fileUri.FileUri(grant.uri).path);
      return await dir.perform(action, call.argument('name') as string, call.argument('bytes') as Uint8Array);
    } finally {
      await fileShare.deactivatePermission(rules);
    }
  }
}
