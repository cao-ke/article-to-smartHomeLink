import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { SnapshotStorage } from '../core/SnapshotStore';

export class LocalFileStorage implements SnapshotStorage {
  private readonly path: string;

  constructor(directory: string) {
    this.path = directory + '/dormitory-v1.json';
  }

  read(): string | null {
    if (!fileIo.accessSync(this.path)) return null;
    return fileIo.readTextSync(this.path);
  }

  write(content: string): void {
    const temp = this.path + '.tmp';
    const file = fileIo.openSync(temp, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      const bytes = new util.TextEncoder().encodeInto(content);
      const written = fileIo.writeSync(file.fd, bytes.buffer);
      if (written !== bytes.byteLength) throw new Error('存档写入不完整');
      fileIo.fsyncSync(file.fd);
    } finally {
      fileIo.closeSync(file);
    }
    fileIo.renameSync(temp, this.path);
  }
}
