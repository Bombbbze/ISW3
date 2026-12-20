"""Configuración local: python manage.py runserver --settings=LittlecowApi.settings_local."""
from .settings import *

DATABASES = {'default': {
    'ENGINE': 'django.db.backends.sqlite3',
    'NAME': BASE_DIR / 'db.local.sqlite3',
}}
