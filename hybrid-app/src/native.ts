import { Capacitor, registerPlugin } from '@capacitor/core';

export interface XiaowoRuntimeInfo {
  available: boolean;
  platform?: string;
  packageId?: string;
  appVersion?: string;
  sdkInt?: number;
  bridgeError?: string;
}

interface XiaowoNativePlugin {
  getRuntimeInfo(): Promise<XiaowoRuntimeInfo>;
  readLegacyChatData(): Promise<{available:boolean;preferences:Record<string,string>}>;
  readSecureValue(options:{key:string}): Promise<{value:string}>;
  readLegacySecureValue(options:{key:string}): Promise<{value:string}>;
  writeSecureValue(options:{key:string;value:string}): Promise<{success:boolean}>;
  apiRequest(options:{url:string;headers:Record<string,string>;method?:string}): Promise<{status:number;contentType:string;body:string}>;
  chatRequest(options:{url:string;headers:Record<string,string>;body:string;requestId:string}): Promise<{status:number;contentType:string;body?:string}>;
  cancelChatRequest(options:{requestId:string}): Promise<{success:boolean}>;
  saveGeneratedFile(options:{name:string;mime:string;base64:string}): Promise<{uri:string}>;
  addListener(eventName:'chatDelta',listener:(event:{requestId:string;text:string;reasoning:string;usage?:Record<string,unknown>})=>void):Promise<{remove:()=>Promise<void>}>;
}

export const XiaowoNative = registerPlugin<XiaowoNativePlugin>('XiaowoNative');

export async function getRuntimeInfo(): Promise<XiaowoRuntimeInfo> {
  const platform=Capacitor.getPlatform();
  const native=Capacitor.isNativePlatform();
  if(!native)return {available:false,platform:platform||'web'};
  try {
    const info=await XiaowoNative.getRuntimeInfo();
    return {...info,available:true,platform:info.platform||platform};
  } catch(error) {
    return {
      available:true,
      platform,
      bridgeError:error instanceof Error?error.message:String(error)
    };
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

export async function nativeChatRequest(
  url:string,
  headers:Record<string,string>,
  body:string,
  signal:AbortSignal,
  onDelta:(delta:{text:string;reasoning:string;usage?:Record<string,unknown>})=>void
) {
  const requestId='xw-'+Date.now().toString(36)+'-'+Math.random().toString(36).slice(2);
  let listener:{remove:()=>Promise<void>}|null=null;
  try {
    listener=await XiaowoNative.addListener('chatDelta',event=>{
      if(event.requestId===requestId)onDelta({text:event.text||'',reasoning:event.reasoning||'',usage:event.usage&&typeof event.usage==='object'?event.usage as Record<string,unknown>:undefined});
    });
    const abort=()=>{void XiaowoNative.cancelChatRequest({requestId}).catch(()=>{});};
    signal.addEventListener('abort',abort,{once:true});
    try {
      const result=await XiaowoNative.chatRequest({url,headers,body,requestId});
      if(signal.aborted)throw new DOMException('Aborted','AbortError');
      return result;
    } finally {
      signal.removeEventListener('abort',abort);
    }
  } catch (error) {
    if(signal.aborted)throw error;
    const detail=error instanceof Error?error.message:String(error);
    throw new Error('Android 原生网络请求失败：'+detail);
  } finally {
    if(listener)await listener.remove().catch(()=>{});
  }
}

export async function readLegacySecureValue(key:string): Promise<string> {
  try { return (await XiaowoNative.readLegacySecureValue({key})).value || ''; }
  catch { return ''; }
}

export async function nativeApiRequest(url:string,headers:Record<string,string>,method='GET') {
  try { return await XiaowoNative.apiRequest({url,headers,method}); }
  catch (error) { throw new Error('Android 原生 API 请求失败：'+(error instanceof Error?error.message:String(error))); }
}

export async function nativeSaveGeneratedFile(name:string,mime:string,dataUrl:string):Promise<string>{
  const runtime=await getRuntimeInfo();
  if(!runtime.available||runtime.platform!=='android')throw new Error('当前不是 Android APK 环境');
  const base64=dataUrl.includes(',')?dataUrl.slice(dataUrl.indexOf(',')+1):dataUrl;
  const result=await XiaowoNative.saveGeneratedFile({name,mime,base64});
  return result.uri;
}
