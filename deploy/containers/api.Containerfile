# ELLE API (Flask, served by gunicorn). Build context: the repository root;
# the root .containerignore lets in only what the images need.
# Base images are pinned to exact versions; bump them on purpose and rebuild.

FROM docker.io/library/python:3.12.12-slim-trixie AS build
# Compilers only in this stage, in case a package has no wheel for this Python.
RUN apt-get update \
 && apt-get install -y --no-install-recommends gcc g++ \
 && rm -rf /var/lib/apt/lists/*
COPY requirements-prod.txt /tmp/
# requirements-prod.txt includes the 24 spaCy language models (pinned by sha256).
RUN python -m venv /opt/venv \
 && /opt/venv/bin/pip install --no-cache-dir -r /tmp/requirements-prod.txt

FROM docker.io/library/python:3.12.12-slim-trixie
# ffmpeg: audio conversion (pydub, ffmpeg-python) and Tito's voice-file merge.
# tzdata: the quadlet sets TZ=America/New_York.
RUN apt-get update \
 && apt-get install -y --no-install-recommends ffmpeg tzdata \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --system --uid 1000 --home-dir /app --shell /usr/sbin/nologin app
COPY --from=build /opt/venv /opt/venv
COPY __init__.py wsgi.py config.py db.py db_utils.py utils.py exceptions_util.py /app/
COPY resources /app/resources
COPY scripts /app/scripts
COPY pages /app/pages
# Tito lists the background music at startup (resources/conversationElle/config.py).
COPY templates/public/TitoAudios /app/templates/public/TitoAudios
COPY deploy/containers/api-gunicorn.conf.py /etc/elle-api-gunicorn.conf.py
# Uploaded media (images, audios, user_audio_files, temp_uploads, deletes).
# The quadlet mounts ~/elle-files/media here as one folder, because the app
# moves files between the five with os.rename, which can't cross mounts.
RUN mkdir -p /data/media && chown app:app /data/media

ENV PATH=/opt/venv/bin:$PATH \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    ELLE_MEDIA_ROOT=/data/media
WORKDIR /app
USER app
EXPOSE 5050
CMD ["gunicorn", "-c", "/etc/elle-api-gunicorn.conf.py", "wsgi:app"]
