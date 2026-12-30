const state = {
  actor: null,
  role: "owner",
  catalog: null,
  selectedChar: null, // {account_key, char_id}
  inspectorData: null,
};

const NATION_NAME = { drakhar: "Rocket", aethor: "Arbone", uni: "Uni" };
const CLASS_NAME = {
  paladin: "Paladin",
  warrior: "Warrior",
  assassin: "Assassin",
  archer: "Archer",
  white_mage: "White Mage",
  black_mage: "Black Mage",
};

function esc(v) {
  return String(v ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

function fmtTs(ts) {
  if (!ts) return "-";
  const d = new Date(Number(ts) * 1000);
  return d.toISOString().replace("T", " ").slice(0, 19) + "Z";
}

function showToast(msg, isError = false) {
  const el = document.getElementById("toast");
  el.textContent = msg;
  el.style.borderColor = isError ? "var(--red)" : "var(--gold)";
  el.classList.remove("hidden");
  clearTimeout(showToast._t);
  showToast._t = setTimeout(() => el.classList.add("hidden"), 4000);
}

async function api(path, opts = {}) {
  const res = await fetch(path, {
    credentials: "same-origin",
    headers: { "Content-Type": "application/json", ...(opts.headers || {}) },
    ...opts,
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    if (res.status === 401) showLogin();
    throw new Error(data.error || `HTTP ${res.status}`);
  }
  return data;
}

function showLogin() {
  document.getElementById("login-view").classList.remove("hidden");
  document.getElementById("app-view").classList.add("hidden");
}

function showApp(actor) {
  state.actor = actor;
  document.getElementById("actor-badge").textContent = actor;
  document.getElementById("login-view").classList.add("hidden");
  document.getElementById("app-view").classList.remove("hidden");
}

async function boot() {
  const me = await api("/api/auth/me").catch(() => ({ authenticated: false }));
  if (!me.authenticated) {
    showLogin();
    return;
  }
  showApp(me.actor);
  state.role = me.role || "owner";
  state.catalog = await api("/api/catalog");
  await Promise.all([loadOverview(), loadCharacters(), loadAudit(), loadAuctions(), loadBugs(), loadRace()]);
}

document.getElementById("login-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const errEl = document.getElementById("login-error");
  errEl.classList.add("hidden");
  try {
    const res = await api("/api/auth/login", {
      method: "POST",
      body: JSON.stringify({
        actor: document.getElementById("login-actor").value.trim(),
        token: document.getElementById("login-token").value.trim(),
      }),
    });
    document.getElementById("login-token").value = "";
    showApp(res.actor);
    state.role = res.role || "owner";
    state.catalog = await api("/api/catalog");
    await Promise.all([loadOverview(), loadCharacters(), loadAudit(), loadAuctions(), loadBugs(), loadRace()]);
  } catch (err) {
    errEl.textContent = err.message;
    errEl.classList.remove("hidden");
  }
});

document.getElementById("btn-logout").addEventListener("click", async () => {
  await api("/api/auth/logout", { method: "POST" }).catch(() => {});
  showLogin();
});

document.getElementById("btn-scan").addEventListener("click", async () => {
  try {
    const res = await api("/api/scan", { method: "POST", body: "{}" });
    showToast(`Rescanned: ${res.stats.characters} characters, ${res.stats.receipts_synced} GM receipts synced`);
    await Promise.all([loadOverview(), loadCharacters(), loadBugs()]);
    if (state.selectedChar) {
      await loadInspector(state.selectedChar.account_key, state.selectedChar.char_id);
    }
  } catch (err) {
    showToast(err.message, true);
  }
});

document.querySelectorAll(".tab").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".tab").forEach((b) => b.classList.remove("active"));
    document.querySelectorAll(".tab-panel").forEach((p) => p.classList.remove("active"));
    btn.classList.add("active");
    const target = btn.dataset.tab;
    document.getElementById(`tab-${target}`).classList.add("active");
    if (target === "overview") loadOverview();
    if (target === "characters") loadCharacters();
    if (target === "audit") loadAudit();
    if (target === "auctions") loadAuctions();
    if (target === "bugs") loadBugs();
    if (target === "race") loadRace();
  });
});

async function loadRace() {
  const data = await api("/api/gm-race");
  const status = document.getElementById("race-status");
  status.textContent = `Phase: ${data.phase} · day ${data.season_day || 0} · snapshot ${data.snapshot_taken ? "yes" : "no"} · frozen ${data.frozen ? "yes" : "no"}`;
  const tbody = document.querySelector("#race-table tbody");
  tbody.innerHTML = (data.board || [])
    .map((r) => `<tr>
      <td>${esc(r.rank)}</td>
      <td>${esc(r.name)}</td>
      <td>${esc(r.nation)}</td>
      <td>${esc(r.class_name)}</td>
      <td><strong>${esc(r.score)}</strong></td>
      <td>${esc(r.level_delta)}</td>
      <td>${esc(r.quests_delta)}</td>
      <td>${esc(r.gold_delta)}</td>
      <td>${esc(r.floor_delta)}</td>
      <td>${esc(r.bugs)}</td>
    </tr>`)
    .join("") || `<tr><td colspan="10" class="muted">No ranked testers yet.</td></tr>`;
  const lot = data.lottery;
  const lotteryEl = document.getElementById("race-lottery");
  if (lot && lot.winner_name) {
    lotteryEl.textContent = `Finalists: ${(lot.names || []).join(", ")} · seed ${lot.seed} · drawn GM: ${lot.winner_name} · ${lot.confirmed ? "confirmed" : "waiting for owner confirm"}`;
  } else {
    lotteryEl.textContent = "Lottery runs when the 100 days end.";
  }
  const confirmBtn = document.getElementById("btn-race-confirm");
  confirmBtn.disabled = !(data.frozen && lot && lot.winner_name && !lot.confirmed && state.role !== "limited");
}

document.getElementById("btn-race-confirm").addEventListener("click", async () => {
  try {
    const res = await api("/api/gm-race/confirm", { method: "POST", body: "{}" });
    const out = document.getElementById("race-token-out");
    out.textContent = `Winner ${res.winner_name}. Limited GM token (copy once): ${res.limited_token}`;
    out.classList.remove("hidden");
    showToast(`Confirmed GM candidate ${res.winner_name}`);
    await loadRace();
  } catch (err) {
    showToast(err.message, true);
  }
});

async function loadOverview() {
  const data = await api("/api/overview");
  const t = data.totals || {};
  const econ = data.economy || {};
  const pills = document.getElementById("server-pills");
  const ports = [
    [7777, "MMORPG 7777"],
    [7778, "Tower PvE 7778"],
    [7779, "Tower PvP 7779"],
  ];
  pills.innerHTML = ports
    .map(([p, label]) => {
      const info = (data.servers || {})[String(p)];
      const up = info && info.alive;
      const n = up ? info.online_count : 0;
      return `<span class="server-pill ${up ? "up" : "down"}">${esc(label)}: ${up ? `${n} online` : "idle/down"}</span>`;
    })
    .join("");

  const badge = document.getElementById("bugs-badge");
  if (data.open_bugs > 0) {
    badge.textContent = String(data.open_bugs);
    badge.classList.remove("hidden");
  } else {
    badge.classList.add("hidden");
  }

  document.getElementById("kpi-grid").innerHTML = [
    ["Online Players", t.online_count ?? 0],
    ["Accounts", t.accounts ?? 0],
    ["Characters", t.characters ?? 0],
    ["Total Gold", t.total_gold ?? 0],
    ["Castle Box", econ.castle_box ?? 0],
    ["SLETH Staker Pool", econ.sleth_staker_pool ?? 0],
    ["Active Auctions", data.active_auctions ?? 0],
    ["Open Bug Tickets", data.open_bugs ?? 0],
  ]
    .map(([k, v]) => `<div class="kpi"><div class="label">${esc(k)}</div><div class="val">${esc(v)}</div></div>`)
    .join("");

  document.querySelector("#overview-gm-table tbody").innerHTML = (data.recent_gm_actions || [])
    .map(
      (a) => `<tr>
      <td>${esc(fmtTs(a.created_at))}</td>
      <td>${esc(a.char_name || a.char_id)}</td>
      <td><code>${esc(a.type)}</code></td>
      <td>${esc(a.reason)}</td>
      <td><span class="badge ${a.status === "applied" ? "green" : a.status === "failed" ? "red" : "gold"}">${esc(a.status)}</span></td>
    </tr>`
    )
    .join("") || `<tr><td colspan="5" class="muted">No GM actions recorded yet.</td></tr>`;

  document.querySelector("#overview-econ-table tbody").innerHTML = (data.economy_history || [])
    .slice(-15)
    .reverse()
    .map(
      (e) => `<tr>
      <td>${esc(fmtTs(e.ts))}</td>
      <td>${esc(e.online_count)}</td>
      <td>${esc(e.total_gold)}</td>
      <td>${esc(e.castle_box)}</td>
      <td>${esc(e.sleth_staker_pool)}</td>
    </tr>`
    )
    .join("") || `<tr><td colspan="5" class="muted">No snapshots yet.</td></tr>`;
}

async function loadCharacters() {
  const params = new URLSearchParams();
  const q = document.getElementById("char-q").value.trim();
  const faction = document.getElementById("char-faction").value;
  const cls = document.getElementById("char-class").value;
  const item = document.getElementById("char-item").value.trim();
  const online = document.getElementById("char-online").checked;
  if (q) params.set("q", q);
  if (faction) params.set("faction", faction);
  if (cls) params.set("class", cls);
  if (item) params.set("item", item);
  if (online) params.set("online", "1");

  const data = await api(`/api/characters?${params.toString()}`);
  document.getElementById("char-total").textContent = String(data.total || 0);
  const tbody = document.querySelector("#chars-table tbody");
  tbody.innerHTML = (data.items || [])
    .map((c) => {
      const sel =
        state.selectedChar &&
        state.selectedChar.account_key === c.account_key &&
        state.selectedChar.char_id === c.char_id;
      return `<tr class="clickable ${sel ? "selected" : ""}" data-acc="${esc(c.account_key)}" data-cid="${esc(c.char_id)}">
        <td>${c.online_port ? `<span class="badge green">:${c.online_port}</span>` : `<span class="badge muted">offline</span>`}</td>
        <td><strong>${esc(c.name)}</strong><div class="muted" style="font-size:11px">${esc(c.account_key)}</div></td>
        <td>${esc(CLASS_NAME[c.class_code] || c.class_code)}</td>
        <td><span class="badge ${esc(c.faction)}">${esc(NATION_NAME[c.faction] || c.faction)}</span></td>
        <td><strong>Lv ${esc(c.level)}</strong></td>
        <td>${esc(c.gold)}</td>
        <td>${esc(c.eth_shards)} / ${esc(c.safeguards)}</td>
        <td>${esc(c.online_zone || c.zone_id)}</td>
      </tr>`;
    })
    .join("") || `<tr><td colspan="8" class="muted">No characters found.</td></tr>`;

  tbody.querySelectorAll("tr.clickable").forEach((tr) => {
    tr.addEventListener("click", () => {
      loadInspector(tr.dataset.acc, tr.dataset.cid);
    });
  });
}

document.getElementById("btn-char-search").addEventListener("click", loadCharacters);
document.getElementById("char-q").addEventListener("keydown", (e) => {
  if (e.key === "Enter") loadCharacters();
});

async function loadInspector(accountKey, charId) {
  state.selectedChar = { account_key: accountKey, char_id: charId };
  const data = await api(`/api/characters/${encodeURIComponent(accountKey)}/${encodeURIComponent(charId)}`);
  state.inspectorData = data;
  renderInspector(data);
  loadCharacters();
}

function renderInspector(data) {
  const c = data.character;
  const slot = c.slot || {};
  const el = document.getElementById("char-inspector");
  const gearOpts = (state.catalog?.gear || [])
    .map((g) => `<option value="${esc(g.id)}">${esc(g.name)} (T${g.tier} ${esc(g.slot)})</option>`)
    .join("");
  const matOpts = (state.catalog?.materials || [])
    .map((m) => `<option value="${esc(m.id)}">${esc(m.name)}</option>`)
    .join("");
  const potOpts = (state.catalog?.potions || [])
    .map((p) => `<option value="${esc(p.id)}">${esc(p.name)}</option>`)
    .join("");
  const nationOpts = (
    state.catalog?.nations || [
      { code: "drakhar", name: "Rocket" },
      { code: "aethor", name: "Arbone" },
      { code: "uni", name: "Uni" },
    ]
  )
    .map((n) => `<option value="${esc(n.code)}" ${c.faction === n.code ? "selected" : ""}>${esc(n.name)} (${esc(n.code)})</option>`)
    .join("");

  const eqHtml = Object.entries(slot.equipment || {})
    .map(([sl, it]) => `<span class="item-chip"><strong>${esc(sl)}:</strong> ${it && it.item_id ? `${esc(it.item_id)} (${esc(it.rarity)})` : `<span class="muted">empty</span>`}</span>`)
    .join("");
  const bagHtml = (slot.inventory || [])
    .map((it) => `<span class="item-chip">${esc(it.item_id)} (${esc(it.rarity)}) <button class="btn sm danger" data-rm-uid="${esc(it.uid)}">×</button></span>`)
    .join("") || `<span class="muted">Empty bag</span>`;
  const matHtml = Object.entries(slot.materials || {})
    .map(([id, qty]) => `<span class="item-chip">${esc(id)} ×${esc(qty)}</span>`)
    .join("") || `<span class="muted">None</span>`;
  const potHtml = Object.entries(slot.potions || {})
    .map(([id, qty]) => `<span class="item-chip">${esc(id)} ×${esc(qty)}</span>`)
    .join("") || `<span class="muted">None</span>`;
  const eqRelic = slot.eth_equipped && slot.eth_equipped.refine !== undefined
    ? `+${slot.eth_equipped.refine} ${slot.eth_equipped.element || ""} (SLETH ${(slot.eth_equipped.sleth || 0) / 100})`
    : "None";
  const sparesHtml = (slot.eth_spares || [])
    .map((r, i) => `<span class="item-chip">#${i}: +${esc(r.refine)} ${esc(r.element || "")} <button class="btn sm danger" data-rm-relic="${i}">×</button></span>`)
    .join("") || `<span class="muted">None</span>`;

  const snapOpts = (data.snapshots || [])
    .map((s) => `<option value="${s.id}">#${s.id} · ${esc(fmtTs(s.ts))} · Lv${s.level} · ${s.gold}g</option>`)
    .join("");

  el.innerHTML = `
    <div class="bug-head">
      <div>
        <h2 style="margin:0">${esc(c.name)} <span class="badge ${esc(c.faction)}">${esc(NATION_NAME[c.faction] || c.faction)}</span> <span class="badge gold">${esc(CLASS_NAME[c.class_code] || c.class_code)}</span></h2>
        <div class="muted" style="font-size:12px;margin-top:4px">Account: <code>${esc(c.account_key)}</code> · Char ID: <code>${esc(c.char_id)}</code> · ${c.online_port ? `Online on UDP ${c.online_port} (${esc(c.online_zone)})` : "Offline"}</div>
      </div>
      <button id="btn-refresh-insp" class="btn sm">Refresh</button>
    </div>

    <div class="inspector-grid">
      <div class="stat-box"><div class="k">Level / XP</div><div class="v">Lv ${esc(c.level)} (${esc(c.exp)} XP)</div></div>
      <div class="stat-box"><div class="k">Gold</div><div class="v">${esc(c.gold)}</div></div>
      <div class="stat-box"><div class="k">ETH Shards / SLETH</div><div class="v">${esc(c.eth_shards)} / ${esc(c.safeguards)}</div></div>
      <div class="stat-box"><div class="k">Best Tower Floor</div><div class="v">Floor ${esc(c.best_floor)}</div></div>
      <div class="stat-box"><div class="k">Zone / Guild</div><div class="v">${esc(c.zone_id)} ${c.guild_id ? `· ${esc(c.guild_id)}` : ""}</div></div>
      <div class="stat-box"><div class="k">Equipped ETH Relic</div><div class="v" style="font-size:13px">${esc(eqRelic)}</div></div>
    </div>

    <div class="gm-box">
      <h3 style="margin-top:0">Live GM Action Console (Safe Online + Offline Queue)</h3>
      <input id="gm-reason" type="text" placeholder="Mandatory audit reason (e.g. Restore Lv 5 lost to persistence bug)" style="width:100%" />

      <div class="form-row">
        <input id="gm-lvl" type="number" min="1" max="99" value="${esc(c.level)}" placeholder="Level" />
        <input id="gm-exp" type="number" min="0" value="${esc(c.exp)}" placeholder="XP" />
        <button id="btn-gm-level" class="btn primary sm">Set Level &amp; XP</button>
      </div>

      <div class="form-row">
        <select id="gm-gold-mode"><option value="delta">Add/Sub Gold (+/-)</option><option value="set">Set Exact Gold</option></select>
        <input id="gm-gold-amt" type="number" value="0" placeholder="Gold amount" />
        <button id="btn-gm-gold" class="btn sm">Apply Gold</button>
      </div>

      <div class="form-row">
        <input id="gm-shards" type="number" value="${esc(c.eth_shards)}" placeholder="ETH Shards (set)" />
        <input id="gm-sleth" type="number" value="${esc(c.safeguards)}" placeholder="SLETH Safeguards (set)" />
        <button id="btn-gm-curr" class="btn sm">Set Shards &amp; SLETH</button>
      </div>

      <div class="form-row">
        <select id="gm-item-kind">
          <option value="gear">Gear</option>
          <option value="material">Material</option>
          <option value="potion">Potion</option>
        </select>
        <select id="gm-item-id">${gearOpts}</select>
        <select id="gm-item-rarity">
          <option value="common">common</option>
          <option value="uncommon">uncommon</option>
          <option value="rare">rare</option>
          <option value="epic">epic</option>
        </select>
        <input id="gm-item-qty" type="number" min="1" max="999" value="1" style="max-width:80px" />
        <button id="btn-gm-grant-item" class="btn sm">Grant Item</button>
      </div>

      <div class="form-row">
        <input id="gm-relic-ref" type="number" min="0" max="20" value="5" placeholder="Refine +0..20" style="max-width:110px" />
        <select id="gm-relic-el">
          <option value="">No Element</option>
          <option value="fire">fire</option>
          <option value="ice">ice</option>
          <option value="lightning">lightning</option>
          <option value="ether">ether</option>
        </select>
        <select id="gm-relic-target"><option value="spare">To Spares</option><option value="equipped">Equip</option></select>
        <button id="btn-gm-grant-relic" class="btn sm">Grant ETH Relic</button>
      </div>

      <div class="form-row">
        <input id="gm-rename-name" type="text" maxlength="16" value="${esc(c.name)}" placeholder="New character name..." />
        <button id="btn-gm-rename" class="btn sm">Rename Character</button>
      </div>

      <div class="form-row">
        <select id="gm-nation-select">${nationOpts}</select>
        <button id="btn-gm-nation" class="btn sm">Change Nation</button>
      </div>

      <div class="form-row">
        <input id="gm-notice-msg" type="text" placeholder="Send GM notification toast to player..." />
        <button id="btn-gm-notice" class="btn sm">Send Notice</button>
      </div>
    </div>

    <h3>Equipment &amp; Inventory</h3>
    <div>${eqHtml}</div>
    <div style="margin-top:6px"><strong>Bag (${(slot.inventory || []).length}/36):</strong> ${bagHtml}</div>
    <div style="margin-top:6px"><strong>Materials:</strong> ${matHtml}</div>
    <div style="margin-top:6px"><strong>Potions:</strong> ${potHtml}</div>
    <div style="margin-top:6px"><strong>Spare ETH Relics:</strong> ${sparesHtml}</div>

    <h3>Snapshot History &amp; 1-Click Rollback (${(data.snapshots || []).length})</h3>
    <div class="form-row">
      <select id="snap-a">${snapOpts}</select>
      <select id="snap-b">${snapOpts}</select>
      <button id="btn-snap-diff" class="btn sm">Diff A → B</button>
      <button id="btn-snap-rollback" class="btn danger sm">Rollback to Snapshot A</button>
    </div>
    <pre id="snap-diff-out" class="snap-pre hidden"></pre>

    <h3>Recent GM Actions for ${esc(c.name)}</h3>
    <div class="table-wrap">
      <table>
        <thead><tr><th>Time</th><th>Type</th><th>Reason</th><th>Status</th><th>Result</th></tr></thead>
        <tbody>
          ${(data.gm_actions || []).map((a) => `<tr>
            <td>${esc(fmtTs(a.created_at))}</td>
            <td><code>${esc(a.type)}</code></td>
            <td>${esc(a.reason)}</td>
            <td><span class="badge ${a.status === "applied" ? "green" : a.status === "failed" ? "red" : "gold"}">${esc(a.status)}</span></td>
            <td>${esc(a.result_summary || a.result_error || "-")}</td>
          </tr>`).join("") || `<tr><td colspan="5" class="muted">No GM actions for this character.</td></tr>`}
        </tbody>
      </table>
    </div>

    <h3>Character Audit Timeline</h3>
    <div class="table-wrap">
      <table>
        <thead><tr><th>Time</th><th>Port</th><th>Kind</th><th>Reason</th><th>Delta</th></tr></thead>
        <tbody>
          ${(data.audit || []).map((ev) => `<tr>
            <td>${esc(fmtTs(ev.ts))}</td>
            <td>${esc(ev.port)}</td>
            <td><code>${esc(ev.kind)}</code></td>
            <td>${esc(ev.reason)}</td>
            <td><code>${esc(JSON.stringify(ev.delta || {}))}</code></td>
          </tr>`).join("") || `<tr><td colspan="5" class="muted">No audit events yet.</td></tr>`}
        </tbody>
      </table>
    </div>
  `;

  document.getElementById("btn-refresh-insp").addEventListener("click", () => loadInspector(c.account_key, c.char_id));

  const itemKindSel = document.getElementById("gm-item-kind");
  const itemIdSel = document.getElementById("gm-item-id");
  itemKindSel.addEventListener("change", () => {
    const k = itemKindSel.value;
    itemIdSel.innerHTML = k === "gear" ? gearOpts : k === "material" ? matOpts : potOpts;
  });

  async function runGm(type, params) {
    const reason = document.getElementById("gm-reason").value.trim();
    if (reason.length < 3) {
      showToast("Please enter a GM audit reason (at least 3 chars).", true);
      return;
    }
    try {
      const res = await api("/api/gm/actions", {
        method: "POST",
        body: JSON.stringify({ account_key: c.account_key, char_id: c.char_id, type, reason, params }),
      });
      showToast(`Queued ${type} (${res.action.action_id}). Server applies within ~2s.`);
      setTimeout(async () => {
        await api("/api/scan", { method: "POST", body: "{}" }).catch(() => {});
        await loadInspector(c.account_key, c.char_id);
        await loadOverview();
      }, 2600);
    } catch (err) {
      showToast(err.message, true);
    }
  }

  document.getElementById("btn-gm-level").addEventListener("click", () =>
    runGm("set_level_exp", {
      level: Number(document.getElementById("gm-lvl").value),
      exp: Number(document.getElementById("gm-exp").value),
    })
  );
  document.getElementById("btn-gm-gold").addEventListener("click", () =>
    runGm("adjust_gold", {
      mode: document.getElementById("gm-gold-mode").value,
      amount: Number(document.getElementById("gm-gold-amt").value),
    })
  );
  document.getElementById("btn-gm-curr").addEventListener("click", () =>
    runGm("adjust_shards_safeguards", {
      mode: "set",
      eth_shards: Number(document.getElementById("gm-shards").value),
      safeguards: Number(document.getElementById("gm-sleth").value),
    })
  );
  document.getElementById("btn-gm-grant-item").addEventListener("click", () =>
    runGm("grant_item", {
      kind: itemKindSel.value,
      item_id: itemIdSel.value,
      rarity: document.getElementById("gm-item-rarity").value,
      qty: Number(document.getElementById("gm-item-qty").value || 1),
    })
  );
  document.getElementById("btn-gm-grant-relic").addEventListener("click", () =>
    runGm("grant_relic", {
      refine: Number(document.getElementById("gm-relic-ref").value || 0),
      element: document.getElementById("gm-relic-el").value,
      target: document.getElementById("gm-relic-target").value,
    })
  );
  document.getElementById("btn-gm-rename").addEventListener("click", () =>
    runGm("rename_character", { name: document.getElementById("gm-rename-name").value.trim() })
  );
  document.getElementById("btn-gm-nation").addEventListener("click", () =>
    runGm("change_nation", { faction: document.getElementById("gm-nation-select").value })
  );
  document.getElementById("btn-gm-notice").addEventListener("click", () =>
    runGm("send_notice", { message: document.getElementById("gm-notice-msg").value.trim() })
  );

  el.querySelectorAll("[data-rm-uid]").forEach((btn) => {
    btn.addEventListener("click", () => runGm("remove_item", { kind: "gear", uid: btn.dataset.rmUid }));
  });
  el.querySelectorAll("[data-rm-relic]").forEach((btn) => {
    btn.addEventListener("click", () => runGm("remove_relic", { target: "spare", index: Number(btn.dataset.rmRelic) }));
  });

  document.getElementById("btn-snap-diff").addEventListener("click", async () => {
    const a = document.getElementById("snap-a").value;
    const b = document.getElementById("snap-b").value;
    if (!a || !b) return;
    const res = await api(`/api/characters/${encodeURIComponent(c.account_key)}/${encodeURIComponent(c.char_id)}/snapshots?diff_a=${a}&diff_b=${b}`);
    const out = document.getElementById("snap-diff-out");
    out.textContent = JSON.stringify(res.diffs, null, 2);
    out.classList.remove("hidden");
  });

  document.getElementById("btn-snap-rollback").addEventListener("click", () => {
    const snapId = Number(document.getElementById("snap-a").value);
    if (!snapId) return;
    if (!confirm(`Roll back ${c.name} to snapshot #${snapId}?`)) return;
    runGm("rollback_snapshot", { snapshot_id: snapId });
  });
}

async function loadAudit() {
  const params = new URLSearchParams();
  const q = document.getElementById("audit-q").value.trim();
  const kind = document.getElementById("audit-kind").value;
  if (q) params.set("q", q);
  if (kind) params.set("kind", kind);
  const data = await api(`/api/audit?${params.toString()}`);
  document.querySelector("#audit-table tbody").innerHTML = (data.items || [])
    .map(
      (ev) => `<tr>
      <td>${esc(fmtTs(ev.ts))}</td>
      <td>${esc(ev.port)}</td>
      <td><strong>${esc(ev.char_name || ev.char_id)}</strong> <span class="muted">${esc(ev.account_key)}</span></td>
      <td><code>${esc(ev.kind)}</code></td>
      <td>${esc(ev.reason)}</td>
      <td><code>${esc(JSON.stringify(ev.delta || {}))}</code></td>
    </tr>`
    )
    .join("") || `<tr><td colspan="6" class="muted">No audit events recorded yet.</td></tr>`;
}

document.getElementById("btn-audit-search").addEventListener("click", loadAudit);

async function loadAuctions() {
  const data = await api("/api/auctions");
  document.querySelector("#auction-listings-table tbody").innerHTML = (data.listings || [])
    .map(
      (l) => `<tr>
      <td>${esc(l.listing_id)}</td>
      <td>${esc(l.seller_name || l.seller_key)}</td>
      <td>${esc(l.item_name || l.item_kind)}</td>
      <td>${esc(l.price_gold)}</td>
      <td>${esc(fmtTs(l.expires_at))}</td>
    </tr>`
    )
    .join("") || `<tr><td colspan="5" class="muted">No active auction listings.</td></tr>`;

  document.querySelector("#auction-mailboxes-table tbody").innerHTML = (data.mailboxes || [])
    .map(
      (m) => `<tr>
      <td><code>${esc(m.account_key)}</code></td>
      <td>${esc(m.entry_count)}</td>
      <td><code>${esc(JSON.stringify(m.entries || []))}</code></td>
    </tr>`
    )
    .join("") || `<tr><td colspan="3" class="muted">No unclaimed mailboxes.</td></tr>`;
}

function fmtBugDiagBadges(snap) {
  if (!snap || typeof snap !== "object") return "";
  const pills = [];
  if (snap.zone_id) {
    let z = `Zone: ${snap.zone_id}`;
    if (snap.dungeon_floor && Number(snap.dungeon_floor) > 0) {
      z += ` · F${snap.dungeon_floor} (${snap.dungeon_pvp ? "PvP" : "PvE"})`;
    }
    pills.push(z);
  }
  const pos = snap.player_pos;
  if (pos && typeof pos === "object" && (pos.x || pos.y || pos.z)) {
    pills.push(`Pos: ${Number(pos.x || 0).toFixed(1)}, ${Number(pos.y || 0).toFixed(1)}, ${Number(pos.z || 0).toFixed(1)}`);
  }
  const nq = snap.npc_quests;
  if (nq && typeof nq === "object") {
    const activeIds = nq.active && typeof nq.active === "object"
      ? Object.keys(nq.active)
      : Object.entries(nq)
          .filter(([, v]) => v && typeof v === "object" && (v.status === "active" || v.status === "ready_to_turn_in"))
          .map(([k]) => k);
    if (activeIds.length) {
      pills.push(`Quests (${activeIds.length}): ${activeIds.slice(0, 3).join(", ")}${activeIds.length > 3 ? "…" : ""}`);
    }
  }
  if (Array.isArray(snap.recent_feedback) && snap.recent_feedback.length) {
    pills.push(`Last toast: ${String(snap.recent_feedback[snap.recent_feedback.length - 1]).slice(0, 48)}`);
  }
  if (!pills.length) return "";
  return `<div class="bug-diag-row">${pills.map((p) => `<span class="badge muted">${esc(p)}</span>`).join("")}</div>`;
}

const activeBugPlayers = new Map();

function stopAllBugPlayers() {
  activeBugPlayers.forEach((p) => p.destroy());
  activeBugPlayers.clear();
}

function mountBugClipPlayer(container, ticketId, ffmpegAvailable) {
  const img = container.querySelector(".clip-frame");
  const btnPlay = container.querySelector(".clip-play");
  const btnLoop = container.querySelector(".clip-loop");
  const btnSpeed = container.querySelector(".clip-speed");
  const btnPrev = container.querySelector(".clip-prev");
  const btnNext = container.querySelector(".clip-next");
  const btnExpand = container.querySelector(".clip-expand");
  const slider = container.querySelector(".clip-scrub");
  const meta = container.querySelector(".clip-meta");
  const dlLink = container.querySelector(".clip-dl");

  const speeds = [0.5, 1, 2];
  let speedIdx = 1;
  let loop = true;
  let playing = false;
  let loaded = false;
  let loading = false;
  let clip = null;
  let idx = 0;
  let timer = null;

  function renderFrame() {
    if (!clip || !clip.frames.length) return;
    idx = Math.max(0, Math.min(clip.frames.length - 1, idx));
    img.src = `data:image/jpeg;base64,${clip.frames[idx]}`;
    slider.value = String(idx);
    const curSec = (idx / clip.fps).toFixed(1);
    const totSec = (clip.frames.length / clip.fps).toFixed(1);
    meta.textContent = `${idx + 1}/${clip.frames.length} · ${curSec}s / ${totSec}s · ${clip.fps}fps`;
  }

  function stopTimer() {
    if (timer) {
      clearInterval(timer);
      timer = null;
    }
  }

  function startTimer() {
    stopTimer();
    if (!clip || !clip.frames.length) return;
    const ms = Math.max(60, Math.round(1000 / (clip.fps * speeds[speedIdx])));
    timer = setInterval(() => {
      if (idx + 1 >= clip.frames.length) {
        if (loop) {
          idx = 0;
        } else {
          playing = false;
          btnPlay.textContent = "Play";
          stopTimer();
          return;
        }
      } else {
        idx += 1;
      }
      renderFrame();
    }, ms);
  }

  async function ensureLoaded() {
    if (loaded) return true;
    if (loading) return false;
    loading = true;
    meta.textContent = "Loading clip…";
    try {
      clip = await api(`/api/bugs/${encodeURIComponent(ticketId)}/video`);
      loaded = true;
      slider.max = String(Math.max(0, clip.frames.length - 1));
      slider.disabled = false;
      idx = 0;
      renderFrame();
      return true;
    } catch (err) {
      meta.textContent = `Clip load error: ${err.message}`;
      return false;
    } finally {
      loading = false;
    }
  }

  btnPlay.addEventListener("click", async () => {
    if (!(await ensureLoaded())) return;
    playing = !playing;
    btnPlay.textContent = playing ? "Pause" : "Play";
    if (playing) {
      if (idx + 1 >= clip.frames.length) idx = 0;
      startTimer();
    } else {
      stopTimer();
    }
  });

  btnLoop.addEventListener("click", () => {
    loop = !loop;
    btnLoop.classList.toggle("primary", loop);
    btnLoop.textContent = loop ? "Loop: On" : "Loop: Off";
  });

  btnSpeed.addEventListener("click", () => {
    speedIdx = (speedIdx + 1) % speeds.length;
    btnSpeed.textContent = `${speeds[speedIdx]}x`;
    if (playing) startTimer();
  });

  btnPrev.addEventListener("click", async () => {
    if (!(await ensureLoaded())) return;
    playing = false;
    btnPlay.textContent = "Play";
    stopTimer();
    idx = (idx - 1 + clip.frames.length) % clip.frames.length;
    renderFrame();
  });

  btnNext.addEventListener("click", async () => {
    if (!(await ensureLoaded())) return;
    playing = false;
    btnPlay.textContent = "Play";
    stopTimer();
    idx = (idx + 1) % clip.frames.length;
    renderFrame();
  });

  slider.addEventListener("input", () => {
    if (!loaded) return;
    idx = Number(slider.value) || 0;
    renderFrame();
  });

  btnExpand.addEventListener("click", async () => {
    if (!(await ensureLoaded())) return;
    openVideoLightbox(ticketId, clip);
  });

  if (dlLink && ffmpegAvailable) {
    dlLink.classList.remove("hidden");
  }

  // Eagerly fetch first frame so the clip preview card isn't blank.
  ensureLoaded();

  activeBugPlayers.set(ticketId, {
    destroy: () => {
      stopTimer();
    },
  });
}

function openVideoLightbox(ticketId, clip) {
  let lb = document.getElementById("video-lightbox");
  if (!lb) {
    lb = document.createElement("div");
    lb.id = "video-lightbox";
    lb.className = "lightbox";
    lb.innerHTML = `<div class="video-lightbox-box">
      <div class="video-lightbox-head">
        <strong class="vlb-title"></strong>
        <button class="btn sm vlb-close">Close</button>
      </div>
      <img class="vlb-img" alt="Bug clip full view" />
      <div class="clip-controls">
        <button class="btn sm primary vlb-play">Pause</button>
        <input class="clip-scrub vlb-scrub" type="range" min="0" max="0" value="0" />
        <span class="muted vlb-meta"></span>
      </div>
    </div>`;
    document.body.appendChild(lb);
  }
  const box = lb.querySelector(".video-lightbox-box");
  const titleEl = lb.querySelector(".vlb-title");
  const imgEl = lb.querySelector(".vlb-img");
  const playBtn = lb.querySelector(".vlb-play");
  const closeBtn = lb.querySelector(".vlb-close");
  const scrub = lb.querySelector(".vlb-scrub");
  const metaEl = lb.querySelector(".vlb-meta");

  let vIdx = 0;
  let vPlaying = true;
  if (lb._timer) clearInterval(lb._timer);

  titleEl.textContent = `Bug Clip · ${ticketId}`;
  scrub.max = String(Math.max(0, clip.frames.length - 1));

  function draw() {
    imgEl.src = `data:image/jpeg;base64,${clip.frames[vIdx]}`;
    scrub.value = String(vIdx);
    metaEl.textContent = `${vIdx + 1}/${clip.frames.length} · ${(vIdx / clip.fps).toFixed(1)}s / ${(clip.frames.length / clip.fps).toFixed(1)}s`;
  }

  function closeLb() {
    if (lb._timer) {
      clearInterval(lb._timer);
      lb._timer = null;
    }
    lb.classList.add("hidden");
  }

  lb.onclick = (e) => {
    if (e.target === lb) closeLb();
  };
  box.onclick = (e) => e.stopPropagation();
  closeBtn.onclick = closeLb;
  playBtn.onclick = () => {
    vPlaying = !vPlaying;
    playBtn.textContent = vPlaying ? "Pause" : "Play";
  };
  scrub.oninput = () => {
    vIdx = Number(scrub.value) || 0;
    draw();
  };

  draw();
  lb._timer = setInterval(() => {
    if (!vPlaying) return;
    vIdx = (vIdx + 1) % clip.frames.length;
    draw();
  }, Math.max(80, Math.round(1000 / clip.fps)));
  lb.classList.remove("hidden");
}

async function loadBugs() {
  stopAllBugPlayers();
  const params = new URLSearchParams();
  const q = document.getElementById("bugs-q").value.trim();
  const status = document.getElementById("bugs-status").value;
  const cat = document.getElementById("bugs-cat").value;
  if (q) params.set("q", q);
  if (status) params.set("status", status);
  if (cat) params.set("category", cat);
  const data = await api(`/api/bugs?${params.toString()}`);
  const ffmpegAvail = Boolean(data.ffmpeg_available);
  const root = document.getElementById("bugs-list");
  root.innerHTML = (data.items || [])
    .map(
      (t) => `<div class="bug-card" data-ticket="${esc(t.ticket_id)}">
      <div class="bug-head">
        <div>
          <strong>${esc(t.title)}</strong>
          <span class="badge ${t.status === "resolved" ? "green" : t.status === "open" ? "red" : "gold"}">${esc(t.status)}</span>
          <span class="badge muted">${esc(t.category)}</span>
          ${t.has_video ? `<span class="badge gold">VIDEO ${t.video_frames || ""}f</span>` : ""}
          <div class="muted" style="font-size:12px;margin-top:3px">
            <code>${esc(t.ticket_id)}</code> · ${esc(fmtTs(t.created_at))} · Character: <strong>${esc(t.char_name || t.char_id)}</strong> (<code>${esc(t.account_key)}</code>)
          </div>
        </div>
        <button class="btn sm" data-jump-acc="${esc(t.account_key)}" data-jump-cid="${esc(t.char_id)}">Inspect Character</button>
      </div>
      <div class="bug-body">${esc(t.body)}</div>
      ${t.has_screenshot || t.has_video ? `<div class="bug-media-row">
        ${t.has_screenshot ? `<div class="bug-shot-wrap">
          <div class="muted" style="font-size:12px;margin-bottom:4px">Attached Screenshot (click to enlarge)</div>
          <img class="bug-shot" src="/api/bugs/${encodeURIComponent(t.ticket_id)}/screenshot" loading="lazy" alt="Bug report screenshot" />
        </div>` : ""}
        ${t.has_video ? `<div class="bug-video-wrap" data-clip-ticket="${esc(t.ticket_id)}">
          <div class="muted" style="font-size:12px;margin-bottom:4px">Short Gameplay Clip (${t.video_frames || 0} frames @ ${t.video_fps || 4} FPS)</div>
          <img class="clip-frame" alt="Bug clip preview" />
          <div class="clip-controls">
            <button type="button" class="btn sm primary clip-play">Play</button>
            <button type="button" class="btn sm clip-prev" title="Previous frame">&lt;</button>
            <button type="button" class="btn sm clip-next" title="Next frame">&gt;</button>
            <button type="button" class="btn sm primary clip-loop">Loop: On</button>
            <button type="button" class="btn sm clip-speed">1x</button>
            <button type="button" class="btn sm clip-expand">Expand</button>
            <a class="btn sm clip-dl hidden" href="/api/bugs/${encodeURIComponent(t.ticket_id)}/video.mp4" download>MP4</a>
          </div>
          <div class="clip-scrub-row">
            <input class="clip-scrub" type="range" min="0" max="0" value="0" disabled />
            <span class="muted clip-meta">Loading…</span>
          </div>
        </div>` : ""}
      </div>` : ""}
      ${fmtBugDiagBadges(t.snapshot)}
      <details>
        <summary class="muted" style="cursor:pointer">Auto-attached Character Snapshot</summary>
        <pre class="snap-pre">${esc(JSON.stringify(t.snapshot || {}, null, 2))}</pre>
      </details>
      <div class="form-row">
        <select class="bug-status-sel">
          <option value="open" ${t.status === "open" ? "selected" : ""}>open</option>
          <option value="investigating" ${t.status === "investigating" ? "selected" : ""}>investigating</option>
          <option value="resolved" ${t.status === "resolved" ? "selected" : ""}>resolved</option>
          <option value="wontfix" ${t.status === "wontfix" ? "selected" : ""}>wontfix</option>
        </select>
        <input class="bug-note-inp" type="text" value="${esc(t.resolution_note || "")}" placeholder="Resolution note / player message..." />
        <label class="checkbox-inline"><input class="bug-notify-chk" type="checkbox" checked /> Notify player</label>
        <button class="btn primary sm btn-bug-save">Update Ticket</button>
      </div>
    </div>`
    )
    .join("") || `<div class="card muted">No bug tickets matching this filter.</div>`;

  root.querySelectorAll(".bug-shot").forEach((img) => {
    img.addEventListener("click", () => openLightbox(img.src));
  });

  root.querySelectorAll(".bug-video-wrap").forEach((wrap) => {
    mountBugClipPlayer(wrap, wrap.dataset.clipTicket, ffmpegAvail);
  });

  root.querySelectorAll("[data-jump-acc]").forEach((btn) => {
    btn.addEventListener("click", async () => {
      document.querySelector('.tab[data-tab="characters"]').click();
      await loadInspector(btn.dataset.jumpAcc, btn.dataset.jumpCid);
    });
  });

  root.querySelectorAll(".bug-card").forEach((card) => {
    const tid = card.dataset.ticket;
    card.querySelector(".btn-bug-save").addEventListener("click", async () => {
      try {
        await api(`/api/bugs/${encodeURIComponent(tid)}/resolve`, {
          method: "POST",
          body: JSON.stringify({
            status: card.querySelector(".bug-status-sel").value,
            resolution_note: card.querySelector(".bug-note-inp").value.trim(),
            notify_player: card.querySelector(".bug-notify-chk").checked,
          }),
        });
        showToast(`Ticket ${tid} updated.`);
        await Promise.all([loadBugs(), loadOverview()]);
      } catch (err) {
        showToast(err.message, true);
      }
    });
  });
}

document.getElementById("btn-bugs-search").addEventListener("click", loadBugs);

function openLightbox(src) {
  let lb = document.getElementById("shot-lightbox");
  if (!lb) {
    lb = document.createElement("div");
    lb.id = "shot-lightbox";
    lb.className = "lightbox";
    lb.innerHTML = `<img alt="Bug screenshot full view" />`;
    lb.addEventListener("click", () => lb.classList.add("hidden"));
    document.body.appendChild(lb);
  }
  lb.querySelector("img").src = src;
  lb.classList.remove("hidden");
}

boot();
