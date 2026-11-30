import { useMemo, useState } from 'react';
import { ArrowLeft, Bookmark, Check, Lock, LockOpen, Plus, Search, Trash2, X } from 'lucide-react';
import { createChatMemory, deleteChatMemory, loadChatMemories, updateChatMemory, findSimilarChatMemories, type ChatMemoryRecord } from './chatMemory';
import './memory-page.css';

type Props={onBack:()=>void};
const categories=['全部','待确认','个人信息','偏好习惯','重要约定','共同回忆','重要记忆'];
export function MemoryPage({onBack}:Props){
  const [records,setRecords]=useState<ChatMemoryRecord[]>(loadChatMemories);
  const [category,setCategory]=useState('全部');
  const [query,setQuery]=useState('');
  const [editing,setEditing]=useState<ChatMemoryRecord|null>(null);
  const [draft,setDraft]=useState('');
  const [adding,setAdding]=useState(false);
  const [newCategory,setNewCategory]=useState('重要记忆');\n  const similar=useMemo(()=>draft.trim()?findSimilarChatMemories(draft,editing?.id):[],[draft,editing]);
  const refresh=()=>setRecords(loadChatMemories());
  const filtered=useMemo(()=>records.filter(item=>{
    const categoryMatch=category==='全部'||(category==='待确认'?item.pending:item.category===category);
    const queryMatch=!query.trim()||(item.content+' '+item.sourceText).toLowerCase().includes(query.trim().toLowerCase());
    return categoryMatch&&queryMatch;
  }),[records,category,query]);
  function edit(item:ChatMemoryRecord){setEditing(item);setDraft(item.content)}
  function saveEdit(){if(!editing||!draft.trim())return;updateChatMemory(editing.id,{content:draft});setEditing(null);refresh()}
  function add(){if(!draft.trim())return;createChatMemory(draft,newCategory);setDraft('');setAdding(false);refresh()}
  function remove(item:ChatMemoryRecord){if(!window.confirm('确定删除这条独立记忆吗？原始聊天记录不会删除。'))return;deleteChatMemory(item.id);refresh()}
  function approve(item:ChatMemoryRecord){updateChatMemory(item.id,{pending:false});refresh()}
  function toggleLock(item:ChatMemoryRecord){updateChatMemory(item.id,{locked:!item.locked});refresh()}
  return <main className="memory-page">
    <header className="memory-top"><button onClick={onBack} aria-label="返回"><ArrowLeft size={19}/></button><div><b>记忆</b><span>独立保存，不改写原始聊天</span></div><button className="memory-add" onClick={()=>{setAdding(true);setDraft('')}}><Plus size={19}/></button></header>
    <section className="memory-intro"><div className="memory-intro-top"><span>LONG-TERM MEMORY</span><Bookmark size={18}/></div><strong>{records.filter(item=>!item.pending).length}</strong><p>条长期记忆</p><small>原始聊天始终完整保留。这里的记忆可以单独编辑、锁定或删除。</small></section>
    <label className="memory-search"><Search size={16}/><input value={query} onChange={e=>setQuery(e.target.value)} placeholder="搜索记忆内容"/></label>
    <div className="memory-tabs">{categories.map(item=><button key={item} className={category===item?'active':''} onClick={()=>setCategory(item)}>{item}{item==='待确认'&&records.some(x=>x.pending)?<i/>:null}</button>)}</div>
    <div className="memory-list">
      {filtered.length?filtered.map(item=><article className={'memory-card'+(item.pending?' pending':'')} key={item.id}>
        <div className="memory-card-head"><span className="memory-category">{item.pending?'待确认':item.category}</span><span className="memory-origin">{item.origin==='manual'?'手动添加':'从聊天提取'}</span></div>
        <p>{item.content}</p>
        <div className="memory-source">{item.sourceConversationId==='manual'?'手动创建':item.sourceText!==item.content?'原始表达：'+item.sourceText:'来自聊天记录'} · {new Date(item.sourceCreatedAt).toLocaleDateString('zh-CN')}</div>
        <div className="memory-actions">
          {item.pending&&<button className="memory-approve" onClick={()=>approve(item)}><Check size={14}/>确认保存</button>}
          <button onClick={()=>toggleLock(item)}>{item.locked?<Lock size={14}/>:<LockOpen size={14}/>} {item.locked?'已锁定':'锁定'}</button>
          <button onClick={()=>edit(item)}>编辑</button>
          <button className="memory-delete" disabled={item.locked} onClick={()=>remove(item)}><Trash2 size={14}/>{item.locked?"解锁后删除":"删除"}</button>
        </div>
      </article>):<div className="memory-empty"><Bookmark size={23}/><b>这里还没有记忆</b><span>可以手动添加，聊天中提取的内容也会出现在这里等待确认。</span></div>}
    </div>
    {(adding||editing)&&<div className="memory-modal-scrim" onClick={()=>{setAdding(false);setEditing(null)}}><section className="memory-modal" onClick={e=>e.stopPropagation()}>
      <header><b>{adding?'添加一条记忆':'编辑记忆'}</b><button onClick={()=>{setAdding(false);setEditing(null)}}><X size={18}/></button></header>
      <textarea autoFocus value={draft} onChange={e=>setDraft(e.target.value)} placeholder="写下想长期保留的内容"/>\n      {similar.length>0&&<div className="memory-similar-warning"><b>发现相近的已有记忆</b><span>这只是提醒，不会自动合并或覆盖。请检查是否重复，或是否记录了不同时间的变化。</span>{similar.map(item=><div key={item.record.id}><i>{item.kind==='possible-conflict'?'可能存在冲突':'内容相近'}</i><p>{item.record.content}</p></div>)}</div>}
      {adding&&<select value={newCategory} onChange={e=>setNewCategory(e.target.value)}>{categories.filter(x=>x!=='全部'&&x!=='待确认').map(x=><option key={x}>{x}</option>)}</select>}
      <footer><button onClick={()=>{setAdding(false);setEditing(null)}}>取消</button><button className="memory-save" onClick={adding?add:saveEdit}>保存</button></footer>
    </section></div>}
  </main>;
}
