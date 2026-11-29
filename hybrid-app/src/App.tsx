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

type Page = 'home' | 'chat' | 'chatSettings' | 'beautify' | 'memory' | 'diary' | 'more';
type Message = { id: number; role: 'assistant' | 'user'; text: string; time: string };
type ChatPrefs = { showAvatar:boolean; showName:boolean; showTime:boolean; compact:boolean; showReasoning:boolean; showBubbles:boolean; replyLayout:'whole'|'split'; partnerName:string; myName:string; customCss:string };
const defaultChatPrefs: ChatPrefs = { showAvatar:false, showName:true, showTime:true, compact:true, showReasoning:true, showBubbles:true, replyLayout:'whole', partnerName:'宋祁', myName:'我', customCss:'' };
function readChatPrefs(): ChatPrefs { try { return { ...defaultChatPrefs, ...JSON.parse(localStorage.getItem('xiaowo.chat.prefs.v1') || '{}') }; } catch { return defaultChatPrefs; } }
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
  const [chatPrefs, setChatPrefs] = useState<ChatPrefs>(readChatPrefs);
  const [cssDraft, setCssDraft] = useState(chatPrefs.customCss);
  const [runtime, setRuntime] = useState('正在连接 Android');
  const [toast, setToast] = useState('');
  const [bio, setBio] = useState(localStorage.getItem('xiaowo.bio') ?? '把平凡的日子，过成值得收藏的片段。');
  const [quote, setQuote] = useState(localStorage.getItem('xiaowo.quote') ?? '愿我们总有话说，也总有时间慢慢说。');

  useEffect(() => { getRuntimeInfo().then(info => setRuntime(info.available ? 'Android 原生模式' : '网页预览模式')); }, []);
  useEffect(() => { localStorage.setItem('xiaowo.hybrid.messages.v1', JSON.stringify(messages)); }, [messages]);
  useEffect(() => { localStorage.setItem('xiaowo.chat.prefs.v1', JSON.stringify(chatPrefs)); }, [chatPrefs]);
  const pageTitle = useMemo(() => ({home:'小窝',more:'全部功能',chat:'聊天',chatSettings:'聊天设置',beautify:'聊天美化',memory:'记忆',diary:'日记'} as const)[page], [page]);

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
      <button className="icon-button" onClick={() => page === 'home' ? setDrawer(true) : setPage(page === 'beautify' ? 'chatSettings' : page === 'chatSettings' ? 'chat' : 'home')} aria-label={page === 'home' ? '打开侧栏' : '返回'}>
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
        <div className="chat-intro">{chatPrefs.showAvatar && <div className="avatar">祁</div>}<div><b>{chatPrefs.partnerName}</b><p>我们的私人对话</p></div><button className="chat-more" onClick={() => setPage('chatSettings')}>更多设置</button></div>
        <div className="message-list" id="chat"><div className="date-chip">今天</div>
          {messages.map(message => <div key={message.id} className={"message-row mes " + message.role + ((!chatPrefs.showBubbles && message.role === 'assistant') ? ' bubbleless' : '') + (chatPrefs.compact ? ' compact' : '')} data-is-user={message.role === 'user' ? 'true' : 'false'}>
            {message.role === 'assistant' && chatPrefs.showAvatar && <div className="message-avatar">祁</div>}
            <div className="message-body mes_block">{message.role === 'assistant' && chatPrefs.showName && <span className="message-name">{chatPrefs.partnerName}</span>}<div className={(chatPrefs.showBubbles || message.role === 'user' ? 'bubble' : 'plain-message') + ' mes_text'}>{chatPrefs.replyLayout === 'split' && message.role === 'assistant' ? message.text.split(/\n+/).filter(Boolean).map((part,i)=><p key={i}>{part}</p>) : message.text}</div>{chatPrefs.showTime && <time>{message.time}</time>}</div>
          </div>)}
        </div>
        <div className="composer"><button className="composer-plus" onClick={() => notify('附件与更多工具正在迁移')}><Plus size={21}/></button><input value={draft} onChange={event => setDraft(event.target.value)} onKeyDown={event => { if (event.key === 'Enter') sendMessage(); }} placeholder="说点什么…" /><button className="send-button" onClick={sendMessage}><Send size={18}/></button></div>
      </section>}

      {page === 'chatSettings' && <section className="chat-settings-page"><span className="section-en">CHAT PREFERENCES</span><h1>聊天设置</h1><p className="settings-lead">把聊天调整成舒服的样子</p>
        <div className="settings-card"><div className="settings-card-title">消息外观</div>
          <label className="setting-row"><span><b>显示头像</b><small>关闭后消息贴近左右边缘，不留头像空位</small></span><input type="checkbox" checked={chatPrefs.showAvatar} onChange={e=>setChatPrefs(p=>({...p,showAvatar:e.target.checked}))}/></label>
          <label className="setting-row"><span><b>显示对方昵称</b><small>在对方消息上方显示昵称</small></span><input type="checkbox" checked={chatPrefs.showName} onChange={e=>setChatPrefs(p=>({...p,showName:e.target.checked}))}/></label>
          <label className="setting-row"><span><b>显示聊天气泡</b><small>关闭后只隐藏对方气泡，自己的气泡保持不变</small></span><input type="checkbox" checked={chatPrefs.showBubbles} onChange={e=>setChatPrefs(p=>({...p,showBubbles:e.target.checked}))}/></label>
          <label className="setting-row"><span><b>显示消息时间</b><small>在消息下方标记发送时间</small></span><input type="checkbox" checked={chatPrefs.showTime} onChange={e=>setChatPrefs(p=>({...p,showTime:e.target.checked}))}/></label>
          <label className="setting-row"><span><b>连续消息紧凑排列</b><small>减少同一方连续发送消息的间距</small></span><input type="checkbox" checked={chatPrefs.compact} onChange={e=>setChatPrefs(p=>({...p,compact:e.target.checked}))}/></label>
          <label className="setting-row"><span><b>显示思考过程</b><small>后续接入模型后以折叠方式呈现</small></span><input type="checkbox" checked={chatPrefs.showReasoning} onChange={e=>setChatPrefs(p=>({...p,showReasoning:e.target.checked}))}/></label>
        </div>
        <div className="settings-card"><div className="settings-card-title">聊天排版</div><div className="setting-choice"><button className={chatPrefs.replyLayout==='whole'?'selected':''} onClick={()=>setChatPrefs(p=>({...p,replyLayout:'whole'}))}>整段显示</button><button className={chatPrefs.replyLayout==='split'?'selected':''} onClick={()=>setChatPrefs(p=>({...p,replyLayout:'split'}))}>按段落拆分</button></div>
          <label className="setting-row"><span><b>对方昵称</b><small>聊天顶部与消息标签使用</small></span><input className="setting-text" value={chatPrefs.partnerName} onChange={e=>setChatPrefs(p=>({...p,partnerName:e.target.value}))}/></label>
          <label className="setting-row"><span><b>我的昵称</b></span><input className="setting-text" value={chatPrefs.myName} onChange={e=>setChatPrefs(p=>({...p,myName:e.target.value}))}/></label>
        </div>
        <button className="beautify-entry" onClick={()=>{setCssDraft(chatPrefs.customCss);setPage('beautify')}}><span><b>聊天美化工作台</b><small>导入糯米机 CSS 主题，实时应用到聊天界面</small></span><ChevronRight size={18}/></button>
      </section>}
      {page === 'beautify' && <section className="chat-settings-page"><span className="section-en">CHAT BEAUTIFY STUDIO</span><h1>聊天美化工作台</h1><p className="settings-lead">直接使用 CSS，不需要 JSON 配置。</p>
        <div className="settings-card"><div className="settings-card-title">实时预览</div><div className="beautify-preview"><div className="preview-bubble partner">你好，今天过得怎么样？</div><div className="preview-bubble mine">还不错，想和你聊聊。</div></div></div>
        <div className="settings-card"><div className="settings-card-title">自定义 CSS</div><textarea className="css-editor" value={cssDraft} onChange={e=>setCssDraft(e.target.value)} placeholder="/* 粘贴糯米机聊天美化 CSS */" spellCheck={false}/><button className="save-css" onClick={()=>{setChatPrefs(p=>({...p,customCss:cssDraft}));notify('CSS 主题已保存并应用');}}>保存并应用</button></div><p className="settings-note">主题保存在本机，不会覆盖聊天记录。</p>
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
    {chatPrefs.customCss && <style>{chatPrefs.customCss}</style>}
    {toast && <div className="toast">{toast}</div>}
  </div>;
}

export { App };
