document.addEventListener("DOMContentLoaded", () => {
    const nav = document.querySelector(".header_nav");
    const button = nav?.querySelector(".mobile_menu_toggle");
    if (!button) return;
    function setOpen(open, restoreFocus = false) {
        nav.classList.toggle("menu-open", open);
        button.setAttribute("aria-expanded", String(open));
        button.setAttribute("aria-label", open ? "Закрыть меню" : "Открыть меню");
        if (restoreFocus) button.focus();
    }
    button.addEventListener("click", () => setOpen(button.getAttribute("aria-expanded") !== "true"));
    nav.querySelectorAll(".main_nav_list a").forEach(link => link.addEventListener("click", () => setOpen(false)));
    document.addEventListener("click", event => { if (!nav.contains(event.target)) setOpen(false); });
    document.addEventListener("keydown", event => {
        if (event.key === "Escape" && button.getAttribute("aria-expanded") === "true") setOpen(false, true);
    });
    window.matchMedia("(max-width: 699px)").addEventListener("change", () => setOpen(false));
});
