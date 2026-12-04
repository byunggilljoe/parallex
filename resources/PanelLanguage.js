// Both panels use the same native preference. Only static interface text is
// translated here. Document names and other user content stay in their own nodes.
const panelLanguage = (() => {
  const picker = document.getElementById('language');
  const systemLanguage = () => {
    const preferred = navigator.languages.map(tag => tag.split('-')[0].toLowerCase());
    return preferred.find(language => language === 'ko' || language === 'en') || 'en';
  };
  const labels = [...document.querySelectorAll('[data-en]')].map(element => ({
    element, ko: element.textContent, en: element.dataset.en
  }));
  const accessibility = [...document.querySelectorAll('[data-en-aria-label]')].map(element => ({
    element, ko: element.getAttribute('aria-label'), en: element.dataset.enAriaLabel
  }));
  let current;
  function apply(language, setting) {
    picker.value = setting;
    if (current === language) return;
    current = language;
    document.documentElement.lang = language;
    for (const label of labels) label.element.textContent = label[language];
    for (const label of accessibility) label.element.setAttribute('aria-label', label[language]);
    window.dispatchEvent(new Event('parallexlanguagechange'));
  }
  picker.addEventListener('change', () => {
    const setting = picker.value;
    if (window.webkit?.messageHandlers?.parallex) {
      window.webkit.messageHandlers.parallex.postMessage('language:' + setting);
    } else {
      apply(setting === 'system' ? systemLanguage() : setting, setting);
    }
  });
  apply(...(window.parallexInitialLanguage || [systemLanguage(), 'system']));
  return { apply, text: (ko, en) => current === 'en' ? en : ko };
})();
