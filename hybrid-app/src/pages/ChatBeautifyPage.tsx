import { useEffect, useRef, useState } from 'react';
import type { CSSProperties } from 'react';
import { ArrowLeft, Check, Download, FileCode2, ImagePlus, RotateCcw, Upload, X } from 'lucide-react';
import { scopeChatCss } from './chatCss';
import { readChatAsset, saveChatAsset, deleteChatAsset } from './chatStore';
import './chat-beautify.css';

type ThemePrefs = {
  customChatCss?: string; chatThemeName?: string; customChatCssEnabled?: boolean; chatPageColor?: string;
  chatHeaderColor?: string; chatComposerColor?: string; chatInputColor?: string;
  chatBorderColor?: string; myBubbleColor?: string; partnerBubbleColor?: string;
  myTextColor?: string; partnerTextColor?: string; fontSize?: number;
  bubbleRadius?: number; chatInputRadius?: number; chatSpacing?: number;
  myBubbleOpacity?: number; partnerBubbleOpacity?: number;
  myBubbleImageEnabled?:boolean;partnerBubbleImageEnabled?:boolean;
};
const KEY = 'xiaowo.chat.preferences.v1';
const DEFAULT_CSS = `.chat-page { background: #fafafa; }
.chat-header { background: #fafafa; }
.chat-bubble.mine-bubble { background: #333; color: #fff; }
.chat-bubble.partner-bubble { background: #f1f1f1; color: #222; }
.chat-input-shell { border-radius: 22px; }`;
function readPrefs(): ThemePrefs {
  try { return JSON.parse(localStorage.getItem(KEY) || '{}'); } catch { return {}; }
}
function savePrefs(prefs: ThemePrefs) {
  localStorage.setItem(KEY, JSON.stringify({ ...readPrefs(), ...prefs }));
  window.dispatchEvent(new CustomEvent('xiaowo:chat-preferences', { detail: { ...readPrefs(), ...prefs } }));
}
function downloadCss(css: string, name: string) {
  const blob = new Blob([css], { type: 'text/css;charset=utf-8' });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url; anchor.download = name.endsWith('.css') ? name : name + '.css';
  document.body.appendChild(anchor); anchor.click(); anchor.remove();
  window.setTimeout(() => URL.revokeObjectURL(url), 1000);
}
type Props = { onBack: () => void };
export function ChatBeautifyPage({ onBack }: Props) {
  const [prefs, setPrefs] = useState<ThemePrefs>(readPrefs);
  const [css, setCss] = useState(prefs.customChatCss || '');
  const [editing, setEditing] = useState(false);
  const [notice, setNotice] = useState('');
  const [busy, setBusy] = useState(false);
  const [bubbleImages,setBubbleImages]=useState<{mine:string;partner:string}>({mine:'',partner:''});
  const bubbleImageUrlsRef=useRef<string[]>([]);
  const myBubbleFileRef=useRef<HTMLInputElement>(null);
  const partnerBubbleFileRef=useRef<HTMLInputElement>(null);
  const fileRef = useRef<HTMLInputElement>(null);
  const activeCss = prefs.customChatCss || '';
  const cssEnabled = prefs.customChatCssEnabled !== false;

  useEffect(() => {
    if (!activeCss.trim() || !cssEnabled) return;
    const style = document.createElement('style');
    style.dataset.xiaowoBeautifyPreview = 'true';
    style.textContent = scopeChatCss(activeCss);
    document.head.appendChild(style);
    return () => style.remove();
  }, [activeCss, cssEnabled]);

  useEffect(() => {
    let cancelled=false;
    void Promise.all([readChatAsset('my-bubble'),readChatAsset('partner-bubble')]).then(([mine,partner])=>{
      if(cancelled)return;
      const urls:string[]=[];
      const mineUrl=mine?URL.createObjectURL(mine):'';if(mineUrl)urls.push(mineUrl);
      const partnerUrl=partner?URL.createObjectURL(partner):'';if(partnerUrl)urls.push(partnerUrl);
      bubbleImageUrlsRef.current=urls;
      setBubbleImages({mine:mineUrl,partner:partnerUrl});
    }).catch(()=>setNotice('气泡图片读取失败，原有纯色主题仍可使用'));
    return()=>{cancelled=true;bubbleImageUrlsRef.current.forEach(url=>URL.revokeObjectURL(url));bubbleImageUrlsRef.current=[];};
  },[]);

  useEffect(() => {
    const onKey = (event: KeyboardEvent) => { if (event.key === 'Escape' && editing) setEditing(false); };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [editing]);

  function update(patch: Partial<ThemePrefs>, message = '已应用到聊天页面') {
    const next = { ...prefs, ...patch };
    setPrefs(next);
    savePrefs(next);
    setNotice(message);
  }
  async function importCss(file?: File) {
    if (!file) return;
    if (file.size > 2 * 1024 * 1024) { setNotice('CSS 文件不能超过 2 MB'); return; }
    setBusy(true);
    try {
      // Decode UTF-8 first, then fall back to GB18030 for legacy CSS files exported by older editors.
      const bytes = await file.arrayBuffer();
      let text: string;
      try {
        text = new TextDecoder('utf-8', { fatal: true }).decode(bytes);
      } catch {
        text = new TextDecoder('gb18030').decode(bytes);
      }
      // Some shared CSS files contain invisible direction/zero-width markers before the first comment.
      // Remove only leading format characters; preserve emoji, Chinese text and the original CSS body.
      text = text.replace(/^[\uFEFF\u200B-\u200F\u202A-\u202E\u2060-\u206F]+/, '');
      if (!text.includes('{') || !text.includes(':')) throw new Error('没有识别到有效 CSS 规则');
      // Validate both the original stylesheet and the Xiaowo-scoped version before saving.
      const sheet = new CSSStyleSheet();
      sheet.replaceSync(text);
      const adapted = scopeChatCss(text);
      const adaptedSheet = new CSSStyleSheet();
      adaptedSheet.replaceSync(adapted);
      setCss(text);
      const hasExternalImports = /@import\b/i.test(text);
      // A standalone CSS file has no reliable base URL inside the APK. Relative
      // font/image URLs therefore cannot be resolved to the original folder.
      const hasRelativeAssetUrls = Array.from(text.matchAll(/url\(\s*(["']?)(.*?)\1\s*\)/gi)).some(match => {
        const value = String(match[2] || '').trim();
        return Boolean(value) && !/^(?:data:|blob:|https?:|\/\/|#)/i.test(value);
      });
      const themeName = file.name.toLowerCase().endsWith('.css') ? file.name.slice(0, -4) : file.name;
      const warnings = [
        hasExternalImports ? '@import 外链不会加载' : '',
        hasRelativeAssetUrls ? '检测到相对路径图片/字体资源，APK 无法定位原文件夹，请改用绝对 HTTPS 或 data URL' : '',
      ].filter(Boolean);
      update({ customChatCss: text, customChatCssEnabled: true, chatThemeName: themeName }, warnings.length ? 'CSS 已导入并启用；注意：' + warnings.join('；') : 'CSS 已导入并启用');
    } catch (error) {
      setNotice('导入失败：' + (error instanceof Error ? error.message : 'CSS 格式有误'));
    } finally { setBusy(false); if (fileRef.current) fileRef.current.value = ''; }
  }
  function applyEditor() {
    try {
      const sheet = new CSSStyleSheet();
      sheet.replaceSync(css);
      scopeChatCss(css);
      update({ customChatCss: css, customChatCssEnabled: true, chatThemeName: '自定义 CSS' }, 'CSS 已保存并应用');
      setEditing(false);
    } catch (error) { setNotice('CSS 语法有误：' + (error instanceof Error ? error.message : '请检查代码')); }
  }
  async function importBubbleImage(side:'mine'|'partner',file?:File){
    if(!file)return;
    if(!file.type.startsWith('image/')){setNotice('请选择 PNG、JPG、WebP 等图片文件');return;}
    if(file.size>5*1024*1024){setNotice('气泡图片不能超过 5 MB');return;}
    try{
      await saveChatAsset(side==='mine'?'my-bubble':'partner-bubble',file);
      const url=URL.createObjectURL(file);bubbleImageUrlsRef.current.push(url);
      setBubbleImages(old=>({...old,[side]:url}));
      update(side==='mine'?{myBubbleImageEnabled:true}:{partnerBubbleImageEnabled:true},side==='mine'?'我的气泡图片已保存并应用':'宋祁的气泡图片已保存并应用');
      window.dispatchEvent(new CustomEvent('xiaowo:chat-bubble-images'));
    }catch(error){setNotice('气泡图片保存失败：'+(error instanceof Error?error.message:'请稍后重试'));}
  }
  async function removeBubbleImage(side:'mine'|'partner'){
    try{
      await deleteChatAsset(side==='mine'?'my-bubble':'partner-bubble');
      setBubbleImages(old=>({...old,[side]:''}));
      update(side==='mine'?{myBubbleImageEnabled:false}:{partnerBubbleImageEnabled:false},'已移除气泡图片，恢复纯色气泡');
      window.dispatchEvent(new CustomEvent('xiaowo:chat-bubble-images'));
    }catch(error){setNotice('移除图片失败：'+(error instanceof Error?error.message:'请稍后重试'));}
  }
  function reset() {
    setCss('');
    void Promise.all([deleteChatAsset('my-bubble'),deleteChatAsset('partner-bubble')]).then(()=>{
      setBubbleImages({mine:'',partner:''});
      window.dispatchEvent(new CustomEvent('xiaowo:chat-bubble-images'));
    }).catch(()=>setNotice('基础主题已重置，但气泡图片未能全部清除'));
    update({ customChatCss: '', customChatCssEnabled: true, chatThemeName: '雾白', chatPageColor:'#FAFAFA', chatHeaderColor:'#FAFAFA', chatComposerColor:'#FAFAFA', chatInputColor:'#FFFFFF', chatBorderColor:'#E7E7E7', myBubbleColor:'#333333', partnerBubbleColor:'#F1F1F1', myTextColor:'#FFFFFF', partnerTextColor:'#222222', fontSize:14, bubbleRadius:19, chatInputRadius:23, chatSpacing:13, myBubbleOpacity:1, partnerBubbleOpacity:1, myBubbleImageEnabled:false, partnerBubbleImageEnabled:false }, '已恢复雾白默认主题');
  }
  return <section className="beautify-page">
    <header className="beautify-header">
      <button className="beautify-icon-button" onClick={onBack} aria-label="返回"><ArrowLeft size={21}/></button>
      <div><span>CHAT BEAUTY STUDIO</span><h1>聊天美化</h1></div>
      <button className="beautify-icon-button" onClick={reset} aria-label="恢复默认"><RotateCcw size={18}/></button>
    </header>
    <div className="beautify-scroll">
      <section className="beautify-preview-card">
        <div className="beautify-card-heading"><div><b>实时预览</b><small>主题应用在聊天页面，不只是预览卡片</small></div><span className={activeCss && cssEnabled ? 'beautify-status active' : 'beautify-status'}>{activeCss ? (cssEnabled ? '已启用 CSS' : 'CSS 已暂停') : '默认样式'}</span></div>
        <div className="beautify-phone-preview chat-page" style={{"--chat-font-size":`${prefs.fontSize ?? 14}px`,"--chat-bubble-radius":`${prefs.bubbleRadius ?? 19}px`,"--chat-message-gap":`${prefs.chatSpacing ?? 13}px`,"--chat-page-color":prefs.chatPageColor || '#FAFAFA',"--chat-header-color":prefs.chatHeaderColor || '#FAFAFA',"--chat-composer-color":prefs.chatComposerColor || '#FAFAFA',"--chat-input-color":prefs.chatInputColor || '#FFFFFF',"--chat-border-color":prefs.chatBorderColor || '#E7E7E7',"--my-bubble-color":prefs.myBubbleColor || '#333333',"--partner-bubble-color":prefs.partnerBubbleColor || '#F1F1F1',"--my-text-color":prefs.myTextColor || '#FFFFFF',"--partner-text-color":prefs.partnerTextColor || '#222222',"--my-bubble-opacity":prefs.myBubbleOpacity ?? 1,"--partner-bubble-opacity":prefs.partnerBubbleOpacity ?? 1,"--chat-input-radius":`${prefs.chatInputRadius ?? 23}px`,"--my-bubble-image":bubbleImages.mine?`url("${bubbleImages.mine}")`:'none',"--partner-bubble-image":bubbleImages.partner?`url("${bubbleImages.partner}")`:'none'} as CSSProperties}>
          <header className="bp-header chat-header chat-header-custom">
            <button className="chat-header-button header-btn-back" aria-label="打开侧栏">‹</button>
            <div className="chat-person header-profile-section"><span className="chat-header-avatar header-avatar-container">宋</span><strong className="chat-header-title">宋祁</strong><span>在这里陪你</span></div>
            <button className="chat-header-button header-btn-video" aria-label="搜索聊天">⌕</button>
            <button className="chat-header-button header-btn-info" aria-label="更多">···</button>
          </header>
          <div className="chat-message-area chat-messages-area">
            <div className="bp-messages chat-message-list chat-message-list-custom">
              <div className="bp-message chat-message-group msg-bubble-wrapper is-single">
                <div className="chat-message-row mes partner msg-them first_mes last_mes" data-is-user="false">
                  <span className="chat-message-avatar mesAvatarWrapper msg-avatar-them-container">祁</span>
                  <div className="chat-message-content msg-content-stack">
                    <div className="chat-message-name mes_name msg-name-custom">宋祁</div>
                    <div className="chat-reasoning chat-reasoning-outside-bubble mes_reasoning nuo-thinking-wrap"><button type="button"><span className="nuo-thinking-label">查看思考过程</span><span className="nuo-thinking-arrow">+</span></button><div className="nuo-thinking-panel"><p className="nuo-thinking-panel-text">这里是思考过程的预览内容。</p></div></div>
                    <div className="chat-bubble mes_block partner-bubble bubble-them-custom bubble-deco-them"><p className="mes_text">今天想和你一起把聊天界面布置得漂亮一点。</p></div>
                    <time className="chat-message-time mes_timer">20:18</time>
                  </div>
                </div>
              </div>
              <div className="bp-message chat-message-group msg-bubble-wrapper is-single">
                <div className="chat-message-row mes mine msg-me first_mes last_mes" data-is-user="true">
                  <div className="chat-message-content msg-content-stack">
                    <div className="chat-bubble mes_block mine-bubble bubble-me-custom bubble-deco-me"><p className="mes_text">好呀，我们慢慢调成喜欢的样子。</p></div>
                    <time className="chat-message-time mes_timer">20:19</time>
                  </div>
                  <span className="chat-message-avatar user-avatar mesAvatarWrapper msg-avatar-me-container">我</span>
                </div>
              </div>
            </div>
          </div>
          <footer className="bp-input chat-composer input-area-custom">
            <div className="chat-input-shell input-row-wrapper"><button className="chat-add-button input-btn-plus">＋</button><textarea className="input-box-custom" rows={1} readOnly value="说点什么吧…"/><button className="chat-send-button" aria-label="发送">↑</button></div>
          </footer>
        </div>
      </section>
      <section className="beautify-section">
        <div className="beautify-section-title"><div className="beautify-file-icon"><Check size={18}/></div><div><b>先挑一个顺眼的底子</b><small>预设只是起点，之后每个细节都能继续调整</small></div></div>
        <div className="beautify-presets">
          <button onClick={() => update({chatThemeName:'雾白',chatPageColor:'#FAFAFA',chatHeaderColor:'#FAFAFA',chatComposerColor:'#FAFAFA',chatInputColor:'#FFFFFF',chatBorderColor:'#E7E7E7',myBubbleColor:'#333333',partnerBubbleColor:'#F1F1F1',myTextColor:'#FFFFFF',partnerTextColor:'#222222',myBubbleOpacity:1,partnerBubbleOpacity:1})}>雾白</button>
          <button onClick={() => update({chatThemeName:'湖光',chatPageColor:'#F0F7F8',chatHeaderColor:'#F0F7F8',chatComposerColor:'#EAF3F4',chatInputColor:'#E4F0F1',chatBorderColor:'#DCE8E9',myBubbleColor:'#6F9EAA',partnerBubbleColor:'#E4F0F1',myTextColor:'#FFFFFF',partnerTextColor:'#26383B',myBubbleOpacity:1,partnerBubbleOpacity:1})}>湖光</button>
          <button onClick={() => update({chatThemeName:'微信',chatPageColor:'#F2F2F2',chatHeaderColor:'#FFFFFF',chatComposerColor:'#F2F2F2',chatInputColor:'#FFFFFF',chatBorderColor:'#E4E4E4',myBubbleColor:'#95D39A',partnerBubbleColor:'#FFFFFF',myTextColor:'#203020',partnerTextColor:'#222222',myBubbleOpacity:1,partnerBubbleOpacity:1})}>微信</button>
          <button onClick={() => update({chatThemeName:'深海',chatPageColor:'#202D32',chatHeaderColor:'#252525',chatComposerColor:'#29383E',chatInputColor:'#31464D',chatBorderColor:'#40545A',myBubbleColor:'#47636A',partnerBubbleColor:'#31464D',myTextColor:'#FFFFFF',partnerTextColor:'#FFFFFF',myBubbleOpacity:1,partnerBubbleOpacity:1})}>深海</button>
          <button onClick={() => update({chatThemeName:'黑白',chatPageColor:'#F7F7F7',chatHeaderColor:'#FFFFFF',chatComposerColor:'#F7F7F7',chatInputColor:'#FFFFFF',chatBorderColor:'#E0E0E0',myBubbleColor:'#222222',partnerBubbleColor:'#FFFFFF',myTextColor:'#FFFFFF',partnerTextColor:'#222222',myBubbleOpacity:1,partnerBubbleOpacity:1})}>黑白</button>
          <button onClick={() => update({chatThemeName:'深夜',chatPageColor:'#202020',chatHeaderColor:'#252525',chatComposerColor:'#252525',chatInputColor:'#303030',chatBorderColor:'#414141',myBubbleColor:'#F1F1F1',partnerBubbleColor:'#333333',myTextColor:'#222222',partnerTextColor:'#FFFFFF',myBubbleOpacity:1,partnerBubbleOpacity:1})}>深夜</button>
        </div>
        <div className="beautify-subheading"><b>界面颜色</b><small>点选色卡，预览会同步变化</small></div>
        <div className="beautify-color-grid">
          {([
            ['聊天底色','chatPageColor','#FAFAFA'],['顶部栏','chatHeaderColor','#FAFAFA'],['底部输入区','chatComposerColor','#FAFAFA'],['输入框','chatInputColor','#FFFFFF'],['细边框','chatBorderColor','#E7E7E7']
          ] as const).map(([label,key,fallback]) => <label className="beautify-color-item" key={key}><span>{label}</span><input aria-label={label} type="color" value={(prefs[key] as string) || fallback} onChange={event => update({[key]:event.target.value} as Partial<ThemePrefs>)}/></label>)}
        </div>
        <div className="beautify-subheading"><b>气泡与文字</b><small>我的消息和宋祁的消息分开调整</small></div>
        <div className="beautify-color-grid">
          {([
            ['我的气泡','myBubbleColor','#333333'],['我的文字','myTextColor','#FFFFFF'],['宋祁的气泡','partnerBubbleColor','#F1F1F1'],['宋祁的文字','partnerTextColor','#222222']
          ] as const).map(([label,key,fallback]) => <label className="beautify-color-item" key={key}><span>{label}</span><input aria-label={label} type="color" value={(prefs[key] as string) || fallback} onChange={event => update({[key]:event.target.value} as Partial<ThemePrefs>)}/></label>)}
        </div>
        <div className="beautify-range-row"><label>我的气泡透明度</label><strong>{Math.round((prefs.myBubbleOpacity ?? 1)*100)}%</strong><input type="range" min="35" max="100" value={Math.round((prefs.myBubbleOpacity ?? 1)*100)} onChange={e => update({myBubbleOpacity:Number(e.target.value)/100})}/></div>
        <div className="beautify-range-row"><label>宋祁气泡透明度</label><strong>{Math.round((prefs.partnerBubbleOpacity ?? 1)*100)}%</strong><input type="range" min="35" max="100" value={Math.round((prefs.partnerBubbleOpacity ?? 1)*100)} onChange={e => update({partnerBubbleOpacity:Number(e.target.value)/100})}/></div>
        <div className="beautify-range-row"><label>气泡圆角</label><strong>{prefs.bubbleRadius ?? 19}px</strong><input type="range" min="8" max="30" value={prefs.bubbleRadius ?? 19} onChange={e => update({bubbleRadius:Number(e.target.value)})}/></div>
        <div className="beautify-range-row"><label>消息间距</label><strong>{prefs.chatSpacing ?? 9}px</strong><input type="range" min="2" max="22" value={prefs.chatSpacing ?? 9} onChange={e => update({chatSpacing:Number(e.target.value)})}/></div>
        <div className="beautify-range-row"><label>消息字号</label><strong>{prefs.fontSize ?? 14}px</strong><input type="range" min="12" max="20" value={prefs.fontSize ?? 14} onChange={e => update({fontSize:Number(e.target.value)})}/></div>
        <div className="beautify-subheading"><b>输入框细节</b><small>输入区圆角也可以单独调</small></div>
        <div className="beautify-range-row"><label>输入框圆角</label><strong>{prefs.chatInputRadius ?? 23}px</strong><input type="range" min="10" max="32" value={prefs.chatInputRadius ?? 23} onChange={e => update({chatInputRadius:Number(e.target.value)})}/></div>
      </section>
      <section className="beautify-section">
        <div className="beautify-section-title"><div className="beautify-file-icon"><ImagePlus size={18}/></div><div><b>自定义气泡图片</b><small>我方与宋祁分别设置，图片保存在本机，不占用聊天记录</small></div></div>
        <div className="beautify-bubble-image-grid">
          <div className="beautify-bubble-image-card"><div className="beautify-bubble-image-preview mine" style={bubbleImages.mine?{backgroundImage:`url("${bubbleImages.mine}")`}:undefined}>我的消息</div><b>我的气泡</b><div><button onClick={()=>myBubbleFileRef.current?.click()}><Upload size={14}/>{bubbleImages.mine?'更换图片':'上传图片'}</button><button disabled={!bubbleImages.mine} onClick={()=>void removeBubbleImage('mine')}>移除</button></div></div>
          <div className="beautify-bubble-image-card"><div className="beautify-bubble-image-preview partner" style={bubbleImages.partner?{backgroundImage:`url("${bubbleImages.partner}")`}:undefined}>宋祁的消息</div><b>宋祁的气泡</b><div><button onClick={()=>partnerBubbleFileRef.current?.click()}><Upload size={14}/>{bubbleImages.partner?'更换图片':'上传图片'}</button><button disabled={!bubbleImages.partner} onClick={()=>void removeBubbleImage('partner')}>移除</button></div></div>
        </div>
        <input ref={myBubbleFileRef} type="file" accept="image/*" hidden onChange={event=>void importBubbleImage('mine',event.target.files?.[0])}/>
        <input ref={partnerBubbleFileRef} type="file" accept="image/*" hidden onChange={event=>void importBubbleImage('partner',event.target.files?.[0])}/>
        <p className="beautify-help">支持 PNG、JPG、WebP 等常见图片，单张最大 5 MB。图片会随气泡尺寸铺展；文字颜色仍可在上方分别调整。</p>
      </section>
      <section className="beautify-section">
        <div className="beautify-section-title"><div className="beautify-file-icon"><FileCode2 size={18}/></div><div><b>自定义 CSS 主题</b><small>导入 .css 原文件，保留完整 CSS 文本</small></div></div>
        <input ref={fileRef} type="file" accept=".css,text/css,.txt,text/plain" hidden onChange={event => importCss(event.target.files?.[0])}/>
        <div className="beautify-actions">
          <button className="beautify-import-button" onClick={() => fileRef.current?.click()} disabled={busy}><Upload size={19}/><span><b>{busy ? '正在读取主题…' : '选择 CSS 文件'}</b><small>从手机文件中导入 .css</small></span></button>
          <button onClick={() => downloadCss(activeCss || DEFAULT_CSS, (prefs.chatThemeName || 'xiaowo-chat-theme') + '.css')}><Download size={17}/>导出 CSS</button>
        </div>
        <div className="beautify-file-state"><span className={activeCss && cssEnabled ? 'file-dot active' : 'file-dot'}/><span>{activeCss ? (prefs.chatThemeName || '自定义主题') + ' · ' + activeCss.length.toLocaleString() + ' 字符' + (cssEnabled ? ' · 已启用' : ' · 已暂停') : '尚未导入主题文件'}</span>{activeCss && <button onClick={() => update({customChatCssEnabled:!cssEnabled}, cssEnabled ? '已暂停 CSS，基础样式仍可使用' : '已重新启用 CSS 主题')}>{cssEnabled ? '暂停主题' : '启用主题'}</button>}<button onClick={() => { setCss(activeCss); setEditing(true); }}>编辑 CSS</button></div>
        <p className="beautify-help">CSS 原文件会完整保存在本机，并作用于小窝自己的聊天页面。主题只负责外观，不会添加按钮或脚本；为避免样式影响其他页面，所有普通选择器都会限制在聊天区域内，@import 外链样式会跳过。</p>
      </section>
      <section className="beautify-section">
        <div className="beautify-section-title"><div className="beautify-file-icon"><FileCode2 size={18}/></div><div><b>自己制作聊天主题 · 入门说明</b><small>不需要导入别人的主题，从这里开始写</small></div></div>
        <div className="beautify-guide">
          <p><b>1. 从最简单的选择器开始</b></p>
          <p>下面这些是小窝聊天页原生类名，可以直接复制到「编辑 CSS」里：</p>
          <pre>{'.chat-page { background: #fafafa; }\n.chat-header { background: #fff; }\n.chat-message-area { background: #fafafa; }\n.chat-bubble.mine-bubble { background: #333; color: #fff; }\n.chat-bubble.partner-bubble { background: #f1f1f1; color: #222; }\n.chat-message-name { color: #888; }\n.chat-input-shell { border-radius: 20px; }'}</pre>
          <p><b>2. 常用部位</b></p>
          <ul>
            <li><code>.chat-header</code>：聊天顶部栏</li>
            <li><code>.chat-message-area</code>：消息列表背景</li>
            <li><code>.chat-message-row.mine</code> / <code>.chat-message-row.partner</code>：我方 / 角色消息行</li>
            <li><code>.chat-bubble.mine-bubble</code> / <code>.chat-bubble.partner-bubble</code>：双方正文气泡</li>
            <li><code>.chat-message-name</code>：角色昵称</li>
            <li><code>.chat-reasoning-outside-bubble</code>：独立 Thinking 区域</li>
            <li><code>.chat-composer</code> / <code>.chat-input-shell</code>：底部输入区 / 输入框</li>
          </ul>
          <p><b>3. 修改步骤</b></p>
          <ol>
            <li>点「编辑 CSS」，先改颜色、圆角、间距等简单属性。</li>
            <li>点「保存并应用」，回到聊天页查看真实效果。</li>
            <li>不满意就继续编辑；导出 CSS 可以备份或分享主题。</li>
          </ol>
          <p><b>4. 注意</b></p>
          <p>自制主题只负责外观，不会添加不存在的按钮、插件或脚本。建议优先使用上面的类名；外部字体和图片尽量使用 HTTPS 或 data URL。Thinking、昵称、时间和工具记录是独立信息区，不属于正文气泡。</p>
        </div>
      </section>
      <section className="beautify-section">
        <div className="beautify-section-title"><div className="beautify-file-icon"><Check size={18}/></div><div><b>快速调整</b><small>不导入文件也可以先调整基础外观</small></div></div>
        <div className="beautify-range-row"><label>消息字号</label><strong>{prefs.fontSize ?? 14}px</strong><input type="range" min="12" max="20" value={prefs.fontSize ?? 14} onChange={e => update({ fontSize: Number(e.target.value) })}/></div>
        <div className="beautify-range-row"><label>气泡圆角</label><strong>{prefs.bubbleRadius ?? 19}px</strong><input type="range" min="8" max="30" value={prefs.bubbleRadius ?? 19} onChange={e => update({ bubbleRadius: Number(e.target.value) })}/></div>
        <div className="beautify-range-row"><label>消息间距</label><strong>{prefs.chatSpacing ?? 9}px</strong><input type="range" min="2" max="22" value={prefs.chatSpacing ?? 9} onChange={e => update({ chatSpacing: Number(e.target.value) })}/></div>
      </section>
      {notice && <p className="beautify-notice">{notice}</p>}
    </div>
    {editing && <div className="beautify-editor-scrim" onClick={() => setEditing(false)}><section className="beautify-editor" onClick={event => event.stopPropagation()}>
      <header><div><b>编辑 CSS</b><small>保存后立即应用到聊天页</small></div><button onClick={() => setEditing(false)}><X size={19}/></button></header>
      <textarea spellCheck={false} value={css} onChange={event => setCss(event.target.value)} placeholder=".chat-bubble { border-radius: 16px; }"/>
      <footer><button onClick={() => setEditing(false)}>取消</button><button className="primary" onClick={applyEditor}>保存并应用</button></footer>
    </section></div>}
  </section>;
}
