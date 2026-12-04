// Keep the original Korean labels before replacing static interface text.
// Document names live outside this collection.
const panelLanguage = (() => {
  const picker = document.getElementById('language');
  const supported = new Set([...picker.options].map(option => option.value).filter(code => code !== 'system'));
  const labels = [...document.querySelectorAll('[data-en]')].map(element => ({
    element, ko: element.textContent, en: element.dataset.en
  }));
  const accessibility = [...document.querySelectorAll('[data-en-aria-label]')].map(element => ({
    element, ko: element.getAttribute('aria-label'), en: element.dataset.enAriaLabel
  }));
  let current;
  let catalog = {};
  function text(ko, en) {
    if (current === 'ko') return ko;
    return Object.prototype.hasOwnProperty.call(catalog, en) && typeof catalog[en] === 'string' ? catalog[en] : en;
  }
  function format(ko, en, values) {
    return text(ko, en).replace(/\{(\w+)\}/g, (token, name) =>
      Object.prototype.hasOwnProperty.call(values, name) ? values[name] : token);
  }
  function apply(language, setting, messages) {
    picker.value = setting;
    if (current === language) return;
    current = language;
    catalog = messages || {};
    document.documentElement.lang = language;
    for (const label of labels) label.element.textContent = text(label.ko, label.en);
    for (const label of accessibility) label.element.setAttribute('aria-label', text(label.ko, label.en));
    window.dispatchEvent(new Event('parallexlanguagechange'));
  }

  // Native panels receive their catalog from the app. A browser preview can
  // read the same catalog from a static server serving the resources directory.
  let revision = 0;
  function browserLanguage() {
    for (const tag of navigator.languages) {
      const locale = new Intl.Locale(tag);
      if (locale.language === 'zh') return locale.maximize().script === 'Hant' ? 'zh-Hant' : 'zh-Hans';
      if (supported.has(locale.language)) return locale.language;
    }
    return 'en';
  }
  async function preview(setting) {
    const request = ++revision;
    const code = setting === 'system' ? browserLanguage() : setting;
    if (!supported.has(code)) return;
    let messages;
    if (code !== 'ko' && code !== 'en') {
      try {
        const response = await fetch('locales/' + code + '/panels.json');
        if (response.ok) messages = await response.json();
      } catch { /* The source file may have been opened without a local server. */ }
    }
    if (request === revision) apply(code, setting, messages);
  }
  picker.addEventListener('change', () => {
    const setting = picker.value;
    if (window.webkit?.messageHandlers?.parallex) {
      window.webkit.messageHandlers.parallex.postMessage('language:' + setting);
    } else {
      preview(setting);
    }
  });
  if (window.parallexInitialLanguage) apply(...window.parallexInitialLanguage);
  else preview('system');
  return { apply, text, format };
})();
