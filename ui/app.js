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

  window.addEventListener('message', (e) => {
    const m = e.data || {};
    if (m.action === 'board') {
      render(m.board || {});
      root.classList.remove('hidden');
    } else if (m.action === 'hide') {
      root.classList.add('hidden');
    }
  });
})();
