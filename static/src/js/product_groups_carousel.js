document.addEventListener("DOMContentLoaded", function initializeCarousel() {
    const track = document.querySelector(".carousel-track");
    const wrapper = document.querySelector(".carousel-track-wrapper");
    const prevBtn = document.querySelector(".prev-btn");
    const nextBtn = document.querySelector(".next-btn");
    const thumb = document.querySelector(".carousel-scrollbar-thumb");
    const scrollTrack = document.querySelector(".carousel-scrollbar-track");

    if (!track || !wrapper || !prevBtn || !nextBtn) return;

    let currentTranslate = 0;

    function updateCarousel() {
        const maxTranslate = Math.max(0, track.scrollWidth - wrapper.clientWidth);
        currentTranslate = Math.min(maxTranslate, Math.max(0, currentTranslate));
        track.style.transform = `translateX(${-currentTranslate}px)`;

        prevBtn.disabled = currentTranslate <= 0;
        nextBtn.disabled = currentTranslate >= maxTranslate;

        if (thumb && scrollTrack) {
            const style = window.getComputedStyle(scrollTrack);
            const padding = (parseFloat(style.paddingLeft) || 0) +
                (parseFloat(style.paddingRight) || 0);
            const maxThumbTranslate = Math.max(0,
                scrollTrack.clientWidth - thumb.clientWidth - padding);
            const progress = maxTranslate > 0 ? currentTranslate / maxTranslate : 0;
            thumb.style.transform = `translateX(${progress * maxThumbTranslate}px)`;
        }
    }

    function moveCarousel(direction) {
        const card = track.querySelector(".carousel-card");
        if (!card) return;

        const gap = parseFloat(window.getComputedStyle(track).columnGap) || 0;
        const step = card.getBoundingClientRect().width + gap;
        currentTranslate += direction * step;
        updateCarousel();
    }

    nextBtn.addEventListener("click", () => moveCarousel(1));
    prevBtn.addEventListener("click", () => moveCarousel(-1));
    window.addEventListener("resize", updateCarousel);
    updateCarousel();
});
