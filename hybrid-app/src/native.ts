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
  readSecureValue(options:{key:string}): Promise<{value:string}>;
  writeSecureValue(options:{key:string;value:string}): Promise<{success:boolean}>;
  chatRequest(options:{url:string;headers:Record<string,string>;body:string}): Promise<{status:number;contentType:string;body:string}>;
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

export async function readSecureValue(key:string): Promise<string> {
  try { return (await XiaowoNative.readSecureValue({key})).value || ''; }
  catch { return ''; }
}
export async function writeSecureValue(key:string,value:string): Promise<boolean> {
  try { return (await XiaowoNative.writeSecureValue({key,value})).success === true; }
  catch { return false; }
}

export async function nativeChatRequest(url:string,headers:Record<string,string>,body:string) {
  try { return await XiaowoNative.chatRequest({url,headers,body}); }
  catch { return null; }
}
