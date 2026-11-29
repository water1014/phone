import { useEffect, useMemo, useState } from 'react';
import {
  Album, ArrowLeft, Bell, CalendarDays, ChevronRight, CircleUserRound,
  Clock3, FileText, Heart, Home, Image, Menu, MessageCircle, Music2,
  Plus, Send, Settings2, Sparkles, X
} from 'lucide-react';
import type { LucideIcon } from 'lucide-react';
import { getRuntimeInfo } from './native';

type Page = 'home' | 'chat' | 'memory' | 'diary' | 'more';
type Message = { id: number; role: 'assistant' | 'user'; text: string; time: string };

const navItems: { id: Page; label: string; icon: typeof Home }[] = [
  { id: 'home', label: '小窝', icon: Home },
  { id: 'chat', label: '聊天', icon: MessageCircle },
  { id: 'memory', label: '记忆', icon: Heart },
  { id: 'diary', label: '日记', icon: FileText },
  { id: 'more', label: '更多', icon: Menu }
];

const moreItems: { icon: LucideIcon; title: string; desc: string }[] = [
  { icon: Music2, title: '音乐', desc: '一起听喜欢的歌' },
  { icon: Image, title: '相册', desc: '收藏照片与瞬间' },
  { icon: CalendarDays, title: '日程', desc: '日历与安排' },
  { icon: Album, title: '世界书', desc: '设定与故事资料' },
  { icon: Settings2, title: '设置', desc: '外观、数据与连接' },
  { icon: CircleUserRound, title: '联系人', desc: '角色与个人资料' }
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
  } catch {
    return initialMessages;
  }
}

function Header({ title, onMenu, onBack, back }: {
  title: string; onMenu?: () => void; onBack?: () => void; back?: boolean;
}) {
  return <header className="topbar">
    <button className="icon-button" onClick={back ? onBack : onMenu} aria-label={back ? '返回' : '打开菜单'}>
      {back ? <ArrowLeft size={21}/> : <Menu size={21}/>}
    </button>
    <div className="topbar-title">{title}</div>
    <button className="icon-button" aria-label="通知"><Bell size={19}/></button>
  </header>;
}

function App() {
  const [page, setPage] = useState<Page>('home');
  const [drawer, setDrawer] = useState(false);
  const [messages, setMessages] = useState<Message[]>(readMessages);
  const [draft, setDraft] = useState('');
  const [runtime, setRuntime] = useState('正在连接 Android');
  const [toast, setToast] = useState('');

  useEffect(() => {
    getRuntimeInfo().then(info => setRuntime(info.available ? 'Android 原生模式' : '网页预览模式'));
  }, []);

  useEffect(() => {
    localStorage.setItem('xiaowo.hybrid.messages.v1', JSON.stringify(messages));
  }, [messages]);

  const pageTitle = useMemo(() => navItems.find(item => item.id === page)?.label ?? '小窝', [page]);

  function notify(message: string) {
    setToast(message);
    window.setTimeout(() => setToast(''), 2200);
  }

  function sendMessage() {
    const text = draft.trim();
    if (!text) return;
    const now = new Date();
    const time = now.toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit', hour12: false });
    setMessages(old => [...old, { id: Date.now(), role: 'user', text, time }]);
    setDraft('');
    notify('消息已保存在本机。AI 接口将在聊天模块接入。');
  }

  return <div className="app-frame">
    <div className="ambient ambient-one" />
    <div className="ambient ambient-two" />
    <Header title={page === 'home' ? '我们的日常' : pageTitle} onMenu={() => setDrawer(true)} />
    <main className="page-content">
      {page === 'home' && <section className="home-page">
        <div className="greeting-row">
          <div>
            <p className="eyebrow">MONDAY, NOVEMBER 30</p>
            <h1>留一点时间，<br/>给彼此。</h1>
            <p className="muted">这里是只属于我们的小小空间。</p>
          </div>
          <div className="sun-mark"><Sparkles size={25}/></div>
        </div>
        <div className="relationship-card">
          <div className="relationship-top"><span>TOGETHER</span><Heart size={16}/></div>
          <div className="days-number">34 <small>days</small></div>
          <div className="relationship-foot"><span>从 2026 年 10 月 28 日开始</span><span>♡</span></div>
        </div>
        <div className="section-heading"><h2>继续我们的故事</h2><button onClick={() => setPage('more')}>全部 <ChevronRight size={15}/></button></div>
        <div className="quick-grid">
          <button className="quick-card chat-card" onClick={() => setPage('chat')}><span className="quick-icon"><MessageCircle size={19}/></span><b>聊天</b><small>说说今天的事</small></button>
          <button className="quick-card memory-card" onClick={() => setPage('memory')}><span className="quick-icon"><Heart size={19}/></span><b>记忆</b><small>把重要的留下</small></button>
          <button className="quick-card diary-card" onClick={() => setPage('diary')}><span className="quick-icon"><FileText size={19}/></span><b>日记</b><small>写下生活片段</small></button>
          <button className="quick-card calendar-card" onClick={() => notify('日程模块正在搭建')}><span className="quick-icon"><CalendarDays size={19}/></span><b>日程</b><small>安排接下来的日子</small></button>
        </div>
        <div className="today-note"><div className="note-icon"><Clock3 size={18}/></div><div><b>今天的小提醒</b><p>慢慢来，重要的事情值得好好记录。</p></div><ChevronRight size={17}/></div>
      </section>}

      {page === 'chat' && <section className="chat-page">
        <div className="chat-intro"><div className="avatar">祁</div><div><b>宋祁</b><p>我们的私人对话</p></div><span className="online-dot"/></div>
        <div className="message-list">
          <div className="date-chip">今天</div>
          {messages.map(message => <div key={message.id} className={`message-row ${message.role}`}>
            {message.role === 'assistant' && <div className="message-avatar">祁</div>}
            <div className="message-body"><div className="bubble">{message.text}</div><time>{message.time}</time></div>
          </div>)}
        </div>
        <div className="composer"><button className="composer-plus" onClick={() => notify('附件与更多工具稍后接入')}><Plus size={21}/></button><input value={draft} onChange={event => setDraft(event.target.value)} onKeyDown={event => { if (event.key === 'Enter') sendMessage(); }} placeholder="说点什么…" /><button className="send-button" onClick={sendMessage}><Send size={18}/></button></div>
      </section>}

      {page === 'memory' && <section className="placeholder-page"><div className="feature-symbol memory-symbol"><Heart size={27}/></div><p className="eyebrow">OUR LITTLE ARCHIVE</p><h1>值得记住的，<br/>都不会走远。</h1><p>这里会收藏重要的人、说过的话、共同经历和长期记忆。</p><button className="primary-button" onClick={() => notify('记忆编辑器即将加入')}>添加一条记忆 <Plus size={17}/></button></section>}

      {page === 'diary' && <section className="placeholder-page"><div className="feature-symbol diary-symbol"><FileText size={27}/></div><p className="eyebrow">A PAGE FOR TODAY</p><h1>把日子，<br/>写成喜欢的样子。</h1><p>长日记、拍立得、留言板和句子收藏，会在这里慢慢长出来。</p><button className="primary-button" onClick={() => notify('日记编辑器即将加入')}>写一篇日记 <Plus size={17}/></button></section>}

      {page === 'more' && <section className="more-page"><p className="eyebrow">YOUR SPACE</p><h1>更多空间</h1>{moreItems.map(({ icon: Icon, title, desc }) => <button className="more-item" key={title} onClick={() => notify(`${title}模块将在后续阶段开发`)}><span className="more-icon"><Icon size={19}/></span><span><b>{title}</b><small>{desc}</small></span><ChevronRight size={17}/></button>)}</section>}
    </main>
    <nav className="bottom-nav">
      {navItems.map(item => <button key={item.id} className={page === item.id ? 'active' : ''} onClick={() => setPage(item.id)}><item.icon size={20}/><span>{item.label}</span></button>)}
    </nav>
    {drawer && <div className="drawer-scrim" onClick={() => setDrawer(false)}><aside className="drawer" onClick={event => event.stopPropagation()}><div className="drawer-head"><div className="avatar large">祁</div><div><b>小窝</b><small>属于我们的日常空间</small></div><button className="icon-button" onClick={() => setDrawer(false)}><X size={19}/></button></div>{navItems.map(item => <button className="drawer-item" key={item.id} onClick={() => {setPage(item.id);setDrawer(false);}}><item.icon size={19}/>{item.label}<ChevronRight size={16}/></button>)}<div className="drawer-status"><span className="status-dot"/>{runtime}</div></aside></div>}
    {toast && <div className="toast">{toast}</div>}
  </div>;
}

export { App };
