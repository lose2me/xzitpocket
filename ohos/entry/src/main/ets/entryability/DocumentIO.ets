import { fileIo as fs } from '@kit.CoreFileKit';

export const BACKUP_LIMIT: number = 8 * 1024 * 1024;

// Document providers may complete a read or write in several chunks.
export async function readDocument(path: string, limit: number, regular: boolean = false): Promise<Uint8Array> {
  const file = await fs.open(path, fs.OpenMode.READ_ONLY | (regular ? fs.OpenMode.NOFOLLOW : 0));
  try {
    const meta = await fs.stat(file.fd);
    if (meta.size < 0 || meta.size > limit || (regular && !meta.isFile())) throw new Error('文件无效或过大');
    const output = new Uint8Array(meta.size);
    let done = 0;
    const chunk = new ArrayBuffer(Math.min(65536, meta.size));
    while (done < meta.size) {
      const count = await fs.read(file.fd, chunk, {length: Math.min(chunk.byteLength, meta.size - done)});
      if (count <= 0) throw new Error('文件读取未完成');
      output.set(new Uint8Array(chunk, 0, count), done);
      done += count;
    }
    return output;
  } finally {
    await fs.close(file);
  }
}

export async function writeDocument(path: string, data: Uint8Array, create: boolean = false): Promise<void> {
  const flags = create ? fs.OpenMode.CREATE | fs.OpenMode.NOFOLLOW : fs.OpenMode.TRUNC;
  const file = await fs.open(path, fs.OpenMode.WRITE_ONLY | flags);
  let completed = false;
  try {
    let written = 0;
    while (written < data.byteLength) {
      const start = data.byteOffset + written;
      const bytes = data.buffer.slice(start, start + Math.min(65536, data.byteLength - written));
      const count = await fs.write(file.fd, bytes);
      if (count <= 0) throw new Error('文件写入未完成');
      written += count;
    }
    if (create) await fs.fsync(file.fd);
    completed = true;
  } finally {
    await fs.close(file);
    if (create && !completed) await fs.unlink(path);
  }
}
