import { Device, Environment } from './Model';

export interface Preset {
  name: string;
  environment: Environment;
}

export const PRESETS: Preset[] = [
  { name: '白天', environment: { minute: 840, temperature: 24, humidity: 48, light: 550, smoke: 0, occupied: true } },
  { name: '夜间', environment: { minute: 1260, temperature: 23, humidity: 46, light: 20, smoke: 0, occupied: true } },
  { name: '无人', environment: { minute: 900, temperature: 25, humidity: 48, light: 400, smoke: 0, occupied: false } },
  { name: '高温', environment: { minute: 900, temperature: 33, humidity: 48, light: 500, smoke: 0, occupied: true } },
  { name: '干燥', environment: { minute: 960, temperature: 25, humidity: 25, light: 430, smoke: 0, occupied: true } },
  { name: '烟雾异常', environment: { minute: 1170, temperature: 27, humidity: 43, light: 90, smoke: 108, occupied: true } }
];

export function copyEnvironment(value: Environment): Environment {
  return {
    minute: value.minute, temperature: value.temperature, humidity: value.humidity,
    light: value.light, smoke: value.smoke, occupied: value.occupied
  };
}

export function advanceEnvironment(environment: Environment, devices: Device[]): void {
  environment.minute = (environment.minute + 1) % 1440;
  if (devices.some((device: Device) => device.id === 'ac' && device.on && !device.offline) && environment.temperature > 22) {
    environment.temperature = Math.max(22, Math.round((environment.temperature - 0.4) * 10) / 10);
  }
  if (devices.some((device: Device) => device.id === 'humidifier' && device.on && !device.offline) && environment.humidity < 65) {
    environment.humidity = Math.min(65, Math.round((environment.humidity + 0.8) * 10) / 10);
  }
  if (devices.some((device: Device) => device.id === 'fan' && device.on && !device.offline)) {
    environment.smoke = Math.max(0, environment.smoke - 8);
  }
}
