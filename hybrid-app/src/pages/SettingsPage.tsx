import { useEffect, useMemo, useState } from 'react';
import { ArrowLeft, ChevronRight, Palette, UserRound, Bot, SlidersHorizontal, BookOpen, Puzzle, Heart, FolderOpen, Database, Users, MessageCircle, RefreshCw } from 'lucide-react';
import { loadChatApiConfig } from './chatApi';
import './settings-page.css';

type Tab=-1|0|1|2|3|4;
type Props={onBack:()=>void;onOpenApi:()=>void;onOpenContacts:()=>void;onOpenWorldbook:()=>void;onOpenMemory:()=>void;onOpenChatSettings:()=>void;onOpenBeautify:()=>void;onOpenPrompts:()=>void};
const read=(key:string,fallback='')=>localStorage.getItem(key)??fallback;
function Row({icon:Icon,title,subtitle,value,onClick}:{icon:any;title:string;subtitle?:string;value?:string;onClick?:()=>void}){
 return <button className="set-row" onClick={onClick} disabled={!onClick}><span className="set-row-icon"><Icon size={17}/></span><span className="set-row-copy"><b>{title}</b>{subtitle&&<small>{subtitle}</small>}</span>{value&&<span className="set-row-value">{value}</span>}{onClick&&<ChevronRight size={18} className="set-chevron"/>}</button>
}
function Group({title,subtitle,children}:{title:string;subtitle?:string;children:React.ReactNode}){
 return <section className="set-group"><header><b>{title}</b>{subtitle&&<small>{subtitle}</small>}</header>{children}</section>
}
export function SettingsPage({onBack,onOpenApi,onOpenContacts,onOpenWorldbook,onOpenMemory,onOpenChatSettings,onOpenBeautify,onOpenPrompts}:Props){
 const [tab,setTab]=useState<Tab>(-1);
 const [myName,setMyName]=useState(()=>read('xiaowo.chat.preferences.v1')?JSON.parse(read('xiaowo.chat.preferences.v1')).myName||'我':'我');
 const [partnerName,setPartnerName]=useState(()=>read('xiaowo.chat.preferences.v1')?JSON.parse(read('xiaowo.chat.preferences.v1')).partnerName||'宋祁':'宋祁');
 const [date,setDate]=useState(()=>read('xw_loveDate','2026-10-28'));
 const [theme,setTheme]=useState(()=>read('xiaowo.appearance.theme.v1','light'));
 const [scale,setScale]=useState(()=>Number(read('xiaowo.appearance.scale.v1','1')));
 const [api,setApi]=useState({provider:'',model:'',baseUrl:'',configured:false});
 const [storage,setStorage]=useState('计算中…');
 const [notice,setNotice]=useState('');
 const titles=['外观','个人档案','模型与 API','提示词与世界书','数据与备份'];
 useEffect(()=>{void loadChatApiConfig().then(c=>setApi({provider:c.provider==='opencode'?'OpenCode Go':c.provider==='openai'?'OpenAI 兼容接口':'DeepSeek 官方',model:c.model,baseUrl:c.baseUrl,configured:!!(c.apiKey&&c.baseUrl&&c.model)}));},[]);
 useEffect(()=>{document.documentElement.style.setProperty('--xiaowo-ui-scale',String(scale));localStorage.setItem('xiaowo.appearance.scale.v1',String(scale));},[scale]);
 const storageSize=useMemo(()=>{let bytes=0;for(let i=0;i<localStorage.length;i++){const k=localStorage.key(i)||'';const v=localStorage.getItem(k)||'';bytes+=(k.length+v.length)*2}return bytes},[notice]);
 function saveProfile(){
  let prefs:any={};try{prefs=JSON.parse(read('xiaowo.chat.preferences.v1','{}'))}catch{}
  prefs.myName=myName.trim()||'我';prefs.partnerName=partnerName.trim()||'宋祁';
  localStorage.setItem('xiaowo.chat.preferences.v1',JSON.stringify(prefs));
  localStorage.setItem('xw_loveDate',date||'2026-10-28');
  window.dispatchEvent(new CustomEvent('xiaowo:chat-preferences',{detail:prefs}));
  setNotice('档案已保存');
 }
 function refreshStorage(){const n=storageSize;setStorage(n<1024? n+' B':n<1024*1024?(n/1024).toFixed(1)+' KB':(n/1024/1024).toFixed(2)+' MB');setNotice('已刷新本地存储估算');}
 function openTab(value:Tab){setTab(value);setNotice('')}
 return <section className="settings-page">
  <header className="set-header"><button onClick={tab<0?onBack:()=>openTab(-1)} aria-label="返回"><ArrowLeft size={21}/></button><div><h1>{tab<0?'设置':titles[tab]}</h1><small>小窝 · 应用管理</small></div></header>
  <main className="set-scroll">
   {tab===-1&&<><button className="set-profile-card" onClick={()=>openTab(1)}><span className="set-profile-avatar"><UserRound size={25}/></span><span><b>{myName||'我的资料'}</b><small>与{partnerName||'宋祁'}的关系档案</small></span><ChevronRight size={20}/></button>
    <Group title="应用设置"><Row icon={Palette} title="外观" subtitle="主题模式与界面文字大小" onClick={()=>openTab(0)}/><Row icon={UserRound} title="我的资料" subtitle="昵称与关系纪念日" onClick={()=>openTab(1)}/><Row icon={Bot} title="模型与 API" subtitle="AI 服务商、模型与连接状态" onClick={()=>openTab(2)}/><Row icon={SlidersHorizontal} title="提示词管理" subtitle="角色规则与回复行为" onClick={onOpenPrompts}/><Row icon={BookOpen} title="世界书" subtitle="世界观资料与关键词触发" onClick={onOpenWorldbook}/><Row icon={Puzzle} title="MCP 工具" subtitle="工具连接与调用管理"/><Row icon={Heart} title="记忆管理" subtitle="独立长期记忆，不压缩原始聊天" onClick={onOpenMemory}/><Row icon={FolderOpen} title="文件仓库" subtitle="生成和保存的文件"/><Row icon={Database} title="数据与备份" subtitle="本机存储与备份说明" onClick={()=>openTab(4)}/></Group>
   </>}
   {tab===-1&&<Group title="聊天外观"><Row icon={MessageCircle} title="聊天界面设置" subtitle="头像、昵称、消息排版与输入行为" onClick={onOpenChatSettings}/><Row icon={Palette} title="聊天美化" subtitle="气泡、背景、CSS 主题" onClick={onOpenBeautify}/></Group>}
   {tab===-1&&<p className="set-footmark">XIAOWO</p>}
   {tab===0&&<><Group title="主题模式" subtitle="控制应用主题基调。部分独立页面仍在逐步适配深色模式。"><div className="set-choice-row">{[['system','跟随系统'],['light','浅色'],['dark','深色']].map(([value,label])=><button key={value} className={theme===value?'selected':''} onClick={()=>{setTheme(value);localStorage.setItem('xiaowo.appearance.theme.v1',value);document.documentElement.dataset.theme=value}}>{label}</button>)}</div><p className="set-muted">当前主题设置已保存。深色模式会随页面逐步适配。</p></Group><Group title="全局文字" subtitle="调整界面文字比例，不会改变聊天记录原文。"><div className="set-info"><span>界面文字大小</span><b>{Math.round(scale*100)}%</b></div><input className="set-slider" type="range" min="0.85" max="1.2" step="0.05" value={scale} onChange={e=>setScale(Number(e.target.value))}/><div className="set-slider-labels"><span>较小</span><span>较大</span></div></Group><Group title="聊天外观"><Row icon={MessageCircle} title="打开聊天外观" subtitle="气泡、背景、颜色、圆角与排版" onClick={onOpenBeautify}/><Row icon={SlidersHorizontal} title="打开聊天设置" subtitle="头像、昵称、时间、输入和回复方式" onClick={onOpenChatSettings}/></Group></>}
   {tab===1&&<><Group title="个人资料" subtitle="这里管理聊天中显示的昵称。"><label className="set-field">我的昵称<input value={myName} onChange={e=>setMyName(e.target.value)} placeholder="例如：我"/></label><label className="set-field">宋祁的聊天显示名<input value={partnerName} onChange={e=>setPartnerName(e.target.value)} placeholder="例如：宋祁"/></label><button className="set-primary" onClick={saveProfile}>保存档案</button></Group><Group title="关系纪念日" subtitle="用于记录你们开始相伴的日期。"><label className="set-field">关系开始日期<input type="date" value={date} onChange={e=>setDate(e.target.value)}/></label><button className="set-primary" onClick={saveProfile}>保存关系日期</button></Group><Group title="联系人与角色" subtitle="每位联系人的人设、外貌与生图提示词在联系人资料中统一编辑。"><Row icon={Users} title="联系人管理" subtitle="编辑角色设定、外貌提示词与参考图" onClick={onOpenContacts}/></Group></>}
   {tab===2&&<><Group title="当前 AI 连接" subtitle="聊天模型接口与密钥由独立安全配置页管理。"><div className="set-api-state"><i className={api.configured?'configured':''}/>{api.configured?'配置已填写':'尚未完成配置'}</div><div className="set-info"><span>服务商</span><b>{api.provider||'读取中…'}</b></div><div className="set-info"><span>模型</span><b>{api.model||'未设置'}</b></div><div className="set-info"><span>接口地址</span><b>{api.baseUrl||'未设置'}</b></div><button className="set-primary" onClick={onOpenApi}>管理 AI 连接</button></Group><Group title="工具与扩展" subtitle="MCP 工具配置不会与聊天模型接口混为一处。"><Row icon={Puzzle} title="MCP 工具管理" subtitle="本机工具、远程服务与调用记录"/></Group></>}
   {tab===3&&<><Group title="提示词管理" subtitle="集中管理内置规则和自定义提示词，按顺序注入聊天请求。"><Row icon={SlidersHorizontal} title="打开提示词管理" subtitle="管理规则、启用状态与注入顺序" onClick={onOpenPrompts}/></Group><Group title="世界观资料" subtitle="世界书独立于提示词管理，提供地点、人物关系和关键词触发设定。"><Row icon={BookOpen} title="世界书" subtitle="管理世界观资料与触发规则" onClick={onOpenWorldbook}/></Group></>}
   {tab===4&&<><Group title="本机存储" subtitle="这里只估算浏览器本地存储，不包含 IndexedDB、媒体文件或 Android 私有文件目录。"><div className="set-info"><span>LocalStorage</span><b>{storage}</b></div><Row icon={RefreshCw} title="刷新存储估算" subtitle="重新统计本地键值数据" onClick={refreshStorage}/><div className="set-note">暂不开放一键清理，避免误删正在使用的聊天资料。</div></Group><Group title="聊天与记忆数据" subtitle="原始聊天记录与长期记忆分开保存。编辑记忆不会删除原始聊天。"><Row icon={Heart} title="记忆管理" subtitle="查看、编辑、锁定和追溯记忆" onClick={onOpenMemory}/><Row icon={FolderOpen} title="文件仓库" subtitle="查看小窝生成和保存的文件"/></Group><Group title="备份与恢复"><div className="set-note">完整备份与恢复尚未接通。这里暂不提供不完整的备份按钮，避免让你误以为所有聊天和图片都已安全打包。</div></Group></>}
   {notice&&<p className="set-notice">{notice}</p>}
  </main>
 </section>;
}
