from unittest.mock import patch

from django.test import TestCase
from django.urls import reverse
from kombu.exceptions import OperationalError

from apps.core.models import Feedback


class FeedbackSubmissionTests(TestCase):
    def setUp(self):
        self.url = reverse("feedback")
        self.data = {
            "full_name": "Иванов Иван",
            "phone_number": "+79090323322",
            "privacy": "on",
        }

    @patch("apps.core.views.send_feedback_notification_task.delay")
    def test_valid_submission_shows_confirmation_and_resets_form(self, delay):
        with self.captureOnCommitCallbacks(execute=True):
            response = self.client.post(self.url, self.data, HTTP_HX_REQUEST="true")

        feedback = Feedback.objects.get()
        delay.assert_called_once_with(feedback.id)
        self.assertContains(response, "Заявка успешно отправлена!")
        self.assertContains(response, 'role="status"')
        self.assertFalse(response.context["form"].is_bound)

    @patch("apps.core.views.send_feedback_notification_task.delay")
    def test_invalid_submission_has_errors_without_confirmation(self, delay):
        response = self.client.post(self.url, {**self.data, "phone_number": ""},
                                    HTTP_HX_REQUEST="true")

        self.assertNotContains(response, "Заявка успешно отправлена!")
        self.assertIn("phone_number", response.context["form"].errors)
        self.assertEqual(Feedback.objects.count(), 0)
        delay.assert_not_called()

    def test_validation_messages_are_russian_when_browser_validation_is_disabled(self):
        response = self.client.post(self.url, {
            **self.data,
            "phone_number": "+7(922)232-21",
            "email": "demo@",
            "privacy": "",
        }, HTTP_HX_REQUEST="true")

        self.assertContains(response, "Введите полный номер телефона")
        self.assertContains(response, "Введите корректный адрес электронной почты")
        self.assertContains(response, "Подтвердите согласие на обработку персональных данных.")
        self.assertContains(response, 'value="+7(922)232-21"')
        self.assertContains(response, 'value="demo@"')
        self.assertNotContains(response, "Заявка успешно отправлена!")
        self.assertFalse(Feedback.objects.exists())

    @patch("apps.core.views.send_feedback_notification_task.delay",
           side_effect=OperationalError("Broker unavailable"))
    def test_saved_submission_is_confirmed_if_broker_is_unavailable(self, delay):
        with self.captureOnCommitCallbacks(execute=True):
            response = self.client.post(self.url, self.data, HTTP_HX_REQUEST="true")

        self.assertContains(response, "Заявка успешно отправлена!")
        self.assertEqual(Feedback.objects.get().status, Feedback.Status.PENDING)
