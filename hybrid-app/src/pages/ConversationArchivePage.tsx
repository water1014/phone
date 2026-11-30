import { useEffect, useMemo, useState } from 'react';
import { ArrowLeft, ChevronRight, MessageCircle, Search, Pencil, Pin, Trash2, X, Check } from 'lucide-react';
import { loadFlutterConversationBackup, loadChatWindowIndex, readChatArchive, renameChatWindow, setChatWindowPinned, deleteChatWindow, isChatWindowDeleted, type ChatWindowInfo, type FlutterConversationBackup, type StoredChatMessage } from './chatStore';
import './conversation-archive.css';
type Props={onBack:()=>void;onOpenConversation:(id:string)=>void};
export function ConversationArchivePage({onBack,onOpenConversation}:Props){
  const [backup,setBackup]=useState<FlutterConversationBackup|null>(null);
  const [windowIndex,setWindowIndex]=useState<ChatWindowInfo[]>(loadChatWindowIndex);
  const [selectedMessages,setSelectedMessages]=useState<StoredChatMessage[]>([]);
  const [selected,setSelected]=useState<string|null>(null);
  const [query,setQuery]=useState('');
  const [loading,setLoading]=useState(true);
  const [editingTitle,setEditingTitle]=useState(false);
  const [titleDraft,setTitleDraft]=useState('');
  useEffect(()=>{let alive=true;void loadFlutterConversationBackup().then(value=>{if(alive){setBackup(value);setWindowIndex(loadChatWindowIndex());setLoading(false)}});return()=>{alive=false}},[]);
  useEffect(()=>{let alive=true;if(selected){void readChatArchive(selected).then(value=>{if(alive)setSelectedMessages(value)})}else setSelectedMessages([]);return()=>{alive=false}},[selected,backup]);
  const conversations=useMemo(()=>{
    const merged=new Map<string,ChatWindowInfo>();
    for(const item of backup?.conversations||[])if(!isChatWindowDeleted(item.id))merged.set(item.id,{id:item.id,title:item.title||'旧聊天',createdAt:item.createdAt||'',updatedAt:item.updatedAt||'',contactId:item.contactId||''});
    for(const item of windowIndex)merged.set(item.id,{...merged.get(item.id),...item});
    return [...merged.values()].sort((a,b)=>Number(Boolean(b.pinned))-Number(Boolean(a.pinned))||String(b.updatedAt||'').localeCompare(String(a.updatedAt||''))).filter(item=>!query.trim()||item.title.toLowerCase().includes(query.trim().toLowerCase()));
  },[backup,windowIndex,query]);
  const active=conversations.find(item=>item.id===selected)||null;
  const messages:StoredChatMessage[]=selectedMessages;
  function refresh(){setWindowIndex(loadChatWindowIndex())}
  function saveTitle(){if(!active||!titleDraft.trim())return;renameChatWindow(active.id,titleDraft);refresh();setEditingTitle(false)}
  async function removeWindow(item:ChatWindowInfo){
    if(!window.confirm(`从窗口列表中移除“${item.title}”？原始旧版备份不会被改写。`))return;
    await deleteChatWindow(item.id);refresh();
    if(selected===item.id){setSelected(null);setSelectedMessages([])}
  }
  function togglePin(item:ChatWindowInfo){setChatWindowPinned(item.id,!item.pinned);refresh()}
  return <main className="conversation-archive">
    <header className="archive-header"><button onClick={onBack}><ArrowLeft size={19}/></button><div><b>{active?active.title:'聊天窗口'}</b><span>{active?'原始聊天记录与后续消息':'保留的聊天窗口'}</span></div>{active&&<button className="archive-back-list" onClick={()=>setSelected(null)}>全部窗口</button>}</header>
    {active?<section className="archive-detail">
      <div className="archive-info"><MessageCircle size={16}/><span>{messages.length} 条原始消息</span><small>{active.updatedAt?new Date(active.updatedAt).toLocaleString('zh-CN'):'旧聊天'}</small></div>
      <div className="archive-detail-tools"><button onClick={()=>{setTitleDraft(active.title);setEditingTitle(true)}}><Pencil size={14}/>重命名</button><button onClick={()=>togglePin(active)}><Pin size={14}/>{active.pinned?'取消置顶':'置顶窗口'}</button><button className="danger" onClick={()=>void removeWindow(active)}><Trash2 size={14}/>移出列表</button></div>
      <div className="archive-messages">{messages.length?messages.map((item,index)=><article key={item.id||index} className={'archive-message '+item.role}><label>{item.role==='user'?'我':'宋祁'} · {new Date(item.time).toLocaleString('zh-CN')}</label><p>{item.text||'（非文字消息）'}</p></article>):<div className="archive-empty">这个窗口暂时没有可显示的文字消息</div>}</div>
      <div className="archive-open-action"><button onClick={()=>onOpenConversation(active.id)}>在聊天中打开这个窗口</button></div><div className="archive-footnote">原始记录会保留；打开后继续聊天会另存为这个窗口的新内容。</div>
    </section>:<>
      <label className="archive-search"><Search size={16}/><input value={query} onChange={e=>setQuery(e.target.value)} placeholder="搜索聊天窗口"/></label>
      <section className="archive-list">{loading?<div className="archive-empty">正在读取旧聊天窗口…</div>:conversations.length?conversations.map(item=>{
        const count=item.messageCount??backup?.messagesByConversation?.[item.id]?.length??0;
        const latestText=item.lastMessage||backup?.messagesByConversation?.[item.id]?.slice(-1)[0]?.text||'';
        return <div className="archive-row-wrap" key={item.id}>
          <button className="archive-row" onClick={()=>setSelected(item.id)}><div className="archive-icon"><MessageCircle size={17}/></div><div className="archive-row-main"><b>{item.title||'新聊天'}</b><span>{latestText||'还没有文字消息'}</span><small>{count} 条消息 · {item.updatedAt?new Date(item.updatedAt).toLocaleDateString('zh-CN'):'旧聊天'}</small></div><ChevronRight size={17}/></button>
          <div className="archive-row-actions"><button aria-label="置顶" onClick={()=>togglePin(item)}><Pin size={14}/></button><button aria-label="重命名" onClick={()=>{setSelected(item.id);setTitleDraft(item.title);setEditingTitle(true)}}><Pencil size={14}/></button><button aria-label="移出列表" onClick={()=>void removeWindow(item)}><Trash2 size={14}/></button></div>
        </div>
      }):<div className="archive-empty">{backup?'没有找到旧聊天窗口':'暂未读取到旧版聊天归档'}</div>}</section>
    </>}
    {editingTitle&&active&&<div className="archive-modal-scrim" onClick={()=>setEditingTitle(false)}><section className="archive-title-modal" onClick={e=>e.stopPropagation()}><header><b>重命名聊天窗口</b><button onClick={()=>setEditingTitle(false)}><X size={17}/></button></header><input autoFocus maxLength={60} value={titleDraft} onChange={e=>setTitleDraft(e.target.value)} onKeyDown={e=>{if(e.key==='Enter')saveTitle()}}/><footer><button onClick={()=>setEditingTitle(false)}>取消</button><button onClick={saveTitle}><Check size={14}/>保存</button></footer></section></div>}
  </main>;
}
