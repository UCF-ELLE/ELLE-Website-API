"""Entry point for gunicorn: `gunicorn wsgi:app` (see deploy/). The app itself lives in __init__.py."""
import importlib.util
import os
import sys

_here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, _here)
_spec = importlib.util.spec_from_file_location("elle_api", os.path.join(_here, "__init__.py"))
_module = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_module)
app = _module.app
