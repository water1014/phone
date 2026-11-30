import { useEffect, useState } from 'react';
import { ArrowLeft, Eye, EyeOff, LockKeyhole, Save, RefreshCw, Plus, Trash2 } from 'lucide-react';
import { loadChatApiConfig, type ChatApiConfig, type ChatApiProvider } from './chatApi';
import { getRuntimeInfo, nativeApiRequest, readSecureValue, writeSecureValue } from '../native';
import './chat-api-settings.css';

type Provider = ChatApiProvider;
type Config = ChatApiConfig;
type ExtraApi = { baseUrl:string; apiKey:string; model:string };
type Preset = { id:string; name:string; config:Config };\ntype VoiceApi = { baseUrl:string; apiKey:string; groupId:string; model:string; voiceId:string; speed:number; volume:number; pitch:number };\ntype ImageApi = { provider:'openai'|'novelai'; baseUrl:string; apiKey:string; model:string; width:number; height:number };
const KEY='xiaowo.chat.api.config.v1';
const EXTRA_KEY='xiaowo.chat.api.extra.v1';
const PRESET_KEY='chat.api.presets';
const defaults:Record<Provider,{baseUrl:string;model:string}>={
  deepseek:{baseUrl:'https://api.deepseek.com',model:'deepseek-reasoner'},
  opencode:{baseUrl:'https://opencode.ai/inference/go/openai',model:'deepseek-v4.1-flash'},
  openai:{baseUrl:'',model:''}
};
const blank:Config={provider:'deepseek',...defaults.deepseek,apiKey:'',customHeaders:'',temperature:1,maxHistory:40,stream:true};
const emptyExtra:ExtraApi={baseUrl:'',apiKey:'',model:''};\nconst emptyVoice:VoiceApi={baseUrl:'https://api.minimax.io/v1',apiKey:'',groupId:'',model:'speech-02-turbo',voiceId:'',speed:1,volume:1,pitch:0};\nconst emptyImage:ImageApi={provider:'openai',baseUrl:'',apiKey:'',model:'',width:1024,height:1024};
type Props={onBack:()=>void};
function modelsUrl(base:string){const clean=base.trim().replace(/\/+$/,'');return clean.endsWith('/v1')?clean+'/models':clean+'/v1/models';}
async function fetchModels(api:ExtraApi,headersText=''):Promise<string[]>{
  if(!api.baseUrl.trim())throw new Error('请先填写接口地址');
  const headers:Record<string,string>={Accept:'application/json'};
  if(api.apiKey.trim())headers.Authorization='Bearer '+api.apiKey.trim();
  if(headersText.trim()){
    const parsed=JSON.parse(headersText);
    if(!parsed||Array.isArray(parsed)||typeof parsed!=='object')throw new Error('请求头必须是 JSON 对象');
    Object.assign(headers,parsed);
  }
  const runtime=await getRuntimeInfo();
  let status:number,body:string;
  if(runtime.available&&runtime.platform==='android'){
    const response=await nativeApiRequest(modelsUrl(api.baseUrl),headers,'GET');
    status=response.status;body=response.body;
  }else{
    const response=await fetch(modelsUrl(api.baseUrl),{headers});
    status=response.status;body=await response.text();
  }
  if(status<200||status>=300)throw new Error('HTTP '+status+'：'+body.slice(0,240));
  const data=JSON.parse(body) as any;
  const list=Array.isArray(data?.data)?data.data:Array.isArray(data?.models)?data.models:[];
  return list.map((item:any)=>String(item?.id||item?.name||'')).filter(Boolean).sort((a:string,b:string)=>a.localeCompare(b));
}
export function ChatApiSettingsPage({onBack}:Props){
  const [config,setConfig]=useState<Config>(blank);
  const [secondary,setSecondary]=useState<ExtraApi>(emptyExtra);
  const [embedding,setEmbedding]=useState<ExtraApi>(emptyExtra);\n  const [voice,setVoice]=useState<VoiceApi>(emptyVoice);\n  const [imageApi,setImageApi]=useState<ImageApi>(emptyImage);\n  const [showVoiceKey,setShowVoiceKey]=useState(false);\n  const [showImageKey,setShowImageKey]=useState(false);
  const [presets,setPresets]=useState<Preset[]>([]);
  const [presetName,setPresetName]=useState('');
  const [selectedPreset,setSelectedPreset]=useState('');
  const [models,setModels]=useState<string[]>([]);
  const [secondaryModels,setSecondaryModels]=useState<string[]>([]);
  const [embeddingModels,setEmbeddingModels]=useState<string[]>([]);
  const [modelBusy,setModelBusy]=useState('');
  const [loading,setLoading]=useState(true);
  const [saving,setSaving]=useState(false);
  const [showKey,setShowKey]=useState(false);
  const [showSecondaryKey,setShowSecondaryKey]=useState(false);
  const [showEmbeddingKey,setShowEmbeddingKey]=useState(false);
  const [error,setError]=useState('');
  const [notice,setNotice]=useState('');
  const [testResult,setTestResult]=useState('');
  const [testing,setTesting]=useState(false);
  useEffect(()=>{
    let live=true;
    void (async()=>{
      const [stored,extraRaw,presetRaw]=await Promise.all([
        loadChatApiConfig(),
        readSecureValue('chat.api.extra'),
        readSecureValue(PRESET_KEY)
      ]);
      if(!live)return;
      setConfig(stored);
      try{const parsed=JSON.parse(extraRaw||'{}');setSecondary({...emptyExtra,...parsed.secondary});setEmbedding({...emptyExtra,...parsed.embedding});setVoice({...emptyVoice,...parsed.voice});setImageApi({...emptyImage,...parsed.imageApi})}catch{}
      try{const parsed=JSON.parse(presetRaw||'[]');if(Array.isArray(parsed))setPresets(parsed)}catch{}
      setLoading(false);
    })();
    return()=>{live=false};
  },[]);
  function selectProvider(provider:Provider){
    setConfig(old=>({...old,provider,
      baseUrl:!old.baseUrl||old.baseUrl===defaults[old.provider].baseUrl?defaults[provider].baseUrl:old.baseUrl,
      model:!old.model||old.model===defaults[old.provider].model?defaults[provider].model:old.model
    }));
  }
  async function save(){
    setError('');setNotice('');
    if(!config.baseUrl.trim()){setError('请填写主 API 接口地址');return}
    if(!config.model.trim()){setError('请填写主 API 模型名称');return}
    if(config.customHeaders.trim()){
      try{const parsed=JSON.parse(config.customHeaders);if(!parsed||Array.isArray(parsed)||typeof parsed!=='object')throw new Error()}
      catch{setError('自定义请求头必须是 JSON 对象');return}
    }
    const hasAuth=config.apiKey.trim()||Object.entries((()=>{try{return JSON.parse(config.customHeaders)}catch{return {}}})()).some(([k,v])=>/^(authorization|x-api-key|api-key|apikey|token|cookie|anthropic-api-key)$/i.test(k)&&String(v||'').trim());
    if(!hasAuth){setError('请填写 API Key，或在自定义请求头中配置认证信息');return}
    setSaving(true);
    try{
      localStorage.setItem(KEY,JSON.stringify({provider:config.provider,baseUrl:config.baseUrl.trim(),model:config.model.trim(),temperature:config.temperature,maxHistory:config.maxHistory,stream:config.stream}));
      const [keySaved,headersSaved,extraSaved]=await Promise.all([
        writeSecureValue('chat.api.key',config.apiKey.trim()),
        writeSecureValue('chat.api.headers',config.customHeaders.trim()),
        writeSecureValue('chat.api.extra',JSON.stringify({secondary,embedding,voice,imageApi}))
      ]);
      if(!keySaved||!headersSaved||!extraSaved){
        sessionStorage.setItem('xiaowo.chat.api.preview-secret',config.apiKey.trim());
        sessionStorage.setItem('xiaowo.chat.api.preview-headers',config.customHeaders.trim());
        setNotice('网页预览已暂存主 API 密钥。副 API / Embedding 密钥需在 Android 安装版使用安全存储。');
      }else setNotice('主 API、副 API 与 Embedding 配置已保存，密钥由 Android Keystore 加密保护。');
      window.dispatchEvent(new CustomEvent('xiaowo:chat-api-updated'));
    }catch(e){setError(e instanceof Error?e.message:'保存失败')}
    finally{setSaving(false)}
  }
  async function testConnection(){
    setError('');setNotice('');setTestResult('');setTesting(true);
    const controller=new AbortController();const timeout=window.setTimeout(()=>controller.abort(),45000);let answer='';
    try{
      const {streamChatReply}=await import('./chatApi');
      await streamChatReply(config,[{role:'user',content:'请只回复：连接成功'}],controller.signal,delta=>{answer+=delta.text});
      setTestResult(answer.trim()?('连接成功：'+answer.trim().slice(0,160)):'接口请求成功，但没有收到文本内容。');
    }catch(e){setTestResult(controller.signal.aborted?'连接测试超时（45 秒）。':e instanceof Error?e.message:String(e))}
    finally{window.clearTimeout(timeout);setTesting(false)}
  }
  async function pullModels(which:'main'|'secondary'|'embedding'){
    setModelBusy(which);setError('');setNotice('');
    try{
      const source=which==='main'?{baseUrl:config.baseUrl,apiKey:config.apiKey,model:config.model}:which==='secondary'?secondary:embedding;
      const result=await fetchModels(source,which==='main'?config.customHeaders:'');
      if(which==='main')setModels(result);else if(which==='secondary')setSecondaryModels(result);else setEmbeddingModels(result);
      if(!result.length)setNotice('接口可访问，但没有返回标准模型列表。可以继续手动填写模型 ID。');
      else setNotice('已获取 '+result.length+' 个模型，点选即可填入。');
    }catch(e){setError('模型列表获取失败：'+(e instanceof Error?e.message:String(e))+'。部分服务商不开放 /models 或有跨域限制，可手动填写模型 ID。')}
    finally{setModelBusy('')}
  }
  async function savePreset(){
    const name=presetName.trim();if(!name){setError('先给预设起个名字');return}
    const next=[{id:'preset-'+Date.now(),name,config:{...config}},...presets];
    setPresets(next);setPresetName('');
    const ok=await writeSecureValue(PRESET_KEY,JSON.stringify(next));
    if(!ok){setError('预设密钥无法安全保存，请在 Android 安装版中操作');return}
    setNotice('预设已保存（包含密钥和请求头，加密保存在本机）。');
  }
  async function loadPreset(){
    const item=presets.find(p=>p.id===selectedPreset);if(!item)return;
    setConfig({...item.config});setModels([]);setNotice('已载入预设，检查后点击保存接口配置即可生效。');
  }
  async function deletePreset(){
    const next=presets.filter(p=>p.id!==selectedPreset);setPresets(next);setSelectedPreset('');
    const ok=await writeSecureValue(PRESET_KEY,JSON.stringify(next));
    if(!ok)setError('预设删除未能写入安全存储');else setNotice('预设已删除。');
  }
  if(loading)return <section className="chat-api-page"><div className="capi-loading">正在读取接口配置…</div></section>;
  return <section className="chat-api-page">
    <header className="capi-header"><button onClick={onBack} aria-label="返回"><ArrowLeft size={21}/></button><div><h1>模型与 API</h1><p>主模型、辅助模型和生成参数</p></div></header>
    <div className="capi-scroll">
      <section className="capi-card"><h2>01 · 主 API</h2>
        <div className="capi-provider-grid">{([['deepseek','DeepSeek 官方'],['opencode','OpenCode Go'],['openai','OpenAI 兼容']] as [Provider,string][]).map(([id,label])=><button key={id} className={config.provider===id?'active':''} onClick={()=>selectProvider(id)}>{label}</button>)}</div>
        <label className="capi-field"><span>接口地址</span><input value={config.baseUrl} onChange={e=>setConfig(old=>({...old,baseUrl:e.target.value}))} placeholder="https://…"/></label>
        <label className="capi-field"><span>API Key</span><div className="capi-key"><input type={showKey?'text':'password'} value={config.apiKey} onChange={e=>setConfig(old=>({...old,apiKey:e.target.value}))} placeholder="填写 API Key"/><button onClick={()=>setShowKey(v=>!v)}>{showKey?<EyeOff size={17}/>:<Eye size={17}/>}</button></div></label>
        <label className="capi-field"><span>模型 ID</span><input value={config.model} onChange={e=>setConfig(old=>({...old,model:e.target.value}))} placeholder="手动填写模型 ID"/></label>
        <div className="capi-inline-actions"><button onClick={()=>void pullModels('main')} disabled={!!modelBusy}><RefreshCw size={14}/> {modelBusy==='main'?'正在获取…':'拉取模型列表'}</button><span>获取失败仍可手动填写</span></div>
        {models.length>0&&<div className="capi-model-list">{models.map(model=><button key={model} className={config.model===model?'selected':''} onClick={()=>setConfig(old=>({...old,model}))}>{model}</button>)}</div>}
        <label className="capi-field"><span>自定义请求头（JSON）</span><textarea rows={4} value={config.customHeaders} onChange={e=>setConfig(old=>({...old,customHeaders:e.target.value}))} placeholder={'{"X-Custom-Header":"value"}'}/></label>
        <div className="capi-security"><LockKeyhole size={15}/><span>主 API Key 与自定义请求头使用 Android Keystore 加密保存。</span></div>
      </section>
      <section className="capi-card"><h2>02 · API 预设</h2><p className="capi-help">保存整套主 API 配置，切换服务商时不必重复填写。预设密钥单独加密保存。</p>
        <label className="capi-field"><span>预设名称</span><input value={presetName} onChange={e=>setPresetName(e.target.value)} placeholder="例如：OpenCode Go 主力"/></label>
        <button className="capi-wide-button" onClick={()=>void savePreset()}><Plus size={15}/>保存当前配置为预设</button>
        {presets.length>0&&<><label className="capi-field"><span>已保存预设</span><select value={selectedPreset} onChange={e=>setSelectedPreset(e.target.value)}><option value="">选择一个预设</option>{presets.map(item=><option key={item.id} value={item.id}>{item.name}</option>)}</select></label><div className="capi-inline-actions"><button onClick={()=>void loadPreset()} disabled={!selectedPreset}>载入预设</button><button onClick={()=>void deletePreset()} disabled={!selectedPreset} className="danger"><Trash2 size={14}/>删除</button></div></>}
      </section>
      <section className="capi-card"><h2>03 · 生成参数</h2>
        <label className="capi-field"><span>Temperature（0–2）</span><input type="number" min="0" max="2" step="0.1" value={config.temperature??1} onChange={e=>setConfig(old=>({...old,temperature:Math.max(0,Math.min(2,Number(e.target.value)))}))}/></label>
        <label className="capi-field"><span>发送历史消息数量（0–100）</span><input type="number" min="0" max="100" step="1" value={config.maxHistory??40} onChange={e=>setConfig(old=>({...old,maxHistory:Math.max(0,Math.min(100,Math.floor(Number(e.target.value)||0)))}))}/></label>
        <label className="capi-check"><input type="checkbox" checked={config.stream!==false} onChange={e=>setConfig(old=>({...old,stream:e.target.checked}))}/>流式输出</label>
        <p className="capi-help">历史消息数量只限制本次发送给模型的上下文，不会删除、压缩或改写本机原始聊天记录。</p>
      </section>
      <section className="capi-card"><h2>04 · 副 API（可选）</h2><p className="capi-help">预留给记忆整理、后台任务等低成本工作。留空时不启用，不会替代主聊天 API。</p>
        <label className="capi-field"><span>副 API 地址</span><input value={secondary.baseUrl} onChange={e=>setSecondary(old=>({...old,baseUrl:e.target.value}))} placeholder="留空表示未配置"/></label>
        <label className="capi-field"><span>副 API Key</span><div className="capi-key"><input type={showSecondaryKey?'text':'password'} value={secondary.apiKey} onChange={e=>setSecondary(old=>({...old,apiKey:e.target.value}))} placeholder="副 API Key"/><button onClick={()=>setShowSecondaryKey(v=>!v)}>{showSecondaryKey?<EyeOff size={17}/>:<Eye size={17}/>}</button></div></label>
        <label className="capi-field"><span>副 API 模型 ID</span><input value={secondary.model} onChange={e=>setSecondary(old=>({...old,model:e.target.value}))} placeholder="手动填写模型 ID"/></label>
        <div className="capi-inline-actions"><button onClick={()=>void pullModels('secondary')} disabled={!!modelBusy}><RefreshCw size={14}/> {modelBusy==='secondary'?'正在获取…':'拉取副 API 模型'}</button></div>
        {secondaryModels.map(model=><button className="capi-model-chip" key={model} onClick={()=>setSecondary(old=>({...old,model}))}>{model}</button>)}
      </section>
      <section className="capi-card"><h2>05 · Embedding API</h2><p className="capi-help">用于向量记忆检索，可独立于聊天模型。注意：模型列表存在不代表模型支持 Embedding。</p>
        <label className="capi-field"><span>Embedding 接口地址</span><input value={embedding.baseUrl} onChange={e=>setEmbedding(old=>({...old,baseUrl:e.target.value}))} placeholder="留空表示未配置"/></label>
        <label className="capi-field"><span>Embedding API Key</span><div className="capi-key"><input type={showEmbeddingKey?'text':'password'} value={embedding.apiKey} onChange={e=>setEmbedding(old=>({...old,apiKey:e.target.value}))} placeholder="Embedding API Key"/><button onClick={()=>setShowEmbeddingKey(v=>!v)}>{showEmbeddingKey?<EyeOff size={17}/>:<Eye size={17}/>}</button></div></label>
        <label className="capi-field"><span>Embedding 模型 ID</span><input value={embedding.model} onChange={e=>setEmbedding(old=>({...old,model:e.target.value}))} placeholder="例如 text-embedding-3-small"/></label>
        <div className="capi-inline-actions"><button onClick={()=>void pullModels('embedding')} disabled={!!modelBusy}><RefreshCw size={14}/> {modelBusy==='embedding'?'正在获取…':'拉取 Embedding 模型'}</button><button onClick={()=>setEmbedding(emptyExtra)}>清空</button></div>
        {embeddingModels.map(model=><button className="capi-model-chip" key={model} onClick={()=>setEmbedding(old=>({...old,model}))}>{model}</button>)}
      </section>
      <section className="capi-card"><h2>06 · 语音 API（MiniMax）</h2><p className="capi-help">独立于聊天模型保存语音合成配置。当前先保存参数，语音发送与播放链路接入后会读取这些配置。</p>
        <label className="capi-field"><span>语音 API 地址</span><input value={voice.baseUrl} onChange={e=>setVoice(old=>({...old,baseUrl:e.target.value}))} placeholder="https://api.minimax.io/v1"/></label>
        <label className="capi-field"><span>语音 API Key</span><div className="capi-key"><input type={showVoiceKey?'text':'password'} value={voice.apiKey} onChange={e=>setVoice(old=>({...old,apiKey:e.target.value}))} placeholder="MiniMax API Key"/><button onClick={()=>setShowVoiceKey(v=>!v)}>{showVoiceKey?<EyeOff size={17}/>:<Eye size={17}/>}</button></div></label>
        <label className="capi-field"><span>Group ID（可选）</span><input value={voice.groupId} onChange={e=>setVoice(old=>({...old,groupId:e.target.value}))} placeholder="按账号要求填写"/></label>
        <label className="capi-field"><span>Voice Model</span><input value={voice.model} onChange={e=>setVoice(old=>({...old,model:e.target.value}))} placeholder="speech-02-turbo"/></label>
        <label className="capi-field"><span>Voice ID</span><input value={voice.voiceId} onChange={e=>setVoice(old=>({...old,voiceId:e.target.value}))} placeholder="例如 female-shaonv"/></label>
        <div className="capi-param-grid"><label className="capi-field"><span>语速（0.5–2）</span><input type="number" min=".5" max="2" step=".1" value={voice.speed} onChange={e=>setVoice(old=>({...old,speed:Math.max(.5,Math.min(2,Number(e.target.value)||1))}))}/></label><label className="capi-field"><span>音量（0–2）</span><input type="number" min="0" max="2" step=".1" value={voice.volume} onChange={e=>setVoice(old=>({...old,volume:Math.max(0,Math.min(2,Number(e.target.value)||0))}))}/></label><label className="capi-field"><span>音调（-12–12）</span><input type="number" min="-12" max="12" step="1" value={voice.pitch} onChange={e=>setVoice(old=>({...old,pitch:Math.max(-12,Math.min(12,Number(e.target.value)||0))}))}/></label></div>
      </section>
      <section className="capi-card"><h2>07 · 图片 API</h2><p className="capi-help">图片生成使用独立配置。GPT/OpenAI 兼容和 NovelAI 分开保存，不会覆盖聊天 API。</p>
        <div className="capi-provider-grid"><button className={imageApi.provider==='openai'?'active':''} onClick={()=>setImageApi(old=>({...old,provider:'openai'}))}>OpenAI 兼容生图</button><button className={imageApi.provider==='novelai'?'active':''} onClick={()=>setImageApi(old=>({...old,provider:'novelai'}))}>NovelAI</button></div>
        <label className="capi-field"><span>图片 API 地址</span><input value={imageApi.baseUrl} onChange={e=>setImageApi(old=>({...old,baseUrl:e.target.value}))} placeholder={imageApi.provider==='novelai'?'https://image.novelai.net':'https://api.openai.com/v1'}/></label>
        <label className="capi-field"><span>图片 API Key</span><div className="capi-key"><input type={showImageKey?'text':'password'} value={imageApi.apiKey} onChange={e=>setImageApi(old=>({...old,apiKey:e.target.value}))} placeholder="图片服务 API Key"/><button onClick={()=>setShowImageKey(v=>!v)}>{showImageKey?<EyeOff size={17}/>:<Eye size={17}/>}</button></div></label>
        <label className="capi-field"><span>图片模型 / 版本</span><input value={imageApi.model} onChange={e=>setImageApi(old=>({...old,model:e.target.value}))} placeholder={imageApi.provider==='novelai'?'例如 nai-diffusion-4-full':'例如 gpt-image-1'}/></label>
        <div className="capi-param-grid"><label className="capi-field"><span>宽度</span><input type="number" min="256" max="2048" step="64" value={imageApi.width} onChange={e=>setImageApi(old=>({...old,width:Math.max(256,Math.min(2048,Number(e.target.value)||1024))}))}/></label><label className="capi-field"><span>高度</span><input type="number" min="256" max="2048" step="64" value={imageApi.height} onChange={e=>setImageApi(old=>({...old,height:Math.max(256,Math.min(2048,Number(e.target.value)||1024))}))}/></label></div>
        <p className="capi-help">图片 API 配置已独立保存；具体生图调用、参考图编辑和 NovelAI 参数仍需在图片工作室功能接入时使用。</p>
      </section>
      {error&&<div className="capi-error">{error}</div>}{notice&&<div className="capi-notice">{notice}</div>}{testResult&&<div className={testResult.startsWith('连接成功')?'capi-notice':'capi-error'}><strong>连接诊断</strong><br/>{testResult}</div>}
      <button className="capi-test" onClick={()=>void testConnection()} disabled={testing||saving}>{testing?'正在测试连接…':'测试主 API 连接'}</button>
      <button className="capi-save" onClick={()=>void save()} disabled={saving}><Save size={17}/>{saving?'正在保存…':'保存全部 API 配置'}</button>
    </div>
  </section>;
}
