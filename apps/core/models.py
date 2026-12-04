from django.db import models
from django.db.models import Q
from solo.models import SingletonModel
from phonenumber_field.modelfields import PhoneNumberField
from django.utils import timezone
from django.core.validators import MaxValueValidator

# Create your models here.
class Manufacturer(models.Model):

    class Product_type(models.TextChoices):
        PRODUCT_TYPE_SOFTWARE = 'S', "ПО"
        PRODUCT_TYPE_COMPONENTS = 'C', "Железо"

    name = models.CharField(
        max_length=50, 
        blank=False, 
        null=False, 
        verbose_name="Название производителя"
    )
    website_link = models.URLField(
        max_length=500,
        blank=True, 
        null=True,
        verbose_name="Ссылка на сайт"
    )
    product_type = models.CharField(
        max_length=1,
        choices=Product_type.choices,
        default=Product_type.PRODUCT_TYPE_SOFTWARE,
        blank=False, 
        null=False,
        verbose_name="Тип продукта"
    )
    register = models.BooleanField(
        default=True, 
        blank=False, 
        null=False,
        verbose_name="Присутствие в регистре"
    )
    logo = models.FileField(
        blank=False, 
        null=False,
        verbose_name="Логотип",
        upload_to="manufacturers/"
        
    )
    
    class Meta:
        verbose_name = "Производитель"
        verbose_name_plural = "Производители"
        ordering = ['name']

    def __str__(self):
        return self.name
    
class ProductGroup(models.Model):
    name = models.CharField(
        verbose_name="Название группы продуктов",
        null=False,
        blank=False,
        max_length=50
    )
    image = models.ImageField(
        verbose_name="Изображение товарной группы",
        null=True,
        blank=True,
        upload_to="product_groups/"
    )

    class Meta:
        verbose_name = "Товарная группа"
        verbose_name_plural = "Товарные группы"
        ordering = ['name']

    def __str__(self):
        return self.name
    
    

class Client(models.Model):
    name = models.CharField(
        verbose_name="Название клиента", 
        max_length=50,
        null=False,
        blank=False
    )

    image = models.FileField(
        upload_to="clients/",
        verbose_name="Логотип клиента"
    )

    class Meta:
        verbose_name = "Клиент"
        verbose_name_plural = "Клиенты"
        ordering = ['name']

    def __str__(self):
        return self.name
    
class Feedback(models.Model):

    class Status(models.TextChoices):

        PENDING = "pending", "ожидает отправки"
        PROCESSING = "processing", "отправка в процессе"
        SENT = "sent", "отправка успешно зафиксирована"
        FAILED = "failed", "попытки отправки завершились с ошибкой"

    last_name = models.CharField(
        verbose_name="Фамилия",
        max_length=70,
        null=False,
        blank=False
        )
    first_name = models.CharField(
        verbose_name="Имя",
        max_length=70,
        null=False,
        blank=False
    )
    middle_name = models.CharField(
        verbose_name="Отчество",
        max_length=70,
        null=True,
        blank=True
    )
    phone_number = PhoneNumberField(
        verbose_name="Номер телефона",
        max_length=30,
        null=False,
        blank=False
    )
    email = models.EmailField(
        verbose_name="Почта",
        null=True,
        blank=True
    )
    text = models.TextField(
        verbose_name="Текст сообщения",
        null=True,
        blank=True
    )
    privacy = models.BooleanField(
        verbose_name="Подтверждение на обработку персональных данных",
        null=False,
        blank=False
    )
    created_at = models.DateTimeField(
        verbose_name="Время отправки",
        null=False,
        blank=False,
        auto_now_add=True
    )
    status = models.CharField(
        choices=Status.choices,
        default=Status.PENDING,
        blank=False,
        null=False,
        verbose_name="Статус задачи"
    )
    processing_expires_at = models.DateTimeField(
        verbose_name="Лимит времени на задачу",
        null=True,
        blank=True
    )
    next_retry_at = models.DateTimeField(
        verbose_name="Время следующей отправки при ошибке",
        null=True,
        blank=True,
        default=timezone.now
    )
    started_attempts_count = models.PositiveIntegerField(
        verbose_name="Количество начатых попыток отправки",
        null=False,
        blank=False,
        default=0,
        validators=[MaxValueValidator(5)]
    )
    last_error = models.TextField(
        verbose_name="Ошибки для диагностики",
        null=True,
        blank=True
    )
    processing_token = models.UUIDField(
        verbose_name="Id попытки обработки",
        null=True,
        blank=True
    ) 

    class Meta:
        verbose_name = "Обратная связь клиента"
        verbose_name_plural = "Обратная связь"
        ordering = ['created_at']

        constraints = [
            models.CheckConstraint(
                condition=Q(started_attempts_count__lte=5), name="attempts_count_lte_5"
            )
        ]

    def __str__(self):
        return self.last_name
    
class SiteSettings(SingletonModel):
    site_name = models.CharField(
        verbose_name="Название сайта",
        max_length=100,
        default="Моя компания"
    )
    logo_header = models.FileField(
        upload_to="settings/",
        verbose_name="Логотип",
        blank=True,
        null=True
    )
    copyright_text = models.TextField(
        verbose_name="Текст копирайта", 
        default="© 2026 Все права защищены", 
        max_length=255

    )
    seo_title = models.CharField(
        verbose_name="Зоголовок в теге title",
        max_length=50,
        blank=True,
        default="Официальный сайт компании Abis"
    )
    seo_description = models.TextField(
        verbose_name="Главный SEO Description",
        blank=True,
    )

    class Meta:
        verbose_name = "Настройки сайта"
        verbose_name_plural = "Настройки сайта"

    def __str__(self):
        return "Общие настройки"
    
class Contacts(SingletonModel):
    address = models.CharField(
        verbose_name="Адрес офиса", 
        max_length=255,
        default="г. Сургут Нефтеюганское шоссе, 46"
    )
    main_phone = PhoneNumberField(
        verbose_name="Основной номер телефона", 
        max_length=30,
        default="+79090323322"
    )
    second_phone = PhoneNumberField(
        verbose_name="Дополнительный номер", 
        max_length=30,
        default="+79090323322"
    )
    email = models.EmailField(
        verbose_name="Адрес электронной почты",
        default="a.a.kharchenko@yandex.ru"
    )
    work_hours = models.CharField(
        verbose_name="Часы работы", 
        max_length=100,
        default="пн-пт, с 9:00 до 18:00"
    )

    map_code = models.TextField(
        verbose_name="Код интерактивной карты",
        blank=True,
        null=True,
        help_text="Вствьте src из тега iframe виджета карты"
    )

    class Meta:
        verbose_name = "Контакты компании"
        verbose_name_plural = "Контакты компании"

    def __str__(self):
        return "Контакты"

class HeroSlider(models.Model):
    title = models.CharField(
        max_length=50, 
        verbose_name="Заголовок на баннере",
        blank=True,
        null=True
    )
    subtitle = models.TextField(
        max_length=255,
        verbose_name="Описание",
        null=True,
        blank=True
    )
    image = models.ImageField(
        upload_to="slider",
        verbose_name="Фоновое изображение"
    )
    mobile_image = models.ImageField(
        upload_to="slider/mobile/",
        verbose_name="Изображение для телефона",
        blank=True,
        null=True,
        help_text="Портретный баннер. Если не задан, используется готовый вариант производителя или основное изображение."
    )
    tablet_image = models.ImageField(
        upload_to="slider/tablet/",
        verbose_name="Изображение для планшета",
        blank=True,
        null=True,
        help_text="Горизонтальный баннер для планшета. Если не задан, используется готовый вариант производителя или основное изображение."
    )
    position = models.PositiveIntegerField(
        default=0,
        verbose_name="Поизиция в слайдере"
    )
    is_active = models.BooleanField(
        verbose_name="Активен",
        default=True
    )
    link = models.URLField(
        max_length=500,
        blank=True, 
        null=True,
        verbose_name="Ссылка на сайт"
    )

    class Meta:
        verbose_name = "Слайд на главной"
        verbose_name_plural = "Слайды на главной"
        ordering = ["position"]

    @property
    def responsive_banner(self):
        """Built-in variants of the supplied brand banners; custom uploads take priority."""
        identity = " ".join((self.title or "", self.image.name or "", self.link or "")).casefold()
        for slug, names in (
            ("eltex", ("eltex", "элтекс", "элtex")),
            ("aquarius", ("aquarius", "аквариус")),
            ("katyusha", ("katyusha", "катюша")),
        ):
            if any(name in identity for name in names):
                return {
                    "mobile": f"banners/{slug}-mobile.jpg",
                    "tablet_small": f"banners/{slug}-tablet-small.jpg",
                    "tablet_large": f"banners/{slug}-tablet-large.jpg",
                }
        return None

    def __str__(self):
        if self.title:
            return self.title
        return "Нет названия"
        
        
