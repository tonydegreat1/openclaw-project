import logging
import os

from flask import Flask, jsonify

app = Flask(__name__)

APP_ENV = os.environ.get("APP_ENV", "production")
GCP_PROJECT = os.environ.get("GCP_PROJECT", "")
GREETING = os.environ.get("GREETING", "Hello from OpenClaw")

log_level = os.environ.get("LOG_LEVEL", "INFO").upper()
logging.basicConfig(level=getattr(logging, log_level, logging.INFO))
logger = logging.getLogger("openclaw")

try:
    import google.cloud.logging  # type: ignore

    if GCP_PROJECT:
        google.cloud.logging.Client(project=GCP_PROJECT).setup_logging()
        logger.info("Cloud Logging attached for project %s", GCP_PROJECT)
except Exception as exc:  # noqa: BLE001
    logger.warning("Cloud Logging not attached: %s", exc)


def _read_api_key() -> str:
    env_key = os.environ.get("API_KEY")
    if env_key:
        return env_key
    secret_name = os.environ.get("API_KEY_SECRET")
    if not (secret_name and GCP_PROJECT):
        return ""
    try:
        from google.cloud import secretmanager  # type: ignore

        client = secretmanager.SecretManagerServiceClient()
        path = f"projects/{GCP_PROJECT}/secrets/{secret_name}/versions/latest"
        return client.access_secret_version(name=path).payload.data.decode("utf-8")
    except Exception as exc:  # noqa: BLE001
        logger.warning("Could not load secret %s: %s", secret_name, exc)
        return ""


API_KEY = _read_api_key()


@app.route("/")
def index():
    return jsonify(
        message=GREETING,
        env=APP_ENV,
        project=GCP_PROJECT,
        api_key_loaded=bool(API_KEY),
    )


@app.route("/health")
def health():
    return jsonify(status="ok"), 200


@app.route("/ready")
def ready():
    return jsonify(status="ready"), 200


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", "8080")))
