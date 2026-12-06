const screen = document.getElementById('shopScreen');
const shopTitle = document.getElementById('shopTitle');
const shopSubtitle = document.getElementById('shopSubtitle');
const statusBar = document.getElementById('statusBar');
const itemCount = document.getElementById('itemCount');
const itemGrid = document.getElementById('itemGrid');
const basketList = document.getElementById('basketList');
const basketTotal = document.getElementById('basketTotal');
const closeBtn = document.getElementById('closeBtn');
const clearBtn = document.getElementById('clearBtn');
const payCashBtn = document.getElementById('payCashBtn');
const payCardBtn = document.getElementById('payCardBtn');

let state = {
    currency: '£',
    items: [],
    basket: {},
    cashOnly: false,
    busy: false
};

function formatMoney(amount) {
    return `${state.currency}${Number(amount || 0).toFixed(2)}`;
}

function setStatus(message, isError = false) {
    statusBar.textContent = message || '';
    statusBar.classList.toggle('error', Boolean(isError));
}

function postNui(endpoint, payload = {}) {
    return fetch(`https://cc_shops/${endpoint}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(payload)
    }).then((res) => res.json()).catch(() => ({ ok: false, error: 'NUI request failed.' }));
}

function renderCatalogue() {
    itemGrid.innerHTML = '';
    itemCount.textContent = `${state.items.length} ITEMS`;

    state.items.forEach((item) => {
        const card = document.createElement('div');
        card.className = 'item-card';
        card.innerHTML = `
            <div>
                <div class="item-top">
                    <h3 class="item-title">${item.label}</h3>
                    <span class="item-price">${formatMoney(item.price)}</span>
                </div>
                <p class="item-desc">${item.description || ''}</p>
            </div>
            <button class="add-btn" type="button">+ Add to Basket</button>
        `;
        card.querySelector('.add-btn').addEventListener('click', () => addToBasket(item.id));
        itemGrid.appendChild(card);
    });
}

function renderBasket() {
    basketList.innerHTML = '';
    const entries = Object.values(state.basket);
    let total = 0;

    if (entries.length === 0) {
        basketList.innerHTML = '<div class="basket-empty">Your basket is empty. Add items from the stock list.</div>';
        basketTotal.textContent = formatMoney(0);
        return;
    }

    entries.forEach((entry) => {
        const lineTotal = entry.price * entry.quantity;
        total += lineTotal;

        const row = document.createElement('div');
        row.className = 'basket-row';
        row.innerHTML = `
            <div>
                <div class="basket-name">${entry.label}</div>
                <div class="basket-sub">${formatMoney(entry.price)} each</div>
            </div>
            <div class="qty-controls">
                <button class="qty-btn" type="button" data-act="dec">-</button>
                <span>${entry.quantity}</span>
                <button class="qty-btn" type="button" data-act="inc">+</button>
            </div>
            <div class="item-price">${formatMoney(lineTotal)}</div>
        `;
        row.querySelector('[data-act="dec"]').addEventListener('click', () => changeQty(entry.id, -1));
        row.querySelector('[data-act="inc"]').addEventListener('click', () => changeQty(entry.id, 1));
        basketList.appendChild(row);
    });

    basketTotal.textContent = formatMoney(total);
}

function addToBasket(itemId) {
    const item = state.items.find((i) => i.id === itemId);
    if (!item) return;

    if (!state.basket[itemId]) {
        state.basket[itemId] = { ...item, quantity: 1 };
    } else if (state.basket[itemId].quantity < 50) {
        state.basket[itemId].quantity += 1;
    }
    setStatus('');
    renderBasket();
}

function changeQty(itemId, delta) {
    const entry = state.basket[itemId];
    if (!entry) return;

    entry.quantity += delta;
    if (entry.quantity <= 0) {
        delete state.basket[itemId];
    }
    renderBasket();
}

async function checkout(paymentMethod) {
    if (state.busy) return;
    const basketArray = Object.values(state.basket).map((e) => ({
        id: e.id,
        quantity: e.quantity
    }));

    if (basketArray.length === 0) {
        setStatus('Add at least one item to your basket first.', true);
        return;
    }

    state.busy = true;
    payCashBtn.disabled = true;
    payCardBtn.disabled = true;
    setStatus('Processing payment...');

    const res = await postNui('checkout', {
        basket: basketArray,
        paymentMethod
    });

    state.busy = false;
    payCashBtn.disabled = false;
    payCardBtn.disabled = state.cashOnly;

    if (res && res.ok) {
        state.basket = {};
        renderBasket();
        setStatus('Purchase complete. Thank you!');
    } else {
        setStatus((res && res.error) || 'Payment declined.', true);
    }
}

function closeUi() {
    screen.classList.remove('visible');
    screen.setAttribute('aria-hidden', 'true');
    state.basket = {};
    setStatus('');
    postNui('close');
}

window.addEventListener('message', (event) => {
    const data = event.data;
    if (!data || !data.action) return;

    if (data.action === 'open') {
        state.currency = data.currencySymbol || '£';
        state.items = Array.isArray(data.items) ? data.items : [];
        state.basket = {};
        state.cashOnly = Boolean(data.cashOnly);
        state.busy = false;

        shopTitle.textContent = data.title || 'Shop';
        shopSubtitle.textContent = data.subtitle || '';
        payCashBtn.disabled = false;
        payCardBtn.disabled = state.cashOnly;
        payCardBtn.title = state.cashOnly ? 'Cash only at this merchant' : '';

        setStatus('');
        renderCatalogue();
        renderBasket();

        screen.classList.add('visible');
        screen.setAttribute('aria-hidden', 'false');
    } else if (data.action === 'close') {
        screen.classList.remove('visible');
        screen.setAttribute('aria-hidden', 'true');
        state.basket = {};
        setStatus('');
    }
});

closeBtn.addEventListener('click', closeUi);
clearBtn.addEventListener('click', () => {
    state.basket = {};
    setStatus('');
    renderBasket();
});
payCashBtn.addEventListener('click', () => checkout('cash'));
payCardBtn.addEventListener('click', () => checkout('bank'));

window.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && screen.classList.contains('visible')) {
        closeUi();
    }
});
