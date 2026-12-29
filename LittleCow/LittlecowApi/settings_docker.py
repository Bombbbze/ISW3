import os
from .settings import *

SECRET_KEY = os.environ["DJANGO_SECRET_KEY"]
DEBUG = False
ALLOWED_HOSTS = ["localhost", "127.0.0.1"]
CORS_ALLOW_ALL_ORIGINS = False
CORS_ALLOWED_ORIGINS = ['http://localhost:5173', 'http://127.0.0.1:5173']
STATIC_ROOT = BASE_DIR / 'staticfiles'
MIDDLEWARE.insert(MIDDLEWARE.index('django.middleware.security.SecurityMiddleware') + 1,
                  'whitenoise.middleware.WhiteNoiseMiddleware')
DATABASES = {"default": {
    "ENGINE": "django.db.backends.postgresql",
    "HOST": "db", "PORT": "5432", "NAME": "littlecow", "USER": "littlecow",
    "PASSWORD": os.environ["POSTGRES_PASSWORD"],
}}
