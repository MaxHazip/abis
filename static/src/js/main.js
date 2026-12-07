import '../css/main.scss'; 
import '../css/null.scss';
import '../css/header.scss'
import '../css/product_groups.scss'
import '../css/about.scss'
import './product_groups_carousel'
import '../css/manufacturers.scss'
import '../css/clients.scss'
import '../css/footer.scss'
import '../css/form.scss'
import '../css/responsive.scss'
import './mobile_menu'
import './feedback_form'
import 'vite/modulepreload-polyfill';

document.addEventListener('DOMContentLoaded', () => {

    const slides = document.querySelectorAll('.hero-slider .slide')
    const sliderSection = document.querySelector('.hero-slider')

    if (!slides.length) return;

    let currentSlide = 0
    const slideInterval = 5000
    const wrapper = sliderSection.querySelector('.slider-wrapper')

    function updateHeight() {
        const height = slides[currentSlide].getBoundingClientRect().height
        if (height > 0) sliderSection.style.height = `${height}px`
    }

    const observer = new ResizeObserver(updateHeight)
    slides.forEach(slide => observer.observe(slide))
    updateHeight()
    if (slides.length === 1) return;

    function goToSlide(index) {

        slides[currentSlide].classList.remove('active')

        currentSlide = index

        slides[currentSlide].classList.add('active')

        if (wrapper) {

            wrapper.style.transform = `translateX(-${index * 100}%)`;

        }

        updateHeight()

    }

    function nextSlide() {

        let nextIndex = (currentSlide + 1) % slides.length
        goToSlide(nextIndex)

    }

    function startTimer() {

        setInterval(nextSlide, slideInterval)

    }

    startTimer()

})

document.body.addEventListener('htmx:configRequest', (event) => {
    const csrfToken = document.cookie
        .split('; ')
        .find(row => row.startsWith('csrftoken='))
        ?.split('=')[1];
    
    if (csrfToken) {
        event.detail.headers['X-CSRFToken'] = csrfToken;
    }
});
