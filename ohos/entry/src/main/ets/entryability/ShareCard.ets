import { common } from '@kit.AbilityKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { systemShare } from '@kit.ShareKit';
import { writeDocument } from './DocumentIO';

export async function cardData(cache: string, caption: string, image: Uint8Array): Promise<systemShare.SharedData> {
  const now = Date.now();
  for (const name of await fs.listFile(cache)) {
    const match = /^schedule-card-(\d+)\.png$/.exec(name);
    if (match && Number(match[1]) < now - 3600000) await fs.unlink(`${cache}/${name}`);
  }
  const file = `${cache}/schedule-card-${now}.png`;
  await writeDocument(file, image, true);
  return new systemShare.SharedData({
    utd: uniformTypeDescriptor.UniformDataType.PNG,
    uri: fileUri.getUriFromPath(file),
    description: caption
  });
}

export async function shareCard(context: common.UIAbilityContext, caption: string, image: Uint8Array): Promise<void> {
  const controller = new systemShare.ShareController(await cardData(context.cacheDir, caption, image));
  await controller.show(context, { previewMode: systemShare.SharePreviewMode.DETAIL });
}
