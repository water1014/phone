export type ChatFileBlock={filename:string;content:string};
const fence=String.fromCharCode(96).repeat(3);
const customFilePattern=()=>new RegExp(fence+"file\\s+filename=(?:\"([^\"]+)\"|'([^']+)'|([^\\s]+))[^\\n]*\\n([\\s\\S]*?)\\n"+fence,"g");
function safeFilename(name:string):string{return name.replace(/[\\/:*?"<>|]/g,"_").slice(0,120)}
const supportedExtensions=['html','htm','docx','xlsx','pptx','pdf','txt','md','csv','json','xml','css','js','ts','py','svg','yaml','yml','sql','sh'];
export function detectRequestedFileExtension(prompt:string):string|undefined{
 const explicit=[...prompt.matchAll(/\.([a-z0-9]{2,5})\b/gi)].map(match=>match[1].toLowerCase()).find(ext=>supportedExtensions.includes(ext));
 if(explicit)return explicit;
 const value=prompt.toLowerCase();
 if(/\b(xlsx?|excel)\b|表格|电子表格/.test(value))return 'xlsx';
 if(/\b(pptx?|powerpoint)\b|幻灯片|演示文稿/.test(value))return 'pptx';
 if(/\bpdf\b|pdf文件/.test(value))return 'pdf';
 if(/\b(docx?|word)\b|word文档|文档|报告/.test(value))return 'docx';
 if(/\b(html?)\b|网页|网页文件/.test(value))return 'html';
 if(/\bcsv\b|逗号分隔/.test(value))return 'csv';
 if(/\bjson\b/.test(value))return 'json';
 if(/\bmarkdown\b|\bmd文件\b/.test(value))return 'md';
 if(/\bcss\b/.test(value))return 'css';
 if(/\bjavascript\b|\bjs文件\b/.test(value))return 'js';
 if(/\bpython\b|\bpy文件\b/.test(value))return 'py';
 if(/\bxml\b/.test(value))return 'xml';
 if(/\bsvg\b/.test(value))return 'svg';
 if(/\btxt\b|文本文件|纯文本/.test(value))return 'txt';
 return undefined;
}
function suggestFileFilename(text:string,extension:string):string{
 const candidates=[
  text.match(/\[[^\]]*\]\(sandbox:\/mnt\/data\/([^\s)]+)\)/i)?.[1],
  text.match(/filename\s*=\s*["']([^"']+)["']/i)?.[1],
  text.match(/文件名\s*[:：]\s*([^\s，。；;]+)/)?.[1]
 ].filter(Boolean) as string[];
 const candidate=candidates[0]?.split(/[?#]/)[0]?.split('/').pop()||'';
 if(candidate){const clean=safeFilename(candidate);return /\.[a-z0-9]{1,6}$/i.test(clean)?clean:clean+'.'+extension}
 return '小窝生成文件.'+extension;
}
function markdownTableToCsv(source:string):string{
 const lines=source.split(/\r?\n/).filter(line=>/^\s*\|.*\|\s*$/.test(line));
 if(!lines.length)return source;
 const rows=lines.map(line=>line.trim().replace(/^\|/,'').replace(/\|$/,'').split('|').map(cell=>cell.trim()));
 const data=rows.filter(row=>!row.every(cell=>/^:?-{3,}:?$/.test(cell)));
 if(!data.length)return source;
 return data.map(row=>row.map(cell=>'"'+cell.replace(/"/g,'""')+'"').join(',')).join('\n');
}
function rawSourceStart(text:string,extension:string):number{
 const patterns:Record<string,RegExp>={
  json:/[\[{]/,
  xml:/</,
  svg:/<svg\b/i,
  css:/(?:^|\n)\s*(?:@media|@import|[.#a-zA-Z][^{\n]*\{)/,
  js:/(?:^|\n)\s*(?:import\s|export\s|const\s|let\s|var\s|function\s|class\s|async\s+function\s|document\.|window\.|\/\/)/,
  ts:/(?:^|\n)\s*(?:import\s|export\s|const\s|let\s|type\s|interface\s|function\s|class\s|async\s+function\s)/,
  py:/(?:^|\n)\s*(?:from\s+\S+\s+import\s|import\s+\S+|def\s+\w+\s*\(|class\s+\w+|#!)/,
  sql:/(?:^|\n)\s*(?:SELECT|CREATE|INSERT|UPDATE|DELETE|ALTER|WITH)\b/i,
  sh:/(?:^|\n)\s*(?:#!|set\s+-|echo\s|export\s+\w+=)/
 };
 const pattern=patterns[extension];
 if(!pattern)return -1;
 const match=pattern.exec(text);
 return match?match.index+(match[0].startsWith('\n')?1:0):-1;
}

export function extractChatFileBlocks(text:string,fallbackExtension?:string):ChatFileBlock[]{
 const out:ChatFileBlock[]=[];let m:RegExpExecArray|null;const re=customFilePattern();
 while((m=re.exec(text))!==null){const filename=(m[1]||m[2]||m[3]||"").trim();if(filename&&(m[4]||'').trim())out.push({filename:safeFilename(filename),content:m[4]||""})}
 if(out.length||!fallbackExtension)return out;
 const extension=fallbackExtension.toLowerCase();
 if(extension==='html'||extension==='htm'){
  const htmlFence=new RegExp(fence+"\\s*(?:html|htm)?\\s*\\n([\\s\\S]*?)\\n"+fence,"gi");
  while((m=htmlFence.exec(text))!==null){const source=m[1]||"";if(/<\/?[a-z][a-z0-9-]*(?:\s|>|\/)/i.test(source)){out.push({filename:suggestHtmlFilename(text),content:source.trim()});break}}
  if(out.length)return out;
  const rawStart=text.search(htmlFragmentStart);
  if(rawStart>=0){const source=text.slice(rawStart).trim();if(source.length>20)out.push({filename:suggestHtmlFilename(text),content:source})}
  return out;
 }
 const codeBlocks:{language:string;content:string}[]=[];
 const codeFence=new RegExp(fence+"([a-zA-Z0-9_+-]*)[^\\n]*\\n([\\s\\S]*?)\\n"+fence,"g");
 while((m=codeFence.exec(text))!==null){const language=(m[1]||"").toLowerCase();if(language!=='file'&&(m[2]||'').trim())codeBlocks.push({language,content:m[2].trim()})}
 const languageMap:Record<string,string[]>={docx:['markdown','md','text','txt','plain'],xlsx:['csv','tsv','markdown','md','text','txt'],pptx:['markdown','md','text','txt'],pdf:['markdown','md','text','txt'],txt:['text','txt','plain'],md:['markdown','md'],csv:['csv','tsv'],json:['json'],xml:['xml'],css:['css'],js:['js','javascript','typescript','ts'],ts:['ts','typescript'],py:['py','python'],svg:['svg','xml'],yaml:['yaml','yml'],yml:['yaml','yml'],sql:['sql'],sh:['sh','bash','shell']};
 const preferred=codeBlocks.filter(block=>(languageMap[extension]||[]).includes(block.language));
 const selected=preferred.length?preferred:(codeBlocks.length===1?codeBlocks:codeBlocks.slice(-1));
 if(selected.length){out.push({filename:suggestFileFilename(text,extension),content:selected.map(block=>block.content).join('\n\n')});return out}
 const clean=stripFakeSandboxLinks(text).trim();
 if(clean.length<8)return out;
 if(['xlsx','csv'].includes(extension)&&!(/[|,\t]/.test(clean)&&clean.split(/\r?\n/).length>1))return out;
 if(['json','xml','svg','css','js','ts','py','sql','sh'].includes(extension)){
  const rawStart=rawSourceStart(clean,extension);
  if(rawStart<0)return out;
  out.push({filename:suggestFileFilename(text,extension),content:clean.slice(rawStart).trim()});
  return out;
 }
 out.push({filename:suggestFileFilename(text,extension),content:clean});
 return out;
}
function suggestHtmlFilename(text:string):string{
 const match=text.match(/\[[^\]]*\]\(sandbox:\/mnt\/data\/([^\s)]+)\)/i);
 const candidate=match?.[1]?.split(/[?#]/)[0]?.split("/").pop()||"index.html";
 return /\.html?$/i.test(candidate)?safeFilename(candidate):"index.html";
}
function stripFakeSandboxLinks(text:string):string{
 return text.replace(/\[[^\]]*\]\(sandbox:\/mnt\/data\/[^\s)]+\)/gi,"").replace(/sandbox:\/mnt\/data\/[^\s)]+/gi,"").replace(/\n{3,}/g,"\n\n").trim();
}
export function isHtmlFileResponse(text:string):boolean{
 return /sandbox:\/mnt\/data\/[^\s)]+\.html?(?:[?#][^\s)]*)?/i.test(text)||new RegExp(fence+"\\s*(?:html|htm)\\b","i").test(text)||/<!doctype\s+html|<html\b/i.test(text)||htmlFragmentStart.test(text);
}
const htmlFragmentStart=/<(?:!doctype\s+html|html\b|body\b|head\b|div\b|section\b|main\b|article\b|header\b|footer\b|nav\b|style\b|script\b|svg\b|table\b|form\b|button\b|canvas\b|ul\b|ol\b|li\b|p\b|h[1-6]\b)/i;
export function stripChatFileBlocks(text:string,fallbackExtension?:string):string{
 let clean=text.replace(customFilePattern(),"");
 if(fallbackExtension){
  clean=clean.replace(new RegExp(fence+"[^\\n]*\\n[\\s\\S]*?\\n"+fence,"gi"),"");
  clean=stripFakeSandboxLinks(clean);
  if(['html','htm'].includes(fallbackExtension.toLowerCase())){
   const rawStart=clean.search(htmlFragmentStart);
   if(rawStart>=0)clean=clean.slice(0,rawStart);
  }else if(['json','xml','svg','css','js','ts','py','sql','sh'].includes(fallbackExtension.toLowerCase())){
   const rawStart=rawSourceStart(clean,fallbackExtension.toLowerCase());
   if(rawStart>=0)clean=clean.slice(0,rawStart);
  }
 }
 return clean.replace(/\n{3,}/g,"\n\n").trim();
}
function toDataUrl(blob:Blob):Promise<string>{return new Promise((resolve,reject)=>{const r=new FileReader();r.onload=()=>resolve(String(r.result||""));r.onerror=()=>reject(r.error||new Error("文件读取失败"));r.readAsDataURL(blob)})}
function csvRows(s:string):string[][]{const rows:string[][]=[];let row:string[]=[],cell="",q=false;for(let i=0;i<s.length;i++){const c=s[i];if(c==='"'&&q&&s[i+1]==='"'){cell+='"';i++}else if(c==='"')q=!q;else if(c===","&&!q){row.push(cell);cell=""}else if((c==="\n"||c==="\r")&&!q){if(c==="\r"&&s[i+1]==="\n")i++;row.push(cell);rows.push(row);row=[];cell=""}else cell+=c}if(cell||row.length){row.push(cell);rows.push(row)}return rows}
async function docxBlob(s:string):Promise<Blob>{const {Document,Packer,Paragraph,HeadingLevel}=await import("docx");const children=s.replace(/\r/g,"").split("\n").map(line=>{if(/^#{1,6}\s/.test(line)){const n=line.match(/^#+/)?.[0].length||1;return new Paragraph({text:line.replace(/^#{1,6}\s*/,""),heading:n===1?HeadingLevel.HEADING_1:n===2?HeadingLevel.HEADING_2:HeadingLevel.HEADING_3})}if(/^\s*[-*+]\s/.test(line))return new Paragraph({text:line.replace(/^\s*[-*+]\s/,""),bullet:{level:0}});return new Paragraph({text:line})});return Packer.toBlob(new Document({sections:[{children}]}))}
async function xlsxBlob(s:string):Promise<Blob>{const x=await import("xlsx");const w=x.utils.book_new();x.utils.book_append_sheet(w,x.utils.aoa_to_sheet(csvRows(markdownTableToCsv(s))),"Sheet1");return new Blob([x.write(w,{bookType:"xlsx",type:"array"})],{type:"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"})}
async function pptxBlob(s:string):Promise<Blob>{const P=(await import("pptxgenjs")).default;const p=new P();p.layout="LAYOUT_WIDE";let slide=p.addSlide(),y=.7,used=false;for(const line of s.split("\n")){if(!line.trim())continue;if(/^#{1,2}\s/.test(line)){if(used){slide=p.addSlide();y=.7;used=false}slide.addText(line.replace(/^#{1,2}\s*/,""),{x:.7,y,w:12,h:.8,fontSize:26,bold:true});y=1.7;used=true}else{const b=/^\s*[-*+]\s/.test(line);slide.addText(line.replace(/^\s*[-*+]\s*/,""),{x:b?1:.8,y,w:11.4,h:.5,fontSize:17,bullet:b?{indent:18}:undefined,fit:"shrink"});y+=.62;used=true;if(y>6.8){slide=p.addSlide();y=.7;used=false}}}return await p.write({outputType:"blob"}) as Blob}
async function pdfBlob(s:string):Promise<Blob>{const {jsPDF}=await import("jspdf");const pdf=new jsPDF({orientation:"portrait",unit:"pt",format:"a4"});const w=1240,h=1754,m=90,lh=48,max=w-m*2,all:string[]=[];for(const raw of s.split("\n")){if(!raw.trim()){all.push("");continue}const t=raw.replace(/^#{1,6}\s*/,"").replace(/^\s*[-*+]\s*/,"• ").replace(/\*\*/g,"").split(String.fromCharCode(96)).join("");let line="";for(const ch of Array.from(t)){if(line&&(line.length+1)*32>max){all.push(line);line=ch}else line+=ch}all.push(line)}const per=Math.floor((h-m*2)/lh),pages=Math.max(1,Math.ceil(all.length/per));for(let n=0;n<pages;n++){const c=document.createElement("canvas");c.width=w;c.height=h;const x=c.getContext("2d");if(!x)throw new Error("无法创建 PDF 页面");x.fillStyle="#fff";x.fillRect(0,0,w,h);x.fillStyle="#222";x.font='32px "Noto Sans CJK SC", "Microsoft YaHei", sans-serif';x.textBaseline="top";all.slice(n*per,(n+1)*per).forEach((line,i)=>x.fillText(line,m,m+i*lh,max));if(n)pdf.addPage();pdf.addImage(c.toDataURL("image/jpeg",.92),"JPEG",0,0,595.28,841.89)}return pdf.output("blob")}
const mime:Record<string,string>={html:"text/html;charset=utf-8",htm:"text/html;charset=utf-8",txt:"text/plain;charset=utf-8",md:"text/markdown;charset=utf-8",csv:"text/csv;charset=utf-8",json:"application/json;charset=utf-8",xml:"application/xml;charset=utf-8",css:"text/css;charset=utf-8",js:"text/javascript;charset=utf-8",py:"text/x-python;charset=utf-8",svg:"image/svg+xml",yaml:"text/yaml;charset=utf-8",yml:"text/yaml;charset=utf-8",sql:"application/sql;charset=utf-8",sh:"text/x-shellscript;charset=utf-8"};
export async function buildChatFiles(blocks:ChatFileBlock[]){const result:{name:string;size:number;mime:string;dataUrl:string}[]=[];for(const b of blocks){const ext=b.filename.split(".").pop()?.toLowerCase()||"txt";let blob:Blob;if(ext==="docx")blob=await docxBlob(b.content);else if(ext==="xlsx")blob=await xlsxBlob(b.content);else if(ext==="pptx")blob=await pptxBlob(b.content);else if(ext==="pdf")blob=await pdfBlob(b.content);else blob=new Blob([ext==="csv"?markdownTableToCsv(b.content):b.content],{type:mime[ext]||"text/plain;charset=utf-8"});result.push({name:b.filename,size:blob.size,mime:blob.type||"application/octet-stream",dataUrl:await toDataUrl(blob)})}return result}

export function stripChatFileBlocksForDisplay(text:string,fallbackExtension?:string):string{
 const marker=fence+"file";
 let partial=0;
 for(let length=1;length<marker.length;length++)if(text.endsWith(marker.slice(0,length)))partial=length;
 let source=partial?text.slice(0,-partial):text;
 if(fallbackExtension){
  source=stripFakeSandboxLinks(source);
  const opening=new RegExp(fence+"[^\\n]*\\n","g");
  let match:RegExpExecArray|null,lastStart=-1;
  while((match=opening.exec(source))!==null)lastStart=match.index;
  if(lastStart>=0&&source.indexOf(fence,lastStart+fence.length)<0)return source.slice(0,lastStart).trimEnd();
  source=stripChatFileBlocks(source,fallbackExtension);
  if(['html','htm'].includes(fallbackExtension.toLowerCase())){
   const rawStart=source.search(htmlFragmentStart);
   if(rawStart>=0)return source.slice(0,rawStart).trimEnd();
  }
  return source;
 }
 return stripChatFileBlocks(source);
}
