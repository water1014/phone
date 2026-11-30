function splitSelectors(value: string): string[] {
  const parts: string[] = []; let start = 0, depth = 0, quote = '';
  for (let i = 0; i < value.length; i++) {
    const ch = value[i];
    if (quote) { if (ch === quote && value[i - 1] !== '\\') quote = ''; continue; }
    if (ch === '"' || ch === "'") { quote = ch; continue; }
    if (ch === '(' || ch === '[') depth++;
    if (ch === ')' || ch === ']') depth = Math.max(0, depth - 1);
    if (ch === ',' && depth === 0) { parts.push(value.slice(start, i).trim()); start = i + 1; }
  }
  parts.push(value.slice(start).trim()); return parts.filter(Boolean);
}

function scopeDocumentRootTokens(selector: string): string {
  let output = '';
  let quote = '';
  let bracketDepth = 0;
  for (let index = 0; index < selector.length;) {
    const char = selector[index];
    if (quote) {
      output += char;
      if (char === quote && selector[index - 1] !== '\\') quote = '';
      index++;
      continue;
    }
    if (char === '\"' || char === "'") { quote = char; output += char; index++; continue; }
    if (char === '[') bracketDepth++;
    if (char === ']') bracketDepth = Math.max(0, bracketDepth - 1);
    if (bracketDepth === 0) {
      if (selector.startsWith(':root', index) && !/[\w-]/.test(selector[index + 5] || '')) {
        output += '.chat-page'; index += 5; continue;
      }
      const previous = selector[index - 1] || '';
      const atTypeSelectorStart = index === 0 || /[\s>+~,(]/.test(previous);
      const rootName = selector.startsWith('html', index) ? 'html' : selector.startsWith('body', index) ? 'body' : '';
      if (atTypeSelectorStart && rootName && !/[\w-]/.test(selector[index + rootName.length] || '')) {
        output += '.chat-page'; index += rootName.length; continue;
      }
    }
    output += char; index++;
  }
  return output;
}


export function scopeChatCss(source: string): string {
  const cleanSource = source.replace(/^[\uFEFF\u200B-\u200F\u202A-\u202E\u2060-\u206F]+/, '');
  const sheet = new CSSStyleSheet();
  sheet.replaceSync(cleanSource);

  // Keyframe names are document-global, so namespace them to keep themes isolated.
  const keyframes = new Map<string, string>();
  const collectKeyframes = (rules: CSSRuleList) => {
    Array.from(rules).forEach(rule => {
      if (rule.type === 7 || rule.type === 8) {
        const item = rule as CSSKeyframesRule;
        keyframes.set(item.name, 'xiaowo-chat-' + item.name);
      } else if ('cssRules' in rule && rule.type !== 5) {
        collectKeyframes((rule as CSSGroupingRule).cssRules);
      }
    });
  };
  collectKeyframes(sheet.cssRules);

  const rewriteAnimations = (style: CSSStyleDeclaration) => {
    const declarations: string[] = [];
    for (let index = 0; index < style.length; index++) {
      const property = style.item(index);
      let value = style.getPropertyValue(property);
      // Only rewrite animation declarations. Rewriting the whole cssText can
      // accidentally rename matching words in custom properties or content.
      if (/^(?:-webkit-)?animation(?:-name)?$/i.test(property)) {
        keyframes.forEach((renamed, original) => {
          const escaped = original.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
          const matcher = new RegExp('(^|[\\s,])' + escaped + '(?=($|[\\s,;]))', 'g');
          value = value.replace(matcher, '$1' + renamed);
        });
      }
      const priority = style.getPropertyPriority(property);
      declarations.push(property + ':' + value + (priority ? ' !' + priority : '') + ';');
    }
    return declarations.join('');
  };

  const render = (rules: CSSRuleList): string => Array.from(rules).map(rule => {
    // Imports are intentionally skipped because their selectors cannot be safely scoped.
    if (rule.type === 3) return '';
    // Keep keyframe steps (from/to/percentages) as keyframe steps, not DOM selectors.
    if (rule.type === 7 || rule.type === 8) {
      const item = rule as CSSKeyframesRule;
      const name = keyframes.get(item.name) || item.name;
      const prefix = rule.cssText.trimStart().startsWith('@-webkit-') ? '-webkit-' : '';
      return '@' + prefix + 'keyframes ' + name + '{' + Array.from(item.cssRules).map(frame => frame.cssText).join('') + '}';
    }
    if (rule.type === 5) return rule.cssText;
    if (rule.type === CSSRule.STYLE_RULE) {
      const styleRule = rule as CSSStyleRule;
      const selectors = splitSelectors(styleRule.selectorText).map(selector => {
        // A selector rooted at html/body/:root is already scoped, including
        // compound forms such as body.chat, :root[data-theme], and body::before.
        const rootSuffix = selector.slice('.chat-page'.length, '.chat-page'.length + 1);
        if (selector === '.chat-page' || [' ', '>', '+', '~', '.', '#', ':', '['].includes(rootSuffix)) return selector;
        // Leading combinators are relative to the chat root, not the document.
        if (/^[>+~]/.test(selector)) return '.chat-page ' + selector;
        return '.chat-page ' + selector;
      });
      return selectors.join(',\n') + '{' + rewriteAnimations(styleRule.style) + '}';
    }
    if ('cssRules' in rule) {
      const grouping = rule as CSSGroupingRule;
      const head = rule.cssText.slice(0, rule.cssText.indexOf('{')).trim();
      return head + '{' + render(grouping.cssRules) + '}';
    }
    return rule.cssText;
  }).join('\n');
  return render(sheet.cssRules);
}
