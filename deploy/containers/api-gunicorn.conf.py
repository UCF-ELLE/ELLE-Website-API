# Gunicorn settings for the elle-api container (api.Containerfile passes -c).
import logging

bind = "0.0.0.0:5050"
# One process on purpose: Tito's spaCy matcher keeps its queue and per-module
# state in memory (resources/conversationElle/spacy_service.py), and the LLM
# server handles one request at a time anyway. Threads give the concurrency.
workers = 1
threads = 8
# Tito replies come from a CPU-only model and can take a while.
timeout = 300
graceful_timeout = 30
accesslog = "-"
errorlog = "-"


class _SkipHealthz(logging.Filter):
    """Keep the container health check (every 30 s) out of the access log."""

    def filter(self, record):
        return '"GET /elleapi/healthz ' not in record.getMessage()


def post_fork(server, worker):
    logging.getLogger("gunicorn.access").addFilter(_SkipHealthz())
