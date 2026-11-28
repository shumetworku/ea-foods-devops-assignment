from django.http import JsonResponse


class HealthCheckMiddleware:
    """Answer GET /health without touching host validation or the database."""

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        if request.method == "GET" and request.path == "/health":
            return JsonResponse({"status": "ok"})
        return self.get_response(request)
