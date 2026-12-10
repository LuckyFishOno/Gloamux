// The dusk field behind the headline, theme colors, and the terminal you can type in.
// The page is complete without this file.
(() => {
  'use strict';
  const root = document.documentElement;
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const zh = root.lang.startsWith('zh');
  const onTheme = [];

  /* ---------- Dusk field: terminal characters that drift like light after sunset and answer the pointer ---------- */
  const hero = document.querySelector('.hero');
  const main = document.getElementById('main');
  if (hero && main) {
    dusk();
  }

  function dusk() {
    const canvas = document.createElement('canvas');
    canvas.className = 'dusk';
    canvas.setAttribute('aria-hidden', 'true');
    main.prepend(canvas);
    const ctx = canvas.getContext('2d');
    const RAMP = ' .·:-=~+*$>#%@';
    const STEPS = 10;
    const CW = 12;
    const CH = 20;
    const WORDS = [
      'ssh web-01',
      'sftp> get',
      'rdp build-box',
      'vnc mac-mini',
      'uptime -p',
      'mosh bastion',
      'docker exec',
      'kubectl logs',
      'tail -f app.log',
      'git pull',
      'ssh -J jump db',
      'df -h',
    ];
    let W = 0;
    let H = 0;
    let cols = 0;
    let rows = 0;
    let dpr = 1;
    let atlas = null;
    let colors = [];
    let raf = 0;
    let last = 0;
    let visible = true;
    let px = -999;
    let py = -999;
    let heat = 0;
    let boxes = [];
    let waves = [];
    let words = [];

    const css = (name) => getComputedStyle(root).getPropertyValue(name).trim();
    // One sheet of every character in every color, so a frame is only image copies.
    function sheet() {
      const a = css('--accent');
      const b = css('--dusk') || '#ff8fc7';
      const c = css('--accent-2');
      const ramp = document.createElement('canvas');
      ramp.width = STEPS;
      ramp.height = 1;
      const g = ramp.getContext('2d');
      const grad = g.createLinearGradient(0, 0, STEPS, 0);
      grad.addColorStop(0, a);
      grad.addColorStop(0.5, b);
      grad.addColorStop(1, c);
      g.fillStyle = grad;
      g.fillRect(0, 0, STEPS, 1);
      const d = g.getImageData(0, 0, STEPS, 1).data;
      colors = Array.from(
        { length: STEPS },
        (_, i) => `rgb(${d[i * 4]},${d[i * 4 + 1]},${d[i * 4 + 2]})`,
      );
      atlas = document.createElement('canvas');
      atlas.width = RAMP.length * CW * dpr;
      atlas.height = STEPS * CH * dpr;
      const x = atlas.getContext('2d');
      x.scale(dpr, dpr);
      x.font = '500 14px ui-monospace, SFMono-Regular, Menlo, monospace';
      x.textBaseline = 'middle';
      x.textAlign = 'center';
      colors.forEach((color, r) => {
        x.fillStyle = color;
        [...RAMP].forEach((ch, i) => x.fillText(ch, (i + 0.5) * CW, (r + 0.5) * CH));
      });
    }
    function measure() {
      const m = main.getBoundingClientRect();
      const stage = hero.querySelector('.stage').getBoundingClientRect();
      dpr = Math.min(devicePixelRatio || 1, 2);
      W = root.clientWidth;
      H = Math.round(stage.top - m.top + Math.min(stage.height * 0.5, 320));
      cols = Math.ceil(W / CW);
      rows = Math.ceil(H / CH);
      canvas.width = W * dpr;
      canvas.height = H * dpr;
      canvas.style.height = `${H}px`;
      // Where text is, the field stays dark.
      const range = document.createRange();
      boxes = [...hero.querySelectorAll('.badge, h1, .lede, .actions, .meta')].flatMap((el) => {
        range.selectNodeContents(el);
        return [...range.getClientRects()]
          .filter((r) => r.width > 4)
          .map((r) => ({
            l: r.left - 30,
            r: r.right + 30,
            t: r.top - m.top - 16,
            b: r.bottom - m.top + 16,
          }));
      });
      sheet();
    }
    function shade(x, y) {
      let s = 1;
      for (const b of boxes) {
        const dx = Math.max(b.l - x, 0, x - b.r);
        const dy = Math.max(b.t - y, 0, y - b.b);
        if (dx < 120 && dy < 90) {
          s = Math.min(s, Math.hypot(dx / 120, dy / 90));
        }
      }
      return s;
    }
    let mask = null;
    let grain = null;
    let maskKey = '';
    function frame(now) {
      raf = 0;
      if (!reduce && now - last < 32) {
        kick();
        return;
      }
      last = now;
      const t = now / 1000;
      const key = `${cols}x${rows}:${boxes.length}:${boxes[0] ? Math.round(boxes[0].l) : 0}`;
      if (key !== maskKey) {
        maskKey = key;
        mask = new Float32Array(cols * rows);
        grain = new Float32Array(cols * rows);
        for (let r = 0; r < rows; r++) {
          for (let c = 0; c < cols; c++) {
            mask[r * cols + c] = shade((c + 0.5) * CW, (r + 0.5) * CH);
            grain[r * cols + c] = (Math.random() - 0.5) * 0.16;
          }
        }
      }
      heat *= 0.96;
      waves = waves.filter((w) => now - w.t < 1800);
      ctx.setTransform(1, 0, 0, 1, 0, 0);
      ctx.clearRect(0, 0, canvas.width, canvas.height);
      const cw = CW * dpr;
      const ch = CH * dpr;
      const n = RAMP.length;
      for (let r = 0; r < rows; r++) {
        const y = (r + 0.5) * CH;
        const v = y / H;
        // The horizon glows about two thirds down and the sky above it thins out.
        const band = 0.2 + 0.8 * Math.exp(-(((v - 0.66) / 0.34) ** 2));
        const fade = Math.min(1, v * 5) * Math.min(1, (1 - v) * 4);
        for (let c = 0; c < cols; c++) {
          const m = mask[r * cols + c];
          if (m < 0.04) {
            continue;
          }
          const x = (c + 0.5) * CW;
          const u = x / W - 0.5;
          const warp = Math.sin(u * 6 + t * 0.22) * 1.4 + Math.sin(v * 5 - t * 0.17);
          let f =
            Math.sin(u * 9 + warp + t * 0.25) * Math.cos(v * 8 - warp * 0.8 + t * 0.18) +
            0.55 * Math.sin((u + v) * 17 - t * 0.42 + warp * 1.6);
          f = (f * 0.4 + 0.42 + grain[r * cols + c]) * band * fade * (0.55 + Math.abs(u) * 1.1);
          const dx = x - px;
          const dy = y - py;
          const d2 = dx * dx + dy * dy;
          if (d2 < 52000) {
            f +=
              Math.exp(-d2 / 13000) *
              0.6 *
              (0.35 + heat) *
              (0.75 + 0.25 * Math.sin(Math.sqrt(d2) / 11 - t * 5));
          }
          for (const w of waves) {
            const q = Math.hypot(x - w.x, y - w.y) - (now - w.t) * 0.55;
            if (q > -60 && q < 60) {
              f += Math.exp(-(q * q) / 700) * 0.8 * (1 - (now - w.t) / 1800);
            }
          }
          f *= m;
          if (f < 0.07) {
            continue;
          }
          const g = Math.min(n - 1, (f * n * 0.95) | 0);
          const k = Math.max(
            0,
            Math.min(STEPS - 1, ((v * 0.8 + u * 0.35 + 0.12 + Math.sin(warp) * 0.06) * STEPS) | 0),
          );
          ctx.globalAlpha = Math.min(0.92, 0.12 + f * 0.75);
          ctx.drawImage(atlas, g * cw, k * ch, cw, ch, c * cw, r * ch, cw, ch);
        }
      }
      // Commands that surface out of the field and sink again.
      if (!reduce && words.length < (W > 1000 ? 5 : 2) && Math.random() < 0.05) {
        surface(now);
      }
      words = words.filter((w) => now - w.t < 5200);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.font = '600 14px ui-monospace, SFMono-Regular, Menlo, monospace';
      ctx.textBaseline = 'middle';
      for (const w of words) {
        const age = (now - w.t) / 5200;
        const shown = w.s.slice(0, Math.floor((age * 5200) / 55));
        ctx.globalAlpha = Math.min(1, age * 8) * Math.min(1, (1 - age) * 4);
        ctx.clearRect(w.c * CW - 5, w.r * CH, shown.length * 8.6 + 18, CH);
        ctx.fillStyle = colors[w.k];
        ctx.shadowColor = colors[w.k];
        ctx.shadowBlur = 12;
        ctx.fillText(shown, w.c * CW, (w.r + 0.5) * CH);
        if (((now / 450) | 0) % 2 || shown.length < w.s.length) {
          ctx.fillRect(w.c * CW + ctx.measureText(shown).width + 2, w.r * CH + 4, 7, 13);
        }
        ctx.shadowBlur = 0;
      }
      ctx.globalAlpha = 1;
      kick();
    }
    function surface(now) {
      const s = WORDS[(Math.random() * WORDS.length) | 0];
      const len = Math.ceil((s.length * 8.6) / CW) + 2;
      const c = 1 + ((Math.random() * (cols - len - 2)) | 0);
      const r = 3 + ((Math.random() * (rows - 8)) | 0);
      if (words.some((w) => w.s === s || (Math.abs(w.r - r) < 3 && Math.abs(w.c - c) < 22))) {
        return;
      }
      for (let i = -1; i <= len; i++) {
        if (mask[r * cols + c + i] < 0.85) {
          return;
        }
      }
      words.push({ s, c, r, t: now, k: Math.min(STEPS - 1, ((r / rows) * STEPS) | 0) });
    }
    function kick() {
      if (!raf && visible && !document.hidden && !reduce) {
        raf = requestAnimationFrame(frame);
      }
    }
    function remeasure() {
      measure();
      if (reduce) {
        frame(4000);
      } else {
        kick();
      }
    }
    new ResizeObserver(remeasure).observe(hero);
    new IntersectionObserver(([e]) => {
      visible = e.isIntersecting;
      kick();
    }).observe(canvas);
    document.addEventListener('visibilitychange', kick);
    addEventListener(
      'pointermove',
      (e) => {
        const r = canvas.getBoundingClientRect();
        px = e.clientX - r.left;
        py = e.clientY - r.top;
        heat = Math.min(1, heat + 0.06);
      },
      { passive: true },
    );
    main.addEventListener('click', (e) => {
      const r = canvas.getBoundingClientRect();
      if (e.clientY < r.bottom) {
        waves.push({ x: e.clientX - r.left, y: e.clientY - r.top, t: performance.now() });
      }
    });
    onTheme.push(() => {
      sheet();
      if (reduce) {
        frame(4000);
      }
    });
    new MutationObserver(() => onTheme.forEach((fn) => fn())).observe(root, {
      attributes: true,
      attributeFilter: ['data-theme', 'data-palette'],
    });
    matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () =>
      onTheme.forEach((fn) => fn()),
    );
    measure();
    if (reduce) {
      frame(4000);
    } else {
      kick();
    }
  }

  /* ---------- Real Gloamux themes, worn by the whole page ---------- */
  // Window, sidebar, raised, accent, second accent, warm accent; from the app's theme gallery.
  const THEMES = {
    gloam: ['Gloam', 'dark'],
    midnight: ['Midnight', 'dark', '141722', '222337', '27283e', 'afa1ed', '80d1db', 'f4c486'],
    pine: ['Pine', 'dark', '101e1a', '1b3029', '233a30', '8fd5ac', '7ccfc5', 'e6c184'],
    'deep-blue': ['Deep Blue', 'dark', '0a192b', '172a42', '1b3350', '82bcf9', '75d1ec', 'c9a4ff'],
    amber: ['Amber', 'dark', '20170e', '35271a', '423123', 'ffc17b', 'b6cc85', 'f28a75'],
    graphite: ['Graphite', 'dark', '1c1e20', '2b2f34', '34383e', 'b5c8e0', 'a5cca2', 'dccc99'],
    ubuntu: ['Ubuntu', 'dark', '2c001e', '3b0f2f', '411534', 'ff7a45', '8ae234', 'ad7fa8'],
    'kali-dark': ['Kali Dark', 'dark', '1f2229', '272a34', '2c303b', '5a98ff', '5ebdad', 'fea44c'],
    paper: ['Paper', 'light', 'f7f3ea', 'fffdf6', 'ede7da', '5f623a', '166263', 'a32f36'],
    glacier: ['Glacier', 'light', 'f1f6fa', 'ffffff', 'e1ebf4', '245d83', '186377', '713e84'],
  };
  const VARS = [
    '--bg',
    '--bg-elevated',
    '--surface',
    '--surface-2',
    '--accent',
    '--accent-2',
    '--accent-2-soft',
    '--dusk',
    '--accent-soft',
    '--on-accent',
    '--glow-1',
    '--glow-2',
    '--glow-3',
    '--term-bg',
  ];
  const rail = document.querySelector('[data-palette-rail]');
  const system = () => matchMedia('(prefers-color-scheme: dark)').matches;

  function wear(id) {
    const [, mode, bg, surface, raised, accent, second, warm] = THEMES[id];
    VARS.forEach((v) => root.style.removeProperty(v));
    root.dataset.theme = mode;
    if (bg) {
      const set = {
        '--bg': `#${bg}`,
        '--bg-elevated': `#${bg}cc`,
        '--surface': `#${surface}`,
        '--surface-2': `#${raised}`,
        '--accent': `#${accent}`,
        '--accent-2': `#${second}`,
        '--accent-2-soft': `#${second}1c`,
        '--dusk': `#${warm}`,
        '--accent-soft': `#${accent}1c`,
        '--on-accent': mode === 'dark' ? `#${bg}` : '#ffffff',
        '--glow-1': `#${accent}4d`,
        '--glow-2': `#${second}30`,
        '--glow-3': `#${warm}26`,
        '--term-bg': mode === 'dark' ? `#${bg}` : '#1d2430',
      };
      for (const k in set) {
        root.style.setProperty(k, set[k]);
      }
    }
    root.dataset.palette = id;
    rail
      ?.querySelectorAll('button')
      .forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.id === id)));
    const meta = document.querySelector('meta[name="theme-color"]');
    if (meta) {
      meta.content = getComputedStyle(root).getPropertyValue('--bg').trim();
    }
  }
  // Night comes down the page like a blind.
  function nightfall(apply) {
    if (!document.startViewTransition || reduce) {
      return apply();
    }
    document
      .startViewTransition(apply)
      .ready.then(() =>
        root.animate(
          {
            clipPath: [
              'polygon(0 0,100% 0,100% 0,0 0)',
              'polygon(0 0,100% 0,100% 46%,0 30%)',
              'polygon(0 0,100% 0,100% 130%,0 100%)',
            ],
          },
          {
            duration: 780,
            easing: 'cubic-bezier(.45,.05,.2,1)',
            pseudoElement: '::view-transition-new(root)',
          },
        ),
      )
      .catch(() => {});
    return undefined;
  }
  window.gloamuxNightfall = nightfall;
  // Light, dark, and system in the header go back to the page's own colors.
  window.gloamuxOwnColors = () => {
    VARS.forEach((v) => root.style.removeProperty(v));
    delete root.dataset.palette;
    rail?.querySelectorAll('button').forEach((b) => b.setAttribute('aria-pressed', 'false'));
  };
  const own = () => (root.dataset.theme ? root.dataset.theme === 'dark' : system());
  if (rail) {
    Object.entries(THEMES).forEach(([id, [name, mode, bg, surface, , accent, second, warm]]) => {
      const b = document.createElement('button');
      b.type = 'button';
      b.dataset.id = id;
      b.setAttribute('aria-pressed', String(id === 'gloam' && own()));
      const c = bg
        ? [bg, surface, accent, second, warm]
        : ['15132e', '201e42', 'a48cff', '8ee0b5', 'ff7e9d'];
      b.innerHTML = `<svg viewBox="0 0 88 56" aria-hidden="true"><rect width="88" height="56" rx="8" fill="#${c[0]}"/><path d="M0 8a8 8 0 0 1 8-8h14v56H8a8 8 0 0 1-8-8z" fill="#${c[1]}"/><path d="M6 14h10M6 21h8M6 28h10" stroke="#${c[2]}" stroke-width="2.4" stroke-linecap="round" opacity=".75"/><path d="M30 14h16" stroke="#${c[3]}" stroke-width="3" stroke-linecap="round"/><path d="M50 14h24M30 24h30M30 34h18" stroke="${mode === 'dark' ? '#fff' : '#222'}" stroke-width="3" stroke-linecap="round" opacity=".55"/><path d="M64 24h12M52 34h10" stroke="#${c[4]}" stroke-width="3" stroke-linecap="round"/><rect x="30" y="41" width="5" height="8" fill="#${c[2]}"/></svg>`;
      const s = document.createElement('span');
      s.textContent = name;
      b.append(s);
      b.addEventListener('click', () => {
        if (root.dataset.palette !== id) {
          nightfall(() => wear(id));
        }
      });
      rail.append(b);
    });
    rail.closest('[data-palette-box]').hidden = false;
  }

  /* ---------- The terminal takes commands ---------- */
  const term = document.querySelector('[data-terminal]');
  const form = document.querySelector('[data-prompt]');
  if (term && form) {
    const input = form.querySelector('input');
    const say = (en, tw) => (zh ? tw : en);
    const hosts = ['api-1', 'db-primary', 'web-staging'];
    const names = Object.entries(THEMES).map(([id, [n]]) => [id, n]);
    const past = [];
    let at = 0;
    const help = () =>
      say(
        "theme NAME                 change this page's colors\nthemes                     list them\ngloamux sessions list      saved servers\ngloamux ssh NAME           open one\nnight | day                dark or light\nclear                      clear the screen",
        'theme NAME                 換這個網站的配色\nthemes                     列出配色\ngloamux sessions list      已存的伺服器\ngloamux ssh NAME           開啟其中一台\nnight | day                深色或淺色\nclear                      清除畫面',
      );
    function run(line) {
      const w = line.split(/\s+/);
      const cmd = w.join(' ').toLowerCase();
      if (cmd === 'help' || cmd === 'gloamux' || cmd === 'gloamux --help') {
        return help();
      }
      if (cmd === 'themes' || cmd === 'ls themes') {
        return names.map(([, n]) => n).join('\n');
      }
      if (cmd === 'clear') {
        term.textContent = '';
        return null;
      }
      if (cmd === 'night' || cmd === 'day') {
        document.querySelector(`[data-theme-value="${cmd === 'day' ? 'light' : 'dark'}"]`)?.click();
        return cmd === 'day'
          ? say('Good morning.', '早安。')
          : say('The gloam is here.', '暮色到了。');
      }
      if (w[0].toLowerCase() === 'theme' && w[1]) {
        const want = w.slice(1).join(' ').toLowerCase();
        const hit = names.find(([id, n]) => id === want || n.toLowerCase() === want);
        if (!hit) {
          return say('No such theme here. Try themes.', '這裡沒有這個配色，試試 themes。');
        }
        nightfall(() => wear(hit[0]));
        return say(`Now wearing ${hit[1]}.`, `已換成 ${hit[1]}。`);
      }
      if (cmd === 'gloamux sessions list' || cmd === 'ls') {
        return hosts.join('\n');
      }
      const ssh = cmd.match(/^(?:gloamux )?ssh (?:\w+@)?(\S+)$/);
      if (ssh) {
        return hosts.includes(ssh[1])
          ? `deploy@${ssh[1]}:~$ ${say(
              '(a demo: nothing was connected)',
              '（示範，沒有真的連線）',
            )}`
          : say(`No saved session named ${ssh[1]}.`, `沒有名為 ${ssh[1]} 的連線。`);
      }
      if (/^(sudo |rm )/.test(cmd)) {
        return say(
          'Gloamux asks before a risky command runs in production. This page just says no.',
          '在正式環境，Gloamux 會先請你確認危險指令。這個網頁直接說不。',
        );
      }
      if (cmd === 'whoami') {
        return say('someone with too many servers', '管太多伺服器的人');
      }
      return say(`${w[0]}: not found. Try help.`, `${w[0]}：找不到指令，試試 help。`);
    }
    function print(text, cls) {
      const s = document.createElement('span');
      s.className = cls;
      s.textContent = text;
      term.append(s);
    }
    form.hidden = false;
    form.addEventListener('submit', (e) => {
      e.preventDefault();
      const line = input.value.trim();
      input.value = '';
      if (!line) {
        return;
      }
      window.gloamuxStopTyping?.();
      term.querySelector('.cursor')?.remove();
      past.push(line);
      at = past.length;
      const out = run(line);
      if (out !== null) {
        print(`${term.textContent && !term.textContent.endsWith('\n') ? '\n' : ''}$ `, 'p');
        print(`${line}\n`, 't');
        print(`${out}\n`, 'o');
      }
      term.scrollTop = term.scrollHeight;
    });
    input.addEventListener('keydown', (e) => {
      if (e.key === 'ArrowUp' && at > 0) {
        at -= 1;
        input.value = past[at];
        e.preventDefault();
      }
      if (e.key === 'ArrowDown') {
        at = Math.min(past.length, at + 1);
        input.value = past[at] || '';
        e.preventDefault();
      }
      if (e.key === 'Tab' && input.value && !e.shiftKey) {
        const all = [
          'help',
          'themes',
          'clear',
          'night',
          'day',
          'gloamux sessions list',
          ...hosts.map((h) => `gloamux ssh ${h}`),
          ...names.map(([id]) => `theme ${id}`),
        ];
        const hit = all.find((c) => c.startsWith(input.value.toLowerCase()) && c !== input.value);
        if (hit) {
          input.value = hit;
          e.preventDefault();
        }
      }
    });
    term.closest('.terminal').addEventListener('click', (e) => {
      if (!e.target.closest('button, input') && !String(getSelection())) {
        input.focus({ preventScroll: true });
      }
    });
  }
})();
