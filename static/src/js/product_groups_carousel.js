document.addEventListener("DOMContentLoaded", () => {
    const catalog = document.querySelector(".catalog");
    if (!catalog) return;
    const track = catalog.querySelector(".carousel-track");
    const wrapper = catalog.querySelector(".carousel-track-wrapper");
    const prev = catalog.querySelector(".prev-btn");
    const next = catalog.querySelector(".next-btn");
    const thumb = catalog.querySelector(".carousel-scrollbar-thumb");
    const dots = catalog.querySelector(".catalog_dots");
    const toggle = catalog.querySelector(".catalog_toggle");
    const mobile = window.matchMedia("(max-width: 699px)");
    const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)");
    const cards = Array.from(track.children);
    let expanded = false;
    function maxScroll() { return Math.max(0, wrapper.scrollWidth - wrapper.clientWidth); }
    function step() {
        return cards.length ? cards[0].getBoundingClientRect().width +
            (parseFloat(getComputedStyle(track).columnGap) || 0) : 0;
    }
    function scrollTo(left) {
        wrapper.scrollTo({left: Math.max(0, Math.min(maxScroll(), left)),
            behavior: reducedMotion.matches ? "auto" : "smooth"});
    }
    function update() {
        const max = maxScroll();
        const position = Math.max(0, Math.min(max, wrapper.scrollLeft));
        prev.disabled = position < 1;
        next.disabled = position >= max - 1;
        if (thumb) {
            const width = max ? wrapper.clientWidth / wrapper.scrollWidth : 1;
            thumb.style.width = `${width * 100}%`;
            thumb.style.left = `${(max ? position / max : 0) * (1 - width) * 100}%`;
        }
        const buttons = Array.from(dots.children);
        const page = position >= max - 1 && max > 0 ? buttons.length - 1 :
            Math.min(buttons.length - 1, Math.round(position / (step() * 2 || 1)));
        buttons.forEach((button, index) => {
            if (index === page) button.setAttribute("aria-current", "true");
            else button.removeAttribute("aria-current");
        });
    }
    function rebuildDots() {
        dots.replaceChildren();
        if (mobile.matches && !expanded) {
            for (let index = 0; index < Math.ceil(cards.length / 2); index++) {
                const button = document.createElement("button");
                button.type = "button";
                button.setAttribute("aria-label", `Страница товаров ${index + 1}`);
                button.addEventListener("click", () => scrollTo(index * step() * 2));
                dots.append(button);
            }
        }
        update();
    }
    function setExpanded(value) {
        expanded = mobile.matches && value;
        catalog.classList.toggle("catalog-expanded", expanded);
        toggle.setAttribute("aria-expanded", String(expanded));
        toggle.setAttribute("aria-label", expanded ? "Свернуть товары" : "Показать все товары");
        wrapper.scrollLeft = 0;
        rebuildDots();
    }
    prev.addEventListener("click", () => scrollTo(wrapper.scrollLeft - step()));
    next.addEventListener("click", () => scrollTo(wrapper.scrollLeft + step()));
    toggle.addEventListener("click", () => setExpanded(!expanded));
    wrapper.addEventListener("scroll", update, {passive: true});
    mobile.addEventListener("change", () => setExpanded(false));
    new ResizeObserver(update).observe(wrapper);
    rebuildDots();
});
