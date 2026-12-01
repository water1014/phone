export type ChatMemoryRecord = {
  id:string;
  content:string;
  category:string;
  sourceConversationId:string;
  sourceCreatedAt:string;
  sourceText:string;
  createdAt:string;
  locked:boolean;
  origin:'auto'|'manual';
  pending:boolean;
};
const KEY='xiaowo.chat.longTermMemories.v1';
const SETTINGS_KEY='xiaowo.chat.longTermMemories.settings.v1';
export function migrateFlutterMemories(preferences:Record<string,string>){
  const raw=preferences['chat.longTermMemories.v1'];
  if(raw&&!localStorage.getItem(KEY)){
    try{const parsed=JSON.parse(raw);if(Array.isArray(parsed))localStorage.setItem(KEY,JSON.stringify(parsed))}catch{}
  }
  if(!localStorage.getItem(SETTINGS_KEY)){
    localStorage.setItem(SETTINGS_KEY,JSON.stringify({
      autoSuggest:preferences['chat.longTermMemories.settings.v1.autoSuggest']!=='false',
      explicitRequestsAutoApprove:preferences['chat.longTermMemories.settings.v1.explicitRequestsAutoApprove']!=='false'
    }));
  }
}
export function loadChatMemories():ChatMemoryRecord[]{
  try{const raw=localStorage.getItem(KEY);const parsed=raw?JSON.parse(raw):[];return Array.isArray(parsed)?parsed.filter((item:any)=>item&&typeof item.content==='string'):[]}catch{return []}
}
function save(records:ChatMemoryRecord[]){localStorage.setItem(KEY,JSON.stringify(records))}
export function captureChatMemory(text:string,conversationId='hybrid-main',createdAt=new Date().toISOString()){
  const value=text.trim();
  if(value.length<5||value.length>1200)return;
  const explicit=/^(?:请)?(?:帮我)?(?:记住|记一下|记下来|记得)：?\s*/.test(value);
  const settings=(()=>{try{return JSON.parse(localStorage.getItem(SETTINGS_KEY)||'{}')}catch{return {}}})();
  const durable=/(我喜欢|我不喜欢|我讨厌|我希望|我习惯|我偏好|以后不要|以后别|以后记得|请不要忘记|我的生日|我的名字|我的职业|我的专业|我的目标|我正在|我目前|我在准备|我打算|我计划|我养了|我家有|我们的约定|我们约定|我们决定|我们第一次|每年|每周|每天|通常|对我来说很重要)/.test(value);
  if(!explicit&&!durable)return;
  if(settings.autoSuggest===false&&!explicit)return;
  const content=explicit?(value.replace(/^(?:请)?(?:帮我)?(?:记住|记一下|记下来|记得)：?\s*/,'').trim()||value):value;
  const records=loadChatMemories();
  if(records.some(item=>item.sourceConversationId===conversationId&&item.sourceCreatedAt===createdAt))return;
  if(records.some(item=>item.sourceConversationId===conversationId&&item.content===content))return;
  const category=/(喜欢|不喜欢|讨厌|偏好|习惯|希望)/.test(content)?'偏好习惯':/(生日|名字|职业|住在|家人|朋友)/.test(content)?'个人信息':/(约定|第一次|纪念|重要|那天|回忆)/.test(content)?'共同回忆':/(以后|记住|不要|别)/.test(content)?'重要约定':'重要记忆';
  records.unshift({
    id:'memory-'+Date.now()+'-'+Math.random().toString(36).slice(2,7),
    content,category,sourceConversationId:conversationId,sourceCreatedAt:createdAt,
    sourceText:value,createdAt:new Date().toISOString(),locked:false,origin:'auto',
    pending:!explicit||settings.explicitRequestsAutoApprove===false
  });
  save(records);
}
export function searchChatMemories(query:string,limit=4):ChatMemoryRecord[]{
  const records=loadChatMemories().filter(item=>!item.pending);
  const terms=query.toLowerCase().split(/[\s，。！？、；：,.!?;:（）()\[\]{}]+/).filter(x=>x.length>1);
  if(!terms.length)return [];
  return records.map(item=>{
    const content=item.content.toLowerCase(),source=item.sourceText.toLowerCase();
    const matches=terms.filter(term=>content.includes(term)||source.includes(term)).length;
    const score=terms.reduce((sum,term)=>sum+(content.includes(term)?3:source.includes(term)?1:0),0)+(item.locked&&matches?5:0);
    return {item,score};
  }).filter(x=>x.score>0).sort((a,b)=>b.score-a.score).slice(0,limit).map(x=>x.item);
}

export function saveChatMemories(records:ChatMemoryRecord[]):void{save(records)}
export function approveChatMemory(id:string):void{save(loadChatMemories().map(item=>item.id===id?{...item,pending:false}:item))}
export function updateChatMemory(id:string,patch:Partial<Pick<ChatMemoryRecord,'content'|'category'|'locked'|'pending'>>):void{
  save(loadChatMemories().map(item=>item.id===id?{...item,...patch,content:patch.content?.trim()??item.content}:item).filter(item=>item.content.length>0));
}
export function deleteChatMemory(id:string):void{save(loadChatMemories().filter(item=>item.id!==id||item.locked))}
export function createChatMemory(content:string,category='重要记忆'):void{
  const value=content.trim();if(!value)return;
  const now=new Date().toISOString();
  const records=loadChatMemories();
  records.unshift({id:'manual-'+Date.now()+'-'+Math.random().toString(36).slice(2,7),content:value,category,sourceConversationId:'manual',sourceCreatedAt:now,sourceText:value,createdAt:now,locked:false,origin:'manual',pending:false});
  save(records);
}

export type MemorySimilarity={record:ChatMemoryRecord;score:number;kind:'duplicate'|'possible-conflict'};
function memoryTerms(value:string):Set<string>{return new Set((value.toLowerCase().match(/[\p{L}\p{N}]{2,}/gu)||[]).filter(x=>!['我的','我们','以后','现在','之前','一个','这个','那个','因为','所以'].includes(x)))}
export function findSimilarChatMemories(value:string,excludeId?:string):MemorySimilarity[]{const input=value.trim();if(input.length<4)return [];const terms=memoryTerms(input);if(!terms.size)return [];const negation=/(不喜欢|不爱|讨厌|不要|不能|不再|不想|不是|不希望|别)/;return loadChatMemories().filter(item=>!item.pending&&item.id!==excludeId).map(record=>{const other=memoryTerms(record.content);let common=0;for(const term of terms)if(other.has(term))common++;const score=common/Math.max(1,new Set([...terms,...other]).size);const sameTopic=score>=0.28;const conflict=sameTopic&&negation.test(input)!==negation.test(record.content)&&score>=0.42;return {record,score,kind:conflict?'possible-conflict' as const:'duplicate' as const}}).filter(item=>item.score>=0.28).sort((a,b)=>b.score-a.score).slice(0,4)}

export type ChatMemorySettings={autoSuggest:boolean;explicitRequestsAutoApprove:boolean};
const DEFAULT_SETTINGS:ChatMemorySettings={autoSuggest:true,explicitRequestsAutoApprove:true};
export function loadChatMemorySettings():ChatMemorySettings{
  try{const value=JSON.parse(localStorage.getItem(SETTINGS_KEY)||'{}');return {autoSuggest:value.autoSuggest!==false,explicitRequestsAutoApprove:value.explicitRequestsAutoApprove!==false}}catch{return DEFAULT_SETTINGS}
}
export function saveChatMemorySettings(settings:ChatMemorySettings):void{localStorage.setItem(SETTINGS_KEY,JSON.stringify(settings))}
