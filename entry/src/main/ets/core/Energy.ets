import { Device, DeviceId, createDevices } from './Model';

export const DEFAULT_TARIFF: number = 0.6;

export interface DeviceEnergy {
  id: DeviceId;
  name: string;
  watts: number;
  minutes: number;
  wattMinutes: number;
}

export interface EnergySummary {
  devices: DeviceEnergy[];
  wattMinutes: number;
}

function teachingWatts(id: DeviceId): number {
  switch (id) {
    case 'light': return 12;
    case 'ac': return 900;
    case 'curtain': return 0; // 展开状态只代表位置，缺少电机运动时长。
    case 'humidifier': return 30;
    case 'fan': return 40;
    case 'alarm': return 6;
  }
}

export function emptyEnergy(): EnergySummary {
  const devices = createDevices().map((device: Device): DeviceEnergy => ({
    id: device.id, name: device.name, watts: teachingWatts(device.id), minutes: 0, wattMinutes: 0
  }));
  return { devices: devices, wattMinutes: 0 };
}

export function recordEnergyMinute(summary: EnergySummary, devices: Device[]): void {
  for (const row of summary.devices) {
    const device = devices.find(item => item.id === row.id);
    if (row.watts > 0 && device?.on && !device.offline) {
      row.minutes++;
      row.wattMinutes += row.watts;
      summary.wattMinutes += row.watts;
    }
  }
}

export function kilowattHours(wattMinutes: number): number {
  return wattMinutes / 60000;
}

export function estimatedCost(wattMinutes: number, yuanPerKwh: number): number {
  return kilowattHours(wattMinutes) * yuanPerKwh;
}

export function parseTariff(input: string): number | undefined {
  const text = input.trim();
  if (!/^\d+(\.\d{1,4})?$/.test(text)) return undefined;
  const value = Number(text);
  return value <= 10 ? value : undefined;
}
