// Gloamux website interactions. Every section's text is in the HTML; this script only adds motion and controls.
(function () {
  'use strict';
  const root = document.documentElement;
  const reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  const store = {
    get(k) {
      try {
        return localStorage.getItem(k);
      } catch {
        return null;
      }
    },
    set(k, v) {
      try {
        if (v === null) {
          localStorage.removeItem(k);
        } else {
          localStorage.setItem(k, v);
        }
      } catch {
        // Storage may be unavailable; keep the current page usable.
      }
    },
  };

  // Theme: system, light, or dark.
  const themeButtons = document.querySelectorAll('[data-theme-value]');
  const themeColor = document.querySelector('meta[name="theme-color"]');
  function effectiveDark() {
    const t = root.getAttribute('data-theme');
    return t ? t === 'dark' : window.matchMedia('(prefers-color-scheme: dark)').matches;
  }
  function applyTheme(value) {
    if (value === 'light' || value === 'dark') {
      root.setAttribute('data-theme', value);
    } else {
      root.removeAttribute('data-theme');
    }
    themeButtons.forEach((b) => {
      b.setAttribute(
        'aria-checked',
        String(b.getAttribute('data-theme-value') === (value || 'system')),
      );
    });
    if (themeColor) {
      themeColor.setAttribute('content', effectiveDark() ? '#0b0a16' : '#f7f6fc');
    }
  }
  applyTheme(store.get('gloamux-theme'));
  themeButtons.forEach((b) => {
    b.addEventListener('click', () => {
      const v = b.getAttribute('data-theme-value');
      store.set('gloamux-theme', v === 'system' ? null : v);
      // Changing between light and dark, or leaving a tried-on theme, comes down the page like a blind.
      const to =
        v === 'system' ? window.matchMedia('(prefers-color-scheme: dark)').matches : v === 'dark';
      const own = window.gloamuxOwnColors;
      const change = function () {
        if (own) {
          own();
        }
        applyTheme(v);
      };
      if (
        window.gloamuxNightfall &&
        (to !== effectiveDark() || root.hasAttribute('data-palette'))
      ) {
        window.gloamuxNightfall(change);
      } else {
        change();
      }
    });
    b.addEventListener('keydown', (e) => {
      if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') {
        return;
      }
      const list = Array.prototype.slice.call(themeButtons);
      const next =
        list[(list.indexOf(b) + (e.key === 'ArrowRight' ? 1 : list.length - 1)) % list.length];
      next.focus();
      next.click();
      e.preventDefault();
    });
  });
  window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => {
    applyTheme(store.get('gloamux-theme'));
  });

  // Language choice is remembered, so the English home page can send a returning reader to their language.
  document.querySelectorAll('[data-lang]').forEach((a) => {
    a.addEventListener('click', () => {
      store.set('gloamux-lang', a.getAttribute('data-lang'));
    });
  });

  // Header background after scrolling.
  const header = document.querySelector('.site-header');
  const stage = document.querySelector('.stage .window');
  let ticking = false;
  function onScroll() {
    ticking = false;
    const y = window.scrollY;
    if (header) {
      header.classList.toggle('scrolled', y > 8);
    }
    if (stage && !reduce) {
      const p = Math.min(1, Math.max(0, y / (window.innerHeight * 0.6)));
      stage.style.setProperty('--tilt', `${(12 * (1 - p)).toFixed(2)}deg`);
      stage.style.setProperty('--zoom', (0.95 + 0.05 * p).toFixed(3));
    }
  }
  window.addEventListener(
    'scroll',
    () => {
      if (!ticking) {
        ticking = true;
        requestAnimationFrame(onScroll);
      }
    },
    { passive: true },
  );
  onScroll();

  // Reveal on scroll. Only content below the first screen waits; anything already in view stays put.
  const reveal = document.querySelectorAll('[data-reveal]');
  if (!reduce && 'IntersectionObserver' in window) {
    const io = new IntersectionObserver(
      (entries) => {
        entries.forEach((e) => {
          if (e.isIntersecting) {
            e.target.classList.add('in');
            io.unobserve(e.target);
          }
        });
      },
      { rootMargin: '0px 0px -8% 0px', threshold: 0.08 },
    );
    reveal.forEach((el) => {
      if (el.getBoundingClientRect().top > window.innerHeight) {
        el.classList.add('pending');
        io.observe(el);
      }
    });
  }

  // Highlight the current section in the navigation.
  const navLinks = document.querySelectorAll(".navlinks a[href^='#']");
  if ('IntersectionObserver' in window && navLinks.length) {
    const map = {};
    navLinks.forEach((a) => {
      map[a.getAttribute('href').slice(1)] = a;
    });
    const spy = new IntersectionObserver(
      (entries) => {
        entries.forEach((e) => {
          if (!e.isIntersecting) {
            return;
          }
          navLinks.forEach((a) => {
            a.removeAttribute('aria-current');
          });
          if (map[e.target.id]) {
            map[e.target.id].setAttribute('aria-current', 'true');
          }
        });
      },
      { rootMargin: '-45% 0px -50% 0px' },
    );
    Object.keys(map).forEach((id) => {
      const s = document.getElementById(id);
      if (s) {
        spy.observe(s);
      }
    });
  }

  // Spotlight that follows the pointer on cards.
  document.querySelectorAll('.card').forEach((card) => {
    card.addEventListener('pointermove', (e) => {
      const r = card.getBoundingClientRect();
      card.style.setProperty('--mx', `${e.clientX - r.left}px`);
      card.style.setProperty('--my', `${e.clientY - r.top}px`);
    });
  });

  // Tour tabs with autoplay that stops once the reader picks a tab.
  const tour = document.querySelector('.tour');
  if (tour) {
    const tabs = Array.prototype.slice.call(tour.querySelectorAll("[role='tab']"));
    const panels = tabs.map((t) => {
      return document.getElementById(t.getAttribute('aria-controls'));
    });
    let current = 0;
    let timer = null;
    let auto = !reduce;
    let visible = false;
    const ms = 7000;
    if (!reduce) {
      tour.querySelectorAll('video').forEach((v) => {
        v.controls = false;
        v.loop = true;
        v.tabIndex = -1;
      });
    }
    tour.style.setProperty('--tour-ms', `${ms}ms`);
    function select(i, focus) {
      current = i;
      tabs.forEach((t, j) => {
        const on = j === i;
        t.setAttribute('aria-selected', String(on));
        t.tabIndex = on ? 0 : -1;
        panels[j].hidden = !on;
        const video = panels[j].querySelector('video');
        if (video && !reduce) {
          if (on && visible) {
            video.play().catch(() => {});
          } else {
            video.pause();
            if (!on) {
              video.currentTime = 0;
            }
          }
        }
      });
      if (focus) {
        tabs[i].focus();
      }
      schedule();
    }
    function schedule() {
      clearTimeout(timer);
      if (auto && visible) {
        timer = setTimeout(() => {
          select((current + 1) % tabs.length);
        }, ms);
      }
    }
    function stopAuto() {
      auto = false;
      clearTimeout(timer);
      tour.classList.add('paused');
    }
    tabs.forEach((t, i) => {
      t.addEventListener('click', () => {
        stopAuto();
        select(i);
      });
      t.addEventListener('keydown', (e) => {
        const k = e.key;
        const n = tabs.length;
        if (k === 'ArrowDown' || k === 'ArrowRight') {
          stopAuto();
          select((i + 1) % n, true);
          e.preventDefault();
        }
        if (k === 'ArrowUp' || k === 'ArrowLeft') {
          stopAuto();
          select((i + n - 1) % n, true);
          e.preventDefault();
        }
      });
    });
    if (reduce) {
      tour.classList.add('paused');
    }
    if ('IntersectionObserver' in window) {
      new IntersectionObserver(
        (entries) => {
          visible = entries[0].isIntersecting;
          tour.classList.toggle('paused', !visible || !auto);
          select(current);
          if (!visible) {
            clearTimeout(timer);
          }
        },
        { threshold: 0.4 },
      ).observe(tour);
    }
  }

  // Terminal that types real Gloamux commands.
  const term = document.querySelector('[data-terminal]');
  const scriptEl = document.getElementById('terminal-script');
  if (term && scriptEl) {
    const steps = JSON.parse(scriptEl.textContent);
    const replay = document.querySelector('[data-replay]');
    let run = 0;
    window.gloamuxStopTyping = function () {
      run += 1;
    };
    function esc(s) {
      return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
    }
    function full() {
      return steps
        .map((s) => {
          const out = `${
            s.comment ? `<span class="c"># ${esc(s.comment)}</span>\n` : ''
          }<span class="p">$</span> ${esc(s.cmd)}`;
          return out + (s.out ? `\n<span class="o">${esc(s.out)}</span>` : '');
        })
        .join('\n');
    }
    function play() {
      run += 1;
      const id = run;
      let html = '';
      let si = 0;
      function wait(ms, fn) {
        setTimeout(() => {
          if (id === run) {
            fn();
          }
        }, ms);
      }
      function draw(extra) {
        term.innerHTML = `${html + (extra || '')}<span class="cursor" aria-hidden="true"></span>`;
      }
      function next() {
        if (si >= steps.length) {
          draw();
          return;
        }
        const s = steps[si];
        si += 1;
        let ci = 0;
        if (html) {
          html += '\n';
        }
        if (s.comment) {
          html += `<span class="c"># ${esc(s.comment)}</span>\n`;
        }
        html += '<span class="p">$</span> ';
        (function type() {
          if (ci <= s.cmd.length) {
            draw(esc(s.cmd.slice(0, ci)));
            ci += 1;
            wait(18 + Math.random() * 40, type);
            return;
          }
          html += esc(s.cmd);
          wait(380, () => {
            if (s.out) {
              html += `\n<span class="o">${esc(s.out)}</span>`;
            }
            draw();
            wait(900, next);
          });
        })();
      }
      next();
    }
    if (reduce || !('IntersectionObserver' in window)) {
      term.innerHTML = full();
    } else {
      let started = false;
      new IntersectionObserver(
        (entries, obs) => {
          if (entries[0].isIntersecting && !started) {
            started = true;
            play();
            obs.disconnect();
          }
        },
        { threshold: 0.35 },
      ).observe(term);
    }
    if (replay) {
      replay.addEventListener('click', () => {
        if (reduce) {
          term.innerHTML = full();
        } else {
          play();
        }
      });
    }
  }
})();
