export type ChatSticker = {id:string;name:string;category:string;dataUrl:string;createdAt:string};
export type StoredChatMessage = {
  id: string;
  role: 'assistant' | 'user';
  text: string;
  time: string;
  reasoning?: string;
  isSystem?: boolean;
  inputTokens?: number;
  outputTokens?: number;
  cacheHitTokens?: number;
  cacheMissTokens?: number;
  cacheCreationTokens?: number;
  imagePath?: string;
  stickerUrl?: string;
  audioPath?: string;
  audioDurationMs?: number;
  attachmentPath?: string;
  attachmentName?: string;
  attachmentSize?: number;
  attachmentText?: string;
  generatedAttachments?: {name:string;size:number;mime:string;dataUrl:string}[];
  alternateReplies?: string[];
  selectedAlternative?: number;
  replyToText?: string;
  replyToMine?: boolean;
  replyLayoutOverride?: number;
  toolCalls?: {name:string;summary?:string;status?:string}[];
};

const DB_NAME = 'xiaowo-chat-archive';
const DB_VERSION = 1;
const STORE_NAME = 'messages';
const RECORD_KEY = 'all';
const FLUTTER_BACKUP_KEY = 'flutter-all-conversations';
const WINDOW_INDEX_KEY='xiaowo.chat.windows.v1';
export type ChatWindowInfo={id:string;title:string;createdAt:string;updatedAt:string;contactId?:string;messageCount?:number;lastMessage?:string;pinned?:boolean};
const DELETED_WINDOW_KEY='xiaowo.chat.deletedWindows.v1';
export function isChatWindowDeleted(id:string):boolean{return loadDeletedWindowIds().includes(id)}
function loadDeletedWindowIds():string[]{try{const value=JSON.parse(localStorage.getItem(DELETED_WINDOW_KEY)||'[]');return Array.isArray(value)?value.filter((x):x is string=>typeof x==='string'):[]}catch{return []}}
export function renameChatWindow(id:string,title:string):void{const clean=title.trim().slice(0,60);if(!clean)return;const item=loadChatWindowIndex().find(x=>x.id===id);if(item)upsertChatWindow({...item,title:clean});}
export function setChatWindowPinned(id:string,pinned:boolean):void{const item=loadChatWindowIndex().find(x=>x.id===id);if(item)upsertChatWindow({...item,pinned});}
export async function deleteChatWindow(id:string):Promise<void>{const deleted=loadDeletedWindowIds();if(!deleted.includes(id))localStorage.setItem(DELETED_WINDOW_KEY,JSON.stringify([...deleted,id]));localStorage.setItem(WINDOW_INDEX_KEY,JSON.stringify(loadChatWindowIndex().filter(x=>x.id!==id)));try{const db=await openDb();await new Promise<void>((resolve,reject)=>{const tx=db.transaction(STORE_NAME,'readwrite');tx.objectStore(STORE_NAME).delete(`conversation:${id}`);tx.oncomplete=()=>resolve();tx.onerror=()=>reject(tx.error);tx.onabort=()=>reject(tx.error)});db.close()}catch{}localStorage.removeItem(`${LEGACY_LOCAL_KEY}.${id}`);}
export function loadChatWindowIndex():ChatWindowInfo[]{
  try{const parsed=JSON.parse(localStorage.getItem(WINDOW_INDEX_KEY)||'[]');return Array.isArray(parsed)?parsed.filter(item=>item&&typeof item.id==='string'&&!loadDeletedWindowIds().includes(item.id)):[]}catch{return []}
}
export function upsertChatWindow(record:Partial<ChatWindowInfo>&{id:string}):void{
  const records=loadChatWindowIndex();
  const index=records.findIndex(item=>item.id===record.id);
  const now=new Date().toISOString();
  const previous=index>=0?records[index]:undefined;
  const next:ChatWindowInfo={...previous,...record,id:record.id,title:record.title||previous?.title||'新聊天',createdAt:record.createdAt||previous?.createdAt||now,updatedAt:record.updatedAt||now};
  if(index>=0)records[index]=next;else records.unshift(next);
  records.sort((a,b)=>Number(Boolean(b.pinned))-Number(Boolean(a.pinned))||String(b.updatedAt).localeCompare(String(a.updatedAt)));
  localStorage.setItem(WINDOW_INDEX_KEY,JSON.stringify(records));
}

const LEGACY_LOCAL_KEY = 'xiaowo.hybrid.chat.messages.v2';

function openDb(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    if (!('indexedDB' in window)) { reject(new Error('IndexedDB unavailable')); return; }
    const request = indexedDB.open(DB_NAME, DB_VERSION);
    request.onupgradeneeded = () => {
      const db = request.result;
      if (!db.objectStoreNames.contains(STORE_NAME)) db.createObjectStore(STORE_NAME);
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error || new Error('Unable to open chat archive'));
  });
}

const STICKER_LIBRARY_KEY='xiaowo.chat.sticker-library.v1';
export async function loadChatStickers():Promise<ChatSticker[]>{
  try{
    const db=await openDb();
    const values=await new Promise<ChatSticker[]|undefined>((resolve,reject)=>{
      const request=db.transaction(STORE_NAME,'readonly').objectStore(STORE_NAME).get(STICKER_LIBRARY_KEY);
      request.onsuccess=()=>resolve(request.result as ChatSticker[]|undefined);
      request.onerror=()=>reject(request.error);
    });
    db.close();
    if(Array.isArray(values))return values;
  }catch{}
  try{const parsed=JSON.parse(localStorage.getItem(STICKER_LIBRARY_KEY)||'[]');return Array.isArray(parsed)?parsed:[]}catch{return []}
}
export async function saveChatStickers(stickers:ChatSticker[]):Promise<void>{
  try{
    const db=await openDb();
    await new Promise<void>((resolve,reject)=>{
      const tx=db.transaction(STORE_NAME,'readwrite');
      tx.objectStore(STORE_NAME).put(stickers,STICKER_LIBRARY_KEY);
      tx.oncomplete=()=>resolve();tx.onerror=()=>reject(tx.error);tx.onabort=()=>reject(tx.error||new Error('贴纸库保存失败'));
    });
    db.close();
  }catch{localStorage.setItem(STICKER_LIBRARY_KEY,JSON.stringify(stickers))}
}


export async function readChatArchive(conversationId='hybrid-main'): Promise<StoredChatMessage[]> {
  try {
    const db = await openDb();
    const store=db.transaction(STORE_NAME,'readonly').objectStore(STORE_NAME);
    const specific = await new Promise<StoredChatMessage[] | undefined>((resolve,reject)=>{
      const request=store.get(`conversation:${conversationId}`);
      request.onsuccess=()=>resolve(request.result as StoredChatMessage[]|undefined);
      request.onerror=()=>reject(request.error);
    });
    if(Array.isArray(specific)){db.close();return specific;}
    if(conversationId!=='hybrid-main'){
      const backup=await new Promise<FlutterConversationBackup|null>((resolve,reject)=>{
        const request=db.transaction(STORE_NAME,'readonly').objectStore(STORE_NAME).get(FLUTTER_BACKUP_KEY);
        request.onsuccess=()=>resolve(request.result||null);request.onerror=()=>reject(request.error);
      });
      db.close();
      const archived=backup?.messagesByConversation?.[conversationId];
      if(Array.isArray(archived))return archived;
      try{const raw=localStorage.getItem(`${LEGACY_LOCAL_KEY}.${conversationId}`);const parsed=raw?JSON.parse(raw):[];return Array.isArray(parsed)?parsed:[]}catch{return []}
    }
    const value=await new Promise<StoredChatMessage[]|undefined>((resolve,reject)=>{
      const request=db.transaction(STORE_NAME,'readonly').objectStore(STORE_NAME).get(RECORD_KEY);
      request.onsuccess=()=>resolve(request.result as StoredChatMessage[]|undefined);
      request.onerror=()=>reject(request.error);
    });
    db.close();
    if(Array.isArray(value))return value;
  }catch{/* use the compatibility fallback below */}
  try {
    const key=conversationId==='hybrid-main'?LEGACY_LOCAL_KEY:`${LEGACY_LOCAL_KEY}.${conversationId}`;
    const raw=localStorage.getItem(key);
    if(!raw)return [];
    const parsed=JSON.parse(raw);
    return Array.isArray(parsed)?parsed:[];
  }catch{return []}
}

export async function writeChatArchive(messages: StoredChatMessage[],conversationId='hybrid-main'): Promise<void> {
  const existingWindow=loadChatWindowIndex().find(item=>item.id===conversationId);
  const firstUser=messages.find(item=>item.role==='user'&&item.text.trim());
  const title=(!existingWindow||existingWindow.title==='新聊天')&&firstUser?firstUser.text.replace(/\\s+/g,' ').slice(0,22):existingWindow?.title||(conversationId==='hybrid-main'?'当前聊天':'聊天记录');
  const lastMessage=messages[messages.length-1];
  upsertChatWindow({id:conversationId,title,createdAt:existingWindow?.createdAt||messages[0]?.time||new Date().toISOString(),updatedAt:lastMessage?.time||new Date().toISOString(),messageCount:messages.length,lastMessage:lastMessage?.text||''});
  try {
    const db=await openDb();
    await new Promise<void>((resolve,reject)=>{
      const tx=db.transaction(STORE_NAME,'readwrite');
      const store=tx.objectStore(STORE_NAME);
      store.put(messages,RECORD_KEY);
      store.put(messages,`conversation:${conversationId}`);
      tx.oncomplete=()=>resolve();
      tx.onerror=()=>reject(tx.error);
      tx.onabort=()=>reject(tx.error||new Error('Chat archive write aborted'));
    });
    db.close();
    localStorage.setItem('xiaowo.hybrid.chat.archive.v1','indexeddb');
  }catch{
    const key=conversationId==='hybrid-main'?LEGACY_LOCAL_KEY:`${LEGACY_LOCAL_KEY}.${conversationId}`;
    localStorage.setItem(key,JSON.stringify(messages));
    if(conversationId==='hybrid-main')localStorage.setItem(LEGACY_LOCAL_KEY,JSON.stringify(messages));
  }
}

function decodeFlutterMessageList(raw:string|undefined,conversationId:string):StoredChatMessage[]{
  if(!raw)return [];
  try{
    const decoded:unknown=JSON.parse(raw);
    if(!Array.isArray(decoded))return [];
    return decoded.map((entry,index)=>{
      const item=(entry&&typeof entry==='object'?entry:{}) as Record<string,unknown>;
      const time=typeof item.createdAt==='string'?item.createdAt:new Date().toISOString();
      const text=typeof item.text==='string'?item.text:'';
      return {
        id:`flutter-${conversationId}-${index}-${time}`,
        role:item.mine===true?'user':'assistant',
        text,time,
        ...(typeof item.reasoning==='string'?{reasoning:item.reasoning}:{}),
        ...(item.isSystem===true?{isSystem:true}:{}),
        ...(typeof item.inputTokens==='number'?{inputTokens:item.inputTokens}:{}),
        ...(typeof item.outputTokens==='number'?{outputTokens:item.outputTokens}:{}),
        ...(typeof item.cacheHitTokens==='number'?{cacheHitTokens:item.cacheHitTokens}:{}),
        ...(typeof item.cacheMissTokens==='number'?{cacheMissTokens:item.cacheMissTokens}:{}),
        ...(typeof item.cacheCreationTokens==='number'?{cacheCreationTokens:item.cacheCreationTokens}:{}),
        ...(typeof item.imagePath==='string'?{imagePath:item.imagePath}:{}),
        ...(typeof item.stickerUrl==='string'?{stickerUrl:item.stickerUrl}:{}),
        ...(typeof item.audioPath==='string'?{audioPath:item.audioPath}:{}),
        ...(typeof item.audioDurationMs==='number'?{audioDurationMs:item.audioDurationMs}:{}),
        ...(typeof item.attachmentPath==='string'?{attachmentPath:item.attachmentPath}:{}),
        ...(typeof item.attachmentName==='string'?{attachmentName:item.attachmentName}:{}),
        ...(typeof item.attachmentSize==='number'?{attachmentSize:item.attachmentSize}:{}),
        ...(Array.isArray(item.alternateReplies)?{alternateReplies:item.alternateReplies.filter((v):v is string=>typeof v==='string')} : {}),
        ...(typeof item.selectedAlternative==='number'?{selectedAlternative:item.selectedAlternative}:{}),
        ...(typeof item.replyToText==='string'?{replyToText:item.replyToText}:{}),
        ...(typeof item.replyToMine==='boolean'?{replyToMine:item.replyToMine}:{}),
        ...(typeof item.replyLayoutOverride==='number'?{replyLayoutOverride:item.replyLayoutOverride}:{}),
      } satisfies StoredChatMessage;
    });
  }catch{return []}
}

export async function writeFlutterConversationBackup(preferences:Record<string,string>):Promise<void>{
  try{
    const conversations=JSON.parse(preferences['chat.conversations.v1']||'[]');
    const activeId=preferences['chat.activeConversation.v1']||'';
    const index=Array.isArray(conversations)?conversations:[];
    const messagesByConversation:Record<string,StoredChatMessage[]>={};
    for(const conversation of index){
      if(!conversation||typeof conversation.id!=='string')continue;
      messagesByConversation[conversation.id]=decodeFlutterMessageList(preferences[`chat.messages.v2.${conversation.id}`],conversation.id);
    }
    if(!index.length){
      const fallbackId=activeId||'conversation_legacy';
      const fallbackRaw=activeId?preferences[`chat.messages.v2.${activeId}`]:preferences['chat.messages.v1'];
      messagesByConversation[fallbackId]=decodeFlutterMessageList(fallbackRaw,'legacy');
      index.push({id:fallbackId,title:'旧聊天记录',createdAt:'',updatedAt:'',contactId:''});
    }
    const db=await openDb();
    await new Promise<void>((resolve,reject)=>{
      const tx=db.transaction(STORE_NAME,'readwrite');
      tx.objectStore(STORE_NAME).put({activeId:activeId||'conversation_legacy',conversations:index,messagesByConversation},FLUTTER_BACKUP_KEY);
      tx.oncomplete=()=>resolve();tx.onerror=()=>reject(tx.error);tx.onabort=()=>reject(tx.error);
    });
    db.close();
    for(const conversation of index){
      const items=messagesByConversation[String(conversation.id)]||[];
      const last=items[items.length-1];
      upsertChatWindow({id:String(conversation.id),title:String(conversation.title||'旧聊天'),createdAt:String(conversation.createdAt||''),updatedAt:String(conversation.updatedAt||''),contactId:String(conversation.contactId||''),messageCount:items.length,lastMessage:last?.text||''});
    }
  }catch{/* preserve current active archive even if backup migration cannot run */}
}

export type OriginalArchiveMatch={conversationId:string;conversationTitle:string;role:'assistant'|'user';time:string;text:string;score:number};
export async function searchFlutterConversationArchive(query:string,excludedKeys:Set<string>,limit=3):Promise<OriginalArchiveMatch[]>{
  const terms=query.toLowerCase().split(/[\s，。！？、；：,.!?;:（）()\[\]{}]+/).filter(term=>term.length>1);
  if(!terms.length)return [];
  try{
    const db=await openDb();
    const backup=await new Promise<any>((resolve,reject)=>{
      const request=db.transaction(STORE_NAME,'readonly').objectStore(STORE_NAME).get(FLUTTER_BACKUP_KEY);
      request.onsuccess=()=>resolve(request.result);request.onerror=()=>reject(request.error);
    });
    db.close();
    if(!backup?.messagesByConversation)return [];
    const titleById=new Map<string,string>();
    for(const item of backup.conversations||[])titleById.set(String(item.id),String(item.title||'旧聊天'));
    const matches:OriginalArchiveMatch[]=[];
    for(const [conversationId,items] of Object.entries(backup.messagesByConversation as Record<string,StoredChatMessage[]>)){
      for(const item of items||[]){
        if(!item.text?.trim())continue;
        const key=item.time+':'+item.role+':'+item.text;
        if(excludedKeys.has(key))continue;
        const normalized=item.text.toLowerCase();
        const score=terms.reduce((sum,term)=>sum+(normalized.includes(term)?(term.length>3?2:1):0),0)+(normalized.includes(query.toLowerCase())?4:0);
        if(score>0)matches.push({conversationId,conversationTitle:titleById.get(conversationId)||'旧聊天',role:item.role,time:item.time,text:item.text,score});
      }
    }
    return matches.sort((a,b)=>b.score-a.score||b.time.localeCompare(a.time)).slice(0,limit);
  }catch{return []}
}

export type FlutterConversationBackup={activeId:string;conversations:{id:string;title:string;createdAt?:string;updatedAt?:string;summary?:string;contactId?:string}[];messagesByConversation:Record<string,StoredChatMessage[]>};
export async function loadFlutterConversationBackup():Promise<FlutterConversationBackup|null>{
  try{
    const db=await openDb();
    const backup=await new Promise<FlutterConversationBackup|null>((resolve,reject)=>{
      const request=db.transaction(STORE_NAME,'readonly').objectStore(STORE_NAME).get(FLUTTER_BACKUP_KEY);
      request.onsuccess=()=>resolve(request.result||null);request.onerror=()=>reject(request.error);
    });
    db.close();return backup;
  }catch{return null}
}

export function migrateFlutterChatMessages(preferences: Record<string,string>): StoredChatMessage[] {
  const activeId = preferences['chat.activeConversation.v1'] || '';
  const activeRaw = activeId ? preferences[`chat.messages.v2.${activeId}`] : undefined;
  const legacyRaw = preferences['chat.messages.v1'];
  const raw = activeRaw || legacyRaw;
  if (!raw) return [];
  try {
    const decoded: unknown = JSON.parse(raw);
    if (!Array.isArray(decoded)) return [];
    return decoded.map((entry, index) => {
      const item = (entry && typeof entry === 'object' ? entry : {}) as Record<string, unknown>;
      const time = typeof item.createdAt === 'string' ? item.createdAt : new Date().toISOString();
      const text = typeof item.text === 'string' ? item.text : '';
      const role = item.mine === true ? 'user' : 'assistant';
      return {
        id: `flutter-${activeId || 'legacy'}-${index}-${time}`,
        role,
        text,
        time,
        ...(typeof item.reasoning === 'string' ? {reasoning:item.reasoning} : {}),
        ...(item.isSystem === true ? {isSystem:true} : {}),
        ...(typeof item.inputTokens === 'number' ? {inputTokens:item.inputTokens} : {}),
        ...(typeof item.outputTokens === 'number' ? {outputTokens:item.outputTokens} : {}),
        ...(typeof item.cacheHitTokens === 'number' ? {cacheHitTokens:item.cacheHitTokens} : {}),
        ...(typeof item.cacheMissTokens === 'number' ? {cacheMissTokens:item.cacheMissTokens} : {}),
        ...(typeof item.cacheCreationTokens === 'number' ? {cacheCreationTokens:item.cacheCreationTokens} : {}),
        ...(typeof item.imagePath === 'string' ? {imagePath:item.imagePath} : {}),
        ...(typeof item.stickerUrl === 'string' ? {stickerUrl:item.stickerUrl} : {}),
        ...(typeof item.audioPath === 'string' ? {audioPath:item.audioPath} : {}),
        ...(typeof item.audioDurationMs === 'number' ? {audioDurationMs:item.audioDurationMs} : {}),
        ...(typeof item.attachmentPath === 'string' ? {attachmentPath:item.attachmentPath} : {}),
        ...(typeof item.attachmentName === 'string' ? {attachmentName:item.attachmentName} : {}),
        ...(typeof item.attachmentSize === 'number' ? {attachmentSize:item.attachmentSize} : {}),
        ...(Array.isArray(item.alternateReplies) ? {alternateReplies:item.alternateReplies.filter((v):v is string=>typeof v==='string')} : {}),
        ...(typeof item.selectedAlternative === 'number' ? {selectedAlternative:item.selectedAlternative} : {}),
        ...(typeof item.replyToText === 'string' ? {replyToText:item.replyToText} : {}),
        ...(typeof item.replyToMine === 'boolean' ? {replyToMine:item.replyToMine} : {}),
        ...(typeof item.replyLayoutOverride === 'number' ? {replyLayoutOverride:item.replyLayoutOverride} : {}),
      } satisfies StoredChatMessage;
    });
  } catch { return []; }
}
