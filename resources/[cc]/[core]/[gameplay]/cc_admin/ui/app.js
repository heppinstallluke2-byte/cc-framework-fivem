const resourceName = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'cc_admin';

const overlay = document.getElementById('admin-overlay');
const statusBanner = document.getElementById('status-banner');
const staffBadge = document.getElementById('staff-badge');
const playerCountEl = document.getElementById('player-count');
const playerListEl = document.getElementById('player-list');
const playerSearchEl = document.getElementById('player-search');
const inspectorEl = document.getElementById('player-inspector');
const resourceListEl = document.getElementById('resource-list');
let resourcesCache = [];
let auditCache = [];
let reportsCache = [];
let vehicleCatalog = {};
let vehicleDisplayLimit = 96;
let selectedVehicleModel = '';
let selectedVehicleApproved = false;

let playersCache = [];
let selectedPlayerId = null;

function setStatus(msg, isError = false) {
    statusBanner.textContent = msg || '';
    statusBanner.classList.toggle('error', Boolean(isError));
}

async function postNui(endpoint, payload = {}) {
    try {
        const res = await fetch(`https://${resourceName}/${endpoint}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(payload)
        });
        return await res.json();
    } catch (err) {
        return { ok: false, error: 'NUI bridge error.' };
    }
}

function updateToggleStates(states = {}) {
    ['noclip', 'godmode', 'invisible', 'blips', 'ammo'].forEach((key) => {
        const el = document.getElementById(`state-${key}`);
        if (!el) return;
        const active = Boolean(states[key]);
        el.textContent = active ? 'ON' : 'OFF';
        el.classList.toggle('on', active);
        el.classList.toggle('off', !active);
    });
}

function formatGBP(amount) {
    const num = Number(amount) || 0;
    return `£${num.toLocaleString('en-GB', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
}

function renderPlayerInspector() {
    const target = playersCache.find((p) => Number(p.id) === Number(selectedPlayerId));
    if (!target) {
        inspectorEl.innerHTML = '<div class="empty-inspector">Select an online player from the list to manage their session.</div>';
        return;
    }

    const charLabel = target.characterName ? `Character: ${target.characterName}` : 'No active character loaded';
    inspectorEl.innerHTML = `
        <div class="inspector-head">
            <h3>[${target.id}] ${escapeHtml(target.name)}</h3>
            <p>${escapeHtml(charLabel)} &bull; Group: ${escapeHtml(target.group || 'user')}</p>
            <p>Cash: ${formatGBP(target.cash)} &bull; Bank: ${formatGBP(target.bank)}</p>
        </div>

        <div class="inspector-grid">
            <button class="ghost-btn sm" data-paction="teleport_to">Goto Player</button>
            <button class="ghost-btn sm" data-paction="bring">Bring Player</button>
            <button class="ghost-btn sm" data-paction="heal">Heal Player</button>
            <button class="ghost-btn sm" data-paction="revive">Revive Character</button>
            <button class="ghost-btn sm" data-paction="freeze">Toggle Freeze</button>
            <button class="ghost-btn sm" data-paction="spectate">Spectate / Stop</button>
        </div>

        <div class="inspector-form">
            <div class="inline-fields">
                <select id="money-account">
                    <option value="cash">Cash (£)</option>
                    <option value="bank">Bank (£)</option>
                </select>
                <input id="money-amount" type="number" min="1" max="1000000" placeholder="Amount (£)" />
                <button id="give-money-btn" class="gold-btn">Give</button>
            </div>

            <div class="inline-fields">
                <select id="group-select">
                    <option value="user" ${target.group === 'user' ? 'selected' : ''}>user</option>
                    <option value="moderator" ${target.group === 'moderator' ? 'selected' : ''}>moderator</option>
                    <option value="admin" ${target.group === 'admin' ? 'selected' : ''}>admin</option>
                    <option value="owner" ${target.group === 'owner' ? 'selected' : ''}>owner</option>
                    <option value="superadmin" ${target.group === 'superadmin' ? 'selected' : ''}>superadmin</option>
                </select>
                <button id="set-group-btn" class="ghost-btn sm">Set Group</button>
            </div>

            <div class="inline-fields">
                <input id="kick-reason" type="text" maxlength="120" placeholder="Kick reason..." />
                <button id="kick-player-btn" class="danger-btn">Kick</button>
            </div>
            <div class="inline-fields">
                <input id="moderation-reason" type="text" maxlength="255" placeholder="Warning / ban reason…" />
                <input id="ban-hours" type="number" min="0" max="87600" value="0" title="Hours; zero means permanent" placeholder="Hours (0 = permanent)" />
            </div>
            <div class="inline-fields">
                <button id="warn-player-btn" class="ghost-btn sm">Issue warning</button>
                <button id="ban-player-btn" class="danger-btn">Ban player</button>
            </div>
        </div>
    `;

    inspectorEl.querySelectorAll('[data-paction]').forEach((btn) => {
        btn.addEventListener('click', async () => {
            const action = btn.getAttribute('data-paction');
            const res = await postNui('playerAction', { action, targetId: target.id });
            setStatus(res.message || res.error || 'Action executed.', !res.ok);
        });
    });

    document.getElementById('give-money-btn')?.addEventListener('click', async () => {
        const account = document.getElementById('money-account').value;
        const amount = Number(document.getElementById('money-amount').value);
        if (!amount || amount <= 0) {
            setStatus('Enter a valid GBP amount greater than zero.', true);
            return;
        }
        const res = await postNui('playerAction', {
            action: 'give_money',
            targetId: target.id,
            account,
            amount
        });
        setStatus(res.message || res.error || 'Money updated.', !res.ok);
        if (res.ok) refreshPlayers();
    });

    document.getElementById('set-group-btn')?.addEventListener('click', async () => {
        const group = document.getElementById('group-select').value;
        const res = await postNui('playerAction', {
            action: 'set_group',
            targetId: target.id,
            group
        });
        setStatus(res.message || res.error || 'Group updated.', !res.ok);
        if (res.ok) refreshPlayers();
    });

    document.getElementById('kick-player-btn')?.addEventListener('click', async () => {
        const reason = document.getElementById('kick-reason').value.trim() || 'Removed by Capital Creed staff.';
        const res = await postNui('playerAction', {
            action: 'kick',
            targetId: target.id,
            reason
        });
        setStatus(res.message || res.error || 'Player kicked.', !res.ok);
        if (res.ok) {
            selectedPlayerId = null;
            refreshPlayers();
        }
    });

    document.getElementById('warn-player-btn')?.addEventListener('click', async () => {
        const reason = document.getElementById('moderation-reason').value.trim();
        if (!reason) { setStatus('Enter a warning reason.', true); return; }
        const res = await postNui('playerAction', { action: 'warn', targetId: target.id, reason });
        setStatus(res.message || res.error || 'Warning submitted.', !res.ok);
    });

    document.getElementById('ban-player-btn')?.addEventListener('click', async () => {
        const reason = document.getElementById('moderation-reason').value.trim();
        const durationHours = Number(document.getElementById('ban-hours').value);
        if (!reason) { setStatus('Enter a ban reason.', true); return; }
        if (!window.confirm(`Ban ${target.name}? Enter 0 hours for a permanent ban.`)) return;
        const res = await postNui('playerAction', { action: 'ban', targetId: target.id, reason, durationHours });
        setStatus(res.message || res.error || 'Ban submitted.', !res.ok);
        if (res.ok) { selectedPlayerId = null; refreshPlayers(); }
    });
}

function renderPlayerList() {
    const query = (playerSearchEl.value || '').trim().toLowerCase();
    const filtered = playersCache.filter((p) => {
        if (!query) return true;
        return (
            String(p.id).includes(query) ||
            (p.name || '').toLowerCase().includes(query) ||
            (p.characterName || '').toLowerCase().includes(query)
        );
    });

    playerCountEl.textContent = String(playersCache.length);
    document.getElementById('stat-players').textContent = String(playersCache.length);
    document.getElementById('online-count-label').textContent = `${playersCache.length} online`;
    playerListEl.innerHTML = '';

    if (filtered.length === 0) {
        playerListEl.innerHTML = '<div class="empty-inspector">No matching online players found.</div>';
        return;
    }

    filtered.forEach((p) => {
        const row = document.createElement('button');
        row.className = `player-row ${Number(p.id) === Number(selectedPlayerId) ? 'selected' : ''}`;
        row.innerHTML = `
            <div>
                <strong>[${p.id}] ${escapeHtml(p.name)}</strong>
                <small>${escapeHtml(p.characterName || 'In Character Selector')}</small>
            </div>
            <span class="pill ${p.group && p.group !== 'user' ? 'on' : ''}">${escapeHtml(p.group || 'user')}</span>
        `;
        row.addEventListener('click', () => {
            selectedPlayerId = p.id;
            renderPlayerList();
            renderPlayerInspector();
        });
        playerListEl.appendChild(row);
    });
}

async function refreshPlayers() {
    const res = await postNui('getPlayers');
    if (res && res.ok && Array.isArray(res.players)) {
        playersCache = res.players;
        renderPlayerList();
        renderPlayerInspector();
    }
}

function renderActivity(entries) {
    const markup = entries.length ? entries.slice(0, 12).map((entry) => `
        <div class="activity-row"><time>${escapeHtml(entry.time || '')}</time><div><strong>${escapeHtml(entry.actor || 'Staff')} · ${escapeHtml(entry.action || 'action')}</strong><small>${escapeHtml(entry.details || '')}</small></div></div>
    `).join('') : '<div class="empty-state">No staff actions recorded yet.</div>';
    document.getElementById('activity-list').innerHTML = markup;
    document.getElementById('overview-activity').innerHTML = entries.length ? entries.slice(0, 4).map((entry) => `
        <div class="activity-row"><time>${escapeHtml(entry.time || '')}</time><div><strong>${escapeHtml(entry.actor || 'Staff')} · ${escapeHtml(entry.action || 'action')}</strong><small>${escapeHtml(entry.details || '')}</small></div></div>
    `).join('') : '<div class="empty-state">No staff actions recorded yet.</div>';
    document.getElementById('stat-actions').textContent = String(entries.length);
}

function renderResources() {
    const filter = (document.getElementById('resource-search')?.value || '').trim().toLowerCase();
    const items = resourcesCache.filter((resource) => !filter || resource.name.toLowerCase().includes(filter));
    document.getElementById('resource-total').textContent = `${resourcesCache.length} resources`;
    document.getElementById('stat-resources').textContent = String(resourcesCache.length);
    const started = resourcesCache.filter((resource) => resource.state === 'started').length;
    document.getElementById('stat-resource-state').textContent = `${started} started`;
    if (!items.length) {
        resourceListEl.innerHTML = '<div class="empty-state">No matching resources.</div>';
    } else {
        resourceListEl.innerHTML = items.map((resource) => {
            const safeName = escapeHtml(resource.name);
            const state = escapeHtml(resource.state || 'unknown');
            const disabled = resource.protected ? 'disabled title="Protected core resource"' : '';
            return `<div class="resource-row"><strong class="resource-name">${safeName}${resource.protected ? ' <small>CORE</small>' : ''}</strong><span><i class="state-dot ${state}"></i> ${state}</span><div class="resource-actions"><button data-resource-action="start" data-resource="${safeName}" ${disabled}>Start</button><button data-resource-action="stop" data-resource="${safeName}" ${disabled}>Stop</button><button data-resource-action="restart" data-resource="${safeName}" ${disabled}>Restart</button></div></div>`;
        }).join('');
        resourceListEl.querySelectorAll('[data-resource-action]').forEach((button) => {
            button.addEventListener('click', async () => {
                const response = await postNui('resourceAction', { resource: button.dataset.resource, action: button.dataset.resourceAction });
                setStatus(response.message || response.error || 'Resource action submitted.', !response.ok);
            });
        });
    }
    const preview = resourcesCache.filter((resource) => resource.state !== 'started').slice(0, 6);
    document.getElementById('overview-resources').innerHTML = preview.length
        ? preview.map((resource) => `<div class="resource-chip"><i class="state-dot ${escapeHtml(resource.state || 'unknown')}"></i><span>${escapeHtml(resource.name)}</span></div>`).join('')
        : '<div class="empty-state">All listed resources are started.</div>';
}

function renderReports() {
    const root = document.getElementById('report-list');
    if (!reportsCache.length) {
        root.innerHTML = '<div class="empty-state">There are no open reports.</div>';
        return;
    }
    root.innerHTML = reportsCache.map((report) => `<div class="resource-row report-row"><div><strong>${escapeHtml(report.reporter_name || 'Player')}</strong><small class="report-message">${escapeHtml(report.message || '')}</small><small class="muted">#${Number(report.id)} · ${escapeHtml(report.created_at || '')}</small></div><span class="report-state">${escapeHtml(report.status || 'open')}</span><div class="resource-actions"><button data-report-status="claimed" data-report-id="${Number(report.id)}">Claim</button><button data-report-status="resolved" data-report-id="${Number(report.id)}">Resolve</button></div></div>`).join('');
    root.querySelectorAll('[data-report-status]').forEach((button) => button.addEventListener('click', async () => {
        const result = await postNui('reportAction', { id: Number(button.dataset.reportId), status: button.dataset.reportStatus });
        setStatus(result.message || result.error || 'Report action submitted.', !result.ok);
    }));
}

function renderVehicleCatalog() {
    const root = document.getElementById('vehicle-cards');
    if (!root) return;
    const category = document.getElementById('vehicle-category').value;
    const search = (document.getElementById('vehicle-search').value || '').trim().toLowerCase();
    const group = vehicleCatalog[category];
    const items = Array.isArray(group?.vehicles) ? group.vehicles.filter((vehicle) =>
        !search || `${vehicle.label} ${vehicle.model}`.toLowerCase().includes(search)
    ) : [];
    if (category === 'game' && selectedVehicleModel) {
        const selected = items.find((vehicle) => vehicle.model === selectedVehicleModel);
        if (selected) selectedVehicleApproved = selected.approved === true;
    }
    const approveButton = document.getElementById('approve-vehicle-btn');
    const gameCategory = category === 'game';
    if (approveButton) {
        approveButton.classList.toggle('hidden', !gameCategory);
        approveButton.disabled = !gameCategory || !selectedVehicleModel;
        approveButton.textContent = selectedVehicleApproved ? 'Revoke approval' : 'Approve selected';
    }
    const spawnButton = document.getElementById('spawn-vehicle-btn');
    if (spawnButton) spawnButton.disabled = gameCategory && Boolean(selectedVehicleModel) && !selectedVehicleApproved;
    if (!items.length) {
        root.innerHTML = `<div class="empty-state">${gameCategory ? 'No matching GTA vehicles.' : 'No vehicles in this category.'}</div>`;
        return;
    }
    const visibleItems = items.slice(0, vehicleDisplayLimit);
    root.innerHTML = visibleItems.map((vehicle) => {
        const image = typeof vehicle.image === 'string' && /^vehicles\/(land|air|sea|nhs|police)\.jpg$/.test(vehicle.image)
            ? vehicle.image
            : `vehicles/${['land', 'air', 'sea', 'nhs', 'police'].includes(vehicle.type) ? vehicle.type : (['land', 'air', 'sea', 'nhs', 'police'].includes(category) ? category : 'land')}.jpg`;
        const approved = vehicle.approved === true;
        const approvalBadge = gameCategory ? `<span class="vehicle-approval ${approved ? 'approved' : ''}">${approved ? 'APPROVED' : 'NEEDS APPROVAL'}</span>` : '';
        return `<button class="vehicle-card" type="button" data-vehicle-model="${escapeHtml(vehicle.model)}" data-approved="${approved}"><span class="vehicle-photo-wrap"><img class="vehicle-photo" src="${image}" alt="Real ${escapeHtml(vehicle.type || category)} vehicle reference photo" loading="lazy">${approvalBadge}<span class="vehicle-photo-label">PHOTO REFERENCE</span></span><span class="vehicle-card-copy"><strong>${escapeHtml(vehicle.label)}</strong><small>${escapeHtml(vehicle.model)}</small></span><span class="vehicle-selected-mark">SELECT</span></button>`;
    }).join('');
    root.querySelectorAll('.vehicle-card').forEach((card) => card.addEventListener('click', () => {
        root.querySelectorAll('.vehicle-card').forEach((item) => item.classList.remove('selected'));
        card.classList.add('selected');
        selectedVehicleModel = card.dataset.vehicleModel;
        selectedVehicleApproved = card.dataset.approved === 'true';
        document.getElementById('vehicle-model-input').value = card.dataset.vehicleModel;
        if (approveButton) {
            approveButton.disabled = !gameCategory;
            approveButton.textContent = selectedVehicleApproved ? 'Revoke approval' : 'Approve selected';
        }
        const spawnButton = document.getElementById('spawn-vehicle-btn');
        if (spawnButton) spawnButton.disabled = gameCategory && !selectedVehicleApproved;
    }));
    if (items.length > visibleItems.length) {
        const more = document.createElement('button');
        more.type = 'button';
        more.className = 'vehicle-load-more';
        more.textContent = `Show more (${items.length - visibleItems.length} remaining)`;
        more.addEventListener('click', () => {
            vehicleDisplayLimit += 96;
            renderVehicleCatalog();
        });
        root.appendChild(more);
    }
}

function setActiveTab(tab) {
    const section = document.getElementById(`tab-${tab}`);
    if (!section) return;
    document.querySelectorAll('.panel-section').forEach((node) => node.classList.remove('active'));
    section.classList.add('active');
    document.querySelectorAll('[data-tab]').forEach((node) => node.classList.toggle('active', node.dataset.tab === tab));
    const label = document.querySelector(`.nav-item[data-tab="${tab}"]`);
    document.getElementById('page-title').textContent = label ? label.textContent.trim().replace(/\d+$/, '').trim() : tab;
    if (tab === 'players') refreshPlayers();
    if (tab === 'resources') postNui('getResources');
    if (tab === 'reports') postNui('getReports');
}

function escapeHtml(str) {
    return String(str || '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
}

document.querySelectorAll('[data-tab]').forEach((btn) => {
    btn.addEventListener('click', () => {
        setActiveTab(btn.dataset.tab);
    });
});

document.querySelectorAll('[data-quick]').forEach((button) => button.addEventListener('click', async () => {
    const action = button.dataset.quick;
    if (action === 'heal' || action === 'tpm') {
        const result = await postNui('selfAction', { action });
        setStatus(result.message || result.error || 'Action submitted.', !result.ok);
        return;
    }
    const result = await postNui('toggleSelf', { toggle: action });
    setStatus(result.message || result.error || 'Toggle submitted.', !result.ok);
}));

document.querySelectorAll('[data-toggle]').forEach((btn) => {
    btn.addEventListener('click', async () => {
        const toggle = btn.getAttribute('data-toggle');
        const res = await postNui('toggleSelf', { toggle });
        if (res && res.states) updateToggleStates(res.states);
        setStatus(res.message || res.error || '', !res.ok);
    });
});

document.querySelectorAll('[data-self-action]').forEach((btn) => {
    btn.addEventListener('click', async () => {
        const action = btn.getAttribute('data-self-action');
        const res = await postNui('selfAction', { action });
        if (res.ok && res.coords) {
            try {
                await navigator.clipboard.writeText(res.coords);
                setStatus(`${res.coords} copied to clipboard.`);
            } catch (_) {
                setStatus(res.coords, true);
            }
            return;
        }
        setStatus(res.message || res.error || '', !res.ok);
    });
});

document.getElementById('vehicle-category')?.addEventListener('change', () => {
    vehicleDisplayLimit = 96;
    selectedVehicleModel = '';
    selectedVehicleApproved = false;
    renderVehicleCatalog();
});
document.getElementById('vehicle-search')?.addEventListener('input', () => {
    vehicleDisplayLimit = 96;
    renderVehicleCatalog();
});

document.getElementById('approve-vehicle-btn')?.addEventListener('click', async () => {
    if (!selectedVehicleModel || document.getElementById('vehicle-category').value !== 'game') return;
    const res = await postNui('action', {
        action: 'approve_vehicle',
        model: selectedVehicleModel,
        approved: !selectedVehicleApproved
    });
    setStatus(res.message || res.error || 'Vehicle approval sent for server validation.', !res.ok);
});

document.getElementById('spawn-vehicle-btn')?.addEventListener('click', async () => {
    const model = (document.getElementById('vehicle-model-input').value || '').trim();
    if (!model) {
        setStatus('Enter a vehicle model name first.', true);
        return;
    }
    const res = await postNui('vehicleAction', { action: 'spawn', model });
    setStatus(res.message || res.error || '', !res.ok);
});

document.querySelectorAll('[data-veh-action]').forEach((btn) => {
    btn.addEventListener('click', async () => {
        const action = btn.getAttribute('data-veh-action');
        const res = await postNui('vehicleAction', { action });
        setStatus(res.message || res.error || '', !res.ok);
    });
});

document.getElementById('send-announce-btn')?.addEventListener('click', async () => {
    const message = (document.getElementById('announce-input').value || '').trim();
    if (!message) {
        setStatus('Enter an announcement message first.', true);
        return;
    }
    const res = await postNui('announce', { message });
    setStatus(res.message || res.error || '', !res.ok);
    if (res.ok) document.getElementById('announce-input').value = '';
});

document.getElementById('refresh-players-btn')?.addEventListener('click', refreshPlayers);
playerSearchEl?.addEventListener('input', renderPlayerList);
document.getElementById('resource-search')?.addEventListener('input', renderResources);
document.getElementById('refresh-resources-btn')?.addEventListener('click', () => postNui('getResources'));
document.getElementById('refresh-reports-btn')?.addEventListener('click', () => postNui('getReports'));
document.getElementById('refresh-current')?.addEventListener('click', () => {
    const active = document.querySelector('.panel-section.active')?.id?.replace('tab-', '') || 'overview';
    if (active === 'players') refreshPlayers();
    else if (active === 'resources') postNui('getResources');
    else setStatus('Dashboard is up to date.');
});

document.getElementById('close-btn')?.addEventListener('click', () => {
    postNui('close');
});

window.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !overlay.classList.contains('hidden')) {
        postNui('close');
    }
});

window.addEventListener('message', (event) => {
    const data = event.data || {};
    if (data.action === 'vehicleCatalog' && data.categories && typeof data.categories === 'object') {
        vehicleCatalog = data.categories;
        renderVehicleCatalog();
        setStatus('Vehicle approval list updated.');
    } else if (data.action === 'open') {
        const payload = data.data && typeof data.data === 'object' ? data.data : data;
        overlay.classList.remove('hidden');
        const group = data.group || payload.group || payload.selfGroup || 'STAFF';
        staffBadge.textContent = group.toUpperCase();
        document.getElementById('sidebar-role').textContent = `${group} permissions`;
        document.getElementById('welcome-role').textContent = group;
        document.getElementById('server-name').textContent = payload.serverName || 'Server online';
        updateToggleStates(data.states || payload.states || payload.state || {});
        const players = Array.isArray(data.players) ? data.players : payload.players;
        if (Array.isArray(players)) {
            playersCache = players;
            renderPlayerList();
            renderPlayerInspector();
        }
        resourcesCache = Array.isArray(payload.resources) ? payload.resources : [];
        vehicleCatalog = payload.vehicleCategories && typeof payload.vehicleCategories === 'object' ? payload.vehicleCategories : {};
        auditCache = Array.isArray(payload.audit) ? payload.audit : [];
        renderResources();
        renderVehicleCatalog();
        renderActivity(auditCache);
        setActiveTab('overview');
        setStatus('');
    } else if (data.action === 'close') {
        overlay.classList.add('hidden');
    } else if (data.action === 'players' && Array.isArray(data.players)) {
        playersCache = data.players;
        renderPlayerList();
        renderPlayerInspector();
        setStatus('Player list refreshed.');
    } else if (data.action === 'resources' && Array.isArray(data.resources)) {
        resourcesCache = data.resources;
        renderResources();
    } else if (data.action === 'reports' && Array.isArray(data.reports)) {
        reportsCache = data.reports;
        renderReports();
    } else if (data.action === 'audit' && Array.isArray(data.audit)) {
        auditCache = data.audit;
        renderActivity(auditCache);
    } else if (data.action === 'updateStates') {
        updateToggleStates(data.states || {});
    }
});

document.getElementById('top-close')?.addEventListener('click', () => postNui('close'));
