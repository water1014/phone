import { useEffect, useMemo, useState } from 'react';
import { ArrowLeft, ChevronRight, MessageCircle, Search } from 'lucide-react';
import { loadFlutterConversationBackup, type FlutterConversationBackup, type StoredChatMessage } from './chatStore';
import './conversation-archive.css';
type Props={onBack:()=>void;onOpenConversation:(id:string)=>void};
export function ConversationArchivePage({onBack,onOpenConversation}:Props){
  const [backup,setBackup]=useState<FlutterConversationBackup|null>(null);
  const [selected,setSelected]=useState<string|null>(null);
  const [query,setQuery]=useState('');
  const [loading,setLoading]=useState(true);
  useEffect(()=>{let alive=true;void loadFlutterConversationBackup().then(value=>{if(alive){setBackup(value);setLoading(false)}});return()=>{alive=false}},[]);
  const conversations=useMemo(()=>[...(backup?.conversations||[])].sort((a,b)=>String(b.updatedAt||'').localeCompare(String(a.updatedAt||''))).filter(item=>!query.trim()||item.title.toLowerCase().includes(query.trim().toLowerCase())),[backup,query]);
  const active=conversations.find(item=>item.id===selected)||null;
  const messages:StoredChatMessage[]=active?(backup?.messagesByConversation?.[active.id]||[]):[];
  return <main className="conversation-archive">
    <header className="archive-header"><button onClick={onBack}><ArrowLeft size={19}/></button><div><b>{active?active.title:'聊天窗口'}</b><span>{active?'旧版原始聊天记录':'保留的 Flutter 聊天档案'}</span></div>{active&&<button className="archive-back-list" onClick={()=>setSelected(null)}>全部窗口</button>}</header>
    {active?<section className="archive-detail"><div className="archive-info"><MessageCircle size={16}/><span>{messages.length} 条原始消息</span><small>{active.updatedAt?new Date(active.updatedAt).toLocaleString('zh-CN'):'旧聊天'}</small></div><div className="archive-messages">{messages.length?messages.map((item,index)=><article key={item.id||index} className={'archive-message '+item.role}><label>{item.role==='user'?'我':'宋祁'} · {new Date(item.time).toLocaleString('zh-CN')}</label><p>{item.text||'（非文字消息）'}</p></article>):<div className="archive-empty">这个窗口暂时没有可显示的文字消息</div>}</div><div className="archive-open-action"><button onClick={()=>onOpenConversation(active.id)}>在聊天中打开这个窗口</button></div><div className="archive-footnote">原始记录会保留；打开后继续聊天会另存为这个窗口的新内容。</div></section>:<>
      <label className="archive-search"><Search size={16}/><input value={query} onChange={e=>setQuery(e.target.value)} placeholder="搜索聊天窗口"/></label>
      <section className="archive-list">{loading?<div className="archive-empty">正在读取旧聊天窗口…</div>:conversations.length?conversations.map(item=>{
        const count=backup?.messagesByConversation?.[item.id]?.length||0;
        const latest=backup?.messagesByConversation?.[item.id]?.at(-1);
        return <button className="archive-row" key={item.id} onClick={()=>setSelected(item.id)}><div className="archive-icon"><MessageCircle size={17}/></div><div className="archive-row-main"><b>{item.title||'新聊天'}</b><span>{latest?.text||item.summary||'还没有文字消息'}</span><small>{count} 条消息 · {item.updatedAt?new Date(item.updatedAt).toLocaleDateString('zh-CN'):'旧聊天'}</small></div><ChevronRight size={17}/></button>
      }):<div className="archive-empty">{backup?'没有找到旧聊天窗口':'暂未读取到旧版聊天归档'}</div>}</section>
    </>}
  </main>;
}
