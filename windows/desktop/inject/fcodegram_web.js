// Fcodegram Desktop v2.0 — In-Page Engine & Benzinogram UI for Telegram Web K
(() => {
  if (window.__fcodegramInjected) return;
  window.__fcodegramInjected = true;

  const bridge = window.__fcodegramBridge;
  let cfg = {
    alwaysOffline: false,
    hideSelfPhone: false,
    showProfileId: true,
    profileMaskEnabled: true,
    profileMaskTarget: '',
    profileMaskAs: '',
    shadowBanEnabled: true,
    shadowBanList: [],
    keepDeletedMessages: true,
    dimDeletedBroom: true,
    keepTtlMessages: true,
    blockTyping: false,
    blockReadReceipts: false,
    stripNoForwards: true,
    disableSpoilers: false,
    giftSlugRender: true,
    giftSearchSort: true,
    giftMultiCount: 1,
    themeMode: 'purple',
    macosFloatingUi: true,
    hideBirthdays: true,
    hideStories: false,
    disableAds: true,
  };
  let deletedLog = [];
  const deletedMidSet = new Set();
  const seenBubbles = new Map(); // mid -> { html, peerKey, text, time }
  let lastPeerKey = '';
  let modalView = 'root';

  function currentPeerKey() {
    const h = document.querySelector('.chat .peer-title');
    return (h ? h.textContent.trim() : '') + '|' + (location.hash || '');
  }

  function applyBodyClasses() {
    document.body.classList.add('fc-mounted');
    document.body.classList.toggle('fc-macos-ui', !!cfg.macosFloatingUi);
    document.body.classList.toggle('fc-theme-oled', cfg.themeMode === 'oled');
    document.body.classList.toggle('fc-theme-purple', cfg.themeMode !== 'oled');
    document.body.classList.toggle('fc-noforwards', !!cfg.stripNoForwards);
    document.body.classList.toggle('fc-no-spoilers', !!cfg.disableSpoilers);
    document.body.classList.toggle('fc-hide-stories', !!cfg.hideStories);
    document.body.classList.toggle('fc-no-ads', !!cfg.disableAds);
  }

  async function saveCfg() {
    applyBodyClasses();
    runDomSweep();
    if (bridge) cfg = await bridge.saveConfig(cfg);
  }

  async function recordDeleted(peerName, mid, preview) {
    deletedMidSet.add(String(mid));
    deletedLog.unshift({
      peer: peerName || 'Чат',
      mid: String(mid),
      text: (preview || '').slice(0, 120),
      ts: new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }),
    });
    if (deletedLog.length > 500) deletedLog.length = 500;
    if (bridge) bridge.saveDeleted(deletedLog).catch(() => {});
  }

  // ---- Mark Bubble as Deleted (Dim + Broom 🧹 right next to timestamp) ----
  function decorateDeletedBubble(el) {
    if (!el || !el.classList) return;
    if (cfg.dimDeletedBroom) {
      el.classList.add('fc-deleted');
      const timeWrap = el.querySelector('.time-inner, .time');
      if (timeWrap && !timeWrap.querySelector('.fc-broom')) {
        const b = document.createElement('span');
        b.className = 'fc-broom';
        b.title = 'Удалено (сохранено Fcodegram)';
        b.textContent = '🧹';
        timeWrap.prepend(b);
      }
    }
  }

  // ---- Anti-Delete & TTL MutationObserver ----
  let restoring = false;
  function attachBubbleObserver() {
    const observer = new MutationObserver((mutations) => {
      if (restoring) return;
      const pk = currentPeerKey();
      const sameChat = pk === lastPeerKey && pk !== '|';
      lastPeerKey = pk;

      for (const m of mutations) {
        // Track added bubbles
        for (const node of m.addedNodes) {
          if (node.nodeType !== 1) continue;
          const bubbles = node.classList?.contains('bubble') ? [node] : Array.from(node.querySelectorAll?.('.bubble') || []);
          for (const b of bubbles) {
            const mid = b.getAttribute('data-mid');
            if (!mid) continue;
            if (deletedMidSet.has(mid)) decorateDeletedBubble(b);
            seenBubbles.set(mid, {
              peerKey: pk,
              text: b.querySelector('.message')?.textContent?.trim() || '[Медиа]',
            });
            // Strip copy restrictions on restricted chats
            if (cfg.stripNoForwards) {
              b.oncontextmenu = null;
            }
          }
        }

        // Catch live message deletion inside the active chat!
        if (cfg.keepDeletedMessages && sameChat && m.target?.classList?.contains('bubbles-date-group')) {
          for (const rem of m.removedNodes) {
            if (rem.nodeType !== 1 || !rem.classList?.contains('bubble')) continue;
            if (rem.classList.contains('fc-shadow-hidden')) continue;
            const mid = rem.getAttribute('data-mid');
            if (!mid) continue;
            // Only preserve if the container is still mounted in the document (real delete, not chat switch!)
            if (!document.body.contains(m.target)) continue;
            const isTtl = !!rem.querySelector('.media-ttl, [class*="ttl"]');
            if (isTtl && !cfg.keepTtlMessages) continue;

            restoring = true;
            try {
              const clone = rem.cloneNode(true);
              decorateDeletedBubble(clone);
              if (isTtl) {
                const tw = clone.querySelector('.time-inner, .time');
                if (tw && !tw.querySelector('.fc-ttl-tag')) {
                  const t = document.createElement('span');
                  t.className = 'fc-ttl-tag';
                  t.textContent = '⏱';
                  tw.prepend(t);
                }
              }
              if (m.nextSibling && m.nextSibling.parentNode === m.target) {
                m.target.insertBefore(clone, m.nextSibling);
              } else {
                m.target.appendChild(clone);
              }
              const peerTitle = document.querySelector('.chat .peer-title')?.textContent?.trim() || 'Чат';
              const preview = rem.querySelector('.message')?.textContent?.trim() || '[Медиа]';
              recordDeleted(peerTitle, mid, preview);
            } finally {
              restoring = false;
            }
          }
        }
      }
    });

    observer.observe(document.body, { childList: true, subtree: true });
  }

  // ---- Shadow Ban + Birthday Banner + Gift Slug Renderer + Profile Gift Search & Sort ----
  function normalizedBanTerms() {
    if (!cfg.shadowBanEnabled || !Array.isArray(cfg.shadowBanList)) return [];
    return cfg.shadowBanList
      .map((s) => String(s).trim().replace(/^@/, '').toLowerCase())
      .filter((s) => s.length >= 2);
  }

  function runDomSweep() {
    const bans = normalizedBanTerms();

    // 1. Shadow Ban in Chat List (Main, Folders & Archive!)
    document.querySelectorAll('.chatlist-chat').forEach((row) => {
      if (bans.length === 0) {
        row.classList.remove('fc-shadow-hidden');
        return;
      }
      const peerId = (row.getAttribute('data-peer-id') || '').toLowerCase();
      const txt = (row.querySelector('.peer-title')?.textContent || row.textContent || '').toLowerCase();
      const hit = bans.some((t) => (peerId && peerId === t) || txt.includes(t));
      row.classList.toggle('fc-shadow-hidden', hit);
    });

    // 2. Shadow Ban in Groups / Channels (message bubbles)
    document.querySelectorAll('.bubble').forEach((b) => {
      if (bans.length === 0) {
        b.classList.remove('fc-shadow-hidden');
        return;
      }
      const pid = (b.getAttribute('data-peer-id') || '').toLowerCase();
      const sender = (b.querySelector('.name .peer-title, .bubble-name')?.textContent || '').toLowerCase();
      const hit = bans.some((t) => (pid && pid === t) || (sender && sender.includes(t)));
      b.classList.toggle('fc-shadow-hidden', hit);
    });

    // 3. Hide Birthday Banner
    if (cfg.hideBirthdays) {
      document.querySelectorAll('.chatlist-top, .birthday-banner, [class*="birthday"], [class*="Birthday"]').forEach((el) => {
        if (el.id === 'fc-modal' || el.closest('#fc-modal')) return;
        const txt = (el.textContent || '').toLowerCase();
        if (txt.includes('birthday') || txt.includes('день рождени') || txt.includes('днём рождени')) {
          el.style.display = 'none';
        }
      });
    }

    // 4. Gift Slug Renderer (t.me/nft/<Slug>-<Num> or "gift PlushPepe-1")
    if (cfg.giftSlugRender) {
      document.querySelectorAll('.bubble .message').forEach((msgEl) => {
        if (msgEl.dataset.fcGiftChecked) return;
        const txt = msgEl.textContent || '';
        const m = txt.match(/(?:https?:\/\/)?t\.me\/nft\/([A-Za-z0-9_]+)-(\d+)/i) ||
                  txt.match(/\bgift\s+([A-Za-z][A-Za-z0-9_]{2,})-(\d+)\b/i);
        msgEl.dataset.fcGiftChecked = '1';
        if (m) {
          const slug = m[1];
          const num = m[2];
          const card = document.createElement('a');
          card.className = 'fc-gift-card';
          card.href = `https://t.me/nft/${slug}-${num}`;
          card.target = '_blank';
          card.innerHTML = `<div class="fc-gift-ico">🎁</div><div class="fc-gift-meta"><div class="fc-gift-title">${slug} #${num}</div><div class="fc-gift-sub">Unique Collectible Gift · Fcodegram</div></div>`;
          msgEl.appendChild(card);
        }
      });
    }

    // 5. Profile Masking (local display override)
    if (cfg.profileMaskEnabled && cfg.profileMaskTarget && cfg.profileMaskAs) {
      const target = cfg.profileMaskTarget.trim().replace(/^@/, '').toLowerCase();
      if (target.length >= 2) {
        document.querySelectorAll('.peer-title').forEach((el) => {
          if (el.dataset.fcOrigTitle === undefined) el.dataset.fcOrigTitle = el.textContent;
          if (el.dataset.fcOrigTitle.toLowerCase().includes(target)) {
            el.textContent = cfg.profileMaskAs;
          }
        });
      }
    }

    // 6. Profile Gift Search & Sort Bar injection
    if (cfg.giftSearchSort) {
      document.querySelectorAll('.star-gifts-grid, [class*="gifts-grid"], .profile-gifts').forEach((grid) => {
        if (grid.previousElementSibling?.classList?.contains('fc-gift-toolbar')) return;
        const bar = document.createElement('div');
        bar.className = 'fc-gift-toolbar';
        bar.innerHTML = `
          <input type="search" placeholder="🔍 Поиск подарков (название / #номер)..." />
          <select title="Сортировка">
            <option value="default">По умолчанию</option>
            <option value="num_asc"># по возрастанию</option>
            <option value="num_desc"># по убыванию</option>
            <option value="name">По названию</option>
          </select>
        `;
        const inp = bar.querySelector('input');
        const sel = bar.querySelector('select');
        const applyFilterSort = () => {
          const q = inp.value.trim().toLowerCase();
          const items = Array.from(grid.children);
          items.forEach((it) => {
            if (!it.dataset.fcIdx) it.dataset.fcIdx = String(items.indexOf(it));
            const txt = (it.textContent || it.getAttribute('title') || '').toLowerCase();
            it.style.display = (!q || txt.includes(q)) ? '' : 'none';
          });
          const mode = sel.value;
          const numOf = (el) => {
            const m = (el.textContent || '').match(/#(\d+)/);
            return m ? parseInt(m[1], 10) : 9999999;
          };
          items.sort((a, b) => {
            if (mode === 'num_asc') return numOf(a) - numOf(b);
            if (mode === 'num_desc') return numOf(b) - numOf(a);
            if (mode === 'name') return (a.textContent || '').localeCompare(b.textContent || '');
            return Number(a.dataset.fcIdx) - Number(b.dataset.fcIdx);
          });
          items.forEach((it) => grid.appendChild(it));
        };
        inp.addEventListener('input', applyFilterSort);
        sel.addEventListener('change', applyFilterSort);
        grid.parentNode.insertBefore(bar, grid);
      });
    }
  }

  // ---- Top Frameless Titlebar + Fcodegram Button ----
  function mountTitlebar() {
    if (document.getElementById('fc-titlebar')) return;
    const bar = document.createElement('div');
    bar.id = 'fc-titlebar';
    bar.innerHTML = `
      <div class="fc-brand">
        <span class="fc-brand-dot"></span>
        <span>Fcodegram</span>
      </div>
      <button id="fc-open-btn" title="Настройки Fcodegram (Ctrl+Shift+F)">⚡ Fcodegram</button>
    `;
    document.body.prepend(bar);
    document.getElementById('fc-open-btn').addEventListener('click', () => openModal('root'));
  }

  // ---- Benzinogram-Style Settings Modal ----
  function swRow(icon, title, sub, key) {
    return `
      <div class="fc-row">
        <div class="fc-row-left">
          <span class="fc-row-ico">${icon}</span>
          <div class="fc-row-text">
            <div class="fc-row-title">${title}</div>
            ${sub ? `<div class="fc-row-sub">${sub}</div>` : ''}
          </div>
        </div>
        <label class="fc-sw">
          <input type="checkbox" data-fc-key="${key}" ${cfg[key] ? 'checked' : ''} />
          <span></span>
        </label>
      </div>
    `;
  }

  function navRow(icon, title, sub, target) {
    return `
      <div class="fc-row clickable" data-fc-nav="${target}">
        <div class="fc-row-left">
          <span class="fc-row-ico">${icon}</span>
          <div class="fc-row-text">
            <div class="fc-row-title">${title}</div>
            ${sub ? `<div class="fc-row-sub">${sub}</div>` : ''}
          </div>
        </div>
        <span class="fc-chev">›</span>
      </div>
    `;
  }

  function renderModal() {
    const modal = document.getElementById('fc-modal');
    if (!modal) return;

    const titles = {
      root: '',
      accounts: 'Accounts',
      messages: 'Messages',
      gifts: 'Gifts',
      appearance: 'Appearance',
      misc: 'Misc',
      settings: 'Settings',
    };

    let bodyHtml = '';
    if (modalView === 'root') {
      bodyHtml = `
        <div class="fc-hero">
          <div class="fc-hero-icon">🛡️</div>
          <div class="fc-hero-name">Fcodegram</div>
          <div class="fc-hero-ver">Desktop 2.0 (macOS Glass)</div>
        </div>
        <div class="fc-sec-lbl">FUNCTIONS</div>
        <div class="fc-card">
          ${navRow('👤', 'Accounts', `Shadow Ban: ${cfg.shadowBanList.length} · Profile Mask`, 'accounts')}
          ${navRow('💬', 'Messages', 'Anti-Delete 🧹 · TTL · Ghost', 'messages')}
          ${navRow('🎁', 'Gifts', 'Поиск/сортировка · Slug Renderer', 'gifts')}
          ${navRow('🖌️', 'Appearance', cfg.themeMode === 'oled' ? 'Benzinogram OLED' : 'Patchgram Purple Glass', 'appearance')}
          ${navRow('🧪', 'Misc', `Удалённых в логе: ${deletedLog.length}`, 'misc')}
          ${navRow('⚙️', 'Settings', 'Сброс и управление', 'settings')}
        </div>
      `;
    } else if (modalView === 'accounts') {
      const chips = (cfg.shadowBanList || []).map((t, i) =>
        `<span class="fc-chip">${t} <button data-fc-rm-sb="${i}">×</button></span>`
      ).join('');
      bodyHtml = `
        <div class="fc-sec-lbl">SHADOW BAN (ЛС / ГРУППЫ / АРХИВ)</div>
        <div class="fc-card">
          ${swRow('👁️‍🗨️', 'Shadow Ban Active', 'Скрывать выбранных отовсюду', 'shadowBanEnabled')}
          <div class="fc-inline-input">
            <input id="fc-sb-input" placeholder="@username, имя или peer ID" />
            <button id="fc-sb-add">Скрыть</button>
          </div>
          ${chips ? `<div class="fc-chip-list">${chips}</div>` : ''}
        </div>
        <div class="fc-sec-lbl">PROFILE MASKING & PRIVACY</div>
        <div class="fc-card">
          ${swRow('🎭', 'Profile Masking', 'Локальная подмена имени контакта', 'profileMaskEnabled')}
          <div class="fc-inline-input">
            <input id="fc-mask-target" value="${cfg.profileMaskTarget || ''}" placeholder="Кого маскировать" />
            <input id="fc-mask-as" value="${cfg.profileMaskAs || ''}" placeholder="Показать как" />
            <button id="fc-mask-save">OK</button>
          </div>
          ${swRow('🌙', 'Always Offline', 'Скрывать онлайн-статус', 'alwaysOffline')}
          ${swRow('🆔', 'Show Profile ID', 'Отображать ID профилей', 'showProfileId')}
        </div>
      `;
    } else if (modalView === 'messages') {
      bodyHtml = `
        <div class="fc-sec-lbl">ANTI-DELETE & TTL</div>
        <div class="fc-card">
          ${swRow('🧹', 'Keep Deleted Messages', 'Сохранять удалённые сообщения в чате', 'keepDeletedMessages')}
          ${swRow('✨', 'Dim + Broom Icon 🧹', 'Затемнять и ставить метлу рядом с датой', 'dimDeletedBroom')}
          ${swRow('⏱️', 'Keep Disappearing (TTL)', 'Сохранять исчезающие сообщения/медиа', 'keepTtlMessages')}
        </div>
        <div class="fc-sec-lbl">PROTECTION</div>
        <div class="fc-card">
          ${swRow('📋', 'Copy Protected Content', 'Снимает запрет копирования в чатах', 'stripNoForwards')}
          ${swRow('👁️', 'Disable Media Spoilers', 'Автоматически раскрывать спойлеры', 'disableSpoilers')}
          ${swRow('⌨️', 'Block Typing Activity', 'Не показывать «печатает...»', 'blockTyping')}
          ${swRow('✓', 'Block Read Receipts', 'Не отмечать прочитанным', 'blockReadReceipts')}
        </div>
      `;
    } else if (modalView === 'gifts') {
      bodyHtml = `
        <div class="fc-sec-lbl">GIFTS TOOLS</div>
        <div class="fc-card">
          ${swRow('🎁', 'Gift Slug Renderer', 't.me/nft/<Slug>-<Num> · gift PlushPepe-1', 'giftSlugRender')}
          ${swRow('🔍', 'Profile Gift Search & Sort', 'Поиск и сортировка подарков в профиле', 'giftSearchSort')}
        </div>
      `;
    } else if (modalView === 'appearance') {
      bodyHtml = `
        <div class="fc-sec-lbl">THEME & MACOS INTERFACE</div>
        <div class="fc-card">
          <div class="fc-row clickable" data-fc-theme="purple">
            <div class="fc-row-left"><span class="fc-row-ico">💜</span><div class="fc-row-text"><div class="fc-row-title">Patchgram / Kurganium Purple Glass</div><div class="fc-row-sub">Плавающий сайдбар + фиолетовый акцент</div></div></div>
            <span>${cfg.themeMode !== 'oled' ? '✓' : ''}</span>
          </div>
          <div class="fc-row clickable" data-fc-theme="oled">
            <div class="fc-row-left"><span class="fc-row-ico">🖤</span><div class="fc-row-text"><div class="fc-row-title">Benzinogram Pure OLED Black</div><div class="fc-row-sub">Чисто-чёрный #000000 + графитовые карточки</div></div></div>
            <span>${cfg.themeMode === 'oled' ? '✓' : ''}</span>
          </div>
          ${swRow('🪟', 'macOS Floating Glass UI', 'Плавающие скруглённые панели + 60fps', 'macosFloatingUi')}
        </div>
        <div class="fc-sec-lbl">CLEANUP</div>
        <div class="fc-card">
          ${swRow('🎂', 'Hide Birthday Banner', 'Убирать плашку дней рождения', 'hideBirthdays')}
          ${swRow('⭕', 'Hide Stories', 'Скрыть панель историй', 'hideStories')}
          ${swRow('📢', 'Disable Telegram Ads', 'Скрывать рекламные посты', 'disableAds')}
        </div>
      `;
    } else if (modalView === 'misc') {
      const items = deletedLog.slice(0, 30).map((d) => `
        <div class="fc-row">
          <div class="fc-row-text">
            <div class="fc-row-title">🧹 ${d.peer} · ${d.ts}</div>
            <div class="fc-row-sub">${d.text}</div>
          </div>
        </div>
      `).join('') || `<div class="fc-row"><div class="fc-row-sub">Пока нет перехваченных удалений</div></div>`;
      bodyHtml = `
        <div class="fc-sec-lbl">SAVED DELETED LOG 🧹</div>
        <div class="fc-card">${items}</div>
      `;
    } else if (modalView === 'settings') {
      bodyHtml = `
        <div class="fc-sec-lbl">RESET</div>
        <div class="fc-card">
          <div class="fc-row clickable" id="fc-reset-btn">
            <div class="fc-row-left"><span class="fc-row-ico">↺</span><div class="fc-row-text"><div class="fc-row-title">Сбросить настройки Fcodegram</div><div class="fc-row-sub">Вернуть все переключатели по умолчанию</div></div></div>
          </div>
        </div>
      `;
    }

    modal.innerHTML = `
      <div class="fc-m-head">
        <button class="fc-m-btn-round" id="fc-back-btn">${modalView === 'root' ? '✕' : '‹'}</button>
        <div class="fc-m-title">${titles[modalView] || ''}</div>
        <div style="width:34px"></div>
      </div>
      <div class="fc-m-body">${bodyHtml}</div>
    `;

    modal.querySelector('#fc-back-btn').onclick = () => {
      if (modalView === 'root') closeModal();
      else { modalView = 'root'; renderModal(); }
    };

    modal.querySelectorAll('[data-fc-nav]').forEach((el) => {
      el.onclick = () => { modalView = el.dataset.fcNav; renderModal(); };
    });

    modal.querySelectorAll('[data-fc-key]').forEach((inp) => {
      inp.onchange = () => { cfg[inp.dataset.fcKey] = inp.checked; saveCfg(); };
    });

    modal.querySelectorAll('[data-fc-theme]').forEach((el) => {
      el.onclick = () => { cfg.themeMode = el.dataset.fcTheme; saveCfg(); renderModal(); };
    });

    const sbAdd = modal.querySelector('#fc-sb-add');
    if (sbAdd) {
      sbAdd.onclick = () => {
        const val = (modal.querySelector('#fc-sb-input')?.value || '').trim();
        if (val && !cfg.shadowBanList.includes(val)) {
          cfg.shadowBanList.push(val);
          saveCfg();
          renderModal();
        }
      };
    }

    modal.querySelectorAll('[data-fc-rm-sb]').forEach((btn) => {
      btn.onclick = () => {
        cfg.shadowBanList.splice(Number(btn.dataset.fcRmSb), 1);
        saveCfg();
        renderModal();
      };
    });

    const maskSave = modal.querySelector('#fc-mask-save');
    if (maskSave) {
      maskSave.onclick = () => {
        cfg.profileMaskTarget = modal.querySelector('#fc-mask-target')?.value?.trim() || '';
        cfg.profileMaskAs = modal.querySelector('#fc-mask-as')?.value?.trim() || '';
        saveCfg();
        renderModal();
      };
    }

    const resetBtn = modal.querySelector('#fc-reset-btn');
    if (resetBtn) {
      resetBtn.onclick = async () => {
        if (bridge) cfg = await bridge.saveConfig({});
        applyBodyClasses();
        runDomSweep();
        modalView = 'root';
        renderModal();
      };
    }
  }

  function ensureModal() {
    if (document.getElementById('fc-modal-backdrop')) return;
    const bd = document.createElement('div');
    bd.id = 'fc-modal-backdrop';
    bd.innerHTML = `<div id="fc-modal"></div>`;
    bd.addEventListener('click', (e) => { if (e.target === bd) closeModal(); });
    document.body.appendChild(bd);
  }

  function openModal(view = 'root') {
    ensureModal();
    modalView = view;
    renderModal();
    document.getElementById('fc-modal-backdrop').classList.add('open');
  }

  function closeModal() {
    document.getElementById('fc-modal-backdrop')?.classList.remove('open');
  }

  // Hotkey Ctrl+Shift+F opens Fcodegram Settings
  window.addEventListener('keydown', (e) => {
    if (e.ctrlKey && e.shiftKey && e.key.toLowerCase() === 'f') {
      e.preventDefault();
      openModal('root');
    } else if (e.key === 'Escape') {
      closeModal();
    }
  });

  async function init() {
    if (bridge) {
      try { cfg = await bridge.getConfig(); } catch (_) {}
      try {
        deletedLog = await bridge.getDeleted();
        deletedLog.forEach((d) => deletedMidSet.add(String(d.mid)));
      } catch (_) {}
    }
    mountTitlebar();
    applyBodyClasses();
    attachBubbleObserver();
    runDomSweep();
    setInterval(runDomSweep, 900);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
