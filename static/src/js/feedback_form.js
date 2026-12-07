document.body.addEventListener('htmx:responseError', (event) => {
    const { xhr, elt } = event.detail ?? {};
    if (xhr?.status !== 429 || !(elt instanceof Element)) return;

    const form = elt.closest('#feedbackForm');
    if (!form || form !== document.getElementById('feedbackForm')) return;

    form.querySelector('.feedback_success')?.remove();
    const notification = form.querySelector('#feedbackRateLimitError');
    if (notification) notification.hidden = false;
});
