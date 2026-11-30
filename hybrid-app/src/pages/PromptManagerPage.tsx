import { useMemo, useState } from 'react';
import { ArrowDown, ArrowLeft, ArrowUp, GripVertical, MoreHorizontal, Plus, Search, X } from 'lucide-react';
import './prompt-manager.css';

type Trigger='always'|'narrator_on'|'narrator_off'|'reply_long'|'reply_chat';
type Prompt={id:string;title:string;content:string;enabled:boolean;trigger:Trigger;isBuiltin?:boolean};
const KEY='xiaowo.promptManager.items.v1';
const defaults:Prompt[]=[
{id:'builtin_base',title:'基础聊天氛围',content:'你在「小窝」这个私人空间里。你就是你自己，不是客服。说话自然、有体温，偶尔走神、偶尔说重一点。',enabled:true,trigger:'always',isBuiltin:true},
{id:'builtin_narrator_on',title:'允许旁白描写',content:'可以自然使用括号描写动作、神态和环境，不要每句话都写旁白。',enabled:true,trigger:'narrator_on',isBuiltin:true},
{id:'builtin_narrator_off',title:'关闭旁白描写',content:'以直接对话为主，不主动添加括号动作、神态或环境旁白。',enabled:true,trigger:'narrator_off',isBuiltin:true},
{id:'builtin_reply_long',title:'完整长段回复',content:'回复时采用完整长段模式：允许根据情境写连贯、完整的长段落，不要为了短而刻意拆成多条消息。',enabled:true,trigger:'reply_long',isBuiltin:true},
{id:'builtin_reply_chat',title:'聊天分句回复',content:'回复时采用即时聊天分句模式：像微信连续发消息一样，把每个自然完整的短句或短意群分开，句与句之间留一个空行；一条消息尽量控制在一到两句，不要把几句话连成一个大段，也不要把每个词拆成碎片。长回复应自然分成多条独立消息。代码、表格、列表和文件内容必须保持原样，不要拆坏。',enabled:true,trigger:'reply_chat',isBuiltin:true},
{id:'builtin_memory_truth',title:'记忆真实性',content:'如果检索到的记忆或原始聊天记录没有明确答案，不要假装记得，也不要编造共同经历。不要列条目。',enabled:true,trigger:'always',isBuiltin:true},
{id:'builtin_file_output',title:'文件生成规则',content:'用户要求制作文件时，应交付实际文件而不是把源码散落在聊天气泡。客户端支持的文件格式应生成对应文件；不支持的格式应明确说明，不要伪装成已经生成。',enabled:true,trigger:'always',isBuiltin:true}
];
const labels:Record<Trigger,string>={always:'始终注入',narrator_on:'旁白开启时',narrator_off:'旁白关闭时',reply_long:'完整长段模式',reply_chat:'聊天分句模式'};
function load():Prompt[]{try{const raw=localStorage.getItem(KEY);if(raw){const rows=JSON.parse(raw);if(Array.isArray(rows))return rows.filter(x=>x&&x.id&&x.title&&typeof x.content==='string').map(x=>({...x,enabled:x.enabled!==false,trigger:labels[x.trigger as Trigger]?x.trigger:'always'}))}}catch{}const rows=[...defaults];try{const old=JSON.parse(localStorage.getItem('xiaowo.chat.preferences.v1')||'{}');const legacy=String(old.additionalPrompt||old.additionalSystemPrompt||'').trim();if(legacy)rows.push({id:'migrated_legacy_prompt',title:'旧版全局补充提示词',content:legacy,enabled:true,trigger:'always'})}catch{}localStorage.setItem(KEY,JSON.stringify(rows));return rows}
type Props={onBack:()=>void};
export function PromptManagerPage({onBack}:Props){
 const [items,setItems]=useState<Prompt[]>(load);
 const [search,setSearch]=useState('');
 const [editing,setEditing]=useState<Prompt|null>(null);
 const [draftTitle,setDraftTitle]=useState('');
 const [draftContent,setDraftContent]=useState('');
 const [draftTrigger,setDraftTrigger]=useState<Trigger>('always');
 const [menu,setMenu]=useState<string|null>(null);
 const [notice,setNotice]=useState('');
 const visible=useMemo(()=>items.filter(x=>(x.title+' '+x.content).toLowerCase().includes(search.toLowerCase())),[items,search]);
 function persist(next:Prompt[]){setItems(next);localStorage.setItem(KEY,JSON.stringify(next));window.dispatchEvent(new CustomEvent('xiaowo:prompts-updated',{detail:next}));}
 function begin(item?:Prompt){setEditing(item||{id:'',title:'',content:'',enabled:true,trigger:'always'});setDraftTitle(item?.title||'');setDraftContent(item?.content||'');setDraftTrigger(item?.trigger||'always');setMenu(null)}
 function save(){const title=draftTitle.trim(),content=draftContent.trim();if(!title||!content){setNotice('名称和提示词内容都不能为空');return}if(editing?.id){persist(items.map(x=>x.id===editing.id?{...x,title,content,trigger:draftTrigger}:x))}else{persist([...items,{id:'custom_'+Date.now(),title,content,enabled:true,trigger:draftTrigger}])}setEditing(null);setNotice('已保存提示词')}
 function move(id:string,delta:number){const i=items.findIndex(x=>x.id===id),j=i+delta;if(i<0||j<0||j>=items.length)return;const next=[...items];[next[i],next[j]]=[next[j],next[i]];persist(next)}
 function remove(item:Prompt){if(!window.confirm('确定删除「'+item.title+'」吗？'))return;persist(items.filter(x=>x.id!==item.id));setMenu(null)}
 function toggle(item:Prompt){persist(items.map(x=>x.id===item.id?{...x,enabled:!x.enabled}:x))}
 return <section className="prompt-page"><header className="pm-header"><button onClick={onBack}><ArrowLeft size={20}/></button><div><h1>提示词管理</h1><small>管理发送给模型的行为规则</small></div><button onClick={()=>begin()}><Plus size={21}/></button></header><main className="pm-scroll"><div className="pm-intro">每条提示词都可以单独编辑、启用、删除和排序。关闭的条目会保留在这里，但当前聊天请求尚未接入提示词组装流程。世界书和联系人设定仍然独立管理。</div><label className="pm-search"><Search size={16}/><input value={search} onChange={e=>setSearch(e.target.value)} placeholder="搜索提示词"/></label><div className="pm-count">共 {items.length} 条 · 已启用 {items.filter(x=>x.enabled).length} 条</div>{visible.length===0?<div className="pm-empty">没有找到提示词</div>:visible.map(item=><article className={'pm-card '+(!item.enabled?'disabled':'')} key={item.id}><div className="pm-card-top"><GripVertical size={17} className="pm-grip"/><div className="pm-card-title"><b>{item.title}</b><span>{labels[item.trigger]}</span></div><label className="pm-switch"><input type="checkbox" checked={item.enabled} onChange={()=>toggle(item)}/><i/></label><button className="pm-more" onClick={()=>setMenu(menu===item.id?null:item.id)}><MoreHorizontal size={19}/></button></div><p>{item.content}</p>{menu===item.id&&<div className="pm-actions"><button onClick={()=>begin(item)}>编辑</button><button onClick={()=>move(item.id,-1)}><ArrowUp size={14}/>上移</button><button onClick={()=>move(item.id,1)}><ArrowDown size={14}/>下移</button><button className="danger" onClick={()=>remove(item)}>删除</button></div>}</article>)}{notice&&<p className="pm-notice">{notice}</p>}</main>{editing&&<div className="pm-modal-backdrop" onClick={()=>setEditing(null)}><section className="pm-modal" onClick={e=>e.stopPropagation()}><header><b>{editing.id?'编辑提示词':'新增提示词'}</b><button onClick={()=>setEditing(null)}><X size={19}/></button></header><label>名称<input value={draftTitle} onChange={e=>setDraftTitle(e.target.value)} placeholder="例如：回复语气"/></label><label>触发条件<select value={draftTrigger} onChange={e=>setDraftTrigger(e.target.value as Trigger)}>{Object.entries(labels).map(([v,l])=><option key={v} value={v}>{l}</option>)}</select></label><label>提示词内容<textarea value={draftContent} onChange={e=>setDraftContent(e.target.value)} rows={9} placeholder="写下希望模型遵循的规则或指令"/></label><button className="pm-save" onClick={save}>保存</button></section></div>}</section>
}
