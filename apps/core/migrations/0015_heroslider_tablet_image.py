from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [("core", "0014_heroslider_mobile_image")]

    operations = [
        migrations.AddField(
            model_name="heroslider",
            name="tablet_image",
            field=models.ImageField(
                blank=True, null=True, upload_to="slider/tablet/",
                verbose_name="Изображение для планшета",
                help_text="Горизонтальный баннер для планшета. Если не задан, используется готовый вариант производителя или основное изображение.",
            ),
        ),
        migrations.AlterField(
            model_name="heroslider",
            name="mobile_image",
            field=models.ImageField(
                blank=True, null=True, upload_to="slider/mobile/",
                verbose_name="Изображение для телефона",
                help_text="Портретный баннер. Если не задан, используется готовый вариант производителя или основное изображение.",
            ),
        ),
    ]
