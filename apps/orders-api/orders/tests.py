from django.test import TestCase

from orders.models import Order


class HealthTests(TestCase):
    def test_health_returns_ok_without_database(self):
        response = self.client.get("/health")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), {"status": "ok"})

    def test_health_rejects_post(self):
        self.assertNotEqual(self.client.post("/health").status_code, 200)


class ReadyTests(TestCase):
    def test_ready_when_db_reachable(self):
        self.assertEqual(self.client.get("/ready").status_code, 200)


class OrdersTests(TestCase):
    def test_empty_list(self):
        response = self.client.get("/orders")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["count"], 0)

    def test_returns_orders(self):
        Order.objects.create(customer="Alem", item="Teff flour", quantity=2)
        body = self.client.get("/orders").json()
        self.assertEqual(body["count"], 1)
        self.assertEqual(body["orders"][0]["customer"], "Alem")

    def test_limited_to_50(self):
        Order.objects.bulk_create([Order(customer="c", item="i") for _ in range(60)])
        self.assertEqual(self.client.get("/orders").json()["count"], 50)
