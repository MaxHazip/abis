from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [
        ("core", "0013_alter_feedback_next_retry_at"),
    ]
    operations = [
        migrations.AddField(
            model_name="heroslider",
            name="mobile_image",
            field=models.ImageField(blank=True, null=True, upload_to="slider/mobile/",
                verbose_name="Изображение для телефона",
                help_text="Портретный баннер. Если не задан, используется основное изображение."),
        ),
    ]
