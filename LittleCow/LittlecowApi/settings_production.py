"""Perfil HTTPS para despliegue detrás de un proxy de confianza."""
from .settings_docker import *

ALLOWED_HOSTS = [os.environ['PUBLIC_HOST']]
CORS_ALLOWED_ORIGINS = [os.environ['PUBLIC_ORIGIN']]
CSRF_TRUSTED_ORIGINS = CORS_ALLOWED_ORIGINS
SECURE_SSL_REDIRECT = True
SESSION_COOKIE_SECURE = True
CSRF_COOKIE_SECURE = True
SECURE_HSTS_SECONDS = 3600
SECURE_HSTS_INCLUDE_SUBDOMAINS = True
SECURE_HSTS_PRELOAD = True
# El proxy debe eliminar el encabezado recibido y establecerlo él mismo.
SECURE_PROXY_SSL_HEADER = ('HTTP_X_FORWARDED_PROTO', 'https')
