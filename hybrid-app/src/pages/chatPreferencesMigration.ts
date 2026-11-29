export function migrateFlutterChatPreferences(raw:Record<string,string>):Record<string,unknown>{
  const bool=(key:string,fallback:boolean)=>raw[key]===undefined?fallback:raw[key]==='true';
  const num=(key:string,fallback:number)=>raw[key]===undefined?fallback:Number(raw[key]);
  const str=(key:string,fallback:string)=>raw[key]??fallback;
  let quickReplies=['在吗','抱抱','晚安'];
  try{const parsed=JSON.parse(raw['chat.quickReplies']||'null');if(Array.isArray(parsed))quickReplies=parsed.filter((v):v is string=>typeof v==='string')}catch{}
  return {
    showAvatar:bool('chat.showAvatar',false),
    showName:bool('chat.showName',true),
    showTime:bool('chat.showTime',true),
    compact:bool('chat.compact',true),
    enterSend:bool('chat.enterSend',true),
    showReasoning:bool('chat.showReasoning',true),
    narratorEnabled:bool('chat.narratorEnabled',true),
    worldbookEnabled:bool('chat.worldbookEnabled',false),
    worldbookJson:str('chat.worldbookJson',''),
    narratorEnabled:bool('chat.narratorEnabled',true),
    additionalSystemPrompt:str('chat.additionalSystemPrompt',''),
    showBubbles:bool('chat.showBubbles',true),
    bubbleStyle:num('chat.bubbleStyle',0),
    replyLayout:num('chat.replyLayout',0),
    fontSize:num('chat.fontSize',14),
    bubbleRadius:num('chat.bubbleRadius',19),
    partnerName:str('chat.partnerName','宋祁'),
    myName:str('chat.myName','我'),
    additionalSystemPrompt:str('chat.additionalSystemPrompt',''),
    quickReplies,
    chatPageColor:str('chat.beauty.pageColor','#FAFAFA'),
    chatHeaderColor:str('chat.beauty.headerColor','#FAFAFA'),
    chatComposerColor:str('chat.beauty.composerColor','#FAFAFA'),
    chatInputColor:str('chat.beauty.inputColor','#FFFFFF'),
    chatBorderColor:str('chat.beauty.borderColor','#E7E7E7'),
    myBubbleColor:str('chat.beauty.myBubbleColor','#333333'),
    partnerBubbleColor:str('chat.beauty.partnerBubbleColor','#FFFFFF'),
    myTextColor:str('chat.beauty.myTextColor','#FFFFFF'),
    partnerTextColor:str('chat.beauty.partnerTextColor','#222222'),
    myBubbleOpacity:num('chat.beauty.myBubbleOpacity',1),
    partnerBubbleOpacity:num('chat.beauty.partnerBubbleOpacity',1),
    chatInputRadius:num('chat.beauty.inputRadius',23),
    chatSpacing:num('chat.beauty.spacing',9),
    chatThemeName:str('chat.beauty.themeName','雾白'),
    customChatCss:str('chat.beauty.customCss','')
  };
}
