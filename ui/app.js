(function () {
  const el = (id) => document.getElementById(id);
  const root = el('root');

  function render(b) {
    const st = el('status');
    st.textContent = b.open ? 'OPEN' : 'CLOSED';
    st.className = 'bet-status ' + (b.open ? 'open' : 'closed');

    el('pool').textContent = b.total != null ? b.total : 0;

    const list = el('list');
    list.innerHTML = '';
    const racers = b.racers || [];
    const myBets = b.myBets || {};

    racers.forEach((r) => {
      const row = document.createElement('div');
      row.className = 'mod brow'
        + (myBets[r.src] ? ' mine' : '')
        + (r.position === 1 ? ' leader' : '');

      const pos = document.createElement('span');
      pos.className = 'bpos';
      pos.textContent = 'P' + (r.position != null ? r.position : '?');
      row.appendChild(pos);

      if (r.nation) {
        const flag = document.createElement('img');
        flag.className = 'bflag';
        flag.src = 'asset/flags/' + String(r.nation).toLowerCase() + '.webp';
        flag.onerror = () => flag.remove();
        row.appendChild(flag);
      }

      if (r.number != null) {
        const num = document.createElement('span');
        num.className = 'bnum';
        num.textContent = r.number;
        row.appendChild(num);
      }

      const name = document.createElement('span');
      name.className = 'bname';
      name.textContent = r.name || 'Racer';
      row.appendChild(name);

      const odds = document.createElement('span');
      if (r.odds != null) {
        odds.className = 'bodds';
        odds.textContent = 'x' + Number(r.odds).toFixed(2);
      } else {
        odds.className = 'bodds open';
        odds.textContent = 'OPEN';
      }
      row.appendChild(odds);

      list.appendChild(row);
    });
  }

  // Base theme (server.cfg spz_theme_* convars, pushed from spz-core).
  const THEME_VARS = { accent: '--primary', gold: '--gold' };
  const THEME_RGB_VARS = { accent: '--primary-rgb' };
  function hexToRgbTriplet(hex) {
    const m = /^#?([a-f\d]{2})([a-f\d]{2})([a-f\d]{2})$/i.exec(hex || '');
    return m ? `${parseInt(m[1], 16)}, ${parseInt(m[2], 16)}, ${parseInt(m[3], 16)}` : null;
  }
  function applyTheme(theme) {
    if (!theme) return;
    for (const key in THEME_VARS) {
      if (theme[key]) document.documentElement.style.setProperty(THEME_VARS[key], theme[key]);
    }
    for (const key in THEME_RGB_VARS) {
      const rgb = theme[key] && hexToRgbTriplet(theme[key]);
      if (rgb) document.documentElement.style.setProperty(THEME_RGB_VARS[key], rgb);
    }
  }

  window.addEventListener('message', (e) => {
    const m = e.data || {};
    if (m.action === 'board') {
      render(m.board || {});
      root.classList.remove('hidden');
    } else if (m.action === 'hide') {
      root.classList.add('hidden');
    } else if (m.action === 'theme') {
      applyTheme(m.theme);
    }
  });
})();
