import { useEffect, useMemo, useRef, useState } from 'react';
import { ArrowLeft, BookOpen, Check, ChevronRight, Download, FileUp, Folder, Plus, Search, Trash2, X } from 'lucide-react';
import './worldbook.css';

type Entry = {
  id:string; title:string; content:string; keys:string; secondaryKeys:string;
  scope:'global'|'contact'; trigger:'always'|'keyword'; position:'before'|'after';
  enabled:boolean; contacts:string[]; category:string; bookName:string; raw:Record<string,unknown>;
};
const PREF_KEY='xiaowo.chat.preferences.v1';
const CONTACT_KEY='xiaowo.contacts.v1';
type ContactOption={id:string;name:string};
function loadContactOptions():ContactOption[]{try{const rows=JSON.parse(localStorage.getItem(CONTACT_KEY)||'[]');return Array.isArray(rows)?rows.map((v:any)=>({id:String(v.id||''),name:String(v.name||'未命名联系人')})).filter((v:ContactOption)=>v.id):[]}catch{return []}}
const CATEGORY_KEY='xiaowo.worldbook.categories.v1';
const defaults=['世界观','人物关系','地点设定','故事规则'];
const split=(v:unknown)=>Array.isArray(v)?v.map(String).join(', '):String(v??'');
const parseEntry=(v:any):Entry=>{
 const keys=split(v?.key??v?.keys), secondary=split(v?.keysecondary??v?.secondary_keys);
 const trigger=String(v?.trigger??'');
 return {id:String(v?.id??'world_'+Date.now()+'_'+Math.random().toString(36).slice(2,7)),
 title:String(v?.comment??v?.title??v?.name??''),content:String(v?.content??v?.text??''),
 keys,secondaryKeys:secondary,scope:v?.scope==='contact'?'contact':'global',
 trigger:trigger==='keyword'||(trigger===''&&keys.trim()!==''&&v?.constant!==true)?'keyword':'always',
 position:v?.position==='before'?'before':'after',enabled:v?.enabled!==false&&v?.disable!==true,
 contacts:Array.isArray(v?.contacts)?v.contacts.map(String):[],category:String(v?.cat??v?.category??''),
 bookName:String(v?.bookName??v?.book_name??v?.worldbook_name??''),raw:v&&typeof v==='object'?v:{}};
};
const toJson=(e:Entry)=>({...e.raw,id:e.id,comment:e.title,name:e.title,content:e.content,key:e.keys.split(/[,，;；\n]/).map(x=>x.trim()).filter(Boolean),keysecondary:e.secondaryKeys.split(/[,，;；\n]/).map(x=>x.trim()).filter(Boolean),constant:e.trigger==='always',enabled:e.enabled,disable:!e.enabled,scope:e.scope,contacts:e.contacts,position:e.position,cat:e.category,trigger:e.trigger,bookName:e.bookName});
function extract(raw:string):{entries:Entry[];bookName:string}{
 const d=JSON.parse(raw);let src:any=d;
 if(d&&typeof d==='object'&&!Array.isArray(d)){
  src=d.entries??d.worldbook?.entries??d.data?.entries??d.data?.character_book?.entries??d.character_book?.entries??d.worldbook??d.data;
 }
 const list=Array.isArray(src)?src:src&&typeof src==='object'?Object.values(src):[];
 const name=String(d?.book_name??d?.worldbook_name??d?.name??d?.title??d?.worldbook?.name??d?.data?.name??d?.character_book?.name??'');
 return {entries:list.filter(x=>x&&typeof x==='object').map(parseEntry).filter(x=>x.title.trim()||x.content.trim()),bookName:name};
}
function loadPrefs(){try{return JSON.parse(localStorage.getItem(PREF_KEY)||'{}')}catch{return {}}}
function saveEntries(entries:Entry[]){
 const prefs=loadPrefs();prefs.worldbookJson=JSON.stringify({entries:entries.map(toJson)});
 localStorage.setItem(PREF_KEY,JSON.stringify(prefs));
 window.dispatchEvent(new CustomEvent('xiaowo:chat-preferences',{detail:prefs}));
}
function readCategories(scope:string):string[]{try{const d=JSON.parse(localStorage.getItem(CATEGORY_KEY)||'{}');return Array.isArray(d[scope])&&d[scope].length?d[scope]:defaults}catch{return defaults}}
function saveCategories(scope:string,cats:string[]){const d=(()=>{try{return JSON.parse(localStorage.getItem(CATEGORY_KEY)||'{}')}catch{return {}}})();d[scope]=cats;localStorage.setItem(CATEGORY_KEY,JSON.stringify(d))}
const emptyEntry=():Entry=>({id:'world_'+Date.now(),title:'',content:'',keys:'',secondaryKeys:'',scope:'global',trigger:'always',position:'after',enabled:true,contacts:[],category:'',bookName:'',raw:{}});
export function WorldbookPage({onBack}:{onBack:()=>void}){
 const [entries,setEntries]=useState<Entry[]>(()=>{try{const raw=loadPrefs().worldbookJson||'';return raw?extract(raw).entries:[]}catch{return []}});
 const [contactOptions]=useState<ContactOption[]>(loadContactOptions);
 const [scope,setScope]=useState<'global'|'contact'>('global');
 const [categories,setCategories]=useState<string[]>(()=>readCategories('global'));
 const [category,setCategory]=useState('');const [book,setBook]=useState('');
 const [query,setQuery]=useState('');const [editing,setEditing]=useState<Entry|null>(null);
 const [toast,setToast]=useState('');
 const [enabled,setEnabled]=useState(()=>loadPrefs().worldbookEnabled===true);
 const fileRef=useRef<HTMLInputElement>(null);
 const books=useMemo(()=>Array.from(new Set(entries.filter(e=>e.scope===scope&&e.bookName).map(e=>e.bookName))),[entries,scope]);
 const visible=useMemo(()=>entries.filter(e=>{const matchesScope=e.scope===scope;const matchesBook=!book||e.bookName===book;const matchesCategory=!category||e.category===category;const needle=query.toLowerCase();const matchesQuery=!needle||[e.title,e.content,e.keys,e.secondaryKeys,e.bookName].some(v=>v.toLowerCase().includes(needle));return matchesScope&&matchesBook&&matchesCategory&&matchesQuery}),[entries,scope,book,category,query]);
 const notify=(s:string)=>{setToast(s);window.setTimeout(()=>setToast(''),2200)};
 const persist=(next:Entry[])=>{setEntries(next);saveEntries(next)};
 const changeScope=(v:'global'|'contact')=>{setScope(v);setCategory('');setBook('');setCategories(readCategories(v))};
 const toggleLibrary=(v:boolean)=>{setEnabled(v);const p=loadPrefs();p.worldbookEnabled=v;localStorage.setItem(PREF_KEY,JSON.stringify(p));window.dispatchEvent(new CustomEvent('xiaowo:chat-preferences',{detail:p}))};
 const saveEdit=()=>{if(!editing)return;if(!editing.title.trim()&&!editing.content.trim()){notify('标题和内容至少填写一项');return}if(editing.scope==='contact'&&!editing.contacts.length){notify('请至少绑定一个联系人');return}const next=[...entries];const i=next.findIndex(x=>x.id===editing.id);if(i<0)next.push(editing);else next[i]=editing;persist(next);setEditing(null);notify('已保存世界书条目')};
 const importFile=async(file?:File)=>{if(!file)return;try{if(file.size>4*1024*1024)throw new Error('文件超过 4 MB');const {entries:incoming,bookName}=extract(await file.text());if(!incoming.length)throw new Error('没有找到可用条目');const inferred=bookName||file.name.replace(/\.json$/i,'');const next=[...entries];let added=0;for(const item of incoming){const value={...item,bookName:item.bookName||inferred};const dup=next.some(old=>old.title.trim()===value.title.trim()&&old.content.trim()===value.content.trim()&&old.scope===value.scope&&old.bookName===value.bookName);if(!dup){next.push(value);added++}}if(!added)throw new Error('这些条目已经存在');persist(next);notify('已导入 '+added+' 条，重复条目已跳过')}catch(e){notify('导入失败：'+(e instanceof Error?e.message:'JSON 格式错误'))}finally{if(fileRef.current)fileRef.current.value=''}};
 const exportFile=()=>{const blob=new Blob([JSON.stringify({entries:entries.map(toJson),categories:{global:readCategories('global'),contact:readCategories('contact')}},null,2)],{type:'application/json'});const url=URL.createObjectURL(blob);const a=document.createElement('a');a.href=url;a.download='xiaowo_worldbook.json';a.click();URL.revokeObjectURL(url)};
 const manageCategory=()=>{const old=category;const value=window.prompt(old?'重命名分类':'新建分类',old);if(value===null)return;const name=value.trim();if(!name){notify('分类名称不能为空');return}if(old){setCategories(c=>c.map(x=>x===old?name:x));saveCategories(scope,categories.map(x=>x===old?name:x));persist(entries.map(e=>e.scope===scope&&e.category===old?{...e,category:name}:e));setCategory(name)}else if(!categories.includes(name)){const next=[...categories,name];setCategories(next);saveCategories(scope,next)}};
 const removeCategory=()=>{if(!category)return;if(!window.confirm('删除分类？条目会保留，只会变成未分类。'))return;const next=categories.filter(x=>x!==category);setCategories(next);saveCategories(scope,next);persist(entries.map(e=>e.scope===scope&&e.category===category?{...e,category:''}:e));setCategory('')};
 const removeEntry=(id:string)=>{if(!window.confirm('确定删除这条世界书设定吗？'))return;persist(entries.filter(e=>e.id!==id));notify('已删除')};
 useEffect(()=>{const onPrefs=(ev:Event)=>{const p=(ev as CustomEvent<any>).detail;if(p?.worldbookJson){try{setEntries(extract(p.worldbookJson).entries)}catch{}}if(typeof p?.worldbookEnabled==='boolean')setEnabled(p.worldbookEnabled)};window.addEventListener('xiaowo:chat-preferences',onPrefs);return()=>window.removeEventListener('xiaowo:chat-preferences',onPrefs)},[]);
 return <div className="worldbook-page">
  <header className="wb-header"><button className="wb-icon" onClick={onBack}><ArrowLeft size={20}/></button><div><b>世界书</b><span>设定资料库</span></div><button className="wb-icon" onClick={exportFile} title="导出"><Download size={19}/></button><button className="wb-icon" onClick={()=>fileRef.current?.click()} title="导入"><FileUp size={19}/></button><input ref={fileRef} hidden type="file" accept=".json,application/json" onChange={e=>void importFile(e.target.files?.[0])}/></header>
  <main className="wb-scroll">
   <section className="wb-intro"><div><small>YOUR LIBRARY</small><h2>把设定好好收在这里</h2><p>世界观、人物关系、地点与故事规则</p></div><label className="wb-switch"><input type="checkbox" checked={enabled} onChange={e=>toggleLibrary(e.target.checked)}/><span/><em>聊天注入</em></label></section>
   <div className="wb-tabs"><button className={scope==='global'?'active':''} onClick={()=>changeScope('global')}>全局世界书</button><button className={scope==='contact'?'active':''} onClick={()=>changeScope('contact')}>联系人世界书</button></div>
   <label className="wb-search"><Search size={17}/><input value={query} onChange={e=>{setQuery(e.target.value);setBook('');setCategory('')}} placeholder="搜索标题、内容或关键词"/></label>
   {!query&&!book&&!category&&<><div className="wb-section-title">世界书书架 <span>{books.length} 本</span></div>{books.map(name=><button className="wb-folder" key={name} onClick={()=>setBook(name)}><span className="wb-folder-icon"><BookOpen size={19}/></span><span><b>{name}</b><small>{entries.filter(e=>e.scope===scope&&e.bookName===name).length} 个条目</small></span><ChevronRight size={17}/></button>)}
    <div className="wb-section-title">分类 <button onClick={manageCategory}><Plus size={14}/> 新建分类</button></div>{categories.map(name=><button className="wb-folder" key={name} onClick={()=>setCategory(name)}><span className="wb-folder-icon"><Folder size={18}/></span><span><b>{name}</b><small>{entries.filter(e=>e.scope===scope&&e.category===name&&!e.bookName).length} 个条目</small></span><ChevronRight size={17}/></button>)}
   </>}
   {(query||book||category)&&<div className="wb-filter-head"><button onClick={()=>{setBook('');setCategory('');setQuery('')}}><ArrowLeft size={15}/> 全部</button><b>{book||category||'搜索结果'}</b>{category&&<><button onClick={manageCategory}>重命名</button><button onClick={removeCategory}><Trash2 size={15}/></button></>}</div>}
   {visible.map(e=><article className="wb-entry" key={e.id}><div className="wb-entry-top"><div><small>{e.bookName||e.category||'未分类'} · {e.trigger==='always'?'始终启用':'关键词触发'}</small><h3>{e.title||'未命名条目'}</h3></div><input aria-label="启用条目" type="checkbox" checked={e.enabled} onChange={ev=>persist(entries.map(x=>x.id===e.id?{...x,enabled:ev.target.checked}:x))}/></div><p>{e.content||'暂无内容'}</p>{e.keys&&<div className="wb-keywords">关键词：{e.keys}</div>}<div className="wb-entry-actions"><button onClick={()=>setEditing({...e})}>编辑</button><button onClick={()=>removeEntry(e.id)}><Trash2 size={14}/> 删除</button></div></article>)}
   {!visible.length&&<div className="wb-empty"><BookOpen size={27}/><b>这里还没有条目</b><span>导入一本世界书，或亲手添加第一条设定。</span></div>}
  </main>
  <button className="wb-add" onClick={()=>setEditing({...emptyEntry(),scope})}><Plus size={20}/> 新增设定</button>
  {editing&&<div className="wb-modal-scrim" onClick={()=>setEditing(null)}><section className="wb-editor" onClick={e=>e.stopPropagation()}><header><b>{entries.some(e=>e.id===editing.id)?'编辑设定':'新增设定'}</b><button onClick={()=>setEditing(null)}><X size={19}/></button></header><label>条目名称<input value={editing.title} onChange={e=>setEditing({...editing,title:e.target.value})} placeholder="例如：宋祁的性格"/></label><label>设定内容<textarea rows={6} value={editing.content} onChange={e=>setEditing({...editing,content:e.target.value})} placeholder="写下需要注入聊天的设定"/></label><label>关键词<input value={editing.keys} onChange={e=>setEditing({...editing,keys:e.target.value})} placeholder="逗号分隔，留空时可设为始终启用"/></label><label>次级关键词<input value={editing.secondaryKeys} onChange={e=>setEditing({...editing,secondaryKeys:e.target.value})} placeholder="可选"/></label><div className="wb-two"><label>触发方式<select value={editing.trigger} onChange={e=>setEditing({...editing,trigger:e.target.value as Entry['trigger']})}><option value="always">始终启用</option><option value="keyword">关键词触发</option></select></label><label>注入位置<select value={editing.position} onChange={e=>setEditing({...editing,position:e.target.value as Entry['position']})}><option value="after">提示词之后</option><option value="before">提示词之前</option></select></label></div><div className="wb-two"><label>分类<input value={editing.category} onChange={e=>setEditing({...editing,category:e.target.value})} placeholder="可留空"/></label><label>书名<input value={editing.bookName} onChange={e=>setEditing({...editing,bookName:e.target.value})} placeholder="可留空"/></label></div><label>归属<select value={editing.scope} onChange={e=>setEditing({...editing,scope:e.target.value as Entry['scope'],contacts:e.target.value==='global'?[]:editing.contacts})}><option value="global">全局</option><option value="contact">联系人</option></select></label>{editing.scope==='contact'&&<div className="wb-contact-bindings"><b>绑定联系人</b><span>只有选中的联系人聊天时，才会注入这条设定。</span>{contactOptions.length?contactOptions.map(contact=><label key={contact.id}><input type="checkbox" checked={editing.contacts.includes(contact.id)} onChange={e=>setEditing({...editing,contacts:e.target.checked?[...editing.contacts,contact.id]:editing.contacts.filter(id=>id!==contact.id)})}/>{contact.name}</label>):<small>还没有联系人，请先到联系人页面添加。</small>}</div>}<footer><button onClick={()=>setEditing(null)}>取消</button><button className="primary" onClick={saveEdit}><Check size={16}/> 保存设定</button></footer></section></div>}
  {toast&&<div className="wb-toast">{toast}</div>}
 </div>
}
