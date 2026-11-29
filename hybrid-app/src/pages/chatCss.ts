function splitSelectors(value: string): string[] {
  const parts: string[] = []; let start = 0, depth = 0, quote = '';
  for (let i = 0; i < value.length; i++) {
    const ch = value[i];
    if (quote) { if (ch === quote && value[i - 1] !== '\\\\') quote = ''; continue; }
    if (ch === '"' || ch === "'") { quote = ch; continue; }
    if (ch === '(' || ch === '[') depth++;
    if (ch === ')' || ch === ']') depth = Math.max(0, depth - 1);
    if (ch === ',' && depth === 0) { parts.push(value.slice(start, i).trim()); start = i + 1; }
  }
  parts.push(value.slice(start).trim()); return parts.filter(Boolean);
}

function adaptLegacySelector(input: string): string {
  let selector = input.trim();
  // SillyTavern / 糯米机 selectors -> Xiaowo's chat DOM.
  selector = selector.replace(/\\[is_user\\s*=\\s*(["'])true\\1\\]/gi, '[data-is-user="true"]');
  selector = selector.replace(/\\[is_user\\s*=\\s*(["'])false\\1\\]/gi, '[data-is-user="false"]');
  selector = selector.replace(/#top-bar\\b/g, '.chat-header')
    .replace(/#send_form\\b/g, '.chat-composer')
    .replace(/#send_textarea\\b/g, '.chat-input-shell textarea')
    .replace(/#send_but\\b/g, '.chat-send-button');
  // #chat is the old outer message list. Remove it when it is an ancestor,
  // then scope the rule to this app's chat page below.
  selector = selector.replace(/#chat\\b/g, '.chat-page');
  selector = selector.replace(/\\bhtml\\b|\\bbody\\b|:root/g, '.chat-page');
  selector = selector.replace(/\\.chat-page\\s+\\.chat-page/g, '.chat-page');
  return selector;
}

export function scopeChatCss(source: string): string {
  const sheet = new CSSStyleSheet();
  sheet.replaceSync(source);
  const render = (rules: CSSRuleList): string => Array.from(rules).map(rule => {
    if (rule.type === CSSRule.STYLE_RULE) {
      const styleRule = rule as CSSStyleRule;
      const selectors = splitSelectors(styleRule.selectorText).map(adaptLegacySelector).map(selector => {
        if (selector === '.chat-page' || selector.startsWith('.chat-page ')) return selector;
        return '.chat-page ' + selector;
      });
      return selectors.join(',\\n') + '{' + styleRule.style.cssText + '}';
    }
    if ('cssRules' in rule && rule.type !== 7 && rule.type !== 5) {
      const grouping = rule as CSSGroupingRule;
      const head = rule.cssText.slice(0, rule.cssText.indexOf('{')).trim();
      return head + '{' + render(grouping.cssRules) + '}';
    }
    return rule.cssText;
  }).join('\\n');
  return render(sheet.cssRules);
}
