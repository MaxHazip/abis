from django.template.loader import render_to_string
from django.test import SimpleTestCase

from apps.core.models import HeroSlider


class HeroSliderTests(SimpleTestCase):
    def test_known_banners_get_responsive_sources(self):
        for brand in ("Eltex", "Aquarius", "Katyusha"):
            with self.subTest(brand=brand):
                slide = HeroSlider(image=f"slider/banner{brand}.jpg")
                html = render_to_string("includes/slider.html", {"slider": [slide]})
                prefix = f"/static/banners/{brand.lower()}"
                self.assertIn(f"{prefix}-mobile.jpg", html)
                self.assertIn(f"{prefix}-tablet-small.jpg 746w", html)
                self.assertIn(f"{prefix}-tablet-large.jpg 1193w", html)
                self.assertIn(f"/media/slider/banner{brand}.jpg", html)

    def test_explicit_uploads_take_precedence(self):
        slide = HeroSlider(title="Eltex", image="slider/desktop.jpg",
                           mobile_image="slider/mobile/custom.jpg",
                           tablet_image="slider/tablet/custom.jpg")
        html = render_to_string("includes/slider.html", {"slider": [slide]})
        self.assertIn("/media/slider/mobile/custom.jpg", html)
        self.assertIn("/media/slider/tablet/custom.jpg", html)
        self.assertNotIn("/static/banners/", html)

    def test_unknown_slide_keeps_original_image(self):
        slide = HeroSlider(image="slider/custom.jpg")
        html = render_to_string("includes/slider.html", {"slider": [slide]})
        self.assertNotIn("<source", html)
        self.assertIn("/media/slider/custom.jpg", html)
