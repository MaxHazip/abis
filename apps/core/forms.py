from django import forms
from . import models

class FeedbackForm(forms.ModelForm):

    full_name = forms.CharField(
        required=False,
        max_length=212,
        error_messages={'max_length': 'ФИО должно содержать не более %(limit_value)d символов.'},
        widget=forms.TextInput(attrs={
            'placeholder': 'ФИО', 'class': 'form_last_name',
            'autocomplete': 'name', 'aria-label': 'ФИО', 'required': True,
        }),
    )

    def __init__(self, data=None, *args, **kwargs):
        # Preserve the existing model fields and legacy POST format.
        if data is not None and 'full_name' in data:
            data = data.copy()
            parts = data['full_name'].split(maxsplit=2)
            for index, field in enumerate(('last_name', 'first_name', 'middle_name')):
                data[field] = parts[index] if index < len(parts) else ''
        super().__init__(data, *args, **kwargs)
        self.fields['privacy'].required = True

    class Meta: 
        model = models.Feedback
        fields = [
            'last_name',
            'first_name', 
            'middle_name', 
            'phone_number',
            'email', 
            'text', 
            'privacy'
        ]
        error_messages = {
            'last_name': {
                'required': 'Введите фамилию.',
                'max_length': 'Фамилия должна содержать не более %(limit_value)d символов.',
            },
            'first_name': {
                'required': 'Введите имя.',
                'max_length': 'Имя должно содержать не более %(limit_value)d символов.',
            },
            'middle_name': {
                'max_length': 'Отчество должно содержать не более %(limit_value)d символов.',
            },
            'phone_number': {
                'required': 'Введите номер телефона.',
                'invalid': 'Введите полный номер телефона, например +7 (900) 123-45-67.',
            },
            'email': {
                'invalid': 'Введите корректный адрес электронной почты, например name@example.ru.',
                'max_length': 'Адрес электронной почты должен содержать не более %(limit_value)d символов.',
            },
            'privacy': {'required': 'Подтвердите согласие на обработку персональных данных.'},
        }
        widgets = {
            'text': forms.Textarea(
                attrs={
                    'rows':1,
                    'placeholder': "По какому вопросу",
                    'aria-label': "По какому вопросу",
                    'class': "form_message"
                }
            ),
            'last_name': forms.TextInput(
                attrs={
                    'placeholder': "Фамилия",
                    'class': "form_last_name"
                }
            ),
            'first_name': forms.TextInput(
                attrs={
                    'placeholder': "Имя",
                    'class': "form_first_name"
                }
            ),
            'middle_name': forms.TextInput(
                attrs={
                    'placeholder': "Отчество",
                    'class': "form_middle_name"
                }
            ),
            'phone_number': forms.TextInput(
                attrs={
                    'placeholder': "Номер телефона",
                    'aria-label': "Номер телефона",
                    'class': "form_phone"
                }
            ),
            'email': forms.TextInput(
                attrs={
                    'placeholder': "Электронная почта",
                    'aria-label': "Электронная почта",
                    'class': "form_email"
                }
            ),
            'privacy': forms.CheckboxInput(
                attrs={
                    'required':True,
                    'class': "form_privacy"
                }
            )
        }

        labels = {
            'last_name': "",
            'first_name': "", 
            'middle_name': "", 
            'phone_number': "",
            'email': "", 
            'text': "", 
            'privacy': 'Нажимая кнопку «Отправить», я даю свое согласие на обработку моих персональных данных'
        }
