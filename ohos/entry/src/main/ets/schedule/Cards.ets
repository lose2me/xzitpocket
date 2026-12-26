import { Configuration, ConfigurationConstant } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { formBindingData, formProvider } from '@kit.FormKit';
import { DisplayData } from './Plan';
import { projectCard } from './CardModel';

const prefix = 'schedule-card-';
const snapshot = '/widget.json';

function write(path: string, value: string): void {
  const output = fs.openSync(path + '.tmp', fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
  try {
    fs.writeSync(output.fd, value);
  } finally {
    fs.closeSync(output);
  }
  fs.renameSync(path + '.tmp', path);
}

export class Cards {
  static add(dir: string, id: string, name: string, config: Configuration): formBindingData.FormBindingData {
    if (/^[0-9]+$/.test(id)) write(dir + '/' + prefix + id, name);
    return Cards.read(dir, name, id, config);
  }

  static remove(dir: string, id: string): void {
    const file = dir + '/' + prefix + id;
    if (/^[0-9]+$/.test(id) && fs.accessSync(file)) fs.unlinkSync(file);
  }

  private static read(dir: string, name: string, id: string, config: Configuration): formBindingData.FormBindingData {
    let data: DisplayData = { events: [], widget: {} };
    try {
      data = JSON.parse(fs.readTextSync(dir + snapshot)) as DisplayData;
    } catch { /* An empty card can be pinned before first launch. */ }
    const dark = config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    const card = projectCard(data, name, new Date(), dark);
    // The regular half-hour update remains available if the OS throttles
    // one of these requests or the form disappears during a refresh.
    if (card.refreshMinutes < 30 && /^[0-9]+$/.test(id)) {
      formProvider.setFormNextRefreshTime(id, card.refreshMinutes).catch(() => {});
    }
    const content = card.content;
    const key = content.image;
    if (/^widget-[a-f0-9-]{36}[.]png$/.test(key) && fs.accessSync(dir + '/' + key)) {
      const file = fs.openSync(dir + '/' + key, fs.OpenMode.READ_ONLY);
      try {
        const images: Record<string, number> = {};
        images[key] = file.fd;
        content.formImages = images;
        return formBindingData.createFormBindingData(content);
      } finally {
        fs.closeSync(file);
      }
    }
    content.image = '';
    return formBindingData.createFormBindingData(content);
  }

  static async update(dir: string, id: string, config: Configuration): Promise<void> {
    if (!/^[0-9]+$/.test(id)) return;
    const file = dir + '/' + prefix + id;
    if (!fs.accessSync(file)) return;
    const name = fs.readTextSync(file);
    await formProvider.updateForm(id, Cards.read(dir, name, id, config));
  }

  static async refresh(dir: string, data: DisplayData, config: Configuration): Promise<void> {
    const content: DisplayData = { events: data.events, widget: data.widget };
    write(dir + snapshot, JSON.stringify(content));
    await Cards.refreshAll(dir, config);
  }

  static async refreshAll(dir: string, config: Configuration): Promise<void> {
    const files = await fs.listFile(dir);
    for (const file of files) {
      if (file.startsWith(prefix)) {
        try {
          await Cards.update(dir, file.substring(prefix.length), config);
        } catch { /* A card may be removed while the data changes. */ }
      }
    }
  }
}

