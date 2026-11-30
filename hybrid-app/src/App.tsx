import { useEffect, useMemo, useRef, useState } from 'react';
import {
  Activity, ArrowLeft, BookOpen, Bookmark, CalendarDays, Camera, ChevronRight, Home,
  FileText, Gamepad2, Heart, Image, Menu, MessageCircle, Music2, Package,
  Palette, Puzzle, Settings2, SlidersHorizontal, Smile, Sparkles, UserRound, Users, Wallet, WandSparkles, X
} from 'lucide-react';
import type { LucideIcon } from 'lucide-react';
import { App as CapacitorApp } from '@capacitor/app';
import { ChatPage } from './pages/ChatPage';
import { ChatSettingsPage } from './pages/ChatSettingsPage';
import { ChatBeautifyPage } from './pages/ChatBeautifyPage';
import { ChatApiSettingsPage } from './pages/ChatApiSettingsPage';
import { MemoryPage } from './pages/MemoryPage';
import { ConversationArchivePage } from './pages/ConversationArchivePage';
import { WorldbookPage } from './pages/WorldbookPage';
import { ContactsPage } from './pages/ContactsPage';
import { DiaryPage } from './pages/DiaryPage';
import { SettingsPage } from './pages/SettingsPage';
import { PromptManagerPage } from './pages/PromptManagerPage';
import { upsertChatWindow } from './pages/chatStore';
import { loadChatMemories } from './pages/chatMemory';

type Page = 'home' | 'chat' | 'chatArchive' | 'chatSettings' | 'chatBeauty' | 'chatApi' | 'diary' | 'settings' | 'promptManager' | 'memory' | 'worldbook' | 'contacts' | 'more';
type Message = { text: string; time: string };
type Diary = { date: string; text: string };
type NavItem = { title: string; id: Page | string; icon: LucideIcon };
const groups: { title: string; items: NavItem[] }[] = [
  { title: '聊天与关系', items: [
    { title: '聊天', id: 'chat', icon: MessageCircle }, { title: '联系人', id: 'contacts', icon: Users },
    { title: '记忆', id: 'memory', icon: Heart }, { title: '世界书', id: 'worldbook', icon: BookOpen },
    { title: '动态', id: 'moments', icon: Sparkles }
  ]},
  { title: '生活与记录', items: [
    { title: '日记', id: 'diary', icon: FileText }, { title: '日程', id: 'calendar', icon: CalendarDays },
    { title: '记账', id: 'ledger', icon: Wallet }, { title: '心情', id: 'mood', icon: Smile },
    { title: '健康', id: 'health', icon: Activity }
  ]},
  { title: '内容与收藏', items: [
    { title: '相册', id: 'album', icon: Image }, { title: '表情包', id: 'stickers', icon: Smile },
    { title: '一起听', id: 'music', icon: Music2 }, { title: '仓库', id: 'workspace', icon: Package },
    { title: '收藏', id: 'favorite', icon: Bookmark }, { title: '游戏', id: 'game', icon: Gamepad2 },
    { title: '生图室', id: 'imageStudio', icon: WandSparkles }
  ]},
  { title: '系统与扩展', items: [
    { title: 'MCP', id: 'mcp', icon: Puzzle }, { title: '美化', id: 'beautify', icon: Palette },
    { title: '设置', id: 'settings', icon: Settings2 }
  ]}
];
const read = (key:string, fallback:string) => localStorage.getItem(key) ?? fallback;
const readList = <T,>(key:string, fallback:T[]):T[] => { try { const v=localStorage.getItem(key); return v?JSON.parse(v):fallback; } catch { return fallback; } };
const defaultMessages:Message[] = [];
function readHomeMessages():Message[]{return readList<any>('xw_home_messages',defaultMessages).map(m=>({text:String(m.text??m.content??''),time:String(m.time??m.date??'')})).slice(0,3);}
function readLatestDiary():Diary|null{try{const raw=localStorage.getItem('xw_home_latest_diary');if(!raw)return null;const m=JSON.parse(raw);return {date:String(m.date??m.time??''),text:String(m.text??m.content??m.body??'')};}catch{return null;}}
function HomeCard({children,className='',onClick}:{children:React.ReactNode;className?:string;onClick?:()=>void}) {
  return <section className={'home-card '+className} onClick={onClick}>{children}</section>;
}
function App() {
  const [page,setPageState]=useState<Page>('home');
  const pageStackRef=useRef<Page[]>([]);
  const goBackRef=useRef<()=>void>(()=>{});
  const [conversationId,setConversationId]=useState(()=>read('xiaowo.chat.activeConversation.v1','hybrid-main'));
  const [drawer,setDrawer]=useState(false);
  const [now,setNow]=useState(new Date());
  const [bio,setBio]=useState(read('xw_bio',''));
  const [quote,setQuote]=useState(read('xw_quote',''));
  const [since,setSince]=useState(read('xw_loveDate','2026-10-28'));
  const [messages]=useState<Message[]>(readHomeMessages);
  const [diary,setDiary]=useState<Diary|null>(()=>{const rows=readList<any>('xiaowo.diary.entries.v1',[]);const latest=[...rows].sort((a,b)=>String(b.date||'').localeCompare(String(a.date||'')))[0];return latest?{date:String(latest.date||''),text:String(latest.title||latest.body||'')}:readLatestDiary()});
  const memoryRecords=loadChatMemories();
  const memoryCount=localStorage.getItem('xiaowo.chat.longTermMemories.v1')!==null?memoryRecords.filter(item=>!item.pending).length:Number(read('xw_home_memory_count','0'));
  const [diaryCount,setDiaryCount]=useState(()=>{const rows=readList<any>('xiaowo.diary.entries.v1',[]);return rows.length||Number(read('xw_home_diary_count','0'))});
  const [photoCount]=useState(Number(read('xw_home_photo_count','0')));
  const [avatar]=useState(read('xw_ava_his',''));
  const [toast,setToast]=useState('');
  const [editKind,setEditKind]=useState<'bio'|'quote'|'since'|null>(null);
  const [editDraft,setEditDraft]=useState('');
  useEffect(()=>{const timer=window.setInterval(()=>setNow(new Date()),20000);const updateDiary=(ev:Event)=>{const rows=(ev as CustomEvent<any[]>).detail||[];setDiaryCount(rows.length);const latest=[...rows].sort((a,b)=>String(b.date||'').localeCompare(String(a.date||'')))[0];setDiary(latest?{date:String(latest.date||''),text:String(latest.title||latest.body||'')}:null)};window.addEventListener('xiaowo:diary-updated',updateDiary);return()=>{window.clearInterval(timer);window.removeEventListener('xiaowo:diary-updated',updateDiary)};},[]);
  const days=useMemo(()=>{const d=new Date(since+'T00:00:00');return Number.isNaN(d.getTime())?'—':Math.max(0,Math.floor((new Date().setHours(0,0,0,0)-d.getTime())/86400000));},[since,now]);
  const title=({home:'小窝',chat:'聊天',chatArchive:'聊天窗口',chatSettings:'聊天设置',chatBeauty:'聊天美化',chatApi:'聊天接口',diary:'日记',settings:'设置',promptManager:'提示词管理',memory:'记忆',worldbook:'世界书',contacts:'联系人',more:'全部功能'} as Record<Page,string>)[page];
  function toastMsg(s:string){setToast(s);window.setTimeout(()=>setToast(''),2100);}
  function navigateTo(next:Page){
    if(next===page)return;
    pageStackRef.current.push(page);
    setPageState(next);
  }
  function goBack(){
    if(drawer){setDrawer(false);return;}
    if(editKind){setEditKind(null);return;}
    const previous=pageStackRef.current.pop();
    if(previous){setPageState(previous);return;}
    if(page!=='home'){setPageState('home');return;}
    toastMsg('已经在首页啦');
  }
  goBackRef.current=goBack;
  useEffect(()=>{
    let active=true;
    let listener:{remove:()=>Promise<void>}|undefined;
    CapacitorApp.addListener('backButton',()=>goBackRef.current())
      .then(handle=>{if(active)listener=handle;else void handle.remove();})
      .catch(()=>{});
    return()=>{active=false;if(listener)void listener.remove();};
  },[]);
  function edit(kind:'bio'|'quote'|'since'){
    setEditKind(kind);
    setEditDraft(kind==='bio'?bio:kind==='quote'?quote:since);
  }
  function saveEdit(){
    if(!editKind)return;
    const value=editDraft.trim();
    if(editKind==='since'&&value&&Number.isNaN(Date.parse(value))){toastMsg('日期请使用 YYYY-MM-DD 格式');return;}
    const key=editKind==='bio'?'xw_bio':editKind==='quote'?'xw_quote':'xw_loveDate';
    if(value)localStorage.setItem(key,value);else localStorage.removeItem(key);
    if(editKind==='bio')setBio(value);
    else if(editKind==='quote')setQuote(value);
    else setSince(value||'2026-10-28');
    setEditKind(null);
  }
  function navigate(id:string){
    setDrawer(false);
    if(['home','chat','diary','settings','memory','worldbook','contacts','more'].includes(id))navigateTo(id as Page);
    else toastMsg('这个页面稍后按 Flutter 原版继续迁移');
  }
  const clock=now.toLocaleTimeString('zh-CN',{hour:'2-digit',minute:'2-digit',hour12:false});
  const dateText=now.toLocaleDateString('zh-CN',{year:'numeric',month:'long',day:'numeric'});
  const weekday=['星期日','星期一','星期二','星期三','星期四','星期五','星期六'][now.getDay()];
  return <div className="app-shell">
    {page==='promptManager' ? <PromptManagerPage onBack={()=>navigateTo('settings')}/> : page==='settings' ? <SettingsPage onBack={()=>navigateTo('home')} onOpenApi={()=>navigateTo('chatApi')} onOpenContacts={()=>navigateTo('contacts')} onOpenWorldbook={()=>navigateTo('worldbook')} onOpenMemory={()=>navigateTo('memory')} onOpenChatSettings={()=>navigateTo('chatSettings')} onOpenBeautify={()=>navigateTo('chatBeauty')} onOpenPrompts={()=>navigateTo('promptManager')}/> : page==='diary' ? <DiaryPage onBack={()=>navigateTo('home')}/> : page==='memory' ? <MemoryPage onBack={()=>navigateTo('home')}/> : page==='worldbook' ? <WorldbookPage onBack={()=>navigateTo('home')}/> : page==='contacts' ? <ContactsPage onBack={()=>navigateTo('home')} onOpenChat={(contactId)=>{const id=contactId==='songqi'?'hybrid-main':'contact-'+contactId;localStorage.setItem('xiaowo.chat.activeConversation.v1',id);setConversationId(id);navigateTo('chat')}}/> : page==='chatArchive' ? <ConversationArchivePage onBack={()=>navigateTo('chat')} onOpenConversation={(id)=>{localStorage.setItem('xiaowo.chat.activeConversation.v1',id);setConversationId(id);navigateTo('chat')}}/> : page==='chatSettings' ? <ChatSettingsPage onBack={()=>navigateTo('chat')} onOpenBeautify={()=>navigateTo('chatBeauty')} onOpenContacts={()=>navigateTo('contacts')} onOpenApi={()=>navigateTo('chatApi')}/> : page==='chatBeauty' ? <ChatBeautifyPage onBack={()=>navigateTo('chatSettings')}/> : page==='chatApi' ? <ChatApiSettingsPage onBack={()=>navigateTo('chatSettings')}/> : page==='chat' ? <ChatPage conversationId={conversationId} onOpenDrawer={()=>setDrawer(true)} onOpenSettings={()=>navigateTo('chatSettings')} onOpenArchive={()=>navigateTo('chatArchive')} onCreateConversation={()=>{const id='conversation_'+Date.now();localStorage.setItem('xiaowo.chat.activeConversation.v1',id);upsertChatWindow({id,title:'新聊天'});setConversationId(id);navigateTo('chat')}}/> : <main className="page-scroll">
      <div className="page-inner">
        <header className="home-topbar">
          <button className="square-button" aria-label="打开侧栏" onClick={()=>setDrawer(true)}><Menu size={19}/></button>
          {page==='home'?<div className="clock-block"><strong>{clock}</strong><span>{dateText}<br/>{weekday}</span></div>:<div className="inner-page-title"><button className="back-button" onClick={()=>navigateTo('home')}><ArrowLeft size={19}/></button>{title}</div>}
        </header>
        {page==='home'&&<div className="home-dashboard">
          <HomeCard className="profile-card">
            <div className="profile-avatar">{avatar?<img src={avatar} alt="宋祁头像"/>:<UserRound size={22}/>}</div>
            <div className="profile-info">
              <div className="profile-name">宋祁 &amp; 我 <span className="verified">✓</span></div>
              <div className="profile-handle">@xiaowo</div>
              {bio?<p className="profile-bio" onClick={()=>edit('bio')}>{bio}</p>:<button className="add-text" onClick={()=>edit('bio')}>+ 写一句介绍</button>}
              <button className="together-date" onClick={()=>edit('since')}>第 {days} 天　·　从 {since} 开始</button>
            </div>
          </HomeCard>
          <div className="stats-row">
            <div><strong>{days}</strong><span>天</span></div><div><strong>{memoryCount}</strong><span>记忆</span></div><div><strong>{diaryCount}</strong><span>日记</span></div><div><strong>{photoCount}</strong><span>照片</span></div>
          </div>
          <div className="home-two-columns">
            <HomeCard className="info-card"><label>WEATHER</label><strong className="weather-value">--</strong><span className="muted-copy">天气暂不可用</span></HomeCard>
            <HomeCard className="info-card messages-card"><label>MESSAGES</label>{messages.length?messages.slice(0,3).map((m,i)=><div className="message-preview" key={i}><i/><span>{m.text}</span><time>{m.time}</time></div>):<span className="empty-copy">还没有消息</span>}</HomeCard>
          </div>
          <HomeCard className="quote-card">
            {quote?<p onClick={()=>edit('quote')}>{quote}</p>:<><span className="empty-copy">这句话还没写。</span><button className="add-text" onClick={()=>edit('quote')}>+ 写一句话</button></>}
            <div className="photo-placeholders"><div><Camera size={18}/></div><div><Camera size={18}/></div><div><Camera size={18}/></div></div>
          </HomeCard>
          {diary&&<HomeCard className="recent-diary" onClick={()=>navigate('diary')}><label>{diary.date}　·　最近写过</label><p>{diary.text}</p></HomeCard>}
        </div>}
        {page!=='home'&&<section className="empty-page"><span className="eyebrow">XIAOWO</span><h1>{title}</h1><p>页面框架已建立，接下来按旧 Flutter 版逐页重建。</p></section>}
      </div>
    </main>}
    {page==='home'&&<nav className="home-dock">
      <button className="active" onClick={()=>navigate('home')}><Home size={21}/>首页</button>
      <button onClick={()=>navigate('chat')}><MessageCircle size={19}/>聊天</button>
      <button onClick={()=>navigate('diary')}><BookOpen size={19}/>日记</button>
      <button onClick={()=>navigate('settings')}><SlidersHorizontal size={19}/>设置</button>
    </nav>}
    {drawer&&<div className="drawer-scrim" onClick={()=>setDrawer(false)}><aside className="side-drawer" onClick={e=>e.stopPropagation()}>
      <div className="drawer-head"><div className="drawer-mark">祁</div><div><b>小窝</b><span>和宋祁一起生活的地方</span></div><button onClick={()=>setDrawer(false)}><X size={19}/></button></div>
      <button className="drawer-home" onClick={()=>navigate('home')}>⌂　回到首页 <ChevronRight size={15}/></button>
      <div className="drawer-list">{groups.map(group=><section key={group.title}><h3>{group.title}</h3>{group.items.map(item=><button key={item.id} onClick={()=>navigate(item.id)} className={page===item.id?'selected':''}><item.icon size={18}/><span>{item.title}</span>{page===item.id?<i className="drawer-selected-dot"/>:<i className="drawer-trailing-space"/>}</button>)}</section>)}</div>
      <footer className="drawer-footer"><span className="drawer-footer-cloud">⌁</span><span>小窝 · Hybrid</span><span className="drawer-footer-right">侧边导航</span></footer>
    </aside></div>}
    {editKind&&<div className="dialog-scrim" onClick={()=>setEditKind(null)}><section className="edit-dialog" onClick={e=>e.stopPropagation()}><h2>{editKind==='bio'?'写一句介绍':editKind==='quote'?'留下一句话':'相伴起算日'}</h2>{editKind==='quote'?<textarea autoFocus rows={3} value={editDraft} placeholder="写一点想留下的内容" onChange={e=>setEditDraft(e.target.value)}/>:<input autoFocus value={editDraft} placeholder={editKind==='since'?'2026-10-28':'写一点想留下的内容'} onChange={e=>setEditDraft(e.target.value)}/>}<div className="dialog-actions"><button onClick={()=>setEditKind(null)}>取消</button><button className="save-action" onClick={saveEdit}>保存</button></div></section></div>}
    {toast&&<div className="toast-message">{toast}</div>}
  </div>;
}
export { App };
