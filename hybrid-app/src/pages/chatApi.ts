import { readLegacyChatData, readSecureValue, getRuntimeInfo, nativeChatRequest } from '../native';

export type ChatApiConfig = {
  provider:string;
  baseUrl:string;
  model:string;
  apiKey:string;
  customHeaders:string;
};

const CONFIG_KEY='xiaowo.chat.api.config.v1';
const DEFAULTS:Record<string,{baseUrl:string;model:string}>={
  deepseek:{baseUrl:'https://api.deepseek.com',model:'deepseek-reasoner'},
  opencode:{baseUrl:'https://opencode.ai/inference/go',model:'deepseek-v4.1-flash'},
  openai:{baseUrl:'',model:''}
};

export async function loadChatApiConfig():Promise<ChatApiConfig>{
  let saved:Partial<ChatApiConfig>={};
  try{saved=JSON.parse(localStorage.getItem(CONFIG_KEY)||'{}') as Partial<ChatApiConfig>}catch{}
  const legacy=await readLegacyChatData();
  const old=legacy.preferences||{};
  const provider=saved.provider||old['chat.api.provider']||'deepseek';
  const fallback=DEFAULTS[provider]||DEFAULTS.deepseek;
  const [secureKey,secureHeaders]=await Promise.all([readSecureValue('chat.api.key'),readSecureValue('chat.api.headers')]);
  return {
    provider,
    baseUrl:saved.baseUrl||old['chat.api.url']||fallback.baseUrl,
    model:saved.model||old['chat.api.model']||fallback.model,
    apiKey:secureKey||sessionStorage.getItem('xiaowo.chat.api.preview-secret')||'',
    customHeaders:secureHeaders||sessionStorage.getItem('xiaowo.chat.api.preview-headers')||old['chat.api.headers']||''
  };
}

function endpoints(value:string):string[]{
  const raw=value.trim().replace(/\/+$/,'');
  if(!raw)return [];
  if(raw.endsWith('/chat/completions'))return [raw];
  if(raw.endsWith('/v1'))return [raw+'/chat/completions',raw.replace(/\/v1$/,'')+'/chat/completions'];
  return [raw+'/v1/chat/completions',raw+'/chat/completions'];
}

export type ChatDelta={text:string;reasoning:string};
export async function streamChatReply(
  config:ChatApiConfig,
  messages:{role:'system'|'user'|'assistant';content:string}[],
  signal:AbortSignal,
  onDelta:(delta:ChatDelta)=>void
):Promise<void>{
  if(!config.baseUrl.trim()||!config.model.trim())throw new Error('请先配置聊天接口地址和模型名称');
  let custom:Record<string,string>={};
  if(config.customHeaders.trim()){
    try{
      const parsed=JSON.parse(config.customHeaders);
      if(!parsed||Array.isArray(parsed)||typeof parsed!=='object')throw new Error();
      custom=Object.fromEntries(Object.entries(parsed).map(([k,v])=>[k,String(v)]));
    }catch{throw new Error('自定义请求头 JSON 格式不正确')}
  }
  const headers:Record<string,string>={'Content-Type':'application/json','Accept':'text/event-stream, application/json'};
  if(config.apiKey.trim())headers.Authorization='Bearer '+config.apiKey.trim();
  Object.assign(headers,custom);
  if(config.provider==='opencode'&&!Object.keys(headers).some(key=>key.toLowerCase()==='x-opencode-session')){
    let session=localStorage.getItem('xiaowo.opencode.session');
    if(!session){session='xw-'+(typeof crypto!=='undefined'&&'randomUUID'in crypto?crypto.randomUUID():Date.now().toString(36));localStorage.setItem('xiaowo.opencode.session',session)}
    headers['x-opencode-session']=session;
  }
  const hasAuth=Object.entries(headers).some(([key,value])=>/^(authorization|x-api-key|api-key|apikey|token|cookie|anthropic-api-key)$/i.test(key)&&!!value.trim());
  if(!hasAuth)throw new Error('请先填写 API Key 或认证请求头');
  let lastError='请求失败';
  const requestBody=JSON.stringify({
    model:config.model.trim(),messages,stream:true,
    ...(config.provider==='deepseek'||config.provider==='openai'?{stream_options:{include_usage:true}}:{})
  });
  const runtime=await getRuntimeInfo();
  for(const url of endpoints(config.baseUrl)){
    try{
      if(runtime.available&&runtime.platform==='android'){
        const nativeResponse=await nativeChatRequest(url,headers,requestBody);
        if(nativeResponse){
          if(nativeResponse.status===404||nativeResponse.status===405){lastError='接口路径不存在：'+url;continue}
          if(nativeResponse.status<200||nativeResponse.status>=300)throw new Error('HTTP '+nativeResponse.status+'：'+nativeResponse.body.slice(0,320));
          if(nativeResponse.contentType.includes('application/json')){
            const data=JSON.parse(nativeResponse.body) as any;
            const message=data?.choices?.[0]?.message||{};
            const raw=message.content;
            const text=typeof raw==='string'?raw:Array.isArray(raw)?raw.map((x:any)=>x?.text||'').join():'';
            const reasoning=String(message.reasoning_content||message.reasoning||'');
            if(text||reasoning)onDelta({text,reasoning});
            return;
          }
          for(const line of nativeResponse.body.split(/\\r?\\n/)){
            if(!line.startsWith('data:'))continue;
            const data=line.slice(5).trim();
            if(!data||data==='[DONE]')continue;
            try{
              const payload=JSON.parse(data);
              const delta=payload?.choices?.[0]?.delta||payload?.choices?.[0]?.message||{};
              const raw=delta.content;
              const text=typeof raw==='string'?raw:Array.isArray(raw)?raw.map((x:any)=>x?.text||'').join():'';
              const reasoning=String(delta.reasoning_content||delta.reasoning||'');
              if(text||reasoning)onDelta({text,reasoning});
            }catch{/* skip malformed provider frames */}
          }
          return;
        }
      }
      const response=await fetch(url,{method:'POST',headers,signal,body:requestBody});
      if(response.status===404||response.status===405){lastError='接口路径不存在：'+url;continue}
      if(!response.ok){const detail=(await response.text()).slice(0,320);throw new Error('HTTP '+response.status+(detail?'：'+detail:''))}
      const contentType=response.headers.get('content-type')||'';
      if(contentType.includes('application/json')){
        const data=await response.json() as any;
        const message=data?.choices?.[0]?.message||{};
        const content=typeof message.content==='string'?message.content:Array.isArray(message.content)?message.content.map((x:any)=>x?.text||'').join(''):'';
        const reasoning=String(message.reasoning_content||message.reasoning||'');
        if(content||reasoning)onDelta({text:content,reasoning});
        return;
      }
      if(!response.body)throw new Error('接口没有返回可读取的数据流');
      const reader=response.body.getReader();
      const decoder=new TextDecoder();
      let buffer='';
      while(true){
        const {done,value}=await reader.read();
        if(done)break;
        buffer+=decoder.decode(value,{stream:true});
        const lines=buffer.split(/\r?\n/);buffer=lines.pop()||'';
        for(const line of lines){
          if(!line.startsWith('data:'))continue;
          const data=line.slice(5).trim();
          if(!data||data==='[DONE]')continue;
          try{
            const payload=JSON.parse(data);
            const delta=payload?.choices?.[0]?.delta||payload?.choices?.[0]?.message||{};
            const raw=delta.content;
            const text=typeof raw==='string'?raw:Array.isArray(raw)?raw.map((x:any)=>x?.text||'').join():'';
            const reasoning=String(delta.reasoning_content||delta.reasoning||'');
            if(text||reasoning)onDelta({text,reasoning});
          }catch{/* ignore incomplete or provider-specific SSE frames */}
        }
      }
      return;
    }catch(error){
      if(signal.aborted)throw error;
      if(error instanceof TypeError){lastError='网络连接失败，请检查网络或接口跨域设置';continue}
      throw error;
    }
  }
  throw new Error(lastError);
}
