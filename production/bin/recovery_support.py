"""Shared storage and database operations for the backup and restore commands."""

import base64
import datetime as dt
import hashlib
import json
import re
import shutil
import subprocess
from pathlib import Path

PRODUCTION_DIR = Path(__file__).resolve().parents[1]
OBJECT_ID = re.compile(r"[0-9]{8}T[0-9]{6}Z-[0-9a-f]{12}")
DB_NAME = "hookrelay_production"
SCHEMA_SQL = "SELECT max(version) FROM public.schema_migrations"
ARCHIVE_LIMIT = 1024 * 1024 * 1024


def read_settings(path):
    values = {}
    for line in path.read_text().splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        name, found, value = line.partition("=")
        if not found or not re.fullmatch(r"[A-Z][A-Z0-9_]+", name):
            raise ValueError("Expected KEY=VALUE settings")
        values[name] = value.strip()
    return values


def compose(env_file, project):
    return ["docker", "compose", "--project-name", project, "--env-file",
            str(env_file.resolve()), "--file", str(PRODUCTION_DIR / "compose.yaml")]


def run(command, **kwargs):
    return subprocess.run(command, check=True, timeout=300, **kwargs)


def output(command):
    return run(command, capture_output=True, text=True).stdout.strip()


def in_postgres(compose_command, role, *arguments):
    if role not in ("backup", "migrate"):
        raise ValueError("Unexpected database role")
    password_file = "db_backup_password" if role == "backup" else "db_migration_password"
    return compose_command + [
        "exec", "-T", "postgres", "sh", "-ec",
        'PGPASSWORD="$(cat "$1")"; export PGPASSWORD; shift; exec "$@"',
        "hookrelay", f"/run/secrets/{password_file}", arguments[0],
        "-h", "127.0.0.1", "-U", f"hookrelay_{role}", "-d", DB_NAME, *arguments[1:],
    ]


def schema_version(compose_command, role):
    return output(in_postgres(compose_command, role, "psql", "-AXtc", SCHEMA_SQL))


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def utc_now():
    return dt.datetime.now(dt.timezone.utc)


def verify_object(ciphertext, manifest, object_id):
    if manifest["object_id"] != object_id:
        raise ValueError("Backup manifest identifies a different object")
    if not manifest["upload_verified_at"]:
        raise ValueError("Backup upload has no verification timestamp")
    if manifest["object_size"] != ciphertext.stat().st_size or manifest["checksum"] != digest(ciphertext):
        raise ValueError("Encrypted backup checksum or size mismatch")
    if not manifest["recovery_key_ids"] or not manifest["artifact_ids"] or not manifest["schema_version"]:
        raise ValueError("Backup manifest is missing recovery or release information")


class ObjectStore:
    def __init__(self, settings, operation):
        self.mode = settings["HOOKRELAY_BACKUP_STORE"]
        self.directory = None
        if self.mode == "local":
            if settings.get("HOOKRELAY_REHEARSAL") != "1":
                raise ValueError("Same-host backup target is restricted to rehearsal")
            self.directory = Path(settings["HOOKRELAY_BACKUP_LOCAL_DIR"]).resolve(strict=True)
            data_dir = Path(settings["HOOKRELAY_DATA_DIR"]).resolve()
            if self.directory == data_dir or self.directory.is_relative_to(data_dir):
                raise ValueError("Backup target must be separate from the data volume")
        elif self.mode == "oci":
            if settings.get("HOOKRELAY_REHEARSAL") == "1":
                raise ValueError("Rehearsal settings cannot reach cloud backup storage")
            self.profile = settings[f"HOOKRELAY_BACKUP_OCI_{operation.upper()}_PROFILE"]
            self.config = Path(settings[f"HOOKRELAY_BACKUP_OCI_{operation.upper()}_CONFIG"]).resolve(strict=True)
            self.namespace = settings["HOOKRELAY_BACKUP_OCI_NAMESPACE"]
            self.bucket = settings["HOOKRELAY_BACKUP_OCI_BUCKET"]
            self.prefix = settings["HOOKRELAY_BACKUP_PREFIX"].strip("/")
            if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9/_-]*", self.prefix):
                raise ValueError("Unexpected backup prefix")
        else:
            raise ValueError("Expected a local rehearsal or OCI object store")

    def command(self, action, name, target):
        return [
            "oci", "--config-file", str(self.config), "--profile", self.profile, "os", "object",
            action, "--namespace-name", self.namespace, "--bucket-name", self.bucket,
            "--name", f"{self.prefix}/{name}", "--file", str(target),
        ]

    def upload(self, source, name):
        expected = digest(source)
        if self.directory:
            target = self.directory / name
            with source.open("rb") as payload, target.open("xb") as destination:
                shutil.copyfileobj(payload, destination)
            if digest(target) != expected:
                raise ValueError("Rehearsal upload checksum mismatch")
            return
        encoded = base64.b64encode(bytes.fromhex(expected)).decode("ascii")
        result = output(self.command("put", name, source) + [
            "--no-multipart", "--no-overwrite", "--opc-checksum-algorithm", "SHA256",
            "--opc-content-sha256", encoded,
        ])
        if json.loads(result).get("opc-content-sha256") != encoded:
            raise ValueError("Object Storage did not confirm the uploaded SHA-256 checksum")

    def download(self, name, target):
        if self.directory:
            shutil.copyfile(self.directory / name, target)
            return
        run(self.command("get", name, target), stdout=subprocess.DEVNULL)
