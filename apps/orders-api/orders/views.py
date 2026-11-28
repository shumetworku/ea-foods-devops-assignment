import logging

from django.db import connection
from django.http import JsonResponse

from .models import Order

logger = logging.getLogger(__name__)


def orders(request):
    # Hard limit: an unbounded query on a growing table is a production incident.
    rows = list(Order.objects.values("id", "customer", "item", "quantity", "created_at")[:50])
    return JsonResponse({"count": len(rows), "orders": rows})


def ready(request):
    """Deep check: can we reach the database?"""
    try:
        connection.ensure_connection()
    except Exception:
        logger.exception("readiness check failed")
        return JsonResponse({"status": "unavailable"}, status=503)
    return JsonResponse({"status": "ready"})
