import os
from datetime import timedelta

_BASE_DIR = os.path.dirname(os.path.abspath(__file__))


class Config:
    SQLALCHEMY_DATABASE_URI = os.getenv(
        'DATABASE_URL',
        'mysql+pymysql://root:Mysql20039248@127.0.0.1:3306/SmartDesk?charset=utf8mb4',
    )
    SQLALCHEMY_TRACK_MODIFICATIONS = False
    # MySQL closes idle connections (often after 8 hours). Probe pooled
    # connections before reuse and recycle them before the server timeout.
    SQLALCHEMY_ENGINE_OPTIONS = {
        'pool_pre_ping': True,
        'pool_recycle': int(os.getenv('DB_POOL_RECYCLE_SECONDS', '1800')),
    }
    SECRET_KEY = os.getenv('SECRET_KEY', 'dev-secret')
    JWT_SECRET_KEY = os.getenv('JWT_SECRET_KEY', 'jwt-secret-key')
    JWT_ACCESS_TOKEN_EXPIRES = timedelta(days=30)
    JWT_REFRESH_TOKEN_EXPIRES = timedelta(days=30)
    CLIPBOARD_MAX_CONTENT_BYTES = min(
        int(os.getenv('CLIPBOARD_MAX_CONTENT_BYTES', str(16 * 1024 * 1024 - 1))),
        16 * 1024 * 1024 - 1,
    )
    CLIPBOARD_MAX_IMAGE_BYTES = min(
        int(os.getenv('CLIPBOARD_MAX_IMAGE_BYTES', str(16 * 1024 * 1024 - 1))),
        16 * 1024 * 1024 - 1,
    )
    CLIPBOARD_IMAGE_STORE_ROOT = os.getenv(
        'CLIPBOARD_IMAGE_STORE_ROOT',
        os.path.join(_BASE_DIR, 'image_store'),
    )
    CLIPBOARD_IMAGE_MAX_COUNT = max(int(os.getenv('CLIPBOARD_IMAGE_MAX_COUNT', '50')), 1)
