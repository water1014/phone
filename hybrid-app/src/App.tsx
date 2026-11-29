import { useEffect, useMemo, useState } from 'react';
import {
  Album, ArrowLeft, Bell, CalendarDays, ChevronRight, CircleUserRound,
  Clock3, FileText, Heart, Home, Image, Menu, MessageCircle, Music2,
  Plus, Send, Settings2, Sparkles, X, Users, BookOpen, Wallet,
  Smile, Activity, Bookmark, Gamepad2, Palette, Puzzle, Package,
  Camera, WandSparkles
} from 'lucide-react';
import type { LucideIcon } from 'lucide-react';
import { getRuntimeInfo } from './native';

type Page = 'home' | 'chat' | 'memory' | 'diary' | 'more';
type Message = { id: number; role: 'assistant' | 'user'; text: string; time: string };
type DrawerItem = { title: string; icon: LucideIcon; page?: Page; desc?: string };

const drawerGroups: { title: string; items: DrawerItem[] }[] = [
  { title: '聊天与关系', items: [
    { title: '聊天', icon: MessageCircle, page: 'chat' },
    { title: '联系人', icon: Users }, { title: '记忆', icon: Heart, page: 'memory' },
    { title: '世界书', icon: BookOpen }, { title: '动态', icon: Sparkles }
  ]},
  { title: '生活与记录', items: [
    { title: '日记', icon: FileText, page: 'diary' },
    { title: '日程', icon: CalendarDays }, { title: '记账', icon: Wallet },
    { title: '心情', icon: Smile }, { title: '健康', icon: Activity }
  ]},
  { title: '内容与收藏', items: [
    { title: '相册', icon: Image }, { title: '表情包', icon: Smile },
    { title: '一起听', icon: Music2 }, { title: '仓库', icon: Package },
    { title: '收藏', icon: Bookmark }, { title: '游戏', icon: Gamepad2 },
    { title: '生图室', icon: WandSparkles }
  ]},
  { title: '系统与扩展', items: [
    { title: 'MCP', icon: Puzzle }, { title: '美化', icon: Palette },
    { title: '设置', icon: Settings2 }
  ]}
];

const initialMessages: Message[] = [
  { id: 1, role: 'assistant', text: '今天也想把一些小小的日常，认真地收藏起来。', time: '21:08' },
  { id: 2, role: 'user', text: '那我们从今天开始吧。', time: '21:09' },
  { id: 3, role: 'assistant', text: '好呀。今天发生的事情、突然想到的话，还有想一起完成的愿望，都可以慢慢放进小窝。', time: '21:09' }
];

function readMessages(): Message[] {
  try {
    const raw = localStorage.getItem('xiaowo.hybrid.messages.v1');
    return raw ? JSON.parse(raw) as Message[] : initialMessages;
  } catch { return initialMessages; }
}

function App() {
  const [page, setPage] = useState<Page>('home');
  const [drawer, setDrawer] = useState(false);
  const [messages, setMessages] = useState<Message[]>(readMessages);
  const [draft, setDraft] = useState('');
  const [runtime, setRuntime] = useState('正在连接 Android');
  const [toast, setToast] = useState('');
  const [bio, setBio] = useState(localStorage.getItem('xiaowo.bio') ?? '把平凡的日子，过成值得收藏的片段。');
  const [quote, setQuote] = useState(localStorage.getItem('xiaowo.quote') ?? '愿我们总有话说，也总有时间慢慢说。');

  useEffect(() => { getRuntimeInfo().then(info => setRuntime(info.available ? 'Android 原生模式' : '网页预览模式')); }, []);
  useEffect(() => { localStorage.setItem('xiaowo.hybrid.messages.v1', JSON.stringify(messages)); }, [messages]);
  const pageTitle = useMemo(() => page === 'home' ? '小窝' : page === 'more' ? '全部功能' : ({chat:'聊天',memory:'记忆',diary:'日记'} as const)[page], [page]);

  function notify(message: string) {
    setToast(message);
    window.setTimeout(() => setToast(''), 2200);
  }
  function sendMessage() {
    const text = draft.trim();
    if (!text) return;
    const time = new Date().toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit', hour12: false });
    setMessages(old => [...old, { id: Date.now(), role: 'user', text, time }]);
    setDraft('');
    notify('消息已保存在本机，AI 服务将在下一阶段接入。');
  }
  function openItem(item: DrawerItem) {
    setDrawer(false);
    if (item.page) setPage(item.page);
    else notify(`${item.title}页面正在从 Flutter 版本迁移`);
  }

  return <div className="app-frame">
    <header className="topbar">
      <button className="icon-button" onClick={() => page === 'home' ? setDrawer(true) : setPage('home')} aria-label={page === 'home' ? '打开侧栏' : '返回'}>
        {page === 'home' ? <Menu size={21}/> : <ArrowLeft size={22}/>}
      </button>
      <div className="topbar-title">{pageTitle}</div>
      <button className="icon-button" onClick={() => notify('暂时没有新通知')} aria-label="通知"><Bell size={19}/></button>
    </header>

    <main className="page-content">
      {page === 'home' && <section className="home-page">
        <div className="home-date"><span>OUR EVERYDAY</span><span>{new Date().toLocaleDateString('zh-CN',{year:'numeric',month:'long',day:'numeric',weekday:'long'})}</span></div>
        <div className="profile-card">
          <div className="profile-avatar">祁</div>
          <div className="profile-info"><div className="profile-kicker">YOUR COMPANION</div><h1>宋祁</h1><p>{bio}</p></div>
          <button className="edit-profile" onClick={() => {const next=window.prompt('写一句介绍',bio);if(next!==null){setBio(next);localStorage.setItem('xiaowo.bio',next);}}}>编辑</button>
        </div>
        <div className="together-panel">
          <div><span className="small-label">相伴的日子</span><div className="days-line"><strong>{Math.max(0,Math.floor((Date.now()-new Date('2026-10-28T00:00:00').getTime())/86400000))}</strong><span>天</span></div></div>
          <div className="since-date"><Heart size={15}/><span>始于 2026.10.28</span></div>
        </div>
        <div className="stats-row">
          <button onClick={() => setPage('memory')}><strong>0</strong><span>条记忆</span></button>
          <button onClick={() => setPage('diary')}><strong>0</strong><span>篇日记</span></button>
          <button onClick={() => notify('相册正在迁移')}><strong>0</strong><span>张照片</span></button>
        </div>
        <div className="home-section-title"><div><span className="section-en">A LITTLE UPDATE</span><h2>最近的日常</h2></div><button onClick={() => setPage('chat')}>去聊天 <ChevronRight size={15}/></button></div>
        <div className="home-two-col">
          <button className="weather-card" onClick={() => notify('天气服务稍后接入')}><span className="card-overline">TODAY'S WEATHER</span><div className="weather-main"><span>--°</span><Sparkles size={21}/></div><p>天气暂不可用</p><small>愿今天也是舒服的一天</small></button>
          <button className="recent-card" onClick={() => setPage('chat')}><span className="card-overline">RECENT MESSAGE</span><div className="recent-avatar">祁</div><p>{messages[messages.length-1]?.text ?? '还没有新的消息'}</p><small>{messages[messages.length-1]?.time ?? '去聊一聊'} · 宋祁</small></button>
        </div>
        <div className="home-section-title quote-heading"><div><span className="section-en">WORDS TO KEEP</span><h2>留下一句话</h2></div><button onClick={() => {const next=window.prompt('写下一句想收藏的话',quote);if(next!==null){setQuote(next);localStorage.setItem('xiaowo.quote',next);}}}>编辑 <ChevronRight size={15}/></button></div>
        <div className="quote-card"><span>“</span><p>{quote}</p><small>一段想被记住的话</small></div>
        <div className="home-section-title"><div><span className="section-en">LITTLE MOMENTS</span><h2>最近的记录</h2></div><button onClick={() => setPage('diary')}>打开日记 <ChevronRight size={15}/></button></div>
        <button className="diary-preview" onClick={() => setPage('diary')}><div className="diary-date"><strong>{new Date().getDate()}</strong><span>{new Date().toLocaleDateString('zh-CN',{month:'long'})}</span></div><div><b>今天也可以写点什么</b><p>把生活里的小事，留在这一页。</p></div><ChevronRight size={18}/></button>
      </section>}

      {page === 'chat' && <section className="chat-page">
        <div className="chat-intro"><div className="avatar">祁</div><div><b>宋祁</b><p>我们的私人对话</p></div><button className="chat-more" onClick={() => notify('聊天设置正在迁移')}>设置</button></div>
        <div className="message-list"><div className="date-chip">今天</div>
          {messages.map(message => <div key={message.id} className={`message-row ${message.role}`}>
            {message.role === 'assistant' && <div className="message-avatar">祁</div>}
            <div className="message-body"><div className="bubble">{message.text}</div><time>{message.time}</time></div>
          </div>)}
        </div>
        <div className="composer"><button className="composer-plus" onClick={() => notify('附件与更多工具正在迁移')}><Plus size={21}/></button><input value={draft} onChange={event => setDraft(event.target.value)} onKeyDown={event => { if (event.key === 'Enter') sendMessage(); }} placeholder="说点什么…" /><button className="send-button" onClick={sendMessage}><Send size={18}/></button></div>
      </section>}

      {page === 'memory' && <section className="simple-page"><span className="section-en">OUR LITTLE ARCHIVE</span><h1>记忆</h1><p>重要的人、说过的话和共同经历，都会在这里被好好保存。</p><button className="outline-action" onClick={() => notify('记忆列表和编辑器正在迁移')}>添加记忆 <Plus size={16}/></button></section>}
      {page === 'diary' && <section className="simple-page"><span className="section-en">A PAGE FOR TODAY</span><h1>日记</h1><p>长日记、拍立得、留言板和句子收藏，沿用 Flutter 版的内容结构继续迁移。</p><button className="outline-action" onClick={() => notify('日记编辑器正在迁移')}>写一篇日记 <Plus size={16}/></button></section>}
      {page === 'more' && <section className="more-page"><span className="section-en">YOUR SPACE</span><h1>全部功能</h1>{drawerGroups.map(group=><div className="more-group" key={group.title}><h2>{group.title}</h2>{group.items.map(item=><button className="more-item" key={item.title} onClick={()=>openItem(item)}><item.icon size={19}/><span>{item.title}</span><ChevronRight size={17}/></button>)}</div>)}</section>}
    </main>

    {drawer && <div className="drawer-scrim" onClick={() => setDrawer(false)}><aside className="drawer" onClick={event => event.stopPropagation()}>
      <div className="drawer-head"><div className="drawer-avatar">祁</div><div><b>小窝</b><small>把我们的日常认真收好</small></div><button className="icon-button" onClick={() => setDrawer(false)}><X size={19}/></button></div>
      <button className="drawer-home" onClick={() => {setPage('home');setDrawer(false);}}><Home size={18}/>首页<ChevronRight size={16}/></button>
      {drawerGroups.map(group=><div className="drawer-group" key={group.title}><div className="drawer-group-title">{group.title}</div>{group.items.map(item=><button className="drawer-item" key={item.title} onClick={() => openItem(item)}><item.icon size={18}/><span>{item.title}</span><ChevronRight size={15}/></button>)}</div>)}
      <div className="drawer-status"><span className="status-dot"/>{runtime}</div>
    </aside></div>}
    {toast && <div className="toast">{toast}</div>}
  </div>;
}

export { App };
