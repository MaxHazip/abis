from django.test import SimpleTestCase

from apps.core.forms import FeedbackForm


class FeedbackFormTests(SimpleTestCase):
    def setUp(self):
        self.data = {
            "phone_number": "+79090323322",
            "email": "test@example.com",
            "text": "Тестовое сообщение",
            "privacy": "on",
        }

    def test_full_name_is_saved_in_existing_model_fields(self):
        form = FeedbackForm({**self.data, "full_name": "Иванов Иван Иванович"})
        self.assertTrue(form.is_valid(), form.errors)
        feedback = form.save(commit=False)
        self.assertEqual(feedback.last_name, "Иванов")
        self.assertEqual(feedback.first_name, "Иван")
        self.assertEqual(feedback.middle_name, "Иванович")

    def test_middle_name_remains_optional(self):
        form = FeedbackForm({**self.data, "full_name": "Иванов Иван"})
        self.assertTrue(form.is_valid(), form.errors)
        self.assertIsNone(form.save(commit=False).middle_name)

    def test_first_name_is_still_required(self):
        form = FeedbackForm({**self.data, "full_name": "Иванов"})
        self.assertFalse(form.is_valid())
        self.assertIn("first_name", form.errors)

    def test_legacy_post_format_remains_valid(self):
        form = FeedbackForm({**self.data, "last_name": "Иванов", "first_name": "Иван"})
        self.assertTrue(form.is_valid(), form.errors)
