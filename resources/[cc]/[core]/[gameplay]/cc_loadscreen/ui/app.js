(() => {
    'use strict';

    const progressTrack = document.getElementById('progressTrack');
    const progressFill = document.getElementById('progressFill');
    const progressText = document.getElementById('progressText');
    const statusText = document.getElementById('statusText');
    const connectionHint = document.getElementById('connectionHint');
    const playerLine = document.getElementById('playerLine');
    const playerName = document.getElementById('playerName');
    const tipText = document.getElementById('tipText');
    const tipIndex = document.getElementById('tipIndex');

    const tips = [
        'Good stories start with good roleplay. Give every scene room to breathe.',
        'New to the city? Take a moment to learn the local rules and ask for help.',
        'Keep character knowledge separate from what you know outside the city.',
        'A thoughtful conversation can make a scene more memorable than a quick win.',
        'Respect emergency services and leave room for everyone to play their part.'
    ];

    let lastFraction = 0;
    let lastProgressAt = Date.now();
    let tipPosition = 0;

    function setProgress(value) {
        const fraction = Math.min(1, Math.max(0, Number(value) || 0));
        lastFraction = Math.max(lastFraction, fraction);
        lastProgressAt = Date.now();
        const percent = Math.round(lastFraction * 100);
        if (progressFill) progressFill.style.width = String(Math.max(4, percent)) + '%';
        if (progressTrack) progressTrack.setAttribute('aria-valuenow', String(percent));
        if (progressText) progressText.textContent = percent >= 100 ? 'Almost ready' : String(percent) + '%';

        if (statusText) {
            if (percent < 20) statusText.textContent = 'Connecting to the city…';
            else if (percent < 55) statusText.textContent = 'Loading the Capital Creed world…';
            else if (percent < 88) statusText.textContent = 'Preparing your character and surroundings…';
            else statusText.textContent = 'Finalising your session…';
        }
    }

    function updateHandover(data) {
        if (!data || typeof data !== 'object') return;
        const candidate = data.name || data.playerName || data.player_name;
        if (typeof candidate === 'string' && candidate.trim() && playerLine && playerName) {
            playerName.textContent = candidate.trim().slice(0, 40);
            playerLine.hidden = false;
        }
    }

    window.addEventListener('message', (event) => {
        const data = event.data;
        if (!data || typeof data !== 'object') return;
        if (data.eventName === 'loadProgress') {
            setProgress(data.loadFraction);
            if (lastFraction >= 0.98 && connectionHint) {
                connectionHint.textContent = 'Just a moment — your character is joining the city.';
            }
        }
        if (data.eventName === 'handoverData') updateHandover(data);
    });

    updateHandover(window.nuiHandoverData);
    setProgress(0);

    const progressTimer = window.setInterval(() => {
        if (Date.now() - lastProgressAt > 12000) {
            if (statusText) statusText.textContent = 'Still preparing your session — please wait…';
            if (progressText) progressText.textContent = lastFraction > 0 ? String(Math.round(lastFraction * 100)) + '%' : 'Please wait';
            if (connectionHint) connectionHint.textContent = 'The first connection can take a little longer.';
        }
    }, 1000);

    const tipTimer = window.setInterval(() => {
        tipPosition = (tipPosition + 1) % tips.length;
        if (tipText) tipText.textContent = tips[tipPosition];
        if (tipIndex) tipIndex.textContent = String(tipPosition + 1).padStart(2, '0');
    }, 8500);

    window.addEventListener('pagehide', () => {
        window.clearInterval(progressTimer);
        window.clearInterval(tipTimer);
    }, { once: true });
})();
