import { useMemo, useState } from 'react';
import { ArrowLeft, Bookmark, Check, ChevronDown, Clock3, Lock, LockOpen, Plus, Search, Settings2, Trash2, X } from 'lucide-react';
import { createChatMemory, deleteChatMemory, loadChatMemories, loadChatMemorySettings, saveChatMemorySettings, updateChatMemory, findSimilarChatMemories, type ChatMemoryRecord, type ChatMemorySettings } from './chatMemory';
import './memory-page.css';

type Props={onBack:()=>void};
const categories=['全部','待确认','个人信息','偏好习惯','重要约定','共同回忆','重要记忆'];
const categoryIcon:Record<string,string>={'个人信息':'◌','偏好习惯':'✳','重要约定':'⌑','共同回忆':'♡','重要记忆':'✧'};
function monthKey(value:string){const d=new Date(value);return Number.isNaN(d.getTime())?'未标注日期':`${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}`}
function monthLabel(key:string){if(key==='未标注日期')return key;const [y,m]=key.split('-');return `${y} 年 · ${m} 月`}
export function MemoryPage({onBack}:Props){
  const [records,setRecords]=useState<ChatMemoryRecord[]>(loadChatMemories);
  const [category,setCategory]=useState('全部');
  const [query,setQuery]=useState('');
  const [editing,setEditing]=useState<ChatMemoryRecord|null>(null);
  const [detail,setDetail]=useState<ChatMemoryRecord|null>(null);
  const [draft,setDraft]=useState('');
  const [adding,setAdding]=useState(false);
  const [showSettings,setShowSettings]=useState(false);
  const [settings,setSettings]=useState<ChatMemorySettings>(loadChatMemorySettings);
  const [settingsDraft,setSettingsDraft]=useState<ChatMemorySettings>(settings);
  const [newCategory,setNewCategory]=useState('重要记忆');
  const [oldestFirst,setOldestFirst]=useState(false);
  const similar=useMemo(()=>draft.trim()?findSimilarChatMemories(draft,editing?.id):[],[draft,editing]);
  const refresh=()=>setRecords(loadChatMemories());
  const filtered=useMemo(()=>records.filter(item=>{
    const categoryMatch=category==='全部'||(category==='待确认'?item.pending:item.category===category);
    const queryMatch=!query.trim()||(item.content+' '+item.sourceText).toLowerCase().includes(query.trim().toLowerCase());
    return categoryMatch&&queryMatch;
  }),[records,category,query]);
  const grouped=useMemo(()=>{
    const sorted=[...filtered].sort((a,b)=>{const delta=new Date(a.sourceCreatedAt).getTime()-new Date(b.sourceCreatedAt).getTime();return oldestFirst?delta:-delta});
    const groups=new Map<string,ChatMemoryRecord[]>();
    for(const item of sorted){const key=monthKey(item.sourceCreatedAt);groups.set(key,[...(groups.get(key)||[]),item])}
    return [...groups.entries()];
  },[filtered,oldestFirst]);
  const confirmed=records.filter(item=>!item.pending).length;
  const pending=records.length-confirmed;
  function edit(item:ChatMemoryRecord){setDetail(null);setEditing(item);setDraft(item.content)}
  function saveEdit(){if(!editing||!draft.trim())return;updateChatMemory(editing.id,{content:draft,category:editing.category});setEditing(null);refresh()}
  function add(){if(!draft.trim())return;createChatMemory(draft,newCategory);setDraft('');setAdding(false);refresh()}
  function remove(item:ChatMemoryRecord){if(item.locked)return;if(!window.confirm('确定删除这条独立记忆吗？原始聊天记录不会删除。'))return;deleteChatMemory(item.id);setDetail(null);refresh()}
  function approve(item:ChatMemoryRecord){updateChatMemory(item.id,{pending:false});setDetail(null);refresh()}
  function toggleLock(item:ChatMemoryRecord){updateChatMemory(item.id,{locked:!item.locked});setDetail(current=>current?{...current,locked:!item.locked}:null);refresh()}
  function saveRules(){saveChatMemorySettings(settingsDraft);setSettings(settingsDraft);setShowSettings(false)}
  return <main className="memory-page">
    <header className="memory-top"><button onClick={onBack} aria-label="返回"><ArrowLeft size={19}/></button><div><b>记忆</b><span>独立保存，不改写原始聊天</span></div><button className="memory-rule-button" aria-label="记忆规则" onClick={()=>{setSettingsDraft(settings);setShowSettings(true)}}><Settings2 size={18}/></button><button className="memory-add" onClick={()=>{setAdding(true);setDraft('')}} aria-label="添加记忆"><Plus size={19}/></button></header>
    <div className="memory-scroll">
      <section className="memory-archive-cover">
        <div className="memory-archive-counts">
          <div><strong>{records.length}</strong><span>全部记忆</span></div>
          <div><strong>{confirmed}</strong><span>已确认</span></div>
          <div><strong>{pending}</strong><span>待确认</span></div>
          <button onClick={()=>{setSettingsDraft(settings);setShowSettings(true)}} aria-label="记忆整理规则"><Settings2 size={18}/></button>
        </div>
        <div className="memory-archive-divider"/>
        <div className="memory-archive-foot"><Bookmark size={14}/><span>独立长期记忆 · 原始聊天完整保留</span><small>MEMORY</small></div>
      </section>
      <label className="memory-search"><Search size={16}/><input value={query} onChange={e=>setQuery(e.target.value)} placeholder="寻找一段记忆，或搜索当时留下的内容"/></label>
      <div className="memory-section-heading"><b>记忆分类</b><small>CATEGORIES</small><span>{filtered.length} 条记录</span></div>
      <div className="memory-tabs">{categories.map(item=>{
        const count=item==='全部'?records.length:item==='待确认'?pending:records.filter(record=>!record.pending&&record.category===item).length;
        return <button key={item} className={category===item?'active':''} onClick={()=>setCategory(item)}>{item}<i>{count}</i></button>
      })}</div>
      <div className="memory-section-heading memory-entry-heading"><b>记忆条目</b><button onClick={()=>setOldestFirst(value=>!value)}><Clock3 size={13}/>{oldestFirst?'从最早开始':'从最近开始'}<ChevronDown size={13}/></button></div>
      {grouped.length?grouped.map(([month,items])=><section className="memory-month-group" key={month}>
        <div className="memory-month-heading"><strong>{monthLabel(month)}</strong><span>{items.length} 条片段</span></div>
        {items.map(item=><article className={'memory-card'+(item.pending?' pending':'')} key={item.id} onClick={()=>setDetail(item)}>
          <div className="memory-card-head"><span className="memory-category">{categoryIcon[item.category]||'✧'}　{item.category}</span><span className="memory-origin">{item.origin==='manual'?'手动收藏':new Date(item.sourceCreatedAt).toLocaleDateString('zh-CN')}</span><span className="memory-card-flags">{item.pending?'待确认':''}{item.locked?<Lock size={13}/>:null}</span></div>
          <p>{item.content}</p>
          <div className="memory-source">{item.sourceConversationId==='manual'?'手动创建':item.sourceText!==item.content?'保留了原始表达':'来自聊天记录'} · {new Date(item.createdAt).toLocaleDateString('zh-CN')}</div>
          <div className="memory-actions" onClick={event=>event.stopPropagation()}>
            {item.pending&&<button className="memory-approve" onClick={()=>approve(item)}><Check size={14}/>确认收录</button>}
            <button onClick={()=>toggleLock(item)}>{item.locked?<Lock size={14}/>:<LockOpen size={14}/>} {item.locked?'已锁定':'锁定'}</button>
            <button onClick={()=>edit(item)}>编辑</button>
            <button className="memory-delete" disabled={item.locked} onClick={()=>remove(item)}><Trash2 size={14}/>删除</button>
          </div>
        </article>)}
      </section>):<div className="memory-empty"><Bookmark size={23}/><b>这里还没有记忆</b><span>{records.length?'没有找到符合条件的记忆。':'可以手动添加，聊天中提取的内容也会出现在这里等待确认。'}</span></div>}
      <p className="memory-endnote">每一段被认真留下的日子，都有它的位置。</p>
    </div>
    {(adding||editing)&&<div className="memory-modal-scrim" onClick={()=>{setAdding(false);setEditing(null)}}><section className="memory-modal" onClick={e=>e.stopPropagation()}>
      <header><b>{adding?'添加一条记忆':'编辑记忆'}</b><button onClick={()=>{setAdding(false);setEditing(null)}}><X size={18}/></button></header>
      <textarea autoFocus value={draft} onChange={e=>setDraft(e.target.value)} placeholder="写下想长期保留的内容"/>
      {similar.length>0&&<div className="memory-similar-warning"><b>发现相近的已有记忆</b><span>这只是提醒，不会自动合并或覆盖。请检查是否重复，或是否记录了不同时间的变化。</span>{similar.map(item=><div key={item.record.id}><i>{item.kind==='possible-conflict'?'可能存在冲突':'内容相近'}</i><p>{item.record.content}</p></div>)}</div>}
      {adding&&<select value={newCategory} onChange={e=>setNewCategory(e.target.value)}>{categories.filter(x=>x!=='全部'&&x!=='待确认').map(x=><option key={x}>{x}</option>)}</select>}
      <footer><button onClick={()=>{setAdding(false);setEditing(null)}}>取消</button><button className="memory-save" onClick={adding?add:saveEdit}>保存</button></footer>
    </section></div>}
    {showSettings&&<div className="memory-modal-scrim" onClick={()=>setShowSettings(false)}><section className="memory-modal memory-rules-modal" onClick={e=>e.stopPropagation()}>
      <header><b>记忆整理规则</b><button onClick={()=>setShowSettings(false)}><X size={18}/></button></header>
      <label className="memory-rule-row"><span><b>自动提出记忆建议</b><small>识别偏好、习惯、约定等稳定信息，并放入“待确认”，不会直接参与长期记忆。</small></span><input type="checkbox" checked={settingsDraft.autoSuggest} onChange={e=>setSettingsDraft(value=>({...value,autoSuggest:e.target.checked}))}/></label>
      <label className="memory-rule-row"><span><b>明确要求记住时直接收录</b><small>开启后，说“记住这件事”会直接加入正式记忆；关闭后仍会保存为待确认。</small></span><input type="checkbox" checked={settingsDraft.explicitRequestsAutoApprove} onChange={e=>setSettingsDraft(value=>({...value,explicitRequestsAutoApprove:e.target.checked}))}/></label>
      <div className="memory-protection-note">保护规则：锁定的记忆不会被自动删除；重复或矛盾只会显示核对提示。任何记忆整理都不会改写原始聊天。</div>
      <footer><button onClick={()=>setShowSettings(false)}>取消</button><button className="memory-save" onClick={saveRules}>保存设置</button></footer>
    </section></div>}
    {detail&&<div className="memory-modal-scrim" onClick={()=>setDetail(null)}><section className="memory-modal memory-detail-modal" onClick={e=>e.stopPropagation()}>
      <header><b>记忆详情</b><button onClick={()=>setDetail(null)}><X size={18}/></button></header>
      <div className="memory-detail-meta"><span>{detail.category}</span><span>{detail.pending?'待确认':detail.locked?'已锁定':'已收录'}</span></div>
      <p className="memory-detail-content">{detail.content}</p>
      <div className="memory-detail-source"><b>原始来源</b><p>{detail.sourceText||'这条记忆没有附带原始表达。'}</p><small>{detail.sourceConversationId==='manual'?'手动添加':new Date(detail.sourceCreatedAt).toLocaleString('zh-CN')}</small></div>
      <footer><button onClick={()=>toggleLock(detail)}>{detail.locked?'解除锁定':'锁定'}</button>{detail.pending&&<button onClick={()=>approve(detail)}>确认收录</button>}<button onClick={()=>edit(detail)}>编辑</button><button className="memory-save" onClick={()=>remove(detail)}>删除</button></footer>
    </section></div>}
  </main>;
}