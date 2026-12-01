import { useEffect, useMemo, useRef, useState } from 'react';
import type { CSSProperties } from 'react';
import { scopeChatCss } from './chatCss';
import { readChatArchive, writeChatArchive, migrateFlutterChatMessages, writeFlutterConversationBackup, searchFlutterConversationArchive, loadChatStickers, saveChatStickers, readChatAsset, type ChatSticker, type StoredChatMessage } from './chatStore';
import { readLegacyChatData, getRuntimeInfo, nativeSaveGeneratedFile } from '../native';
import { migrateFlutterChatPreferences } from './chatPreferencesMigration';
import { captureChatMemory, migrateFlutterMemories, searchChatMemories } from './chatMemory';
import { loadChatApiConfig, streamChatReply, type ChatUsage } from './chatApi';
import { buildChatFiles, detectRequestedFileExtension, extractChatFileBlocks, stripChatFileBlocks, stripChatFileBlocksForDisplay } from './chatFiles';
import {
  ArrowUp, Pause, CalendarDays, FilePlus2, ImagePlus, Menu, MoreHorizontal,
  Search, Settings2, Smile, X, Plus, MessageSquareText, ChevronDown
} from 'lucide-react';
import './chat.css';

type ChatMessage = StoredChatMessage;
type Props = { onOpenDrawer: () => void; onOpenSettings: () => void; onOpenArchive: () => void; conversationId:string; onCreateConversation:()=>void };
type ChatPrefs = {showAvatar:boolean;showName:boolean;showTime:boolean;compact:boolean;enterSend:boolean;showBubbles:boolean;showReasoning:boolean;replyLayout:number;narratorEnabled?:boolean;worldbookEnabled?:boolean;worldbookJson?:string;additionalSystemPrompt?:string;myName?:string;fontSize:number;bubbleRadius:number;chatSpacing?:number;chatPageColor?:string;chatHeaderColor?:string;chatComposerColor?:string;chatInputColor?:string;chatBorderColor?:string;myBubbleColor?:string;partnerBubbleColor?:string;myTextColor?:string;partnerTextColor?:string;myBubbleOpacity?:number;partnerBubbleOpacity?:number;chatInputRadius?:number;customChatCss?:string;customChatCssEnabled?:boolean;partnerName:string;quickReplies:string[];myBubbleImageEnabled?:boolean;partnerBubbleImageEnabled?:boolean;chatWallpaperScale?:number;wallpaperPositionX?:number;wallpaperPositionY?:number};
const DEFAULT_PREFS:ChatPrefs={showAvatar:false,showName:true,showTime:true,compact:true,enterSend:true,showBubbles:true,showReasoning:true,replyLayout:0,narratorEnabled:true,worldbookEnabled:false,worldbookJson:'',additionalSystemPrompt:'',myName:'我',fontSize:14,bubbleRadius:19,chatPageColor:'#FAFAFA',chatHeaderColor:'#FAFAFA',chatComposerColor:'#FAFAFA',chatInputColor:'#FFFFFF',chatBorderColor:'#E7E7E7',myBubbleColor:'#333333',partnerBubbleColor:'#F1F1F1',myTextColor:'#FFFFFF',partnerTextColor:'#222222',myBubbleOpacity:1,partnerBubbleOpacity:1,chatInputRadius:23,chatWallpaperScale:1,wallpaperPositionX:0,wallpaperPositionY:0,partnerName:'宋祁',quickReplies:['在吗','抱抱','晚安']};
function loadPrefs():ChatPrefs{try{return {...DEFAULT_PREFS,...JSON.parse(localStorage.getItem('xiaowo.chat.preferences.v1')||'{}')};}catch{return DEFAULT_PREFS;}}
function resolveWorldbookContexts(raw:string,context:string,activeContactId:string):{before:string;after:string}{
  try{
    const decoded=JSON.parse(raw);
    let entries:any=Array.isArray(decoded)?decoded:decoded?.entries??decoded?.worldbook?.entries??decoded?.data?.entries??decoded?.character_book?.entries;
    const values=Array.isArray(entries)?entries:Object.values(entries||{});
    const before:string[]=[],after:string[]=[];
    for(const entry of values as any[]){
      if(!entry||entry.enabled===false||entry.disable===true)continue;
      if(entry.scope==='contact'){
        const contacts=Array.isArray(entry.contacts)?entry.contacts.map(String):[];
        if(!activeContactId||!contacts.includes(activeContactId))continue;
      }
      const content=String(entry.content||'').trim();if(!content)continue;
      const words=(value:any):string[]=>Array.isArray(value)?value.map(String).map(x=>x.trim()).filter(Boolean):String(value||'').split(/[,，;；\n]/).map(x=>x.trim()).filter(Boolean);
      const primary=words(entry.key??entry.keys),secondary=words(entry.keysecondary??entry.secondary_keys);
      const constant=entry.trigger==='always'||entry.constant===true||entry.always_active===true||(entry.trigger===''&&primary.length===0);
      const match=primary.length>0&&primary.some(word=>context.toLowerCase().includes(word.toLowerCase()));
      const selective=entry.selective===true;
      const secondaryMatch=secondary.length===0||secondary.some(word=>context.toLowerCase().includes(word.toLowerCase()));
      if(!constant&&!(match&&(!selective||secondaryMatch)))continue;
      const title=String(entry.comment||entry.name||'世界书设定').trim()||'世界书设定';
      (entry.position==='before'?before:after).push('['+title+']\n'+content);
    }
    return {before:before.join('\n\n').slice(0,10000),after:after.join('\n\n').slice(0,10000)};
  }catch{return {before:'',after:''}}
}
function retrieveOriginalMessages(archive:ChatMessage[],query:string,recentIds:Set<string>){
  const terms=query.toLowerCase().split(/[\\s，。！？、；：,.!?;:（）()\\[\\]{}]+/).filter(x=>x.length>1);
  if(!terms.length)return [];
  return archive.filter(item=>!recentIds.has(item.id)&&item.text.trim().length>0).map(item=>{
    const text=item.text.toLowerCase();
    const score=terms.reduce((sum,term)=>sum+(text.includes(term)?(term.length>3?2:1):0),0);
    return {item,score};
  }).filter(x=>x.score>0).sort((a,b)=>b.score-a.score).slice(0,3).map(x=>x.item);
}
function formatTokenCount(value:number):string{return Math.max(0,Math.floor(value)).toLocaleString('zh-CN');}
function replySegments(text:string, mode:number):string[] {
  const value=text.trim();
  if(mode!==1 || !value || value.includes('```') || value.split('\n').some(line=>/^\s*(#{1,6}\s|>|[-*+]\s|\d+[.)]\s|\|)/.test(line))) return [text];
  return value.split(/\n\s*\n+/).flatMap(paragraph=>{
    const pieces=paragraph.split(/(?<=[。！？!?；;])/).map(part=>part.trim()).filter(Boolean);
    return pieces.length===1 && pieces[0].length>42
      ? (pieces[0].split(/(?<=[，,、])/).map(part=>part.trim()).filter(Boolean).length>1 ? pieces[0].split(/(?<=[，,、])/).map(part=>part.trim()).filter(Boolean) : pieces)
      : pieces;
  });
}

export function ChatPage({ onOpenDrawer, onOpenSettings, onOpenArchive, conversationId, onCreateConversation }: Props) {
  const [messages, setMessages] = useState<ChatMessage[]>([]);
  const [bubbleImages,setBubbleImages]=useState<{mine:string;partner:string}>({mine:'',partner:''});
  const [chatAssets,setChatAssets]=useState<{myAvatar:string;partnerAvatar:string;wallpaper:string}>({myAvatar:'',partnerAvatar:'',wallpaper:''});
  const bubbleImageUrlsRef=useRef<string[]>([]);
  const [archiveLoaded, setArchiveLoaded] = useState(false);
  const [sending,setSending]=useState(false);
  const [showJumpLatest,setShowJumpLatest]=useState(false);
  const [prefs,setPrefs]=useState<ChatPrefs>(loadPrefs);
  const [draft, setDraft] = useState('');
  const [pendingMedia,setPendingMedia]=useState<{kind:'image'|'file';data:string;name:string;size:number;mime:string;sticker?:boolean;extractedText?:string}|null>(null);
  const [stickers,setStickers]=useState<ChatSticker[]>([]);
  const [stickerCategories,setStickerCategories]=useState<string[]>(()=>{try{return JSON.parse(localStorage.getItem('xiaowo.chat.sticker-categories.v1')||'[\"默认\"]')}catch{return ['默认']}});
  const [showStickerLibrary,setShowStickerLibrary]=useState(false);
  const [stickerCategory,setStickerCategory]=useState('全部');
  const [newStickerCategory,setNewStickerCategory]=useState('');
  const stickerInputRef=useRef<HTMLInputElement>(null);
  const [showEmojiPicker,setShowEmojiPicker]=useState(false);
  const [imagePreview,setImagePreview]=useState<{src:string;alt:string}|null>(null);
  const imageInputRef=useRef<HTMLInputElement>(null);
  const fileInputRef=useRef<HTMLInputElement>(null);
  useEffect(()=>{void loadChatStickers().then(setStickers)},[]);
  const [searching, setSearching] = useState(false);
  const [query, setQuery] = useState('');
  const [searchType,setSearchType]=useState<'all'|'images'|'files'>('all');
  const [displayLimit,setDisplayLimit]=useState(80);
  const pendingPrependRef=useRef<{height:number;top:number}|null>(null);
  const pendingScrollRestoreRef=useRef<{id:string;offset:number}|null>(null);
  const scrollSaveTimerRef=useRef<number|null>(null);
  const [showMore, setShowMore] = useState(false);
  const [showUsagePanel,setShowUsagePanel]=useState(false);
  const [showAttach, setShowAttach] = useState(false);
  const [dateFilter, setDateFilter] = useState('');
  const [toast, setToast] = useState('');
  const [actionMessageId, setActionMessageId] = useState<string | null>(null);
  const [replyingTo, setReplyingTo] = useState<ChatMessage | null>(null);
  const [expandedDetails, setExpandedDetails] = useState<Record<string, boolean>>({});
  const [batchMode,setBatchMode]=useState(false);
  const [selectedMessageIds,setSelectedMessageIds]=useState<string[]>([]);
  const [favoritesOnly,setFavoritesOnly]=useState(false);
  const backupInputRef=useRef<HTMLInputElement>(null);
  const inputRef = useRef<HTMLTextAreaElement>(null);
  const listRef = useRef<HTMLDivElement>(null);
  const stickToLatestRef = useRef(true);
  const touchTimer = useRef<number | null>(null);
  const abortRef = useRef<AbortController | null>(null);
  const usageTotals=useMemo(()=>{
    const totals={input:0,output:0,cacheHit:0,cacheMiss:0,cacheCreation:0,responses:0,cacheResponses:0,hasCache:false};
    for(const item of messages){
      if(item.role!=='assistant')continue;
      const hasCache=item.cacheInfoAvailable===true||typeof item.cacheHitTokens==='number'||typeof item.cacheMissTokens==='number';
      const hasAny=[item.inputTokens,item.outputTokens,item.cacheHitTokens,item.cacheMissTokens,item.cacheCreationTokens].some(value=>typeof value==='number')||hasCache;
      if(!hasAny)continue;
      totals.responses++;
      totals.input+=item.inputTokens||0;totals.output+=item.outputTokens||0;
      totals.cacheHit+=item.cacheHitTokens||0;totals.cacheMiss+=item.cacheMissTokens||0;
      totals.cacheCreation+=item.cacheCreationTokens||0;
      if(hasCache){totals.hasCache=true;totals.cacheResponses++}
    }
    return totals;
  },[messages]);

  useEffect(()=>{
    let cancelled=false;let urls:string[]=[];
    const loadAssets=async()=>{
      try{
        const [mine,partner,wallpaper]=await Promise.all([readChatAsset('my-avatar'),readChatAsset('partner-avatar'),readChatAsset('chat-wallpaper')]);
        if(cancelled)return;
        urls.forEach(URL.revokeObjectURL);urls=[];
        const make=(blob:Blob|null)=>{if(!blob)return '';const url=URL.createObjectURL(blob);urls.push(url);return url;};
        setChatAssets({myAvatar:make(mine),partnerAvatar:make(partner),wallpaper:make(wallpaper)});
      }catch{/* optional profile and wallpaper assets */}
    };
    void loadAssets();
    window.addEventListener('xiaowo:chat-profile-assets',loadAssets);
    return()=>{cancelled=true;window.removeEventListener('xiaowo:chat-profile-assets',loadAssets);urls.forEach(URL.revokeObjectURL);};
  },[]);
  useEffect(() => {
    let cancelled=false;
    const loadBubbleImages=async()=>{
      try{
        const [mine,partner]=await Promise.all([readChatAsset('my-bubble'),readChatAsset('partner-bubble')]);
        if(cancelled)return;
        const urls=[mine,partner].filter((blob):blob is Blob=>!!blob).map(blob=>URL.createObjectURL(blob));
        bubbleImageUrlsRef.current.forEach(url=>URL.revokeObjectURL(url));
        bubbleImageUrlsRef.current=urls;
        setBubbleImages({mine:mine?urls[0]:'',partner:partner?urls[mine?1:0]:''});
      }catch{/* bubble art is optional; keep color bubbles available */}
    };
    void loadBubbleImages();
    window.addEventListener('xiaowo:chat-bubble-images',loadBubbleImages);
    return()=>{cancelled=true;window.removeEventListener('xiaowo:chat-bubble-images',loadBubbleImages);bubbleImageUrlsRef.current.forEach(url=>URL.revokeObjectURL(url));bubbleImageUrlsRef.current=[];};
  },[]);

  useEffect(() => {
    let cancelled = false;
    if(scrollSaveTimerRef.current!==null){window.clearTimeout(scrollSaveTimerRef.current);scrollSaveTimerRef.current=null;}
    pendingPrependRef.current=null;
    setArchiveLoaded(false);
    setMessages([]);
    setDisplayLimit(80);
    pendingScrollRestoreRef.current=null;
    void (async () => {
      const existing = await readChatArchive(conversationId);
      if (existing.length > 0) {
        if (!cancelled) {
          const savedRaw=localStorage.getItem('xiaowo.chat.read-position.'+conversationId);
          if(savedRaw){try{const saved=JSON.parse(savedRaw) as {id?:string;offset?:number};if(saved.id){const index=existing.findIndex(item=>item.id===saved.id);if(index>=0){pendingScrollRestoreRef.current={id:saved.id,offset:Number(saved.offset)||0};setDisplayLimit(Math.max(80,existing.length-index+30));}}}catch{}}
          setMessages(existing); setArchiveLoaded(true);
        }
        return;
      }
      const alreadyMigrated = localStorage.getItem('xiaowo.chat.flutter-migrated.v1') === 'true';
      if (!alreadyMigrated && conversationId==='hybrid-main') {
        const legacy = await readLegacyChatData();
        if (legacy.available && Object.keys(legacy.preferences || {}).length > 0) {
          const migrated = migrateFlutterChatMessages(legacy.preferences);
          if (migrated.length > 0) await writeChatArchive(migrated,conversationId);
          localStorage.setItem('xiaowo.chat.flutter-migrated.v1', 'true');
          if (!cancelled) setMessages(migrated);
        }
      }
      if (!cancelled) setArchiveLoaded(true);
    })();
    return () => { cancelled = true; };
  }, [conversationId]);
  useEffect(() => {
    if (archiveLoaded) void writeChatArchive(messages,conversationId);
  }, [messages, archiveLoaded, conversationId]);
  useEffect(()=>{
    const key='xiaowo.chat.draft.'+conversationId;
    setDraft(localStorage.getItem(key)||'');
  },[conversationId]);
  useEffect(()=>{
    const key='xiaowo.chat.draft.'+conversationId;
    if(draft.trim())localStorage.setItem(key,draft);else localStorage.removeItem(key);
  },[draft,conversationId]);
  useEffect(()=>{const update=(event:Event)=>setPrefs((event as CustomEvent<ChatPrefs>).detail||loadPrefs());window.addEventListener('xiaowo:chat-preferences',update);return()=>window.removeEventListener('xiaowo:chat-preferences',update);},[]);
  useEffect(()=>{
    let cancelled=false;
    void (async()=>{
      const legacy=await readLegacyChatData();
      if(cancelled||!legacy.available)return;
      const prefs=legacy.preferences||{};
      if(localStorage.getItem('xiaowo.chat.flutter-conversations-migrated.v1')!=='true'){
        await writeFlutterConversationBackup(prefs);
        localStorage.setItem('xiaowo.chat.flutter-conversations-migrated.v1','true');
      }
      migrateFlutterMemories(prefs);
      for(const key of ['xiaowo.contacts.v1','xiaowo.contacts.active.v1','xiaowo.promptManager.items.v1']){
        if(!localStorage.getItem(key)&&prefs[key])localStorage.setItem(key,prefs[key]);
      }
    })();
    return()=>{cancelled=true};
  },[]);
  useEffect(()=>{
    let cancelled=false;
    void (async()=>{
      if(localStorage.getItem('xiaowo.chat.preferences.v1'))return;
      const legacy=await readLegacyChatData();
      if(cancelled||!legacy.available||!Object.keys(legacy.preferences||{}).some(key=>key.startsWith('chat.')))return;
      const migrated=migrateFlutterChatPreferences(legacy.preferences);
      localStorage.setItem('xiaowo.chat.preferences.v1',JSON.stringify(migrated));
      if(!cancelled){
        setPrefs(old=>({...old,...migrated} as ChatPrefs));
        window.dispatchEvent(new CustomEvent('xiaowo:chat-preferences',{detail:migrated}));
      }
    })();
    return()=>{cancelled=true};
  },[]);
  useEffect(()=>{const css=prefs.customChatCss||'';if(!css.trim()||prefs.customChatCssEnabled===false)return;const style=document.createElement('style');style.dataset.xiaowoChatTheme='true';style.textContent=scopeChatCss(css);document.head.appendChild(style);return()=>style.remove();},[prefs.customChatCss,prefs.customChatCssEnabled]);
  useEffect(() => {
    const element=listRef.current;
    if(!element)return;
    const onScroll=()=>{
      const distance=element.scrollHeight-element.scrollTop-element.clientHeight;
      const near=distance<110;
      stickToLatestRef.current=near;
      setShowJumpLatest(!near&&messages.length>0);
      if(scrollSaveTimerRef.current!==null)window.clearTimeout(scrollSaveTimerRef.current);
      scrollSaveTimerRef.current=window.setTimeout(()=>{
        const rows=element.querySelectorAll<HTMLElement>('[data-message-id]');
        let anchor:HTMLElement|undefined;
        for(const row of Array.from(rows)){if(row.getBoundingClientRect().bottom>element.getBoundingClientRect().top){anchor=row;break;}}
        if(anchor){const offset=anchor.getBoundingClientRect().top-element.getBoundingClientRect().top;localStorage.setItem('xiaowo.chat.read-position.'+conversationId,JSON.stringify({id:anchor.dataset.messageId,offset}));}
      },260);
    };
    element.addEventListener('scroll',onScroll,{passive:true});
    return()=>element.removeEventListener('scroll',onScroll);
  },[messages.length,archiveLoaded,conversationId]);
  useEffect(()=>()=>{if(scrollSaveTimerRef.current!==null)window.clearTimeout(scrollSaveTimerRef.current);},[]);
  useEffect(()=>{
    const pending=pendingPrependRef.current;const element=listRef.current;
    if(pending&&element){element.scrollTop=element.scrollHeight-pending.height+pending.top;pendingPrependRef.current=null;}
  },[displayLimit]);
  useEffect(()=>{
    const pending=pendingScrollRestoreRef.current;const element=listRef.current;
    if(!pending||!element||!archiveLoaded)return;
    const row=Array.from(element.querySelectorAll<HTMLElement>('[data-message-id]')).find(item=>item.dataset.messageId===pending.id);
    if(row){const delta=row.getBoundingClientRect().top-element.getBoundingClientRect().top-pending.offset;element.scrollTop+=delta;pendingScrollRestoreRef.current=null;stickToLatestRef.current=false;setShowJumpLatest(true);}
  },[archiveLoaded,displayLimit,messages.length]);
  useEffect(() => {
    if(stickToLatestRef.current&&!pendingScrollRestoreRef.current) {
      const element=listRef.current;
      if(element) element.scrollTop=element.scrollHeight;
    }
  },[messages.length,archiveLoaded]);

  // Keep the newest message visible while a long reply grows over multiple streamed chunks.
  useEffect(()=>{
    const element=listRef.current;
    const content=element?.firstElementChild;
    if(!element||!content||typeof ResizeObserver==='undefined')return;
    const observer=new ResizeObserver(()=>{
      if(stickToLatestRef.current) element.scrollTop=element.scrollHeight;
    });
    observer.observe(content);
    return()=>observer.disconnect();
  },[archiveLoaded,messages.length]);
  function jumpToLatest(){
    stickToLatestRef.current=true;
    setShowJumpLatest(false);
    listRef.current?.scrollTo({top:listRef.current.scrollHeight,behavior:'smooth'});
  }
  function resizeComposer(target:HTMLTextAreaElement){
    target.style.height='auto';
    target.style.height=Math.min(target.scrollHeight,116)+'px';
  }

  const visible = useMemo(() => messages.filter(message => {
    const searchText=[message.text,message.attachmentName||'',message.attachmentText||'',...(message.generatedAttachments||[]).map(file=>file.name)].join(' ').toLowerCase();
    const matchesText = !query.trim() || searchText.includes(query.trim().toLowerCase());
    const matchesDate = !dateFilter || message.time.startsWith(dateFilter);
    const hasImage=!!message.imagePath||!!message.stickerUrl||message.generatedAttachments?.some(file=>file.mime.startsWith('image/'));
    const hasFile=!!message.attachmentPath||!!message.audioPath||!!message.attachmentName||!!message.generatedAttachments?.length;
    const matchesType=searchType==='all'||(searchType==='images'?hasImage:hasFile);
    return matchesText && matchesDate && matchesType && (!favoritesOnly||!!message.favorite);
  }), [messages, query, dateFilter, favoritesOnly,searchType]);
  const renderedVisible=useMemo(()=>visible.slice(-displayLimit),[visible,displayLimit]);
  useEffect(()=>{setDisplayLimit(80);},[query,dateFilter,searchType,favoritesOnly]);
  useEffect(()=>{
    const element=listRef.current;if(!element)return;
    const onScroll=()=>{
      if(element.scrollTop<90&&renderedVisible.length<visible.length){
        pendingPrependRef.current={height:element.scrollHeight,top:element.scrollTop};
        setDisplayLimit(value=>Math.min(visible.length,value+80));
      }
    };
    element.addEventListener('scroll',onScroll,{passive:true});
    return()=>element.removeEventListener('scroll',onScroll);
  },[visible.length,renderedVisible.length]);

  function startMessagePress(id: string) {
    if (touchTimer.current !== null) window.clearTimeout(touchTimer.current);
    touchTimer.current = window.setTimeout(() => { setActionMessageId(id); touchTimer.current = null; }, 550);
  }
  function cancelMessagePress() {
    if (touchTimer.current !== null) window.clearTimeout(touchTimer.current);
    touchTimer.current = null;
  }
  function notify(value: string) {
    setToast(value);
    window.setTimeout(() => setToast(''), 2200);
  }
  function readFileAsDataUrl(file:File):Promise<string>{return new Promise((resolve,reject)=>{const reader=new FileReader();reader.onload=()=>resolve(String(reader.result||''));reader.onerror=()=>reject(reader.error||new Error('文件读取失败'));reader.readAsDataURL(file)});}
  async function handlePickedFile(file:File,kind:'image'|'file'){
    const limit=kind==='image'?8:15;
    if(file.size>limit*1024*1024){notify(kind==='image'?'图片不能超过 8 MB':'文件不能超过 15 MB');return;}
    try{
      const data=await readFileAsDataUrl(file);
      let extractedText:string|undefined;
      let extractionNotice='';
      if(kind==='file'){
        const lowerName=file.name.toLowerCase();
        const isPdf=file.type==='application/pdf'||lowerName.endsWith('.pdf');
        const isDocx=file.type==='application/vnd.openxmlformats-officedocument.wordprocessingml.document'||lowerName.endsWith('.docx');
        const isPlainText=/^(text\/|application\/(json|xml))/.test(file.type)||/\.(txt|md|csv|json|xml|ya?ml|log)$/i.test(file.name);
        try{
          if(isPlainText){
            extractedText=await file.text();
          }else if(isPdf){
            const pdfjs=await import('pdfjs-dist/legacy/build/pdf.mjs');
            const pdfWorker=await import('pdfjs-dist/legacy/build/pdf.worker.mjs?url');
            pdfjs.GlobalWorkerOptions.workerSrc=pdfWorker.default;
            const pdf=await pdfjs.getDocument({data:await file.arrayBuffer(),useSystemFonts:true}).promise;
            const pages:string[]=[];
            const pageLimit=Math.min(pdf.numPages,80);
            for(let pageNumber=1;pageNumber<=pageLimit;pageNumber++){
              const page=await pdf.getPage(pageNumber);
              const content=await page.getTextContent();
              const pageText=content.items.filter((item):item is typeof item & {str:string}=>'str' in item).map(item=>item.str).join(' ');
              if(pageText.trim())pages.push('[第 '+pageNumber+' 页]\n'+pageText);
              if(pages.join('\n').length>=120000)break;
            }
            extractedText=pages.join('\n\n');
            if(pdf.numPages>pageLimit)extractionNotice='PDF 超过 80 页，本轮只提取前 80 页。';
            if(!extractedText.trim())extractionNotice='PDF 未提取到可复制文本，可能是扫描图片版 PDF。';
          }else if(isDocx){
            const mammoth=await import('mammoth');
            const result=await mammoth.extractRawText({arrayBuffer:await file.arrayBuffer()});
            extractedText=result.value;
            if(result.messages?.length)extractionNotice='DOCX 中有部分内容可能无法完整提取。';
          }
          if(extractedText&&extractedText.length>120000){
            extractedText=extractedText.slice(0,120000)+'\n[文件内容过长，后续内容未加入本轮上下文]';
          }
        }catch(error){
          extractionNotice='文本提取失败：'+(error instanceof Error?error.message:'未知错误');
          extractedText=undefined;
        }
      }
      setPendingMedia({kind,data,name:file.name,size:file.size,mime:file.type||'application/octet-stream',extractedText});
      setShowAttach(false);
      if(extractionNotice)notify(extractionNotice);
      else if(kind==='file'&&!extractedText)notify('文件已附加，当前格式暂不支持提取文本');
    }catch(error){notify(error instanceof Error?error.message:'读取文件失败');}
  }
  async function addStickers(files:File[]){
    const additions:ChatSticker[]=[];
    for(const file of files){
      if(!file.type.startsWith('image/')){notify(file.name+' 不是图片，已跳过');continue;}
      if(file.size>2*1024*1024){notify(file.name+' 超过 2 MB，已跳过');continue;}
      try{
        const dataUrl=await readFileAsDataUrl(file);
        const category=stickerCategory==='全部'?'默认':stickerCategory;
        additions.push({id:'sticker-'+Date.now()+'-'+Math.random().toString(36).slice(2,7),name:file.name.replace(/\.[^.]+$/,'').slice(0,30)||'贴纸',category,dataUrl,createdAt:new Date().toISOString()});
      }catch{notify(file.name+' 读取失败，已跳过');}
    }
    if(!additions.length)return;
    const next=[...additions,...stickers];
    setStickers(next);
    await saveChatStickers(next);
    const category=additions[0].category;
    const categories=Array.from(new Set([...stickerCategories,...additions.map(item=>item.category)]));
    setStickerCategories(categories);
    localStorage.setItem('xiaowo.chat.sticker-categories.v1',JSON.stringify(categories));
    setStickerCategory(category);
    notify('已添加 '+additions.length+' 张贴纸');
  }
  async function removeSticker(id:string){const next=stickers.filter(item=>item.id!==id);setStickers(next);await saveChatStickers(next);}
  function chooseSticker(item:ChatSticker){setPendingMedia({kind:'image',data:item.dataUrl,name:item.name,size:0,mime:'image/*',sticker:true});setShowStickerLibrary(false);setShowEmojiPicker(false);}
  function addStickerCategory(){const name=newStickerCategory.trim().slice(0,18);if(!name)return;const categories=Array.from(new Set([...stickerCategories,name]));setStickerCategories(categories);localStorage.setItem('xiaowo.chat.sticker-categories.v1',JSON.stringify(categories));setStickerCategory(name);setNewStickerCategory('');notify('已创建贴纸分类「'+name+'」');}
  const emojiList=['😀','😃','😄','😁','🥹','😂','🤣','🥲','😊','😍','🥰','😘','🥺','😭','😤','😳','🤗','🤭','🫶','❤️','🩷','🧡','💛','💚','🩵','💙','💜','🤍','🖤','💕','💞','💗','👍','👏','🙏','🫂','✨','⭐','🌙','🌸','🌷','🍓','🍑','☕','🎧'];
  function insertEmoji(value:string){const input=inputRef.current;const start=input?.selectionStart??draft.length;const end=input?.selectionEnd??draft.length;setDraft(old=>old.slice(0,start)+value+old.slice(end));setShowEmojiPicker(false);requestAnimationFrame(()=>{input?.focus();input?.setSelectionRange(start+value.length,start+value.length)});}
  async function send() {
    const text = draft.trim();
    if ((!text&&!pendingMedia) || sending || !archiveLoaded) return;
    const userMessage:ChatMessage={id:'user-'+Date.now(),role:'user',text,time:new Date().toISOString(),replyToText:replyingTo?.text,replyToMine:replyingTo?.role==='user',...(pendingMedia?.kind==='image'&&!pendingMedia.sticker?{imagePath:pendingMedia.data}:{}),...(pendingMedia?.sticker?{stickerUrl:pendingMedia.data}:{}),...(pendingMedia?.kind==='file'?{attachmentPath:pendingMedia.data,attachmentName:pendingMedia.name,attachmentSize:pendingMedia.size,attachmentText:pendingMedia.extractedText}:{})};
    const assistantId='assistant-'+Date.now();
    const assistantMessage:ChatMessage={id:assistantId,role:'assistant',text:'',time:new Date().toISOString()};
    const history=[...messages,userMessage];
    setMessages(old=>[...old,userMessage,assistantMessage]);
    captureChatMemory(text,conversationId,userMessage.time);
    setDraft('');
    setPendingMedia(null);
    if(inputRef.current)inputRef.current.style.height='auto';
    setShowAttach(false);
    setReplyingTo(null);
    setSending(true);
    const controller=new AbortController();
    abortRef.current=controller;
    try{
      const config=await loadChatApiConfig();
      const recentLimit=Math.max(0,Math.min(100,config.maxHistory??40));
      const recentMessages=recentLimit===0?history.slice(-1):history.slice(-(recentLimit+1));
      const requestMessages:{role:'system'|'user'|'assistant';content:any}[]=[];
      const triggers=new Set(['always',prefs.narratorEnabled===false?'narrator_off':'narrator_on',prefs.replyLayout===1?'reply_chat':'reply_long']);
      let managed:any[]=[];
      try{const parsed=JSON.parse(localStorage.getItem('xiaowo.promptManager.items.v1')||'[]');if(Array.isArray(parsed))managed=parsed}catch{}
      if(!managed.length)managed=[
        {content:'你在「小窝」这个私人空间里。你就是你自己，不是客服。说话自然、有温度，保持角色一致。',enabled:true,trigger:'always'},
        {content:'可以自然使用括号描写动作、神态和环境，不要每句话都写旁白。',enabled:true,trigger:'narrator_on'},
        {content:'以直接对话为主，不主动添加括号动作、神态或环境旁白。',enabled:true,trigger:'narrator_off'},
        {content:'回复时采用完整长段模式，允许写连贯完整的段落。',enabled:true,trigger:'reply_long'},
        {content:'回复时采用即时聊天分句模式，按自然完整的短句分开，代码、表格和列表保持原样。',enabled:true,trigger:'reply_chat'},
        {content:'没有明确记忆或原文依据时，不要假装记得，也不要编造共同经历。',enabled:true,trigger:'always'}
      ];
      for(const prompt of managed){if(prompt?.enabled!==false&&triggers.has(String(prompt?.trigger||'always'))&&String(prompt?.content||'').trim())requestMessages.push({role:'system',content:String(prompt.content).trim()})}
      if(prefs.additionalSystemPrompt?.trim())requestMessages.push({role:'system',content:prefs.additionalSystemPrompt.trim()});
      let contacts:any[]=[];
      try{const parsed=JSON.parse(localStorage.getItem('xiaowo.contacts.v1')||'[]');if(Array.isArray(parsed))contacts=parsed}catch{}
      const activeContactId=conversationId.startsWith('contact-')?conversationId.slice('contact-'.length):(localStorage.getItem('xiaowo.contacts.active.v1')||'songqi');
      const activeContact=contacts.find(item=>item?.id===activeContactId)||null;
      const persona=[activeContact?.bio?.trim()?('简介：'+activeContact.bio.trim()):'',activeContact?.prompt?.trim()?('角色设定：'+activeContact.prompt.trim()):''].filter(Boolean).join('\n\n');
      if(persona)requestMessages.push({role:'system',content:'当前聊天联系人的资料与角色设定：\n'+persona});
      const wantsFile=/(生成|制作|做成|整理成|导出|发给我|给我|做一个|创建).{0,24}(文件|文档|表格|PPT|幻灯片|PDF|Word|Excel|网页|HTML|DOCX|XLSX|PPTX)|\.(docx?|xlsx?|pptx?|pdf|html?|csv|txt|md|json|xml|css|js|ts|py|svg|yaml|yml|sql|sh)\b/i.test(text);
      const requestedFileExtension=wantsFile?(detectRequestedFileExtension(text)||'txt'):undefined;
      if(wantsFile)requestMessages.push({role:'system',content:'【文件交付协议】用户要的是可下载的真实文件，不是聊天里展示源码。目标格式：.'+requestedFileExtension+'。优先使用 '+String.fromCharCode(96).repeat(3)+'file filename="文件名.'+requestedFileExtension+'" 专用文件块，文件块内部只放完整文件内容。若不能使用专用文件块，必须把完整内容放在一个语言正确的代码块中；DOCX/PDF/PPTX 请用 Markdown 正文，XLSX/CSV 请用 CSV 或 Markdown 表格，HTML/JS/Python 等请给完整源码。正文只写一句简短说明，不要把完整源码重复贴在正文。不要只回复 sandbox 临时路径；没有真实内容就明确说明无法生成。'});
      for(const item of recentMessages){
        const quoted=item.replyToText?'[引用消息：'+(item.replyToMine?'我':(prefs.partnerName||'宋祁'))+'：'+item.replyToText+']\n':'';
        const fileNote=item.attachmentName?'[用户附加文件：'+item.attachmentName+'，'+formatFileSize(item.attachmentSize||0)+'。'+(item.attachmentText?'文件内容如下：\n'+item.attachmentText:'文件已保存在聊天记录中，当前格式未提取文本。')+']\n':'';
        const imageData=item.imagePath||item.stickerUrl;
        if(imageData?.startsWith('data:image/')){requestMessages.push({role:item.role,content:[{type:'text',text:(quoted+fileNote+item.text)||(item.stickerUrl?'发送了一张贴纸。':'请看看这张图片。')},{type:'image_url',image_url:{url:imageData}}]});}
        else{requestMessages.push({role:item.role,content:quoted+fileNote+item.text});}
      }
      const dynamicContext:string[]=[];
      if(prefs.worldbookEnabled&&prefs.worldbookJson){
        const worldbook=resolveWorldbookContexts(prefs.worldbookJson,history.map(item=>item.text).join('\n'),String(activeContact?.id||activeContactId));
        if(worldbook.before)dynamicContext.push('[世界书前置设定]\n'+worldbook.before);
        if(worldbook.after)dynamicContext.push('[本轮世界书补充设定]\n'+worldbook.after);
      }
      const recentIds=new Set(recentMessages.map(item=>item.id));
      const originalMatches=retrieveOriginalMessages(messages,text,recentIds);
      if(originalMatches.length)dynamicContext.push('[相关原始聊天记录]\n以下内容来自本地完整聊天档案，保持原文，不是摘要：\n'+originalMatches.map(item=>'['+(item.role==='user'?'用户':'宋祁')+'｜'+new Date(item.time).toLocaleString('zh-CN')+']\n'+item.text).join('\n\n'));
      const excludedArchiveKeys=new Set(messages.map(item=>item.time+':'+item.role+':'+item.text));
      const archivedMatches=await searchFlutterConversationArchive(text,excludedArchiveKeys,3);
      if(archivedMatches.length)dynamicContext.push('[其他聊天窗口中的相关原始记录]\n以下内容来自此前聊天窗口，保持原文，不是摘要：\n'+archivedMatches.map(item=>'['+item.conversationTitle+'｜'+(item.role==='user'?'用户':'宋祁')+'｜'+new Date(item.time).toLocaleString('zh-CN')+']\n'+item.text).join('\n\n'));
      const memoryMatches=searchChatMemories(text,4);
      if(memoryMatches.length)dynamicContext.push('[独立长期记忆]\n以下记忆仅作辅助背景，不得覆盖用户当前表达：\n'+memoryMatches.map(item=>'- ['+item.category+'] '+item.content).join('\n'));
      if(dynamicContext.length){
        const latest=[...requestMessages].reverse().find(item=>item.role==='user');
        if(latest)latest.content+='\n\n[本轮检索到的补充背景，仅供理解当前问题]\n'+dynamicContext.join('\n\n');
      }
      let streamedText='',streamedReasoning='';
      let streamedUsage:ChatUsage|undefined;
      await streamChatReply(config,requestMessages,controller.signal,delta=>{
        streamedText+=delta.text;streamedReasoning+=delta.reasoning;
        if(delta.usage)streamedUsage={...streamedUsage,...delta.usage,cacheInfoAvailable:delta.usage.cacheInfoAvailable===true||streamedUsage?.cacheInfoAvailable===true};
        setMessages(old=>old.map(item=>item.id===assistantId?{
          ...item,
          text:stripChatFileBlocksForDisplay(streamedText,requestedFileExtension),
          reasoning:streamedReasoning
        }:item));
        if(stickToLatestRef.current)listRef.current?.scrollTo({top:listRef.current.scrollHeight,behavior:'auto'});
      });
      if(streamedUsage)setMessages(old=>old.map(item=>item.id===assistantId?{...item,...streamedUsage}:item));
      const fileBlocks=extractChatFileBlocks(streamedText,requestedFileExtension);
      if(fileBlocks.length){
        try{
          const generatedAttachments=await buildChatFiles(fileBlocks);
          const displayText=stripChatFileBlocks(streamedText,requestedFileExtension).trim();
          setMessages(old=>old.map(item=>item.id===assistantId?{...item,text:displayText||'文件已制作完成，附件在下方。',generatedAttachments}:item));
        }catch(fileError){
          setMessages(old=>old.map(item=>item.id===assistantId?{...item,text:'文件内容已收到，但转换附件失败：'+(fileError instanceof Error?fileError.message:String(fileError))}:item));
        }
      }else if(wantsFile){
        setMessages(old=>old.map(item=>item.id===assistantId?{...item,text:'这次没有生成可下载附件。模型没有按文件交付格式返回可转换的完整内容，请再试一次，或换一个支持完整文件内容输出的模型。'}:item));
      }
      setMessages(old=>old.map(item=>item.id===assistantId&&!item.text.trim()?{...item,text:'（接口已完成响应，但没有返回文本内容）'}:item));
    }catch(error){
      const message=controller.signal.aborted?'已停止生成':(error instanceof Error?error.message:'未知错误');
      setMessages(old=>old.map(item=>item.id===assistantId?{...item,text:item.text||('请求失败：'+message)}:item));
    }finally{
      abortRef.current=null;
      setSending(false);
    }
  }
  async function copyMessage(message: ChatMessage) {
    try {
      if (navigator.clipboard?.writeText) await navigator.clipboard.writeText(message.text);
      else {
        const area = document.createElement('textarea'); area.value = message.text;
        area.style.position = 'fixed'; area.style.opacity = '0'; document.body.appendChild(area);
        area.select(); document.execCommand('copy'); area.remove();
      }
      notify('已复制消息');
    } catch { notify('复制失败，请长按文字选择复制'); }
    setActionMessageId(null);
  }
  function editMessage(message: ChatMessage) {
    if (message.role !== 'user') return;
    setDraft(message.text);
    inputRef.current?.focus();
    setActionMessageId(null);
    notify('已放回输入框，修改后可以重新发送');
  }
  function quoteMessage(message: ChatMessage) {
    setReplyingTo(message);
    setActionMessageId(null);
    inputRef.current?.focus();
  }
  function toggleMessageLayout(message: ChatMessage) {
    setMessages(old=>old.map(item=>item.id===message.id?{...item,replyLayoutOverride:(item.replyLayoutOverride ?? prefs.replyLayout)===1?0:1}:item));
    setActionMessageId(null);
    notify((message.replyLayoutOverride ?? prefs.replyLayout)===1?'已切换为完整长段':'已切换为聊天分句');
  }
  function deleteMessage(message: ChatMessage) {
    setMessages(old => old.filter(item => item.id !== message.id));
    setActionMessageId(null);
    notify('消息已从本机记录删除');
  }
  function toggleReaction(message:ChatMessage,emoji:string){
    setMessages(old=>old.map(item=>item.id===message.id?{...item,reactions:item.reactions?.includes(emoji)?item.reactions.filter(value=>value!==emoji):[...(item.reactions||[]),emoji]}:item));
    setActionMessageId(null);
  }
  function toggleFavorite(message:ChatMessage){
    setMessages(old=>old.map(item=>item.id===message.id?{...item,favorite:!item.favorite}:item));
    setActionMessageId(null);notify(message.favorite?'已取消收藏':'已收藏这条消息');
  }
  function editMessageNote(message:ChatMessage){
    const value=window.prompt('给这条消息添加备注（留空可清除）',message.note||'');
    if(value===null)return;
    setMessages(old=>old.map(item=>item.id===message.id?{...item,note:value.trim()||undefined}:item));
    setActionMessageId(null);notify(value.trim()?'备注已保存':'备注已清除');
  }
  function togglePinned(message:ChatMessage){
    setMessages(old=>old.map(item=>item.id===message.id?{...item,pinned:!item.pinned}:item));
    setActionMessageId(null);notify(message.pinned?'已取消置顶':'已置顶这条消息');
  }
  function toggleSelected(id:string){setSelectedMessageIds(old=>old.includes(id)?old.filter(value=>value!==id):[...old,id]);}
  function deleteSelected(){
    if(!selectedMessageIds.length)return;
    if(!window.confirm('确定从本机聊天记录中删除选中的 '+selectedMessageIds.length+' 条消息吗？'))return;
    setMessages(old=>old.filter(item=>!selectedMessageIds.includes(item.id)));
    setSelectedMessageIds([]);setBatchMode(false);notify('已删除所选消息');
  }
  function downloadTextFile(name:string,content:string,mime='text/plain;charset=utf-8'){
    const blob=new Blob([content],{type:mime});const url=URL.createObjectURL(blob);const link=document.createElement('a');link.href=url;link.download=name;document.body.appendChild(link);link.click();link.remove();window.setTimeout(()=>URL.revokeObjectURL(url),1500);
  }
  async function exportChat(selectedOnly=false){
    try{
      // Hydrate generated-file blobs, then make every local blob URL portable before export.
      const archived=await readChatArchive(conversationId);
      const archivedById=new Map(archived.map(item=>[item.id,item]));
      const toPortableDataUrl=async(value:string|undefined):Promise<string|undefined>=>{
        if(!value)return undefined;
        if(value.startsWith('data:'))return value;
        if(/^https?:\/\//i.test(value))return value;
        if(!/^(blob:|file:|content:)/i.test(value))return undefined;
        const response=await fetch(value);
        if(!response.ok)throw new Error('读取本机附件失败');
        const blob=await response.blob();
        return await new Promise<string>((resolve,reject)=>{
          const reader=new FileReader();
          reader.onload=()=>typeof reader.result==='string'?resolve(reader.result):reject(new Error('附件转换失败'));
          reader.onerror=()=>reject(reader.error||new Error('附件读取失败'));
          reader.readAsDataURL(blob);
        });
      };
      const portable=await Promise.all(messages.map(async message=>{
        const stored=archivedById.get(message.id);
        const storedFiles=stored?.generatedAttachments||[];
        let missing=0;
        const generatedAttachments=(message.generatedAttachments||[]).flatMap((file,index)=>{
          const dataUrl=file.dataUrl?.startsWith('data:')?file.dataUrl:storedFiles[index]?.dataUrl||'';
          if(!dataUrl.startsWith('data:')){missing++;return [];}
          const {blobKey: _blobKey,...portableFile}=file;
          return [{...portableFile,dataUrl}];
        });
        const next={...message} as ChatMessage;
        for(const field of ['imagePath','stickerUrl','audioPath','attachmentPath'] as const){
          const value=message[field];
          if(typeof value!=='string'||!value)continue;
          try{
            const portableValue=await toPortableDataUrl(value);
            if(portableValue)next[field]=portableValue;
            else{next[field]=undefined;missing++;}
          }catch{next[field]=undefined;missing++;}
        }
        return {...next,generatedAttachments:generatedAttachments.length?generatedAttachments:undefined,__backupMissingFiles:missing} as ChatMessage & {__backupMissingFiles:number};
      }));
      const selected=selectedOnly?portable.filter(item=>selectedMessageIds.includes(item.id)):portable;
      const missingAttachments=selected.reduce((sum,item)=>sum+item.__backupMissingFiles,0);
      const rows=selected.map(({__backupMissingFiles,...item})=>item);
      const payload={format:'xiaowo-chat-backup',version:3,attachmentsIncluded:true,conversationId,exportedAt:new Date().toISOString(),missingAttachments,messages:rows};
      downloadTextFile('小窝聊天备份-'+new Date().toISOString().slice(0,10)+'.json',JSON.stringify(payload,null,2),'application/json;charset=utf-8');
      notify('已导出 '+rows.length+' 条原始消息'+(missingAttachments?'；有 '+missingAttachments+' 个附件因原文件不可读取未能打包':'，本机图片、音频、文件及生成附件已一并打包'));
    }catch(error){notify(error instanceof Error?error.message:'导出失败');}
  }
  async function importChatBackup(file:File){
    try{
      const parsed=JSON.parse(await file.text());
      const incoming=Array.isArray(parsed)?parsed:parsed?.messages;
      if(!Array.isArray(incoming)||!incoming.every(item=>item&&typeof item.id==='string'&&typeof item.text==='string'&&['user','assistant'].includes(item.role)))throw new Error('文件不是有效的小窝聊天备份');
      const existingById=new Map(messages.map(item=>[item.id,item]));
      const knownIds=new Set(existingById.keys());
      const seenIncoming=new Map<string,any>();
      const fingerprint=(item:any)=>{
        const portableIdentity=(value:any)=>{
          if(typeof value!=='string'||!value)return '';
          if(value.startsWith('data:'))return value.slice(0,48)+'|'+value.length+'|'+value.slice(-32);
          return value;
        };
        const generated=Array.isArray(item.generatedAttachments)?item.generatedAttachments.map((file:any)=>[file?.name||'',file?.size||0,file?.mime||'',portableIdentity(file?.dataUrl)]):[];
        return JSON.stringify([item.role,item.time||'',item.text||'',portableIdentity(item.imagePath),portableIdentity(item.stickerUrl),portableIdentity(item.audioPath),item.attachmentName||'',item.attachmentSize||0,item.attachmentText||'',portableIdentity(item.attachmentPath),generated,item.inputTokens??null,item.outputTokens??null,item.cacheHitTokens??null,item.cacheMissTokens??null,item.cacheCreationTokens??null,item.cacheInfoAvailable??null]);
      };
      const knownFingerprints=new Set(messages.map(fingerprint));
      let missingAttachments=0;
      let duplicateCount=0;
      const additions:ChatMessage[]=[];
      for(const item of incoming){
        const priorIncoming=seenIncoming.get(item.id);
        if(priorIncoming){
          if(fingerprint(priorIncoming)===fingerprint(item)){duplicateCount++;continue;}
        }
        const existing=existingById.get(item.id);
        if(existing&&fingerprint(existing)===fingerprint(item)){duplicateCount++;seenIncoming.set(item.id,item);continue;}
        if(knownFingerprints.has(fingerprint(item))){duplicateCount++;seenIncoming.set(item.id,item);continue;}
        let id=String(item.id);
        if(knownIds.has(id)){
          id=typeof crypto!=='undefined'&&'randomUUID' in crypto?crypto.randomUUID():'import-'+Date.now().toString(36)+'-'+Math.random().toString(36).slice(2,10);
        }
        knownIds.add(id);
        seenIncoming.set(item.id,item);
        const {generatedAttachments: _oldAttachments,...rawMessage}=item;
        const message={...rawMessage,id} as ChatMessage;
        for(const field of ['imagePath','stickerUrl','audioPath','attachmentPath'] as const){
          const value=message[field];
          if(typeof value==='string'&&(/^(blob:|file:|content:)/i.test(value))){message[field]=undefined;missingAttachments++;}
        }
        const generatedAttachments=Array.isArray(item.generatedAttachments)?item.generatedAttachments.flatMap((attachment:any)=>{
          if(!attachment||typeof attachment.name!=='string'||typeof attachment.mime!=='string')return [];
          // Blob keys are device-local. Only embedded data URLs can be restored on another device.
          const {blobKey: _sourceBlobKey,...portableFile}=attachment;
          if(typeof portableFile.dataUrl!=='string'||!portableFile.dataUrl.startsWith('data:')){missingAttachments++;return [];}
          return [portableFile];
        }):undefined;
        message.generatedAttachments=generatedAttachments?.length?generatedAttachments:undefined;
        message.time=typeof item.time==='string'?item.time:new Date().toISOString();
        additions.push(message);
        knownFingerprints.add(fingerprint(message));
      }
      setMessages(old=>[...old,...additions].sort((a,b)=>a.time.localeCompare(b.time)));
      notify('已导入 '+additions.length+' 条新消息，跳过 '+duplicateCount+' 条重复记录，原有记录已保留'+(missingAttachments?'；有 '+missingAttachments+' 个附件缺少可恢复的原始数据':'，可携带附件将重新写入本机存储'));
    }catch(error){notify(error instanceof Error?error.message:'导入失败');}
  }
  function toggleCollapsed(message:ChatMessage){setMessages(old=>old.map(item=>item.id===message.id?{...item,expanded:!item.expanded}:item));}
  function quickReply(value: string) {
    setDraft(value);
    inputRef.current?.focus();
  }
  async function saveGeneratedAttachment(file:{name:string;mime:string;dataUrl:string}){
    try{
      const runtime=await getRuntimeInfo();
      if(runtime.available&&runtime.platform==='android'){
        await nativeSaveGeneratedFile(file.name,file.mime,file.dataUrl);
        notify('已保存到 下载/小窝/'+file.name);
      }else{
        const link=document.createElement('a');link.href=file.dataUrl;link.download=file.name;document.body.appendChild(link);link.click();link.remove();
        notify('已开始下载 '+file.name);
      }
    }catch(error){notify(error instanceof Error?error.message:'文件保存失败');}
  }
  function formatFileSize(bytes:number){if(bytes<1024)return bytes+' B';if(bytes<1024*1024)return (bytes/1024).toFixed(1)+' KB';return (bytes/1024/1024).toFixed(1)+' MB'}
  function formatTime(value: string) {
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return '';
    return date.toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit', hour12: false });
  }
  return <section className="chat-page" style={{'--my-bubble-image':bubbleImages.mine?`url("${bubbleImages.mine}")`:'none','--partner-bubble-image':bubbleImages.partner?`url("${bubbleImages.partner}")`:'none','--chat-font-size':`${prefs.fontSize}px`,'--chat-bubble-radius':`${prefs.bubbleRadius}px`,'--chat-message-gap':`${prefs.chatSpacing ?? 13}px`,'--chat-page-color':prefs.chatPageColor || '#FAFAFA','--chat-header-color':prefs.chatHeaderColor || '#FAFAFA','--chat-composer-color':prefs.chatComposerColor || '#FAFAFA','--chat-input-color':prefs.chatInputColor || '#FFFFFF','--chat-border-color':prefs.chatBorderColor || '#E7E7E7','--my-bubble-color':prefs.myBubbleColor || '#333333','--partner-bubble-color':prefs.partnerBubbleColor || '#F1F1F1','--my-text-color':prefs.myTextColor || '#FFFFFF','--partner-text-color':prefs.partnerTextColor || '#222222','--my-bubble-opacity':prefs.myBubbleOpacity ?? 1,'--partner-bubble-opacity':prefs.partnerBubbleOpacity ?? 1,'--chat-input-radius':`${prefs.chatInputRadius ?? 23}px`,'--chat-wallpaper-image':chatAssets.wallpaper?`linear-gradient(rgba(250,250,250,.38),rgba(250,250,250,.38)),url("${chatAssets.wallpaper}")`:'none','--chat-wallpaper-scale':prefs.chatWallpaperScale??1,'--chat-wallpaper-x':`${(prefs.wallpaperPositionX??0)*35}%`,'--chat-wallpaper-y':`${(prefs.wallpaperPositionY??0)*35}%`} as CSSProperties}>
    <header className="chat-header">
      <button className="chat-header-button" aria-label="打开侧栏" onClick={onOpenDrawer}><Menu size={22}/></button>
      <div className="chat-person header-profile-section"><span className="chat-header-avatar header-avatar-container">{chatAssets.partnerAvatar?<img src={chatAssets.partnerAvatar} alt=""/>:(prefs.partnerName||'宋祁').trim().slice(0,1)}</span><strong className="chat-header-title">{prefs.partnerName||'宋祁'}</strong><span className="chat-header-subtitle"><i/>在这里陪你</span></div>
      {searching && <div className="chat-search-tools"><input className="chat-search-input" autoFocus value={query} onChange={e => setQuery(e.target.value)} placeholder="搜索文字、文件名或附件内容"/><div className="chat-search-filters"><input aria-label="按日期筛选" type="date" value={dateFilter} onChange={e=>setDateFilter(e.target.value)}/><button className={searchType==='all'?'active':''} onClick={()=>setSearchType('all')}>全部</button><button className={searchType==='images'?'active':''} onClick={()=>setSearchType('images')}>图片</button><button className={searchType==='files'?'active':''} onClick={()=>setSearchType('files')}>文件/语音</button>{(query||dateFilter||searchType!=='all')&&<button onClick={()=>{setQuery('');setDateFilter('');setSearchType('all')}}>清除</button>}</div></div>}
      <button className="chat-header-button" aria-label="搜索聊天" onClick={() => { setSearching(v => !v); setQuery(''); }}><Search size={20}/></button>
      <div className="chat-more-wrap">
        <button className="chat-header-button" aria-label="更多" onClick={() => setShowMore(v => !v)}><MoreHorizontal size={23}/></button>
        {showMore && <div className="chat-menu">
          <button onClick={() => { setSearching(true); setShowMore(false); }}><Search size={16}/>搜索聊天记录</button>
          <button onClick={() => { setShowMore(false); onCreateConversation(); }}><Plus size={16}/>新建聊天窗口</button>
          <button onClick={() => { setShowMore(false); onOpenArchive(); }}><MessageSquareText size={16}/>聊天窗口与旧记录</button>
          <button onClick={() => { setFavoritesOnly(value=>!value); setShowMore(false); }}><span>★</span>{favoritesOnly?'显示全部消息':'只看收藏消息'}</button>
          <button onClick={() => { setBatchMode(true); setSelectedMessageIds([]); setShowMore(false); }}><span>☑</span>批量管理消息</button>
          <button onClick={() => { exportChat(false); setShowMore(false); }}><span>⇩</span>导出聊天备份</button>
          <button onClick={() => { backupInputRef.current?.click(); setShowMore(false); }}><span>⇧</span>导入聊天备份</button>
          <button onClick={() => { setDateFilter(dateFilter ? '' : new Date().toISOString().slice(0,10)); setShowMore(false); }}><CalendarDays size={16}/>{dateFilter ? '显示全部日期' : '查看今天的消息'}</button>
          <button onClick={() => { setShowUsagePanel(value=>!value); setShowMore(false); }}><span>⌁</span>输入输出与缓存统计</button>
          <button onClick={() => { setShowMore(false); onOpenSettings(); }}><Settings2 size={16}/>聊天设置</button>
        </div>}
      </div>
    </header>
    {showUsagePanel&&<section className="chat-usage-summary"><div className="chat-usage-summary-heading"><strong>当前聊天 · 模型用量</strong><button onClick={()=>setShowUsagePanel(false)}>收起</button></div>{usageTotals.responses>0?<><div className="chat-usage-summary-grid"><div><span>输入 Token</span><b>{formatTokenCount(usageTotals.input)}</b></div><div><span>输出 Token</span><b>{formatTokenCount(usageTotals.output)}</b></div><div><span>缓存命中</span><b>{usageTotals.hasCache?formatTokenCount(usageTotals.cacheHit):'未提供'}</b></div><div><span>缓存未命中</span><b>{usageTotals.hasCache?formatTokenCount(usageTotals.cacheMiss):'未提供'}</b></div><div><span>缓存创建</span><b>{formatTokenCount(usageTotals.cacheCreation)}</b></div><div><span>缓存命中率</span><b>{usageTotals.hasCache&&usageTotals.cacheHit+usageTotals.cacheMiss>0?(usageTotals.cacheHit/(usageTotals.cacheHit+usageTotals.cacheMiss)*100).toFixed(1)+'%':'未提供'}</b></div></div><small>累计 {usageTotals.responses} 次有用量回报的回复；其中 {usageTotals.cacheResponses} 次包含接口缓存明细。缓存命中率只按接口明确返回的命中/未命中 Token 计算。</small></>:<p>当前接口尚未返回 Token usage 数据。支持用量回报的模型会在回复完成后自动记录。</p>}</section>}
    {dateFilter && <div className="chat-date-filter"><CalendarDays size={14}/><span>日期筛选：{dateFilter}</span><button onClick={() => setDateFilter('')}><X size={14}/></button></div>}
    {messages.some(item=>item.pinned)&&<div className="chat-pinned-strip"><span>置顶</span><button onClick={()=>{const item=messages.find(value=>value.pinned);if(item){setQuery('');setDateFilter('');listRef.current?.scrollTo({top:0,behavior:'smooth'});}}}>{messages.filter(item=>item.pinned).length} 条置顶消息</button></div>}
    {batchMode&&<div className="chat-batch-toolbar"><span>已选 {selectedMessageIds.length} 条</span><button onClick={()=>setSelectedMessageIds(visible.map(item=>item.id))}>全选当前结果</button><button onClick={()=>exportChat(true)}>导出所选</button><button onClick={deleteSelected}>删除所选</button><button onClick={()=>{setBatchMode(false);setSelectedMessageIds([])}}>完成</button></div>}
    <div className="chat-message-area" ref={listRef}>
      {!archiveLoaded ? <div className="chat-empty-state"><strong>正在读取本机聊天记录…</strong><span>不会压缩或清理已有历史</span></div> : visible.length === 0 ? <div className="chat-empty-state">
        <div className="chat-empty-mark"><MessageSquareText size={23}/></div>
        <strong>{messages.length ? '没有找到相关消息' : '还没有消息'}</strong>
        <span>{messages.length ? '试试其他关键词或清除日期筛选' : '在下面写一句话，开始你们的聊天。'}</span>
      </div> : <div className="chat-message-list">
        {visible.length>renderedVisible.length&&<div className="chat-history-load-hint">向上滑动，继续读取更早的 {visible.length-renderedVisible.length} 条记录</div>}
        {renderedVisible.map((message, index) => {
          const previous = renderedVisible[index - 1];
          const next = renderedVisible[index + 1];
          const samePrevious = !!previous && previous.role === message.role;
          const sameNext = !!next && next.role === message.role;
          const legacyGroupState = !samePrevious && !sameNext ? 'is-single' : !samePrevious ? 'is-first' : !sameNext ? 'is-last' : 'is-mid';
          const dayChanged = !previous || new Date(previous.time).toDateString() !== new Date(message.time).toDateString();
          const compactPrevious = !!previous && previous.role === message.role && prefs.compact;
          return <div className={'chat-message-group msg-bubble-wrapper '+legacyGroupState+(compactPrevious?' compact-previous':'')} key={message.id}>
            {dayChanged && <div className="chat-time-divider">{new Date(message.time).toLocaleDateString('zh-CN', { month: 'long', day: 'numeric' })}</div>}
            <div className={'chat-message-row mes ' + (!samePrevious?'first_mes ':'') + (!sameNext?'last_mes ':'') + (message.role === 'user' ? 'mine msg-me' : 'partner msg-them')+(selectedMessageIds.includes(message.id)?' is-selected':'')} data-is-user={message.role === 'user' ? 'true' : 'false'} data-message-id={message.id} onContextMenu={event => {event.preventDefault();setActionMessageId(message.id);}}>
              {message.role === 'assistant' && <div className={'chat-message-avatar mesAvatarWrapper msg-avatar-them-container'+(!prefs.showAvatar?' chat-avatar-disabled':'')} aria-hidden="true">{chatAssets.partnerAvatar?<img src={chatAssets.partnerAvatar} alt=""/>:'祁'}</div>}
              <div className="chat-message-content msg-content-stack">
                {message.role==='assistant'&&prefs.showName&&<label className="chat-message-name mes_name msg-name-custom">{prefs.partnerName||'宋祁'}</label>}
                {prefs.showReasoning && message.reasoning?.trim() && <div className={'chat-reasoning chat-reasoning-outside-bubble mes_reasoning chat-thinking'+(expandedDetails[message.id]?' is-open':'')} style={{background:'transparent',border:0,boxShadow:'none',padding:0,borderRadius:0}}><button onClick={()=>setExpandedDetails(old=>({...old,[message.id]:!old[message.id]}))}><span className="chat-thinking-label">{'Thinking'}</span><span className="chat-thinking-arrow">{expandedDetails[message.id]?'−':'+'}</span></button>{expandedDetails[message.id]&&<div className="chat-thinking-panel"><p className="chat-thinking-panel-text">{message.reasoning}</p></div>}</div>}
                {message.replyToText && <div className={'msg-reply-block-detached '+(message.role==='user'?'msg-reply-detached-me':'msg-reply-detached-them')}><span className="msg-reply-detached-name">{message.role==='user'?'你':'宋祁'}</span><span className="msg-reply-detached-text">{message.replyToText}</span></div>}
                {message.note&&<div className="chat-message-note">备注：{message.note}</div>}
                {message.toolCalls?.length ? <div className="chat-tool-record"><button onClick={()=>setExpandedDetails(old=>({...old,[message.id+':tools']:!old[message.id+':tools']}))}><span>工具调用记录 · {message.toolCalls.length}</span><span>{expandedDetails[message.id+':tools']?'−':'+'}</span></button>{expandedDetails[message.id+':tools']&&message.toolCalls.map((tool,index)=><div className="chat-tool-item" key={index}><b>{tool.name}</b><span>{tool.summary || tool.status || '已记录'}</span></div>)}</div> : null}
                {(() => {
                  const segments = replySegments(message.text,message.role==='assistant'?(message.replyLayoutOverride ?? prefs.replyLayout):0);
                  const bubbleClass = 'chat-bubble mes_block ' + (message.role === 'user' ? 'mine-bubble bubble-me-custom bubble-deco-me' : 'partner-bubble bubble-them-custom bubble-deco-them') + (message.role === 'assistant' && !prefs.showBubbles ? ' no-bubble' : '');
                  const longText=message.text.length>900;
                  const displaySegments=longText&&!message.expanded?[message.text.slice(0,900)+'…']:segments;
                  return displaySegments.map((part,index) => <div key={index} className={bubbleClass + (segments.length>1 ? ' chat-bubble-segment chat-bubble-segment-'+(index===0?'first':index===segments.length-1?'last':'middle') : '')} onTouchStart={() => startMessagePress(message.id)} onTouchEnd={cancelMessagePress} onTouchMove={cancelMessagePress} onTouchCancel={cancelMessagePress}>
                    {index===0 && (message.imagePath||message.stickerUrl)?.startsWith('data:image/') && <img className={'chat-message-image mes_img msg-image-wrapper'+(message.stickerUrl?' chat-message-sticker':'')} src={message.imagePath||message.stickerUrl} alt={message.stickerUrl?'聊天贴纸':'聊天图片'} onClick={()=>setImagePreview({src:message.imagePath||message.stickerUrl||'',alt:message.stickerUrl?'聊天贴纸':'聊天图片'})}/>}
                    {index===0 && message.attachmentPath?.startsWith('data:') && <a className="chat-message-file" href={message.attachmentPath} download={message.attachmentName||'附件'}><FilePlus2 size={19}/><span>{message.attachmentName||'附件'}<small>{formatFileSize(message.attachmentSize||0)}</small></span></a>}
                    {index===0 && message.generatedAttachments?.map((file,fileIndex)=><button type="button" className="chat-message-file chat-generated-file" key={fileIndex} onClick={()=>void saveGeneratedAttachment(file)}><FilePlus2 size={19}/><span>{file.name}<small>{formatFileSize(file.size)} · 点击保存</small></span></button>)}
                    <p className="mes_text">{part}</p>
                    {longText&&<button className="chat-expand-message" onClick={()=>toggleCollapsed(message)}>{message.expanded?'收起全文':'展开全文'}</button>}
                  </div>);
                })()}
                {!!message.reactions?.length&&<div className="chat-message-reactions">{message.reactions.map(emoji=><button key={emoji} onClick={()=>toggleReaction(message,emoji)}>{emoji}</button>)}</div>}
                {prefs.showTime&&<time className="chat-message-time mes_timer">{formatTime(message.time)}</time>}
                {message.role==='assistant'&&[message.inputTokens,message.outputTokens,message.cacheHitTokens,message.cacheMissTokens].some(value=>typeof value==='number')&&<div className="chat-usage-stats"><span>输入 {formatTokenCount(message.inputTokens||0)}</span><span>输出 {formatTokenCount(message.outputTokens||0)}</span>{message.cacheInfoAvailable===true||typeof message.cacheHitTokens==='number'||typeof message.cacheMissTokens==='number'?<span>缓存命中率 {((message.cacheHitTokens||0)+(message.cacheMissTokens||0))>0?((message.cacheHitTokens||0)/((message.cacheHitTokens||0)+(message.cacheMissTokens||0))*100).toFixed(1)+'%':'0%'}</span>:<span>缓存明细未返回</span>}</div>}
              </div>
              {message.role === 'user' && <div className={'chat-message-avatar user-avatar mesAvatarWrapper msg-avatar-me-container'+(!prefs.showAvatar?' chat-avatar-disabled':'')} aria-hidden="true">{chatAssets.myAvatar?<img src={chatAssets.myAvatar} alt=""/>:'我'}</div>}
            </div>
            {batchMode&&<label className="chat-batch-check"><input type="checkbox" checked={selectedMessageIds.includes(message.id)} onChange={()=>toggleSelected(message.id)}/>选择</label>}
            {actionMessageId===message.id && <div className={'chat-message-actions mes_buttons '+(message.role==='user'?'mine-actions':'partner-actions')}><button onClick={()=>quoteMessage(message)}>引用</button>{message.role==='assistant'&&<button onClick={()=>toggleMessageLayout(message)}>{(message.replyLayoutOverride ?? prefs.replyLayout)===1?'长段':'分句'}</button>}<button onClick={()=>copyMessage(message)}>复制</button><button onClick={()=>toggleReaction(message,'❤️')}>❤️</button><button onClick={()=>toggleReaction(message,'👍')}>👍</button><button onClick={()=>toggleFavorite(message)}>{message.favorite?'取消收藏':'收藏'}</button><button onClick={()=>editMessageNote(message)}>备注</button><button onClick={()=>togglePinned(message)}>{message.pinned?'取消置顶':'置顶'}</button>{message.role==='user'&&<button onClick={()=>editMessage(message)}>编辑</button>}<button onClick={()=>{setBatchMode(true);setSelectedMessageIds(old=>old.includes(message.id)?old:[...old,message.id]);setActionMessageId(null)}}>多选</button><button onClick={()=>deleteMessage(message)}>删除</button><button onClick={()=>setActionMessageId(null)}>关闭</button></div>}
          </div>;
        })}
      </div>}
      {showJumpLatest&&<button className="chat-jump-latest" onClick={jumpToLatest} aria-label="回到最新消息"><ChevronDown size={20}/></button>}
    </div>
    <footer className="chat-composer input-area-custom">
      <input ref={backupInputRef} className="chat-hidden-file-input" type="file" accept=".json,application/json" onChange={event=>{const file=event.currentTarget.files?.[0];if(file)void importChatBackup(file);event.currentTarget.value='';}}/>
      <input ref={imageInputRef} className="chat-hidden-file-input" type="file" accept="image/*" onChange={e=>{const file=e.currentTarget.files?.[0];if(file)void handlePickedFile(file,'image');e.currentTarget.value='';}}/>
      <input ref={stickerInputRef} className="chat-hidden-file-input" type="file" accept="image/*" multiple onChange={e=>{const files=Array.from(e.currentTarget.files||[]);void addStickers(files);e.currentTarget.value='';}}/>
      <input ref={fileInputRef} className="chat-hidden-file-input" type="file" onChange={e=>{const file=e.currentTarget.files?.[0];if(file)void handlePickedFile(file,'file');e.currentTarget.value='';}}/>
      {showEmojiPicker&&<div className="chat-emoji-panel">{emojiList.map(emoji=><button key={emoji} onClick={()=>insertEmoji(emoji)}>{emoji}</button>)}</div>}
      {showStickerLibrary&&<div className="chat-sticker-library">
        <div className="chat-sticker-head"><strong>我的贴纸</strong><button onClick={()=>stickerInputRef.current?.click()}><Plus size={15}/>上传</button></div>
        <div className="chat-sticker-categories">{['全部',...Array.from(new Set([...stickerCategories,...stickers.map(item=>item.category)]))].map(category=><button className={stickerCategory===category?'active':''} key={category} onClick={()=>setStickerCategory(category)}>{category}</button>)}</div>
        <div className="chat-sticker-grid">{stickers.filter(item=>stickerCategory==='全部'||item.category===stickerCategory).map(item=><div className="chat-sticker-item" key={item.id}><button className="chat-sticker-choice" onClick={()=>chooseSticker(item)}><img src={item.dataUrl} alt={item.name}/><span>{item.name}</span></button><button className="chat-sticker-delete" onClick={()=>void removeSticker(item.id)} aria-label="删除贴纸"><X size={13}/></button></div>)}
        {!stickers.length&&<div className="chat-sticker-empty">还没有贴纸，上传喜欢的图片吧</div>}</div>
        <div className="chat-sticker-add-category"><input value={newStickerCategory} onChange={e=>setNewStickerCategory(e.target.value)} placeholder="新分类名称"/><button onClick={addStickerCategory}>添加分类</button></div>
      </div>}
      {pendingMedia&&<div className="chat-pending-attachment">{pendingMedia.kind==='image'?<img src={pendingMedia.data} alt="待发送图片"/>:<div className="chat-pending-file"><FilePlus2 size={19}/><span>{pendingMedia.name}<small>{formatFileSize(pendingMedia.size)}</small></span></div>}<button onClick={()=>setPendingMedia(null)} aria-label="移除附件"><X size={16}/></button></div>}
      {replyingTo && <div className="chat-replying-preview"><span><b>回复 {replyingTo.role==='assistant'?(prefs.partnerName||'宋祁'):'我'}</b><small>{replyingTo.text.slice(0,90)}</small></span><button onClick={()=>setReplyingTo(null)} aria-label="取消引用"><X size={16}/></button></div>}
      <div className="chat-quick-replies">{(prefs.quickReplies.length?prefs.quickReplies:[]).map(item => <button key={item} onClick={() => quickReply(item)}>{item}</button>)}</div>
      <div className="chat-input-shell input-row-wrapper">
        <div className="chat-attach-wrap">
          <button className="chat-add-button" aria-label="更多功能" onClick={() => setShowAttach(v => !v)}><Plus size={23}/></button>
          {showAttach && <div className="chat-attach-menu">
            <button onClick={() => imageInputRef.current?.click()}><ImagePlus size={18}/>相册图片</button>
            <button onClick={() => fileInputRef.current?.click()}><FilePlus2 size={18}/>本地文件</button>
            <button onClick={() => {setShowEmojiPicker(v=>!v);setShowStickerLibrary(false);setShowAttach(false)}}><Smile size={18}/>表情</button>
            <button onClick={() => {setShowStickerLibrary(v=>!v);setShowEmojiPicker(false);setShowAttach(false)}}><ImagePlus size={18}/>我的贴纸</button>
          </div>}
        </div>
        <textarea className="input-box-custom" ref={inputRef} rows={1} value={draft} placeholder="说点什么吧…" onChange={e => {setDraft(e.target.value);resizeComposer(e.currentTarget);}} onKeyDown={e => { if (e.key === 'Enter' && !e.shiftKey && prefs.enterSend) { e.preventDefault(); send(); } }}/>
        <button className="chat-send-button" aria-label={sending?"停止生成":"发送"} onClick={()=>sending?abortRef.current?.abort():void send()} disabled={!sending&&!archiveLoaded}>{sending?<Pause size={19}/>:<ArrowUp size={21}/>}</button>
      </div>
      <div className="chat-composer-hint">{draft.trim()?'草稿已自动保存 · ':''}Enter 发送 · Shift + Enter 换行</div>
    </footer>
    {actionMessageId && <button className="chat-action-dismiss" aria-label="关闭消息操作" onClick={()=>setActionMessageId(null)}/>}
    {showMore && <button className="chat-menu-dismiss" aria-label="关闭菜单" onClick={() => setShowMore(false)}/>}
    {showAttach && <button className="chat-attach-dismiss" aria-label="关闭附件菜单" onClick={() => setShowAttach(false)}/>}
    {toast && <div className="chat-toast">{toast}</div>}
    {imagePreview&&<div className="chat-image-lightbox" role="dialog" aria-modal="true" aria-label="图片预览" onClick={()=>setImagePreview(null)}>
      <button className="chat-image-lightbox-close" onClick={()=>setImagePreview(null)} aria-label="关闭图片预览"><X size={22}/></button>
      <img src={imagePreview.src} alt={imagePreview.alt} onClick={event=>event.stopPropagation()}/>
      <a href={imagePreview.src} download={imagePreview.alt==='聊天贴纸'?'xiaowo-sticker.png':'xiaowo-image'} onClick={event=>event.stopPropagation()}>保存图片</a>
    </div>}
  </section>;
}
