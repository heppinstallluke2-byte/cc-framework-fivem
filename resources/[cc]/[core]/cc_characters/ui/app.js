(() => {
    'use strict';
    const app = document.getElementById('app');
    const list = document.getElementById('character-list');
    const status = document.getElementById('status');
    const slotCount = document.getElementById('slot-count');
    const slotSelect = document.getElementById('slot-select');
    const form = document.getElementById('create-form');
    const createButton = document.getElementById('create-button');
    let characters = [];
    let maxSlots = 3;
    let currencySymbol = '£';

    function post(name, data = {}) {
        return fetch(`https://${GetParentResourceName()}/${name}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data)
        }).then(response => response.json());
    }

    function showStatus(message, error = false) {
        status.textContent = message || '';
        status.classList.toggle('error', error);
    }

    function makeButton(label, className, action) {
        const button = document.createElement('button');
        button.type = 'button';
        button.className = className;
        button.textContent = label;
        button.addEventListener('click', action);
        return button;
    }

    function renderCharacters(items, slots) {
        characters = Array.isArray(items) ? items : [];
        maxSlots = Number.isInteger(Number(slots)) ? Number(slots) : 3;
        list.replaceChildren();
        const occupied = new Set();
        for (const character of characters) {
            const slot = Number(character.slot);
            occupied.add(slot);
            const card = document.createElement('article');
            card.className = 'character-card';
            const badge = document.createElement('div');
            badge.className = 'slot-badge';
            badge.textContent = String(slot);
            const identity = document.createElement('div');
            const name = document.createElement('p');
            name.className = 'character-name';
            name.textContent = `${character.first_name || ''} ${character.last_name || ''}`.trim();
            const meta = document.createElement('p');
            meta.className = 'character-meta';
            meta.textContent = `${character.date_of_birth || 'DOB not set'} · ${(character.sex || 'male').toUpperCase()} · ${(character.nationality || 'British').toUpperCase()}`;
            identity.append(name, meta);
            const balance = document.createElement('span');
            balance.className = 'balance';
            balance.textContent = `${currencySymbol}${Number(character.cash || 0).toFixed(2)} cash`;
            const actions = document.createElement('div');
            actions.append(makeButton('Enter', 'action-button', async () => {
                showStatus('Authorising your character…');
                try {
                    const result = await post('select', { id: character.id });
                    if (!result.ok) showStatus(result.error || 'Could not select this character.', true);
                } catch (_) { showStatus('The character service did not respond.', true); }
            }));
            actions.append(makeButton('Delete', 'action-button delete', async () => {
                if (!window.confirm(`Delete ${name.textContent} from this slot? This cannot be undone.`)) return;
                showStatus('Deleting character…');
                try {
                    const result = await post('delete', { id: character.id });
                    if (!result.ok) showStatus(result.error || 'Could not delete this character.', true);
                    else showStatus('Character deleted.');
                } catch (_) { showStatus('The character service did not respond.', true); }
            }));
            card.append(badge, identity, balance, actions);
            list.append(card);
        }
        for (let slot = 1; slot <= maxSlots; slot += 1) {
            if (occupied.has(slot)) continue;
            const empty = document.createElement('div');
            empty.className = 'empty-slot';
            empty.textContent = `Slot ${slot} · Available for a new identity`;
            list.append(empty);
        }
        slotSelect.replaceChildren();
        for (let slot = 1; slot <= maxSlots; slot += 1) {
            const option = document.createElement('option');
            option.value = String(slot);
            option.textContent = occupied.has(slot) ? `Slot ${slot} · Occupied` : `Slot ${slot} · Available`;
            option.disabled = occupied.has(slot);
            if (!occupied.has(slot) && !slotSelect.value) option.selected = true;
            slotSelect.append(option);
        }
        if (![...slotSelect.options].some(option => !option.disabled)) {
            slotSelect.disabled = true;
            createButton.disabled = true;
        } else {
            slotSelect.disabled = false;
            createButton.disabled = false;
        }
        slotCount.textContent = `${characters.length} / ${maxSlots} character slots in use`;
    }

    document.getElementById('close').addEventListener('click', () => post('close').catch(() => {}));
    document.getElementById('refresh').addEventListener('click', async () => {
        showStatus('Refreshing your records…');
        try {
            const result = await post('refresh');
            if (!result.ok) showStatus(result.error || 'Could not refresh characters.', true);
            else showStatus('Records refreshed.');
        } catch (_) { showStatus('The character service did not respond.', true); }
    });

    form.addEventListener('submit', async event => {
        event.preventDefault();
        const values = Object.fromEntries(new FormData(form).entries());
        const slot = Number(values.slot);
        if (!slot) { showStatus('All character slots are occupied.', true); return; }
        values.slot = slot;
        createButton.disabled = true;
        showStatus('Creating your new identity…');
        try {
            const result = await post('create', values);
            if (!result.ok) showStatus(result.error || 'Could not create this character.', true);
            else {
                showStatus(`Character created in slot ${slot}. Select it above to arrive at the airport.`);
                form.reset();
                form.elements.nationality.value = 'British';
            }
        } catch (_) { showStatus('The character service did not respond.', true); }
        finally { createButton.disabled = false; }
    });

    document.addEventListener('keydown', event => {
        if (event.key === 'Escape') post('close').catch(() => {});
    });

    window.addEventListener('message', event => {
        const data = event.data || {};
        if (data.action === 'open' || data.action === 'loading') {
            app.classList.add('visible');
            app.setAttribute('aria-hidden', 'false');
            showStatus(data.action === 'loading' ? 'Loading your records…' : '');
        } else if (data.action === 'close') {
            app.classList.remove('visible');
            app.setAttribute('aria-hidden', 'true');
            showStatus('');
        } else if (data.action === 'characters') {
            currencySymbol = typeof data.currencySymbol === 'string' ? data.currencySymbol : '£';
            renderCharacters(data.characters, data.maxSlots);
            showStatus('');
        } else if (data.action === 'error') {
            app.classList.add('visible');
            app.setAttribute('aria-hidden', 'false');
            showStatus(String(data.message || 'Character data could not be loaded.'), true);
        }
    });
})();
