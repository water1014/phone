import { useMemo, useRef, useState } from 'react';
import { ArrowLeft, Plus, Search, BookOpen, Camera, MessageCircle, Heart, Lock, Unlock, Trash2, X, Check, Image as ImageIcon } from 'lucide-react';
import './diary.css';
type DiaryEntry={id:string;kind:'long'|'photo'|'note';title:string;body:string;date:string;image:string;locked:boolean;favorite:boolean};
const KEY='xiaowo.diary.entries.v1';
function load():DiaryEntry[]{try{const v=JSON.parse(localStorage.getItem(KEY)||'[]');return Array.isArray(v)?v:[]}catch{return []}}
const today=()=>new Date().toLocaleDateString('sv-SE');
const blank=(kind:DiaryEntry['kind']):DiaryEntry=>({id:'diary_'+Date.now(),kind,title:'',body:'',date:today(),image:'',locked:false,favorite:false});
export function DiaryPage({onBack}:{onBack:()=>void}){
 const [entries,setEntries]=useState<DiaryEntry[]>(load);
 const [tab,setTab]=useState<'all'|'long'|'photo'|'note'>('all');
 const [query,setQuery]=useState('');
 const [editing,setEditing]=useState<DiaryEntry|null>(null);
 const [toast,setToast]=useState('');
 const imageRef=useRef<HTMLInputElement>(null);
 const persist=(next:DiaryEntry[])=>{setEntries(next);localStorage.setItem(KEY,JSON.stringify(next));window.dispatchEvent(new CustomEvent('xiaowo:diary-updated',{detail:next}));};
 const notify=(s:string)=>{setToast(s);window.setTimeout(()=>setToast(''),1800)};
 const visible=useMemo(()=>entries.filter(e=>(tab==='all'||e.kind===tab)&&(!query||[e.title,e.body,e.date].some(v=>v.toLowerCase().includes(query.toLowerCase())))).sort((a,b)=>b.date.localeCompare(a.date)),[entries,tab,query]);
 const save=()=>{if(!editing)return;if(!editing.body.trim()&&!editing.title.trim()){notify('先写下一点内容吧');return}const next=[...entries];const i=next.findIndex(e=>e.id===editing.id);if(i<0)next.push(editing);else next[i]=editing;persist(next);setEditing(null);notify('已珍藏这段日常')};
 const pickImage=(file?:File)=>{if(!file||!editing)return;if(file.size>3*1024*1024){notify('图片请小于 3 MB');return}const reader=new FileReader();reader.onload=()=>setEditing(v=>v?{...v,image:String(reader.result||'')}:v);reader.readAsDataURL(file)};
 const remove=(e:DiaryEntry)=>{if(e.locked){notify('这篇日记已锁定，请先解锁');return}if(!window.confirm('确定删除这篇记录吗？'))return;persist(entries.filter(x=>x.id!==e.id))};
 return <div className="diary-page"><header className="dy-header"><button onClick={onBack}><ArrowLeft size={20}/></button><div><b>日记</b><small>把生活一页页收藏起来</small></div><span>{entries.length} 篇</span></header>
 <main className="dy-scroll"><section className="dy-cover"><small>MY LITTLE JOURNAL</small><h1>日常碎片</h1><p>认真生活的每一天，都值得被记下来。</p><div className="dy-cover-bottom"><span>{today()}</span><span>{entries.filter(e=>e.favorite).length} 条珍藏</span></div></section>
 <label className="dy-search"><Search size={16}/><input value={query} onChange={e=>setQuery(e.target.value)} placeholder="搜索日记内容"/></label>
 <nav className="dy-tabs">{([{id:'all',name:'全部'},{id:'long',name:'长日记'},{id:'photo',name:'拍立得'},{id:'note',name:'留言板'}] as const).map(x=><button key={x.id} className={tab===x.id?'active':''} onClick={()=>setTab(x.id)}>{x.name}</button>)}</nav>
 {!visible.length&&<div className="dy-empty"><BookOpen size={28}/><b>这里还空着</b><span>写下今天的小事，或者贴一张照片。</span></div>}
 <div className="dy-list">{visible.map(e=><article className={'dy-entry '+(e.kind==='photo'?'photo-entry':e.kind==='note'?'note-entry':'')} key={e.id}>
 {e.kind==='photo'&&e.image&&<img className="dy-photo" src={e.image} alt="日记照片"/>}
 <div className="dy-entry-meta"><span>{e.kind==='long'?'长日记':e.kind==='photo'?'拍立得':'留言板'}</span><time>{e.date}</time></div>
 {e.title&&<h2>{e.title}</h2>}<p>{e.locked?'这篇日记已上锁。':e.body}</p>
 <div className="dy-entry-actions"><button onClick={()=>persist(entries.map(x=>x.id===e.id?{...x,favorite:!x.favorite}:x))}><Heart size={15} fill={e.favorite?'currentColor':'none'}/>{e.favorite?'已珍藏':'珍藏'}</button><button onClick={()=>persist(entries.map(x=>x.id===e.id?{...x,locked:!x.locked}:x))}>{e.locked?<Unlock size={15}/>:<Lock size={15}/>} {e.locked?'解锁':'锁定'}</button><button onClick={()=>setEditing({...e})}>编辑</button><button onClick={()=>remove(e)}><Trash2 size={14}/></button></div>
 </article>)}</div></main>
 <div className="dy-addbar"><button onClick={()=>setEditing(blank('long'))}><BookOpen size={17}/> 长日记</button><button onClick={()=>setEditing(blank('photo'))}><Camera size={17}/> 拍立得</button><button onClick={()=>setEditing(blank('note'))}><MessageCircle size={17}/> 留言板</button></div>
 {editing&&<div className="dy-scrim" onClick={()=>setEditing(null)}><section className="dy-editor" onClick={e=>e.stopPropagation()}><header><b>{editing.kind==='long'?'写一篇长日记':editing.kind==='photo'?'制作拍立得':'留一张便签'}</b><button onClick={()=>setEditing(null)}><X size={19}/></button></header><label>日期<input type="date" value={editing.date} onChange={e=>setEditing({...editing,date:e.target.value})}/></label><label>标题<input value={editing.title} onChange={e=>setEditing({...editing,title:e.target.value})} placeholder="给这段日常起个标题"/></label>{editing.kind==='photo'&&<><button className="dy-image-pick" onClick={()=>imageRef.current?.click()}><ImageIcon size={17}/>{editing.image?'更换照片':'添加照片'}</button><input ref={imageRef} hidden type="file" accept="image/*" onChange={e=>pickImage(e.target.files?.[0])}/>{editing.image&&<img className="dy-image-preview" src={editing.image} alt="预览"/>}</>}<label>内容<textarea rows={editing.kind==='long'?9:5} value={editing.body} onChange={e=>setEditing({...editing,body:e.target.value})} placeholder={editing.kind==='note'?'写一句想留下的话…':'今天发生了什么？'}/></label><footer><button onClick={()=>setEditing(null)}>取消</button><button className="dy-save" onClick={save}><Check size={16}/> 保存</button></footer></section></div>}
 {toast&&<div className="dy-toast">{toast}</div>}</div>;
}
