import { readLegacyChatData, readSecureValue, readLegacySecureValue, writeSecureValue, getRuntimeInfo, nativeChatRequest } from '../native';

export type ChatApiProvider = 'deepseek' | 'opencode' | 'openai';
export type ChatApiConfig = {
  provider:ChatApiProvider;baseUrl:string;model:string;apiKey:string;customHeaders:string;
  temperature?:number;maxHistory?:number;stream?:boolean;
};
const CONFIG_KEY='xiaowo.chat.api.config.v1';
const DEFAULTS:Record<ChatApiProvider,{baseUrl:string;model:string}>={
  deepseek:{baseUrl:'https://api.deepseek.com',model:'deepseek-reasoner'},
  opencode:{baseUrl:'https://opencode.ai/inference/go/openai',model:'deepseek-v4.1-flash'},
  openai:{baseUrl:'',model:''}
};
export async function loadChatApiConfig():Promise<ChatApiConfig>{
  let saved:Partial<ChatApiConfig>={};try{saved=JSON.parse(localStorage.getItem(CONFIG_KEY)||'{}') as Partial<ChatApiConfig>}catch{}
  const legacy=await readLegacyChatData();const old=legacy.preferences||{};
  const rawProvider=saved.provider||old['chat.api.provider']||'deepseek';
  const provider:ChatApiProvider=rawProvider in DEFAULTS?rawProvider as ChatApiProvider:'deepseek';const fallback=DEFAULTS[provider];
  let [secureKey,secureHeaders]=await Promise.all([readSecureValue('chat.api.key'),readSecureValue('chat.api.headers')]);
  if(!secureKey){const legacyKey=await readLegacySecureValue('chat.api.key');if(legacyKey){secureKey=legacyKey;await writeSecureValue('chat.api.key',legacyKey)}}
  if(!secureHeaders){const legacyHeaders=await readLegacySecureValue('chat.api.headers');if(legacyHeaders){secureHeaders=legacyHeaders;await writeSecureValue('chat.api.headers',legacyHeaders)}}
  return {provider,baseUrl:(provider==='opencode'&&(saved.baseUrl==='https://opencode.ai/inference/go'||old['chat.api.url']==='https://opencode.ai/inference/go'))?fallback.baseUrl:(saved.baseUrl||old['chat.api.url']||fallback.baseUrl),model:saved.model||old['chat.api.model']||fallback.model,apiKey:secureKey||sessionStorage.getItem('xiaowo.chat.api.preview-secret')||'',customHeaders:secureHeaders||sessionStorage.getItem('xiaowo.chat.api.preview-headers')||old['chat.api.headers']||'',temperature:typeof saved.temperature==='number'?saved.temperature:1,maxHistory:typeof saved.maxHistory==='number'?saved.maxHistory:40,stream:saved.stream!==false};
}
function endpoints(value:string):string[]{const raw=value.trim().replace(/\/+$/,'');if(!raw)return [];if(raw.endsWith('/chat/completions'))return [raw];if(raw.endsWith('/v1'))return [raw+'/chat/completions',raw.replace(/\/v1$/,'')+'/chat/completions'];return [raw+'/v1/chat/completions',raw+'/chat/completions']}
export type ChatUsage={inputTokens?:number;outputTokens?:number;cacheHitTokens?:number;cacheMissTokens?:number;cacheCreationTokens?:number;cacheInfoAvailable?:boolean};
export type ChatDelta={text:string;reasoning:string;usage?:ChatUsage};
function numericUsage(value:any):number|undefined{
 if(value===null||value===undefined||value===''||typeof value==='boolean')return undefined;
 const number=typeof value==='number'?value:typeof value==='string'?Number(value):NaN;
 return Number.isFinite(number)&&number>=0?number:undefined;
}
function firstUsageNumber(...values:any[]):number|undefined{
 for(const value of values){const parsed=numericUsage(value);if(parsed!==undefined)return parsed}
 return undefined;
}
function readUsage(payload:any):ChatUsage|undefined{
 const usage=payload?.usage||payload?.usage_metadata||payload?.token_usage||payload?.response?.usage;
 if(!usage||typeof usage!=='object')return undefined;
 const inputTokens=firstUsageNumber(usage.prompt_tokens,usage.input_tokens,usage.inputTokens,usage.promptTokens);
 const outputTokens=firstUsageNumber(usage.completion_tokens,usage.output_tokens,usage.outputTokens,usage.completionTokens);
 const details=usage.prompt_tokens_details||usage.input_tokens_details||usage.prompt_token_details||usage.input_token_details||{};
 const cache=usage.prompt_cache||usage.cache||usage.cache_usage||{};
 let cacheHitTokens=firstUsageNumber(
  usage.prompt_cache_hit_tokens,usage.cache_hit_input_tokens,usage.cache_read_input_tokens,usage.cache_read_tokens,
  usage.cached_tokens,usage.cache_hit_tokens,usage.promptCacheHitTokens,usage.cacheReadInputTokens,
  details.cached_tokens,details.cache_read_tokens,details.cache_read_input_tokens,details.cache_hit_tokens,
  cache.hit_tokens,cache.read_tokens,cache.cached_tokens
 );
 let cacheMissTokens=firstUsageNumber(
  usage.prompt_cache_miss_tokens,usage.cache_miss_input_tokens,usage.cache_miss_tokens,usage.promptCacheMissTokens,
  details.cache_miss_tokens,details.cache_miss_input_tokens,cache.miss_tokens,cache.write_miss_tokens
 );
 if(inputTokens!==undefined&&inputTokens>0&&cacheHitTokens===0&&cacheMissTokens===0){cacheHitTokens=undefined;cacheMissTokens=undefined}
 const cacheInfoAvailable=cacheHitTokens!==undefined||cacheMissTokens!==undefined;
 if(cacheMissTokens===undefined&&cacheHitTokens!==undefined&&inputTokens!==undefined)cacheMissTokens=Math.max(0,inputTokens-cacheHitTokens);
 if(cacheHitTokens===undefined&&cacheMissTokens!==undefined&&inputTokens!==undefined)cacheHitTokens=Math.max(0,inputTokens-cacheMissTokens);
 const cacheCreationTokens=firstUsageNumber(usage.cache_creation_input_tokens,usage.prompt_cache_creation_tokens,usage.cache_creation_tokens,details.cache_creation_tokens,cache.creation_tokens);
 const result={inputTokens,outputTokens,cacheHitTokens,cacheMissTokens,cacheCreationTokens,cacheInfoAvailable};
 return Object.values(result).some(value=>value!==undefined)?result:undefined;
}
export async function streamChatReply(config:ChatApiConfig,messages:{role:'system'|'user'|'assistant';content:any}[],signal:AbortSignal,onDelta:(delta:ChatDelta)=>void):Promise<void>{
  if(!config.baseUrl.trim()||!config.model.trim())throw new Error('请先配置聊天接口地址和模型名称');
  let custom:Record<string,string>={};if(config.customHeaders.trim()){try{const parsed=JSON.parse(config.customHeaders);if(!parsed||Array.isArray(parsed)||typeof parsed!=='object')throw new Error();custom=Object.fromEntries(Object.entries(parsed).map(([k,v])=>[k,String(v)]))}catch{throw new Error('自定义请求头 JSON 格式不正确')}}
  const headers:Record<string,string>={'Content-Type':'application/json','Accept':config.stream===false?'application/json':'text/event-stream, application/json'};if(config.apiKey.trim())headers.Authorization='Bearer '+config.apiKey.trim();Object.assign(headers,custom);
  if(config.provider==='opencode'&&!Object.keys(headers).some(key=>key.toLowerCase()==='x-opencode-session')){let session=localStorage.getItem('xiaowo.opencode.session');if(!session){const legacy=await readLegacyChatData();session=String(legacy.preferences?.['chat.opencode.session']||'').trim();if(!session)session='xw-'+(typeof crypto!=='undefined'&&'randomUUID'in crypto?crypto.randomUUID():Date.now().toString(36));localStorage.setItem('xiaowo.opencode.session',session)}headers['x-opencode-session']=session}
  const hasAuth=Object.entries(headers).some(([key,value])=>/^(authorization|x-api-key|api-key|apikey|token|cookie|anthropic-api-key)$/i.test(key)&&!!value.trim());if(!hasAuth)throw new Error('请先填写 API Key 或认证请求头');
  const streaming=config.stream!==false;
  const requestBody=JSON.stringify({model:config.model.trim(),messages,stream:streaming,temperature:typeof config.temperature==='number'?config.temperature:1,...((config.provider==='deepseek'||config.provider==='openai')&&streaming?{stream_options:{include_usage:true}}:{})});
  const runtime=await getRuntimeInfo();
  for(const url of endpoints(config.baseUrl)){
    try{
      if(runtime.available&&runtime.platform==='android'){
        const nativeResponse=await nativeChatRequest(url,headers,requestBody,signal,delta=>onDelta({text:delta.text,reasoning:delta.reasoning,usage:readUsage({usage:delta.usage})}));
        if(!nativeResponse)throw new Error('Android 原生网络请求没有返回结果，请重启应用后重试');
        if(nativeResponse.status===404||nativeResponse.status===405)continue;
        if(nativeResponse.status<200||nativeResponse.status>=300)throw new Error('HTTP '+nativeResponse.status+'：'+(nativeResponse.body||'').slice(0,320));
        if(!streaming&&nativeResponse.body){const data=JSON.parse(nativeResponse.body) as any;const msg=data?.choices?.[0]?.message||{};onDelta({text:typeof msg.content==='string'?msg.content:'',reasoning:String(msg.reasoning_content||msg.reasoning||''),usage:readUsage(data)})}
        return;
      }
      const response=await fetch(url,{method:'POST',headers,signal,body:requestBody});
      if(response.status===404||response.status===405)continue;
      if(!response.ok)throw new Error('HTTP '+response.status+'：'+(await response.text()).slice(0,320));
      const contentType=response.headers.get('content-type')||'';
      if(!streaming||contentType.includes('application/json')){const data=await response.json() as any;const msg=data?.choices?.[0]?.message||{};onDelta({text:typeof msg.content==='string'?msg.content:Array.isArray(msg.content)?msg.content.map((x:any)=>x?.text||'').join():'',reasoning:String(msg.reasoning_content||msg.reasoning||''),usage:readUsage(data)});return}
      if(!response.body)throw new Error('接口没有返回可读取的数据流');
      const reader=response.body.getReader(),decoder=new TextDecoder();let buffer='';
      while(true){
        const {done,value}=await reader.read();
        if(done)break;
        buffer+=decoder.decode(value,{stream:true});
        const chunks=buffer.split(/\r?\n/);buffer=chunks.pop()||'';
        for(const line of chunks){
          if(!line.startsWith('data:'))continue;
          const data=line.slice(5).trim();
          if(!data||data==='[DONE]')continue;
          try{
            const payload=JSON.parse(data);
            const delta=payload?.choices?.[0]?.delta||payload?.choices?.[0]?.message||{};
            const raw=delta.content;
            const text=typeof raw==='string'?raw:Array.isArray(raw)?raw.map((x:any)=>x?.text||'').join():'';
            const reasoning=String(delta.reasoning_content||delta.reasoning||'');
            const usage=readUsage(payload);if(text||reasoning||usage)onDelta({text,reasoning,usage});
          }catch{/* ignore malformed or partial SSE frames */}
        }
      }
      const tail=buffer.trim();
      if(tail.startsWith('data:')){
        const data=tail.slice(5).trim();
        if(data&&data!=='[DONE]'){
          try{
            const payload=JSON.parse(data);
            const delta=payload?.choices?.[0]?.delta||payload?.choices?.[0]?.message||{};
            const raw=delta.content;
            const text=typeof raw==='string'?raw:Array.isArray(raw)?raw.map((x:any)=>x?.text||'').join():'';
            const reasoning=String(delta.reasoning_content||delta.reasoning||'');
            const usage=readUsage(payload);if(text||reasoning||usage)onDelta({text,reasoning,usage});
          }catch{/* ignore malformed final SSE frame */}
        }
      }
      return;
    }catch(error){if(signal.aborted)throw error;if(error instanceof TypeError)throw new Error(runtime.available&&runtime.platform==='android'?'Android 网络连接失败：'+error.message:'浏览器网络/CORS 错误：'+error.message);throw error}
  }
  throw new Error('接口路径不存在或服务商未开放该兼容端点');
}
