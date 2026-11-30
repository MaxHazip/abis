from django.contrib import admin
from . import models
from django.utils.html import format_html
import os
from easy_thumbnails.files import get_thumbnailer

def get_image_preview_html(image_field):

    if not image_field or not image_field.name:
        return "Нет изображения"
        
    if not os.path.exists(image_field.path):
        return "Файл не найден"

    
    if image_field.name.lower().endswith('.svg'):
        return format_html(
            '<img src="{}" style="width: 50px; height: 50px; object-fit: contain;" />',
            image_field.url
        )

    
    try:
        thumbnail = get_thumbnailer(image_field).get_thumbnail({"size": (50, 50), "crop": True})
        return format_html(
            '<img src="{}" style="width: 50px; height: 50px; object-fit: cover; border-radius: 4px;" />',
            thumbnail.url
        )
    except Exception:
        return format_html(
            '<img src="{}" style="width: 50px; height: 50px; object-fit: contain;" />',
            image_field.url
        )


@admin.register(models.ProductGroup)
class ProductGroupAdmin(admin.ModelAdmin):
    list_display = ("name", "logo_preview")
    search_fields = ("name",)

    def logo_preview(self, obj):
        return get_image_preview_html(obj.image)
    
    logo_preview.short_description = "Изображение"



@admin.register(models.Client)
class ClientAdmin(admin.ModelAdmin):
    list_display = ("name", "logo_preview")
    search_fields = ("name",)

    def logo_preview(self, obj):
        return get_image_preview_html(obj.image)
    
    logo_preview.short_description = "Логотип"


@admin.register(models.Manufacturer)
class ManufacturerAdmin(admin.ModelAdmin):
    list_display = ("name", "product_type", "register", "logo_preview")
    list_filter = ("product_type", "register")
    search_fields = ("name", "website_link")

    def logo_preview(self, obj):
        return get_image_preview_html(obj.logo)
    
    logo_preview.short_description = "Логотип"



@admin.register(models.Feedback)
class FeedbackAdmin(admin.ModelAdmin):
    list_display = ("last_name", "first_name", "middle_name", "phone_number", "email", "privacy" , "created_at", "status", "started_attempts_count")
    list_filter = ("created_at", "status")
    search_fields = ("last_name", "first_name", "middle_name" , "phone_number", "email")
    readonly_fields = ("last_name", "first_name", "middle_name", "phone_number", "email", "text", "privacy" , "created_at", "status", "processing_expires_at", "next_retry_at", "started_attempts_count", "last_error", "processing_token")
    date_hierarchy = "created_at"


@admin.register(models.SiteSettings)
class SiteSettingsAdmin(admin.ModelAdmin):
    list_display = ("site_name", "logo_preview", "seo_title")

    def logo_preview(self, obj):
        return get_image_preview_html(obj.logo_header)
    
    logo_preview.short_description = "Логотип в шапке"


@admin.register(models.Contacts)
class ContactsAdmin(admin.ModelAdmin):
    list_display = ("address", "main_phone", "second_phone", "email", "work_hours")


@admin.register(models.HeroSlider)
class HeroSliderAdmin(admin.ModelAdmin):
    list_display = ("title", "subtitle", "logo_preview", "position", "is_active")

    def logo_preview(self, obj):
        return get_image_preview_html(obj.image)
    
    logo_preview.short_description = "Превью слайда"