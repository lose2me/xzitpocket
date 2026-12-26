import { Want, wantConstant } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { util } from '@kit.ArkTS';
import { BACKUP_LIMIT, readDocument } from './DocumentIO';

const openFile = 'ohos.want.action.viewData';
const shareFile = 'ohos.want.action.sendData';
const types: string[] = ['general.json', 'general.ics', 'application/json', 'text/calendar'];

export function externalSchedule(uri: string, type: string, bundle: string): boolean {
  const match = /^file:\/\/([a-zA-Z0-9_][a-zA-Z0-9_.-]*)\//.exec(uri);
  if (match === null || match[1].toLowerCase() === bundle.toLowerCase()) return false;
  return type.length > 0 ? types.includes(type.toLowerCase()) : /\.(json|ics)$/i.test(uri);
}

// Keep the original Want until Flutter is ready. Always open the granted
// provider URI, never a path extracted from another app's sandbox.
export class IncomingSchedule {
  private pending?: Want;

  offer(want: Want): boolean {
    if (want.action !== openFile && want.action !== shareFile) return false;
    if (want.uri) {
      const flags = want.flags ?? 0;
      if ((flags & wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION) === 0) return false;
    } else if (want.action !== shareFile) {
      return false;
    }
    this.pending = want;
    return true;
  }

  async take(bundle: string): Promise<string|null> {
    const input = this.pending;
    this.pending = undefined;
    if (!input) return null;
    let uri = input.uri ?? '';
    let type = input.type ?? '';
    if (!uri && input.action === shareFile) {
      const records = (await systemShare.getSharedData(input)).getRecords();
      if (records.length !== 1 || !records[0].uri) return null;
      uri = records[0].uri as string;
      type = records[0].utd;
    }
    if (!externalSchedule(uri, type, bundle)) return null;
    const data = await readDocument(uri, BACKUP_LIMIT, true);
    return util.TextDecoder.create('utf-8', {fatal: true}).decodeToString(data);
  }
}
