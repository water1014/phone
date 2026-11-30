import { useEffect, useState } from 'react';
import { ArrowLeft, Eye, EyeOff, LockKeyhole, Save } from 'lucide-react';
import { loadChatApiConfig, streamChatReply, type ChatApiConfig, type ChatApiProvider } from './chatApi';
import { writeSecureValue } from '../native';
import './chat-api-settings.css';

type Provider = ChatApiProvider;
type Config = ChatApiConfig;
const KEY='xiaowo.chat.api.config.v1';
const defaults:Record<Provider,{baseUrl:string;model:string}>={
  deepseek:{baseUrl:'https://api.deepseek.com',model:'deepseek-reasoner'},
  opencode:{baseUrl:'https://opencode.ai/inference/go/openai',model:'deepseek-v4.1-flash'},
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
  const [testing,setTesting]=useState(false);
  const [testResult,setTestResult]=useState('');
  useEffect(()=>{
    let live=true;
    void (async()=>{
      const stored=await loadChatApiConfig();
      if(!live)return;
      setConfig(stored);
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
  async function testConnection(){
    setError('');setNotice('');setTestResult('');setTesting(true);
    const controller=new AbortController();
    const timeout=window.setTimeout(()=>controller.abort(),45000);
    let received='';
    try{
      await streamChatReply(config,[{role:'user',content:'请只回复两个字：连接成功'}],controller.signal,delta=>{received+=delta.text;});
      setTestResult(received.trim()?('连接成功，模型返回：'+received.trim().slice(0,120)):'接口已返回成功状态，但没有收到文本。请检查模型是否可用。');
    }catch(e){
      setTestResult(e instanceof Error?e.message:'连接测试失败');
    }finally{window.clearTimeout(timeout);setTesting(false);}
  }
  if(loading)return <section className="chat-api-page"><div className="capi-loading">正在读取接口配置…</div></section>;
  return <section className="chat-api-page">
    <header className="capi-header"><button onClick={onBack} aria-label="返回"><ArrowLeft size={21}/></button><div><h1>聊天接口</h1><p>连接模型服务，密钥仅保存在本机</p></div></header>
    <div className="capi-scroll">
      <section className="capi-card"><h2>服务商</h2>
        <div className="capi-provider-grid">
          {([['deepseek','DeepSeek 官方'],['opencode','OpenCode Go'],['openai','OpenAI 兼容']] as [Provider,string][]).map(([id,label])=><button key={id} className={config.provider===id?'active':''} onClick={()=>selectProvider(id)}>{label}</button>)}
        </div>
        <label className="capi-field"><span>接口地址</span><input value={config.baseUrl} onChange={e=>setConfig(old=>({...old,baseUrl:e.target.value}))} placeholder={config.provider==='opencode'?'https://opencode.ai/inference/go/openai':'https://…'}/></label>
        <label className="capi-field"><span>模型名称</span><input value={config.model} onChange={e=>setConfig(old=>({...old,model:e.target.value}))} placeholder="例如 deepseek-reasoner"/></label>
        {config.provider==='deepseek'&&<div className="capi-model-picks"><button onClick={()=>setConfig(old=>({...old,model:'deepseek-chat'}))}>普通对话模型</button><button onClick={()=>setConfig(old=>({...old,model:'deepseek-reasoner'}))}>推理模型</button><small>推理模型会在服务商支持时返回 reasoning 内容。</small></div>}
        <label className="capi-field"><span>API Key</span><div className="capi-key"><input type={showKey?'text':'password'} value={config.apiKey} onChange={e=>setConfig(old=>({...old,apiKey:e.target.value}))} placeholder="填写 API Key"/><button onClick={()=>setShowKey(v=>!v)} aria-label="显示或隐藏密钥">{showKey?<EyeOff size={17}/>:<Eye size={17}/>}</button></div></label>
        <label className="capi-field"><span>自定义请求头（JSON，可留空）</span><textarea rows={4} value={config.customHeaders} onChange={e=>setConfig(old=>({...old,customHeaders:e.target.value}))} placeholder={'{"X-Custom-Header":"value"}'}/></label>
      </section>
      <section className="capi-card"><h2>连接说明</h2>
        <p>{config.provider==='opencode'?'OpenCode Go 默认使用官方 OpenAI 兼容入口 /inference/go/openai/v1/chat/completions，并自动附带稳定的 x-opencode-session。若你使用的是其他入口，请填写不含 /chat/completions 的基础地址，再点“测试连接”验证。':config.provider==='deepseek'?'默认使用 DeepSeek 推理模型 deepseek-reasoner，也可以切换为 deepseek-chat。':'可填写任何兼容 /v1/chat/completions 的服务地址，并通过自定义请求头适配第三方服务。'}</p>
        <div className="capi-security"><LockKeyhole size={15}/><span>API Key 和自定义请求头通过 Android Keystore 加密保存，不写入普通聊天记录。</span></div>
      </section>
      {error&&<div className="capi-error">{error}</div>}{notice&&<div className="capi-notice">{notice}</div>}{testResult&&<div className={testResult.startsWith('连接成功')?'capi-notice':'capi-error'}><strong>连接诊断</strong><br/>{testResult}</div>}
      <button className="capi-test" onClick={testConnection} disabled={testing||saving}>{testing?'正在测试接口…':'测试连接'}</button>
      <button className="capi-save" onClick={save} disabled={saving}><Save size={17}/>{saving?'正在保存…':'保存接口配置'}</button>
    </div>
  </section>;
}
