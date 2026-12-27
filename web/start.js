// Takes the picture away once the app is there, and keeps a copy of the app for opening without internet.
window.addEventListener('flutter-first-frame', () => document.getElementById('wait')?.remove());
if ('serviceWorker' in navigator) window.addEventListener('load', () => navigator.serviceWorker.register('sw.js').catch(() => {}));

// Asks to add WarRoom to the Home Screen, each time it is opened in a browser on a phone. Never when opened from its icon.
(() => {
  const ua = navigator.userAgent, iphone = /iPhone|iPad|iPod/.test(ua) || /Macintosh/.test(ua) && navigator.maxTouchPoints > 1, android = /Android/.test(ua);
  const icon = matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;
  if (icon || !iphone && !android) return;
  try { if (sessionStorage.getItem('later')) return; } catch {}
  // Browsers inside WhatsApp, Instagram and others cannot add anything.
  const inside = /FBAN|FBAV|Instagram|WhatsApp|Line\/|; wv\)/.test(ua) || iphone && !/Safari\//.test(ua);
  const share = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 15V3.5M8 7l4-4 4 4M7 11H5.500v9.500h13V11H17"/></svg>';
  let box, ask;

  // Light, unless the person chose Dark, or Auto on a dark phone, in the app.
  const dark = () => { try { const l = localStorage.getItem('flutter.look') ?? ''; return l.includes('dark') || l.includes('system') && matchMedia('(prefers-color-scheme: dark)').matches; } catch { return false; } };
  const hide = () => { box?.remove(); box = null; };
  const later = () => { try { sessionStorage.setItem('later', '1'); } catch {} hide(); };
  const show = (body, button) => {
    hide();
    box = document.createElement('div');
    box.id = 'add'; box.className = dark() ? 'dark' : ''; box.setAttribute('role', 'dialog'); box.setAttribute('aria-modal', 'true'); box.setAttribute('aria-labelledby', 'add-title');
    box.innerHTML = `<div><img src="icons/icon-192.png" alt=""><h2 id="add-title">Add WarRoom to your Home Screen</h2>${body}${button ? `<button class="yes">${button}</button>` : ''}<button class="no">Not now</button></div>`;
    document.body.append(box);
    box.querySelector('.no').onclick = later;
    box.querySelector(button ? '.yes' : '.no').focus({ preventScroll: true });
    return box.querySelector('.yes');
  };
  const steps = l => `<ol>${l.map(x => `<li><span>${x}</span></li>`).join('')}</ol>`;

  const link = () => {
    const b = show(`<p>Open this link in ${iphone ? 'Safari' : 'Chrome'} first. It cannot be added from here.</p>`, 'Copy the link');
    b.onclick = async () => { try { await navigator.clipboard.writeText(location.origin); b.textContent = 'Copied'; } catch { b.textContent = location.host; } };
  };
  if (inside) return link();
  if (iphone) return void show(steps([`Tap <b>Share</b> ${share} If you do not see it, tap <b>•••</b> first`, 'Scroll down and tap <b>Add to Home Screen</b>', 'Tap <b>Add</b>, then open WarRoom from its icon']));

  // Android: Chrome says when it can ask, and asks only after a tap.
  window.addEventListener('beforeinstallprompt', e => {
    e.preventDefault(); ask = e;
    show('<p>It opens like an app, with one tap.</p>', 'Add').onclick = async () => {
      const it = ask; ask = null; hide();
      if (!it) return;
      it.prompt();
      if ((await it.userChoice).outcome !== 'accepted') later();
    };
  });
  window.addEventListener('appinstalled', later);
  // Other browsers never say it, and Chrome does not when WarRoom is there already.
  setTimeout(() => {
    try { if (box || ask || sessionStorage.getItem('later')) return; } catch {}
    show(steps(['Tap the menu <b>⋮</b> of the browser', 'Tap <b>Add to Home screen</b> or <b>Install</b>']) + '<p>Added it already? Open WarRoom from its icon.</p>');
  }, 5000);
})();

// Android: closing the keyboard can leave the app at half height (a Flutter web bug).
// When the keyboard goes away, leave the text field and ask Flutter to measure the screen again.
(() => {
  const v = window.visualViewport;
  if (!v || !/Android/.test(navigator.userAgent)) return;
  let full = v.height, width = v.width, open = false;
  v.addEventListener('resize', () => {
    // The phone was turned: start measuring afresh.
    if (Math.abs(v.width - width) > 1) { width = v.width; full = v.height; open = false; return; }
    full = Math.max(full, v.height);
    if (full - v.height > 150) open = true;
    else if (open) {
      open = false;
      document.activeElement?.blur();
      setTimeout(() => v.dispatchEvent(new Event('resize')), 300);
    }
  });
})();