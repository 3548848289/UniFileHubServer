import os
from datetime import timedelta

class Config:
    SECRET_KEY = os.getenv("SECRET_KEY", "dev-secret")
    JWT_SECRET_KEY = os.getenv("JWT_SECRET_KEY", "jwt-secret-key")
    JWT_ACCESS_TOKEN_EXPIRES = timedelta(days=30)
    JWT_REFRESH_TOKEN_EXPIRES = timedelta(days=30)

    SQLALCHEMY_DATABASE_URI = os.getenv(
        "DATABASE_URL",
        "mysql+pymysql://root:Mysql20039248@127.0.0.1:3306/SmartDesk?charset=utf8mb4",
    )
    SQLALCHEMY_TRACK_MODIFICATIONS = False
    # MySQL closes idle connections (often after 8 hours). Probe pooled
    # connections before reuse and recycle them before the server timeout.
    SQLALCHEMY_ENGINE_OPTIONS = {
        "pool_pre_ping": True,
        "pool_recycle": int(os.getenv("DB_POOL_RECYCLE_SECONDS", "1800")),
    }
    STORAGE_ROOT = os.getenv("STORAGE_ROOT", os.path.abspath("app/storage"))
    # 缩略图缓存目录（放在 STORAGE_ROOT 之外，避免与用户目录同名冲突）
    THUMB_CACHE_ROOT = os.getenv("THUMB_CACHE_ROOT", os.path.abspath("thumb_cache"))
    DOWNLOAD_RATE_LIMIT_BYTES_PER_SECOND = int(
        os.getenv("DOWNLOAD_RATE_LIMIT_BYTES_PER_SECOND", 100 * 1024 * 1024)
    )
