import { registerPlugin } from '@capacitor/core';

export interface XiaowoRuntimeInfo {
  available: boolean;
  platform?: string;
  packageId?: string;
  appVersion?: string;
  sdkInt?: number;
}

interface XiaowoNativePlugin {
  getRuntimeInfo(): Promise<XiaowoRuntimeInfo>;
  readLegacyChatData(): Promise<{available:boolean;preferences:Record<string,string>}>;
}

export const XiaowoNative = registerPlugin<XiaowoNativePlugin>('XiaowoNative');

export async function getRuntimeInfo(): Promise<XiaowoRuntimeInfo> {
  try {
    return await XiaowoNative.getRuntimeInfo();
  } catch {
    return { available: false, platform: 'web-preview' };
  }
}

export async function readLegacyChatData() {
  try {
    return await XiaowoNative.readLegacyChatData();
  } catch {
    return { available: false, preferences: {} as Record<string,string> };
  }
}
