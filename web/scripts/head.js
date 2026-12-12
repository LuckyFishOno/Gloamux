// Inline before CSS to restore the theme without a flash and honor a saved language.
(() => {
  const root = document.documentElement;
  root.classList.add('js');
  try {
    const theme = localStorage.getItem('gloamux-theme');
    if (theme === 'light' || theme === 'dark') {
      root.setAttribute('data-theme', theme);
    }
    if (
      root.lang === 'en' &&
      window.location.pathname === '/' &&
      localStorage.getItem('gloamux-lang') === 'zh-tw' &&
      !/[?&]lang=en/.test(window.location.search)
    ) {
      window.location.replace(`/zh-tw/${window.location.hash}`);
    }
  } catch {
    // Storage can be denied; keep the page's default theme and language usable.
  }
})();
