import { useEffect, useState } from 'react';
import { ArrowLeft, Eye, EyeOff, KeyRound, LockKeyhole, Save } from 'lucide-react';
import { readLegacyChatData, readSecureValue, writeSecureValue } from '../native';
import './chat-api-settings.css';

type Provider = 'deepseek' | 'opencode' | 'openai';
type Config = {provider:Provider;baseUrl:string;model:string;apiKey:string;customHeaders:string};
const KEY='xiaowo.chat.api.config.v1';
const defaults:Record<Provider,{baseUrl:string;model:string}>={
  deepseek:{baseUrl:'https://api.deepseek.com',model:'deepseek-reasoner'},
  opencode:{baseUrl:'https://opencode.ai/inference/go',model:'deepseek-v4.1-flash'},
  openai:{baseUrl:'',model:''}
};
const blank:Config={provider:'deepseek',...defaults.deepseek,apiKey:'',customHeaders:''};
type Props={onBack:()=>void};
export function ChatApiSettingsPage({onBack}:Props){
  const [config,setConfig]=useState<Config>(blank);
  const [loading,setLoading]=useState(true);
  const [saving,setSaving]=useState(false);
  const [showKey,setShowKey]=useState(false);
  const [error,setError]=useState('');
  const [notice,setNotice]=useState('');
  useEffect(()=>{
    let live=true;
    void (async()=>{
      let stored:Partial<Config>={};
      try{stored=JSON.parse(localStorage.getItem(KEY)||'{}') as Partial<Config>}catch{}
      const legacy=await readLegacyChatData();
      const p=legacy.preferences||{};
      const provider=(stored.provider||p['chat.api.provider']||'deepseek') as Provider;
      const safeProvider=provider in defaults?provider:'deepseek';
      const secret=await readSecureValue('chat.api.key');
      const headers=await readSecureValue('chat.api.headers');
      if(!live)return;
      setConfig({
        provider:safeProvider,
        baseUrl:stored.baseUrl||p['chat.api.url']||defaults[safeProvider].baseUrl,
        model:stored.model||p['chat.api.model']||defaults[safeProvider].model,
        apiKey:secret,
        customHeaders:headers||p['chat.api.headers']||''
      });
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
    if(!config.baseUrl.trim()){setError('请填写接口地址');return}
    if(!config.model.trim()){setError('请填写模型名称');return}
    if(config.customHeaders.trim()){
      try{const parsed=JSON.parse(config.customHeaders);if(!parsed||Array.isArray(parsed)||typeof parsed!=='object')throw new Error()}
      catch{setError('自定义请求头必须是 JSON 对象');return}
    }
    const hasAuth=config.apiKey.trim()||Object.entries((()=>{try{return JSON.parse(config.customHeaders)}catch{return {}}})()).some(([k,v])=>/^(authorization|x-api-key|api-key|apikey|token|cookie|anthropic-api-key)$/i.test(k)&&String(v||'').trim());
    if(!hasAuth){setError('请填写 API Key，或在自定义请求头中配置认证信息');return}
    setSaving(true);
    try{
      localStorage.setItem(KEY,JSON.stringify({provider:config.provider,baseUrl:config.baseUrl.trim(),model:config.model.trim()}));
      const keySaved=await writeSecureValue('chat.api.key',config.apiKey.trim());
      const headersSaved=await writeSecureValue('chat.api.headers',config.customHeaders.trim());
      if(!keySaved||!headersSaved){
        sessionStorage.setItem('xiaowo.chat.api.preview-secret',config.apiKey.trim());
        sessionStorage.setItem('xiaowo.chat.api.preview-headers',config.customHeaders.trim());
        setNotice('网页预览已暂存配置。安装到 Android 后，密钥会由系统安全存储保护。');
      }else setNotice('接口配置已保存，密钥由 Android Keystore 加密保护。');
      window.dispatchEvent(new CustomEvent('xiaowo:chat-api-updated'));
    }catch(e){setError(e instanceof Error?e.message:'保存失败')}
    finally{setSaving(false)}
  }
  if(loading)return <section className="chat-api-page"><div className="capi-loading">正在读取接口配置…</div></section>;
  return <section className="chat-api-page">
    <header className="capi-header"><button onClick={onBack} aria-label="返回"><ArrowLeft size={21}/></button><div><h1>聊天接口</h1><p>连接模型服务，密钥仅保存在本机</p></div></header>
    <div className="capi-scroll">
      <section className="capi-card"><h2>服务商</h2>
        <div className="capi-provider-grid">
          {([['deepseek','DeepSeek 官方'],['opencode','OpenCode Go'],['openai','OpenAI 兼容']] as [Provider,string][]).map(([id,label])=><button key={id} className={config.provider===id?'active':''} onClick={()=>selectProvider(id)}>{label}</button>)}
        </div>
        <label className="capi-field"><span>接口地址</span><input value={config.baseUrl} onChange={e=>setConfig(old=>({...old,baseUrl:e.target.value}))} placeholder="https://…"/></label>
        <label className="capi-field"><span>模型名称</span><input value={config.model} onChange={e=>setConfig(old=>({...old,model:e.target.value}))} placeholder="例如 deepseek-reasoner"/></label>
        {config.provider==='deepseek'&&<div className="capi-model-picks"><button onClick={()=>setConfig(old=>({...old,model:'deepseek-chat'}))}>普通对话模型</button><button onClick={()=>setConfig(old=>({...old,model:'deepseek-reasoner'}))}>推理模型</button><small>推理模型会在服务商支持时返回 reasoning 内容。</small></div>}
        <label className="capi-field"><span>API Key</span><div className="capi-key"><input type={showKey?'text':'password'} value={config.apiKey} onChange={e=>setConfig(old=>({...old,apiKey:e.target.value}))} placeholder="填写 API Key"/><button onClick={()=>setShowKey(v=>!v)} aria-label="显示或隐藏密钥">{showKey?<EyeOff size={17}/>:<Eye size={17}/>}</button></div></label>
        <label className="capi-field"><span>自定义请求头（JSON，可留空）</span><textarea rows={4} value={config.customHeaders} onChange={e=>setConfig(old=>({...old,customHeaders:e.target.value}))} placeholder={'{"X-Custom-Header":"value"}'}/></label>
      </section>
      <section className="capi-card"><h2>连接说明</h2>
        <p>{config.provider==='opencode'?'OpenCode Go 使用官方 Go 推理入口。请求会自动附带稳定的 x-opencode-session；如使用中转站，可修改接口地址和请求头。':config.provider==='deepseek'?'默认使用 DeepSeek 推理模型 deepseek-reasoner，也可以切换为 deepseek-chat。':'可填写任何兼容 /v1/chat/completions 的服务地址，并通过自定义请求头适配第三方服务。'}</p>
        <div className="capi-security"><LockKeyhole size={15}/><span>API Key 和自定义请求头通过 Android Keystore 加密保存，不写入普通聊天记录。</span></div>
      </section>
      {error&&<div className="capi-error">{error}</div>}{notice&&<div className="capi-notice">{notice}</div>}
      <button className="capi-save" onClick={save} disabled={saving}><Save size={17}/>{saving?'正在保存…':'保存接口配置'}</button>
    </div>
  </section>;
}
