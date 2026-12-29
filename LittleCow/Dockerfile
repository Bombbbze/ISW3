# syntax=docker/dockerfile:1
FROM python:3.13-slim
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
WORKDIR /app

# Las dependencias cambian con menor frecuencia que el código fuente.
# Esta separación permite reutilizar la instalación desde la caché.
COPY requirements.txt .
RUN --mount=type=cache,target=/root/.cache/pip \
    pip install -r requirements.txt

# El código se copia al final: al editarlo no se repite la instalación.
COPY manage.py .
COPY lc_api ./lc_api
COPY LittlecowApi ./LittlecowApi

RUN useradd --create-home --uid 10001 littlecow && chown -R littlecow:littlecow /app
USER littlecow
CMD ["gunicorn", "LittlecowApi.wsgi:application", "--bind", "0.0.0.0:8000", "--workers", "2", "--access-logfile", "-", "--error-logfile", "-"]
