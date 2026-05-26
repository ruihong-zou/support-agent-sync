import getpass
import html
import re
from difflib import SequenceMatcher
from pathlib import Path
from urllib.parse import quote

import requests

try:
    import urllib3
except Exception:  # pragma: no cover
    urllib3 = None


DEFAULT_BASE_URL = "https://gitlab.geekplus.com"
DEFAULT_USERNAME = "ricky.zou"
TOOL_DIR = Path(__file__).resolve().parent
WORKSPACE_ROOT = TOOL_DIR.parent
DOWNLOAD_ROOT = WORKSPACE_ROOT / "logs" / "version"

PROJECT_CHOICES = [
    ("RMS backend", ["system_rms/athena"], "RMS_backend"),
    ("RMS frontend", ["system_rms/athena-fe"], "RMS_frontend"),
    ("WMS backend", ["system/apollo"], "WMS_backend"),
    ("WMS frontend", ["system/apollo-fe"], "WMS_frontend"),
    ("Talos backend", ["systems/talos", "system/talos"], "Talos_backend"),
    ("Talos frontend", ["system/talos-fe"], "Talos_frontend"),
]


def sanitize_name(value: str) -> str:
    cleaned = re.sub(r"[^0-9A-Za-z._-]+", "_", value).strip("_")
    return cleaned or "unknown"


def strip_html(text: str) -> str:
    no_tags = re.sub(r"<[^>]+>", " ", text)
    return html.unescape(re.sub(r"\s+", " ", no_tags)).strip()


def prompt(default: str, label: str) -> str:
    value = input(f"{label} [{default}]: ").strip()
    return value or default


class GitLabClient:
    def __init__(self, base_url: str, verify_ssl: bool) -> None:
        self.base_url = base_url.rstrip("/")
        self.verify_ssl = verify_ssl
        self.session = requests.Session()
        self.session.headers.update({"User-Agent": "GitLabVersionToolCLI/1.0"})
        if not verify_ssl and urllib3 is not None:
            urllib3.disable_warnings(urllib3.exceptions.InsecureRequestWarning)

    def _hidden_inputs(self, form_html: str) -> dict[str, str]:
        fields: dict[str, str] = {}
        for name, value in re.findall(
            r'<input[^>]*type="hidden"[^>]*name="([^"]+)"[^>]*value="([^"]*)"',
            form_html,
            re.I,
        ):
            fields[name] = html.unescape(value)
        return fields

    def _error_message(self, response_html: str) -> str:
        match = re.search(
            r'<div[^>]+class="[^"]*gl-alert-body[^"]*"[^>]*>(.*?)</div>',
            response_html,
            re.I | re.S,
        )
        return strip_html(match.group(1)) if match else ""

    def login(self, username: str, password: str) -> str:
        ldap_error = ""
        try:
            self._login_ldap(username, password)
            return "LDAP"
        except Exception as exc:  # noqa: BLE001
            ldap_error = str(exc)

        try:
            self._login_standard(username, password)
            return "Standard"
        except Exception as exc:  # noqa: BLE001
            raise RuntimeError(f"LDAP and standard login both failed.\nLDAP: {ldap_error}\nStandard: {exc}") from exc

    def _login_ldap(self, username: str, password: str) -> None:
        sign_in = f"{self.base_url}/users/sign_in"
        page = self.session.get(sign_in, timeout=30, verify=self.verify_ssl)
        page.raise_for_status()
        form_match = re.search(
            r'<form[^>]+action="/users/auth/([^"/]+)/callback"[^>]*>(.*?)</form>',
            page.text,
            re.I | re.S,
        )
        if not form_match:
            raise RuntimeError("LDAP login form not found.")
        provider = form_match.group(1)
        payload = self._hidden_inputs(form_match.group(2))
        payload.update({"username": username, "password": password, "remember_me": "0"})
        response = self.session.post(
            f"{self.base_url}/users/auth/{provider}/callback",
            data=payload,
            headers={"Referer": sign_in},
            timeout=30,
            verify=self.verify_ssl,
            allow_redirects=True,
        )
        if not self.is_logged_in():
            raise RuntimeError(self._error_message(response.text) or "LDAP login failed.")

    def _login_standard(self, username: str, password: str) -> None:
        sign_in = f"{self.base_url}/users/sign_in"
        page = self.session.get(sign_in, timeout=30, verify=self.verify_ssl)
        page.raise_for_status()
        form_match = re.search(
            r'<form[^>]+action="/users/sign_in"[^>]*>(.*?)</form>',
            page.text,
            re.I | re.S,
        )
        if not form_match:
            raise RuntimeError("Standard login form not found.")
        payload = self._hidden_inputs(form_match.group(1))
        payload.update({"user[login]": username, "user[password]": password, "user[remember_me]": "0"})
        response = self.session.post(
            sign_in,
            data=payload,
            headers={"Referer": sign_in},
            timeout=30,
            verify=self.verify_ssl,
            allow_redirects=True,
        )
        if not self.is_logged_in():
            raise RuntimeError(self._error_message(response.text) or "Standard login failed.")

    def is_logged_in(self) -> bool:
        try:
            response = self.session.get(f"{self.base_url}/api/v4/user", timeout=30, verify=self.verify_ssl)
            return response.status_code == 200 and bool(response.json().get("id"))
        except Exception:
            return False

    def get_project(self, project_path: str) -> dict:
        encoded = quote(project_path, safe="")
        response = self.session.get(f"{self.base_url}/api/v4/projects/{encoded}", timeout=30, verify=self.verify_ssl)
        response.raise_for_status()
        return response.json()

    def fetch_refs(self, project_id: int, keyword: str) -> list[dict]:
        rows: list[dict] = []
        for kind in ("tags", "branches"):
            url = f"{self.base_url}/api/v4/projects/{project_id}/repository/{kind}"
            for page in range(1, 11):
                response = self.session.get(
                    url,
                    params={"page": page, "per_page": 100, "search": keyword},
                    timeout=30,
                    verify=self.verify_ssl,
                )
                response.raise_for_status()
                data = response.json()
                if not data:
                    break
                for item in data:
                    rows.append(
                        {
                            "type": "tag" if kind == "tags" else "branch",
                            "name": item.get("name", ""),
                            "updated": item.get("commit", {}).get("committed_date", ""),
                        }
                    )
                if len(data) < 100:
                    break
        return rank_refs(rows, keyword)

    def download(self, project_id: int, prefix: str, ref_name: str) -> Path:
        DOWNLOAD_ROOT.mkdir(parents=True, exist_ok=True)
        archive_name = sanitize_name(f"{prefix}_{ref_name}")
        zip_path = DOWNLOAD_ROOT / f"{archive_name}.zip"
        if zip_path.exists():
            raise RuntimeError(f"Already downloaded: {zip_path}")
        response = self.session.get(
            f"{self.base_url}/api/v4/projects/{project_id}/repository/archive.zip",
            params={"sha": ref_name},
            stream=True,
            timeout=30,
            verify=self.verify_ssl,
        )
        response.raise_for_status()
        with zip_path.open("wb") as handle:
            for chunk in response.iter_content(chunk_size=1024 * 256):
                if chunk:
                    handle.write(chunk)
        return zip_path


def rank_refs(refs: list[dict], keyword: str) -> list[dict]:
    key = keyword.lower().strip()

    def score(name: str) -> float:
        lower = name.lower()
        value = 0.0
        if lower == key:
            value += 100
        if lower.startswith(key):
            value += 60
        if key and key in lower:
            value += 35
        value += SequenceMatcher(None, key, lower).ratio() * 30 if key else 0
        return round(value, 3)

    for ref in refs:
        ref["score"] = score(ref["name"])
    return sorted(refs, key=lambda r: (r["score"], r["type"] == "tag", r["updated"]), reverse=True)


def main() -> None:
    print("GitLab Version Download Tool CLI")
    base_url = prompt(DEFAULT_BASE_URL, "GitLab URL")
    username = prompt(DEFAULT_USERNAME, "Username")
    password = getpass.getpass("Password: ")
    verify_ssl = input("Verify SSL? [y/N]: ").strip().lower() == "y"

    print("\nProjects:")
    for idx, (label, _, _) in enumerate(PROJECT_CHOICES, start=1):
        print(f"  {idx}. {label}")
    project_idx = int(prompt("1", "Project number")) - 1
    label, paths, prefix = PROJECT_CHOICES[project_idx]
    keyword = input("Version keyword: ").strip()

    client = GitLabClient(base_url, verify_ssl=verify_ssl)
    mode = client.login(username, password)
    print(f"Logged in by {mode}.")

    project = None
    last_error = ""
    for path in paths:
        try:
            project = client.get_project(path)
            break
        except Exception as exc:  # noqa: BLE001
            last_error = str(exc)
    if project is None:
        raise RuntimeError(f"Cannot locate project {label}: {last_error}")

    refs = client.fetch_refs(project["id"], keyword)
    if not refs:
        print("No matching versions.")
        return

    print("\nTop matches:")
    for idx, ref in enumerate(refs[:30], start=1):
        print(f"{idx:2d}. [{ref['type']}] {ref['name']}  score={ref['score']}  {ref['updated'][:19]}")

    choice = int(prompt("1", "Download number")) - 1
    selected = refs[choice]
    zip_path = client.download(project["id"], prefix, selected["name"])
    print(f"Downloaded: {zip_path}")


if __name__ == "__main__":
    main()
