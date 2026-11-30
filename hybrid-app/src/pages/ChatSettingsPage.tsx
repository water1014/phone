import { useEffect, useState } from 'react';
import type { ReactNode } from 'react';
import {
  ArrowLeft, Palette, MessageCircle, UserRound, Type, Clock3, AlignLeft,
  Brain, BookOpen, Mic2, Keyboard, SlidersHorizontal, ChevronRight,
  CheckCircle2, Sparkles, Users, RotateCcw, ImagePlus, Trash2, ZoomIn, MoveHorizontal, MoveVertical
} from 'lucide-react';
import { readChatAsset, saveChatAsset, deleteChatAsset } from './chatStore';
import './chat-settings.css';

type Preferences = {
  showAvatar:boolean; showName:boolean; showTime:boolean; compact:boolean;
  enterSend:boolean; showReasoning:boolean; narratorEnabled:boolean;
  worldbookEnabled:boolean; showBubbles:boolean; bubbleStyle:number; replyLayout:number;
  fontSize:number; bubbleRadius:number; partnerName:string; myName:string;
  quickReplies:string[]; additionalSystemPrompt:string;
  chatWallpaperScale:number; wallpaperPositionX:number; wallpaperPositionY:number;
  chatThemeName?:string;
};
const DEFAULTS:Preferences={
  showAvatar:false,showName:true,showTime:true,compact:true,enterSend:true,
  showReasoning:true,narratorEnabled:true,worldbookEnabled:false,showBubbles:true,
  bubbleStyle:0,replyLayout:0,fontSize:14,bubbleRadius:19,partnerName:'宋祁',myName:'我',
  quickReplies:['在吗','抱抱','晚安'],additionalSystemPrompt:'',
  chatWallpaperScale:1,wallpaperPositionX:0,wallpaperPositionY:0,chatThemeName:'雾白'
};
const KEY='xiaowo.chat.preferences.v1';
function read():Preferences {
  try { const raw=localStorage.getItem(KEY); return raw?{...DEFAULTS,...JSON.parse(raw)}:DEFAULTS; }
  catch { return DEFAULTS; }
}
type Props={onBack:()=>void;onOpenBeautify:()=>void;onOpenContacts:()=>void;onOpenApi:()=>void};
export function ChatSettingsPage({onBack,onOpenBeautify,onOpenContacts,onOpenApi}:Props){
  const [prefs,setPrefs]=useState<Preferences>(read);
  const [editing,setEditing]=useState<'partnerName'|'myName'|'quickReplies'|'additionalSystemPrompt'|null>(null);
  const [draft,setDraft]=useState('');
  const [saved,setSaved]=useState(false);
  const [assets,setAssets]=useState({partnerAvatar:'',myAvatar:'',wallpaper:''});
  useEffect(()=>{let cancelled=false;const urls:string[]=[];void Promise.all([readChatAsset('partner-avatar'),readChatAsset('my-avatar'),readChatAsset('chat-wallpaper')]).then(([partner,my,wallpaper])=>{if(cancelled)return;const make=(blob:Blob|null)=>{if(!blob)return '';const url=URL.createObjectURL(blob);urls.push(url);return url;};setAssets({partnerAvatar:make(partner),myAvatar:make(my),wallpaper:make(wallpaper)});}).catch(()=>{});return()=>{cancelled=true;urls.forEach(URL.revokeObjectURL);};},[]);
  useEffect(()=>{localStorage.setItem(KEY,JSON.stringify(prefs));window.dispatchEvent(new CustomEvent('xiaowo:chat-preferences',{detail:prefs}));setSaved(true);const t=window.setTimeout(()=>setSaved(false),900);return()=>window.clearTimeout(t);},[prefs]);
  function patch<K extends keyof Preferences>(key:K,value:Preferences[K]){setPrefs(old=>({...old,[key]:value}));}
  async function saveImage(key:'partner-avatar'|'my-avatar'|'chat-wallpaper',file?:File){if(!file)return;if(!file.type.startsWith('image/'))return;if(file.size>8*1024*1024)return;try{await saveChatAsset(key,file);const url=URL.createObjectURL(file);setAssets(old=>({...old,[key==='partner-avatar'?'partnerAvatar':key==='my-avatar'?'myAvatar':'wallpaper']:url}));window.dispatchEvent(new CustomEvent('xiaowo:chat-profile-assets'));}catch{window.alert('图片保存失败，请重试');}}
  async function removeImage(key:'partner-avatar'|'my-avatar'|'chat-wallpaper'){try{await deleteChatAsset(key);setAssets(old=>({...old,[key==='partner-avatar'?'partnerAvatar':key==='my-avatar'?'myAvatar':'wallpaper']:''}));window.dispatchEvent(new CustomEvent('xiaowo:chat-profile-assets'));}catch{window.alert('图片移除失败，请重试');}}
  function beginEdit(key:NonNullable<typeof editing>){setEditing(key);setDraft(key==='quickReplies'?prefs.quickReplies.join('\n'):prefs[key]);}
  function saveEdit(){
    if(!editing)return;
    if(editing==='quickReplies')patch('quickReplies',draft.split('\n').map(x=>x.trim()).filter(Boolean).slice(0,8));
    else patch(editing,draft.trim());
    setEditing(null);
  }
  return <section className="chat-settings-page">
    <header className="csp-header">
      <button className="csp-back" onClick={onBack} aria-label="返回聊天"><ArrowLeft size={21}/></button>
      <div><span>CHAT PREFERENCES</span><h1>聊天设置</h1><p>把聊天调整成舒服的样子</p></div>
      <div className="csp-saved">{saved?'已保存':''}</div>
    </header>
    <div className="csp-scroll">
      <section className="csp-section csp-feature">
        <div className="csp-section-title"><div className="csp-icon"><Palette size={17}/></div><div><b>聊天美化工作台</b><small>实时预览、自由配色，管理小窝自己的聊天主题</small></div></div>
        <button className="csp-action csp-beautify" onClick={onOpenBeautify}><span><Sparkles size={17}/>打开美化工作台</span><small>当前 · {prefs.chatThemeName||'雾白'}</small><ChevronRight size={17}/></button>
      </section>

      <section className="csp-section">
        <div className="csp-section-title"><div className="csp-icon"><MessageCircle size={17}/></div><div><b>消息外观</b><small>对话中的头像、昵称与排版</small></div></div>
        <Toggle icon={<UserRound size={17}/>} title="显示头像" detail="关闭后气泡直接贴近左右边缘，不保留头像空位" value={prefs.showAvatar} onChange={v=>patch('showAvatar',v)}/>
        <Toggle icon={<Users size={17}/>} title="显示对方昵称" detail="在每组对方消息上方显示昵称" value={prefs.showName} onChange={v=>patch('showName',v)}/>
        <Action icon={<UserRound size={17}/>} title="对方昵称" value={prefs.partnerName} onClick={()=>beginEdit('partnerName')}/>
        <Action icon={<UserRound size={17}/>} title="我的昵称" value={prefs.myName} onClick={()=>beginEdit('myName')}/>
        <div className="csp-avatar-pickers">
          <label className="csp-avatar-pick"><input type="file" accept="image/*" onChange={e=>void saveImage('partner-avatar',e.target.files?.[0])}/><span className="csp-avatar-preview">{assets.partnerAvatar?<img src={assets.partnerAvatar} alt="宋祁头像"/>:'祁'}</span><span><b>宋祁的头像</b><small>{assets.partnerAvatar?'已设置 · 点击更换':'选择照片'}</small></span><ImagePlus size={16}/></label>
          <label className="csp-avatar-pick"><input type="file" accept="image/*" onChange={e=>void saveImage('my-avatar',e.target.files?.[0])}/><span className="csp-avatar-preview">{assets.myAvatar?<img src={assets.myAvatar} alt="我的头像"/>:'我'}</span><span><b>我的头像</b><small>{assets.myAvatar?'已设置 · 点击更换':'选择照片'}</small></span><ImagePlus size={16}/></label>
          {(assets.partnerAvatar||assets.myAvatar)&&<button className="csp-clear-assets" onClick={()=>{if(assets.partnerAvatar)void removeImage('partner-avatar');if(assets.myAvatar)void removeImage('my-avatar')}}><Trash2 size={13}/>清除头像图片</button>}
        </div>
        <div className="csp-subtitle">聊天气泡样式</div>
        <div className="csp-choice-grid">
          {[{value:0,title:'HelloTalk',detail:'头像在消息旁 · 圆润气泡'},{value:1,title:'iMessage',detail:'经典左右对话 · 简洁气泡'}].map(option=><button key={option.value} className={'csp-choice '+(prefs.bubbleStyle===option.value?'selected':'')} onClick={()=>patch('bubbleStyle',option.value)}>
            <div className="csp-mini-chat"><div className="csp-mini-row"><i>祁</i><span className={option.value===0?'tail-left':''}/></div><div className="csp-mini-row right"><span className="dark"/></div></div><b>{option.title}</b><small>{option.detail}</small>{prefs.bubbleStyle===option.value&&<CheckCircle2 size={16}/>}
          </button>)}
        </div>
        <Toggle icon={<MessageCircle size={17}/>} title="显示聊天气泡" detail="关闭后保留左右聊天排版，但文字不再放在色块气泡里" value={prefs.showBubbles} onChange={v=>patch('showBubbles',v)}/>
        <div className="csp-subtitle">对方回复排版</div>
        <div className="csp-choice-list">
          {[{value:0,title:'完整长段',detail:'保留连贯的大段回复，适合沉浸阅读',icon:<AlignLeft size={17}/>},{value:1,title:'聊天分句',detail:'完整句子独立成泡，短句自然合并，长句按语意停顿',icon:<MessageCircle size={17}/>}].map(option=><button key={option.value} className={'csp-layout-choice '+(prefs.replyLayout===option.value?'selected':'')} onClick={()=>patch('replyLayout',option.value)}><div className="csp-icon">{option.icon}</div><span><b>{option.title}</b><small>{option.detail}</small></span>{prefs.replyLayout===option.value&&<CheckCircle2 size={17}/>}</button>)}
        </div>
        <Action icon={<Sparkles size={17}/>} title="常用语" value={prefs.quickReplies.length?prefs.quickReplies.join(' · '):'未设置'} onClick={()=>beginEdit('quickReplies')}/>
        <Toggle icon={<Clock3 size={17}/>} title="显示消息时间" detail="在消息下方标记发送时间" value={prefs.showTime} onChange={v=>patch('showTime',v)}/>
        <Toggle icon={<AlignLeft size={17}/>} title="合并连续消息" detail="同一方连续发送时收紧气泡间距" value={prefs.compact} onChange={v=>patch('compact',v)}/>
        <Range icon={<Type size={17}/>} title="消息字体大小" value={prefs.fontSize} suffix="px" min={12} max={20} step={1} onChange={v=>patch('fontSize',v)}/>
        <Range icon={<SlidersHorizontal size={17}/>} title="气泡圆角" value={prefs.bubbleRadius} suffix="px" min={12} max={26} step={2} onChange={v=>patch('bubbleRadius',v)}/>
      </section>

      <section className="csp-section">
        <div className="csp-section-title"><div className="csp-icon"><ImagePlus size={17}/></div><div><b>聊天壁纸</b><small>可缩放并调整图片显示范围，避免主体被裁掉</small></div></div>
        <label className="csp-wallpaper-pick"><input type="file" accept="image/*" onChange={e=>void saveImage('chat-wallpaper',e.target.files?.[0])}/>{assets.wallpaper?<img src={assets.wallpaper} alt="聊天壁纸预览"/>:<span className="csp-wallpaper-placeholder"><ImagePlus size={20}/>选择聊天壁纸</span>}</label>
        {assets.wallpaper&&<>
          <Range icon={<ZoomIn size={17}/>} title="背景缩放" value={prefs.chatWallpaperScale} suffix="×" min={1} max={2.5} step={0.05} onChange={v=>patch('chatWallpaperScale',v)}/>
          <Range icon={<MoveHorizontal size={17}/>} title="左右调整显示范围" value={prefs.wallpaperPositionX} suffix="" min={-1} max={1} step={0.05} onChange={v=>patch('wallpaperPositionX',v)}/>
          <Range icon={<MoveVertical size={17}/>} title="上下调整显示范围" value={prefs.wallpaperPositionY} suffix="" min={-1} max={1} step={0.05} onChange={v=>patch('wallpaperPositionY',v)}/>
          <div className="csp-wallpaper-actions"><button onClick={()=>{patch('chatWallpaperScale',1);patch('wallpaperPositionX',0);patch('wallpaperPositionY',0)}}>重置背景范围</button><button onClick={()=>void removeImage('chat-wallpaper')}>清除壁纸</button></div>
        </>}
      </section>

      <section className="csp-section">
        <div className="csp-section-title"><div className="csp-icon"><Brain size={17}/></div><div><b>思考与生成</b><small>控制模型过程信息的呈现</small></div></div>
        <Toggle icon={<Brain size={17}/>} title="显示思考过程" detail="展示接口实际返回的 reasoning 内容" value={prefs.showReasoning} onChange={v=>patch('showReasoning',v)}/>
      </section>

      <section className="csp-section">
        <div className="csp-section-title"><div className="csp-icon"><Users size={17}/></div><div><b>联系人与角色</b><small>每个联系人资料中统一编辑聊天人设、外貌与生图提示词</small></div></div>
        <Action icon={<Users size={17}/>} title="打开联系人" value="管理角色与 NPC" onClick={onOpenContacts}/>
      </section>

      <section className="csp-section">
        <div className="csp-section-title"><div className="csp-icon"><Mic2 size={17}/></div><div><b>旁白与角色表达</b><small>控制动作、神态和场景描写</small></div></div>
        <Toggle icon={<Mic2 size={17}/>} title="允许旁白描写" detail="允许角色自然使用动作、神态和环境描写" value={prefs.narratorEnabled} onChange={v=>patch('narratorEnabled',v)}/>
        <Action icon={<AlignLeft size={17}/>} title="附加系统提示" value={prefs.additionalSystemPrompt.trim()?'已设置 · 编辑':'未设置'} onClick={()=>beginEdit('additionalSystemPrompt')}/>
      </section>

      <section className="csp-section">
        <div className="csp-section-title"><div className="csp-icon"><BookOpen size={17}/></div><div><b>世界书</b><small>导入 Tavern / SillyTavern JSON 设定并按关键词注入</small></div></div>
        <Toggle icon={<BookOpen size={17}/>} title="启用世界书" detail="匹配当前聊天内容后，将相关设定加入本轮请求" value={prefs.worldbookEnabled} onChange={v=>patch('worldbookEnabled',v)}/>
        <div className="csp-note">世界书管理和 Tavern JSON 导入将在世界书页面统一完成，这里只保留聊天启用开关。</div>
      </section>

      <section className="csp-section">
        <div className="csp-section-title"><div className="csp-icon"><Keyboard size={17}/></div><div><b>输入方式</b><small>按自己的习惯发送消息</small></div></div>
        <Toggle icon={<Keyboard size={17}/>} title="按 Enter 发送" detail="关闭后，Enter 换行，点击发送按钮发送" value={prefs.enterSend} onChange={v=>patch('enterSend',v)}/>
      </section>

      <button className="csp-connection" onClick={onOpenApi}>
        <div className="csp-icon"><SlidersHorizontal size={17}/></div><span><b>聊天接口配置</b><small>DeepSeek、OpenCode Go、自定义兼容接口</small></span><ChevronRight size={18}/>
      </button>
      <div className="csp-note csp-disclaimer">这些选项保存在本机，只调整聊天页面的显示方式。思考过程仅显示服务商实际返回的内容，不代表可以读取模型未公开的内部思维。</div>
      <button className="csp-reset" onClick={()=>{if(window.confirm('将聊天显示设置恢复为默认值？'))setPrefs(DEFAULTS);}}><RotateCcw size={14}/>恢复默认聊天设置</button>
    </div>
    {editing&&<div className="csp-modal-scrim" onClick={()=>setEditing(null)}><div className="csp-modal" onClick={e=>e.stopPropagation()}><h2>{editing==='partnerName'?'修改对方昵称':editing==='myName'?'修改我的昵称':editing==='quickReplies'?'编辑常用语':'附加系统提示'}</h2><textarea autoFocus rows={editing==='additionalSystemPrompt'?7:editing==='quickReplies'?5:1} value={draft} maxLength={editing==='additionalSystemPrompt'?3000:editing==='quickReplies'?300:16} placeholder={editing==='quickReplies'?'每行一条常用语':editing==='additionalSystemPrompt'?'写下希望角色长期遵守的补充规则……':'输入显示昵称'} onChange={e=>setDraft(e.target.value)}/><small>{editing==='quickReplies'?'每行一条，最多 8 条':editing==='additionalSystemPrompt'?'最多 3000 字':''}</small><div className="csp-modal-actions"><button onClick={()=>setEditing(null)}>取消</button><button onClick={saveEdit}>保存</button></div></div></div>}
  </section>;
}
function Toggle({icon,title,detail,value,onChange}:{icon:ReactNode;title:string;detail:string;value:boolean;onChange:(v:boolean)=>void}){
 return <div className="csp-toggle"><div className="csp-icon">{icon}</div><span><b>{title}</b><small>{detail}</small></span><button className={'csp-switch '+(value?'on':'')} role="switch" aria-checked={value} onClick={()=>onChange(!value)}><i/></button></div>;
}
function Action({icon,title,value,onClick}:{icon:React.ReactNode;title:string;value:string;onClick:()=>void}){
 return <button className="csp-action" onClick={onClick}><span><span className="csp-icon">{icon}</span><b>{title}</b></span><small>{value}</small><ChevronRight size={16}/></button>;
}
function Range({icon,title,value,suffix,min,max,step,onChange}:{icon:React.ReactNode;title:string;value:number;suffix:string;min:number;max:number;step:number;onChange:(v:number)=>void}){
 return <div className="csp-range"><div className="csp-range-head"><div className="csp-icon">{icon}</div><b>{title}</b><small>{value}{suffix}</small></div><input type="range" min={min} max={max} step={step} value={value} onChange={e=>onChange(Number(e.target.value))}/></div>;
}
