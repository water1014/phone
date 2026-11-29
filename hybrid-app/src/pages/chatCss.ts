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
export function scopeChatCss(source: string): string {
  try {
    const sheet = new CSSStyleSheet(); sheet.replaceSync(source);
    const render = (rules: CSSRuleList): string => Array.from(rules).map(rule => {
      if (rule.type === CSSRule.STYLE_RULE) {
        const styleRule = rule as CSSStyleRule;
        const selectors = splitSelectors(styleRule.selectorText).map(selector => {
          selector = selector.replace(/\[is_user=/g, '[data-is-user=');
          if ([':root','html','body','#chat'].includes(selector)) return '.chat-page';
          selector = selector.replace(/#top-bar/g, '.chat-header').replace(/#send_form/g, '.chat-composer').replace(/#send_textarea/g, '.chat-input-shell textarea').replace(/#send_but/g, '.chat-send-button');
          if (selector.startsWith('.chat-page')) return selector;
          return '.chat-page ' + selector.replace(/^(html|body)\s+/, '');
        });
        return selectors.join(',') + '{' + styleRule.style.cssText + '}';
      }
      if ('cssRules' in rule && rule.type !== 7 && rule.type !== 5) {
        const grouping = rule as CSSGroupingRule;
        const head = rule.cssText.slice(0, rule.cssText.indexOf('{')).trim();
        return head + '{' + render(grouping.cssRules) + '}';
      }
      return rule.cssText;
    }).join('\n');
    return render(sheet.cssRules);
  } catch { return ''; }
}
