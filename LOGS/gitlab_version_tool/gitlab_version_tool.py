import html
import re
import threading
from datetime import datetime
from difflib import SequenceMatcher
from pathlib import Path
from urllib.parse import quote

import requests
import tkinter as tk
from tkinter import messagebox, ttk

try:
    import urllib3
except Exception:  # pragma: no cover
    urllib3 = None


DEFAULT_BASE_URL = "https://gitlab.geekplus.com"
DEFAULT_USERNAME = "ricky.zou"
DEFAULT_PASSWORD = "123qweASD"
TOOL_DIR = Path(__file__).resolve().parent
WORKSPACE_ROOT = TOOL_DIR.parent
DOWNLOAD_ROOT = WORKSPACE_ROOT / "logs" / "version"

PROJECT_CHOICES = {
    "RMS 后端 (system_rms/athena)": {
        "paths": ["system_rms/athena"],
        "label": "rms_backend",
        "output_prefix": "RMS_backend",
    },
    "RMS 前端 (system_rms/athena-fe)": {
        "paths": ["system_rms/athena-fe"],
        "label": "rms_frontend",
        "output_prefix": "RMS_frontend",
    },
    "WMS 后端 (system/apollo)": {
        "paths": ["system/apollo"],
        "label": "wms_backend",
        "output_prefix": "WMS_backend",
    },
    "WMS 前端 (system/apollo-fe)": {
        "paths": ["system/apollo-fe"],
        "label": "wms_frontend",
        "output_prefix": "WMS_frontend",
    },
    "Talos 后端 (systems/talos)": {
        "paths": ["systems/talos", "system/talos"],
        "label": "talos_backend",
        "output_prefix": "Talos_backend",
    },
    "Talos 前端 (system/talos-fe)": {
        "paths": ["system/talos-fe"],
        "label": "talos_frontend",
        "output_prefix": "Talos_frontend",
    },
}


def sanitize_name(value: str) -> str:
    cleaned = re.sub(r"[^0-9A-Za-z._-]+", "_", value).strip("_")
    return cleaned or "unknown"


def find_existing_downloads(target_root: Path, zip_name: str) -> list[Path]:
    if not target_root.exists():
        return []

    matches: list[Path] = []
    seen: set[str] = set()
    for path in target_root.rglob(zip_name):
        key = str(path.resolve()).lower()
        if key not in seen:
            seen.add(key)
            matches.append(path)
    return matches


def strip_html(text: str) -> str:
    no_tags = re.sub(r"<[^>]+>", " ", text)
    return html.unescape(re.sub(r"\s+", " ", no_tags)).strip()


class GitLabLdapClient:
    def __init__(self, base_url: str, verify_ssl: bool = True, timeout: int = 30) -> None:
        self.base_url = base_url.rstrip("/")
        self.verify_ssl = verify_ssl
        self.timeout = timeout
        self.session = requests.Session()
        self.session.headers.update({"User-Agent": "GitLabVersionTool/1.0"})
        if not verify_ssl and urllib3 is not None:
            urllib3.disable_warnings(urllib3.exceptions.InsecureRequestWarning)

    def login(self, username: str, password: str) -> str:
        """Try LDAP first, then fallback to standard GitLab login."""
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
            standard_error = str(exc)
            raise RuntimeError(
                "LDAP 与普通登录都失败。\n"
                f"LDAP: {ldap_error}\n"
                f"Standard: {standard_error}\n"
                "请确认密码是否最新，或尝试将账号改成工号/短名再登录。"
            ) from exc

    def _login_ldap(self, username: str, password: str) -> None:
        sign_in_url = f"{self.base_url}/users/sign_in"
        page = self.session.get(sign_in_url, timeout=self.timeout, verify=self.verify_ssl)
        page.raise_for_status()

        provider, hidden_fields = self._extract_ldap_form(page.text)
        payload = {
            **hidden_fields,
            "username": username,
            "password": password,
            "remember_me": "0",
        }

        callback_url = f"{self.base_url}/users/auth/{provider}/callback"
        resp = self.session.post(
            callback_url,
            data=payload,
            headers={"Referer": sign_in_url},
            timeout=self.timeout,
            verify=self.verify_ssl,
            allow_redirects=True,
        )

        if not self._is_logged_in():
            reason = self._extract_error_message(resp.text) or "LDAP 登录失败，请检查账号密码或网络。"
            raise RuntimeError(reason)

    def _login_standard(self, username: str, password: str) -> None:
        sign_in_url = f"{self.base_url}/users/sign_in"
        page = self.session.get(sign_in_url, timeout=self.timeout, verify=self.verify_ssl)
        page.raise_for_status()

        hidden_fields = self._extract_standard_form(page.text)
        payload = {
            **hidden_fields,
            "user[login]": username,
            "user[password]": password,
            "user[remember_me]": "0",
        }
        resp = self.session.post(
            sign_in_url,
            data=payload,
            headers={"Referer": sign_in_url},
            timeout=self.timeout,
            verify=self.verify_ssl,
            allow_redirects=True,
        )

        if not self._is_logged_in():
            reason = self._extract_error_message(resp.text) or "普通登录失败，请检查账号密码或网络。"
            raise RuntimeError(reason)

    def _is_logged_in(self) -> bool:
        try:
            resp = self.session.get(
                f"{self.base_url}/api/v4/user",
                timeout=self.timeout,
                verify=self.verify_ssl,
                allow_redirects=True,
            )
        except requests.RequestException:
            return False
        if resp.status_code != 200:
            return False
        try:
            data = resp.json()
        except ValueError:
            return False
        return bool(data.get("id") or data.get("username"))

    def _extract_ldap_form(self, page_html: str) -> tuple[str, dict]:
        form_match = re.search(
            r'<form[^>]+action="/users/auth/([^"/]+)/callback"[^>]*>(.*?)</form>',
            page_html,
            re.I | re.S,
        )
        if not form_match:
            raise RuntimeError("未找到 LDAP 登录表单，请确认 GitLab 登录页面结构未变化。")

        provider = form_match.group(1)
        form_html = form_match.group(2)
        hidden_fields = self._extract_hidden_inputs(form_html)
        if "authenticity_token" not in hidden_fields:
            raise RuntimeError("登录页缺少 authenticity_token，无法自动提交 LDAP 登录。")
        return provider, hidden_fields

    def _extract_standard_form(self, page_html: str) -> dict:
        form_match = re.search(
            r'<form[^>]+action="/users/sign_in"[^>]*>(.*?)</form>',
            page_html,
            re.I | re.S,
        )
        if not form_match:
            raise RuntimeError("未找到普通登录表单，请确认 GitLab 登录页面结构未变化。")
        hidden_fields = self._extract_hidden_inputs(form_match.group(1))
        if "authenticity_token" not in hidden_fields:
            raise RuntimeError("普通登录表单缺少 authenticity_token。")
        return hidden_fields

    def _extract_hidden_inputs(self, form_html: str) -> dict:
        hidden_fields: dict[str, str] = {}
        for name, value in re.findall(
            r'<input[^>]*type="hidden"[^>]*name="([^"]+)"[^>]*value="([^"]*)"',
            form_html,
            re.I,
        ):
            hidden_fields[name] = value
        return hidden_fields

    def _extract_error_message(self, response_html: str) -> str:
        alert_match = re.search(
            r'<div[^>]+class="[^"]*gl-alert-body[^"]*"[^>]*>(.*?)</div>',
            response_html,
            re.I | re.S,
        )
        if not alert_match:
            return ""
        return strip_html(alert_match.group(1))

    def get_project(self, project_path: str) -> dict:
        encoded_path = quote(project_path, safe="")
        url = f"{self.base_url}/api/v4/projects/{encoded_path}"
        resp = self.session.get(url, timeout=self.timeout, verify=self.verify_ssl)
        if resp.status_code == 404:
            raise RuntimeError(f"项目不存在或无权限: {project_path}")
        if resp.status_code == 401:
            raise RuntimeError("当前会话未授权，请重新登录。")
        resp.raise_for_status()
        data = resp.json()
        return {
            "id": data["id"],
            "path_with_namespace": data["path_with_namespace"],
            "web_url": data.get("web_url", ""),
        }

    def _fetch_all_pages(self, url: str, search: str = "") -> list[dict]:
        results: list[dict] = []
        for page in range(1, 11):
            params = {"page": page, "per_page": 100}
            if search:
                params["search"] = search
            resp = self.session.get(url, params=params, timeout=self.timeout, verify=self.verify_ssl)
            if resp.status_code == 404:
                return results
            resp.raise_for_status()
            rows = resp.json()
            if not rows:
                break
            results.extend(rows)
            if len(rows) < 100:
                break
        return results

    def search_versions(self, project_id: int, keyword: str) -> list[dict]:
        tags_url = f"{self.base_url}/api/v4/projects/{project_id}/repository/tags"
        branches_url = f"{self.base_url}/api/v4/projects/{project_id}/repository/branches"

        tags = self._fetch_all_pages(tags_url, keyword)
        branches = self._fetch_all_pages(branches_url, keyword)

        refs: list[dict] = []
        for row in tags:
            refs.append(
                {
                    "name": row.get("name", ""),
                    "type": "tag",
                    "updated": row.get("commit", {}).get("committed_date", ""),
                }
            )
        for row in branches:
            refs.append(
                {
                    "name": row.get("name", ""),
                    "type": "branch",
                    "updated": row.get("commit", {}).get("committed_date", ""),
                }
            )

        return self._rank_refs(refs, keyword)

    def _rank_refs(self, refs: list[dict], keyword: str) -> list[dict]:
        keyword = (keyword or "").strip().lower()

        def score_name(name: str) -> float:
            normalized = name.lower()
            if not keyword:
                return 0.0

            score = 0.0
            if normalized == keyword:
                score += 100
            if normalized.startswith(keyword):
                score += 60
            if keyword in normalized:
                score += 35

            ratio = SequenceMatcher(None, keyword, normalized).ratio()
            score += ratio * 30

            parts = [p for p in re.split(r"[._\-/]+", keyword) if p]
            if parts and all(p in normalized for p in parts):
                score += 15
            return score

        ranked = []
        for ref in refs:
            item = dict(ref)
            item["score"] = round(score_name(ref["name"]), 3)
            ranked.append(item)

        ranked.sort(
            key=lambda r: (
                r["score"],
                1 if r["type"] == "tag" else 0,
                r.get("updated", ""),
                r["name"],
            ),
            reverse=True,
        )
        return ranked

    def download_archive(
        self,
        project_id: int,
        archive_name: str,
        ref_name: str,
        target_root: Path,
    ) -> Path:
        target_root.mkdir(parents=True, exist_ok=True)
        zip_name = sanitize_name(f"{archive_name}.zip")
        zip_file = target_root / zip_name
        url = f"{self.base_url}/api/v4/projects/{project_id}/repository/archive.zip"
        with self.session.get(
            url,
            params={"sha": ref_name},
            stream=True,
            timeout=self.timeout,
            verify=self.verify_ssl,
        ) as resp:
            if resp.status_code == 404:
                raise RuntimeError("未找到该版本对应的归档文件。")
            if resp.status_code == 401:
                raise RuntimeError("下载无权限，请重新登录。")
            resp.raise_for_status()
            with zip_file.open("wb") as fw:
                for chunk in resp.iter_content(chunk_size=1024 * 256):
                    if chunk:
                        fw.write(chunk)
        return zip_file

class VersionToolApp:
    def __init__(self, root: tk.Tk) -> None:
        self.root = root
        self.root.title("GitLab 版本下载工具")
        self.root.geometry("1060x760")

        self.client: GitLabLdapClient | None = None
        self.current_project: dict | None = None
        self.current_results: list[dict] = []
        self.working = False
        self.download_root = DOWNLOAD_ROOT

        self.base_url_var = tk.StringVar(value=DEFAULT_BASE_URL)
        self.username_var = tk.StringVar(value=DEFAULT_USERNAME)
        self.password_var = tk.StringVar(value=DEFAULT_PASSWORD)
        self.verify_ssl_var = tk.BooleanVar(value=False)
        self.project_var = tk.StringVar(value=list(PROJECT_CHOICES.keys())[0])
        self.keyword_var = tk.StringVar(value="")

        self._build_ui()

    def _build_ui(self) -> None:
        top = ttk.LabelFrame(self.root, text="1) LDAP 登录")
        top.pack(fill="x", padx=10, pady=8)

        ttk.Label(top, text="GitLab 地址:").grid(row=0, column=0, sticky="w", padx=6, pady=6)
        ttk.Entry(top, textvariable=self.base_url_var, width=42).grid(row=0, column=1, sticky="w", padx=6, pady=6)

        ttk.Label(top, text="账号:").grid(row=0, column=2, sticky="w", padx=6, pady=6)
        ttk.Entry(top, textvariable=self.username_var, width=30).grid(row=0, column=3, sticky="w", padx=6, pady=6)

        ttk.Label(top, text="密码:").grid(row=0, column=4, sticky="w", padx=6, pady=6)
        ttk.Entry(top, textvariable=self.password_var, width=22, show="*").grid(row=0, column=5, sticky="w", padx=6, pady=6)

        ttk.Checkbutton(top, text="忽略 SSL 证书校验", variable=self.verify_ssl_var).grid(row=1, column=1, sticky="w", padx=6, pady=3)
        self.login_btn = ttk.Button(top, text="登录 LDAP", command=self.on_login)
        self.login_btn.grid(row=1, column=5, sticky="e", padx=6, pady=3)

        middle = ttk.LabelFrame(self.root, text="2) 选择项目并搜索版本")
        middle.pack(fill="x", padx=10, pady=8)

        ttk.Label(middle, text="项目:").grid(row=0, column=0, sticky="w", padx=6, pady=6)
        self.project_combo = ttk.Combobox(
            middle,
            textvariable=self.project_var,
            values=list(PROJECT_CHOICES.keys()),
            width=42,
            state="readonly",
        )
        self.project_combo.grid(row=0, column=1, sticky="w", padx=6, pady=6)

        ttk.Label(middle, text="版本关键字:").grid(row=0, column=2, sticky="w", padx=6, pady=6)
        ttk.Entry(middle, textvariable=self.keyword_var, width=30).grid(row=0, column=3, sticky="w", padx=6, pady=6)

        self.search_btn = ttk.Button(middle, text="搜索版本", command=self.on_search)
        self.search_btn.grid(row=0, column=4, sticky="e", padx=6, pady=6)

        ttk.Label(
            middle,
            text="提示: 结果按相关性排序，双击某一行可直接下载。",
            foreground="#2c5f2d",
        ).grid(row=1, column=0, columnspan=5, sticky="w", padx=6, pady=3)

        result_frame = ttk.LabelFrame(self.root, text="3) 匹配版本（点击选择后下载）")
        result_frame.pack(fill="both", expand=True, padx=10, pady=8)

        columns = ("idx", "type", "name", "updated", "score")
        self.tree = ttk.Treeview(result_frame, columns=columns, show="headings", height=16)
        self.tree.heading("idx", text="#")
        self.tree.heading("type", text="类型")
        self.tree.heading("name", text="版本名")
        self.tree.heading("updated", text="提交时间")
        self.tree.heading("score", text="相关性")

        self.tree.column("idx", width=50, anchor="center")
        self.tree.column("type", width=90, anchor="center")
        self.tree.column("name", width=430)
        self.tree.column("updated", width=180, anchor="center")
        self.tree.column("score", width=90, anchor="center")

        y_scroll = ttk.Scrollbar(result_frame, orient="vertical", command=self.tree.yview)
        self.tree.configure(yscrollcommand=y_scroll.set)
        self.tree.pack(side="left", fill="both", expand=True)
        y_scroll.pack(side="right", fill="y")

        self.tree.bind("<Double-1>", self.on_download)

        bottom = ttk.Frame(self.root)
        bottom.pack(fill="x", padx=10, pady=6)

        self.download_btn = ttk.Button(bottom, text="下载选中版本", command=self.on_download)
        self.download_btn.pack(side="left")

        ttk.Label(
            bottom,
            text=f"下载位置: {self.download_root}，文件名: RMS_backend_版本号.zip",
            foreground="#003f5c",
        ).pack(side="left", padx=14)

        log_frame = ttk.LabelFrame(self.root, text="运行日志")
        log_frame.pack(fill="both", expand=False, padx=10, pady=8)

        self.log_text = tk.Text(log_frame, height=9, state="disabled")
        self.log_text.pack(fill="both", expand=True)

    def append_log(self, message: str) -> None:
        stamp = datetime.now().strftime("%H:%M:%S")
        self.log_text.configure(state="normal")
        self.log_text.insert("end", f"[{stamp}] {message}\n")
        self.log_text.see("end")
        self.log_text.configure(state="disabled")

    def safe_log(self, message: str) -> None:
        self.root.after(0, lambda: self.append_log(message))

    def set_busy(self, busy: bool) -> None:
        self.working = busy
        state = "disabled" if busy else "normal"
        self.login_btn.configure(state=state)
        self.search_btn.configure(state=state)
        self.download_btn.configure(state=state)

    def run_in_thread(self, target) -> None:
        if self.working:
            return
        self.set_busy(True)

        def worker() -> None:
            try:
                target()
            except Exception as exc:  # noqa: BLE001
                self.safe_log(f"发生错误: {exc}")
                self.root.after(0, lambda: messagebox.showerror("错误", str(exc)))
            finally:
                self.root.after(0, lambda: self.set_busy(False))

        threading.Thread(target=worker, daemon=True).start()

    def on_login(self) -> None:
        username = self.username_var.get().strip()
        password = self.password_var.get()
        base_url = self.base_url_var.get().strip()
        verify_ssl = not self.verify_ssl_var.get()

        if not username or not password:
            messagebox.showwarning("提示", "请输入账号和密码。")
            return
        if not base_url:
            messagebox.showwarning("提示", "请输入 GitLab 地址。")
            return

        def task() -> None:
            self.safe_log("开始 LDAP 登录...")
            client = GitLabLdapClient(base_url=base_url, verify_ssl=verify_ssl)
            mode = client.login(username, password)
            self.client = client
            self.safe_log(f"登录成功，模式: {mode}")
            self.root.after(0, lambda: messagebox.showinfo("成功", f"登录成功（{mode}），可以搜索版本了。"))

        self.run_in_thread(task)

    def on_search(self) -> None:
        if self.client is None:
            messagebox.showwarning("提示", "请先登录 LDAP。")
            return

        choice = self.project_var.get().strip()
        keyword = self.keyword_var.get().strip()

        if choice not in PROJECT_CHOICES:
            messagebox.showwarning("提示", "请选择有效的项目。")
            return

        candidates = PROJECT_CHOICES[choice]["paths"]

        def task() -> None:
            self.safe_log(f"开始搜索项目: {choice}")
            project = None
            last_err = ""
            for path in candidates:
                try:
                    project = self.client.get_project(path)
                    self.safe_log(f"已定位项目: {project['path_with_namespace']}")
                    break
                except Exception as exc:  # noqa: BLE001
                    last_err = str(exc)
                    self.safe_log(f"尝试项目路径失败: {path} -> {last_err}")

            if project is None:
                raise RuntimeError(f"无法定位项目，最后错误: {last_err}")

            rows = self.client.search_versions(project["id"], keyword)
            self.current_project = project
            self.current_results = rows
            self.safe_log(f"搜索完成，共匹配 {len(rows)} 条版本。")
            self.root.after(0, lambda: self.render_results(rows))

        self.run_in_thread(task)

    def render_results(self, rows: list[dict]) -> None:
        for item in self.tree.get_children():
            self.tree.delete(item)

        if not rows:
            messagebox.showinfo("提示", "没有找到匹配版本，请换个关键字试试。")
            return

        for idx, row in enumerate(rows, start=1):
            updated = row.get("updated", "") or "-"
            updated = updated.replace("T", " ")[:19]
            self.tree.insert(
                "",
                "end",
                iid=str(idx - 1),
                values=(idx, row.get("type", ""), row.get("name", ""), updated, row.get("score", 0)),
            )

    def on_download(self, _event=None) -> None:
        if self.client is None:
            messagebox.showwarning("提示", "请先登录 LDAP。")
            return
        if self.current_project is None or not self.current_results:
            messagebox.showwarning("提示", "请先搜索版本并选择一个结果。")
            return

        selected = self.tree.selection()
        if not selected:
            messagebox.showwarning("提示", "请先在列表中选择一个版本。")
            return

        ref_index = int(selected[0])
        if ref_index < 0 or ref_index >= len(self.current_results):
            messagebox.showwarning("提示", "当前选择无效，请重新选择。")
            return

        item = self.current_results[ref_index]
        ref_name = item["name"]
        project_id = self.current_project["id"]

        project_choice = PROJECT_CHOICES[self.project_var.get()]
        output_prefix = project_choice.get("output_prefix", "project")
        artifact_name = sanitize_name(f"{output_prefix}_{ref_name}")

        download_root = self.download_root
        zip_name = f"{artifact_name}.zip"
        existing_downloads = find_existing_downloads(download_root, zip_name)

        if existing_downloads:
            existing_text = "\n".join(str(path) for path in existing_downloads[:8])
            if len(existing_downloads) > 8:
                existing_text += f"\n... 另有 {len(existing_downloads) - 8} 个匹配文件"
            messagebox.showwarning(
                "重复下载提醒",
                "检测到该版本已下载过，请勿重复下载。\n\n"
                f"{existing_text}",
            )
            return

        def task() -> None:
            self.safe_log(f"开始下载版本: {ref_name}")
            dest_zip = self.client.download_archive(project_id, artifact_name, ref_name, download_root)
            self.safe_log(f"下载完成: {dest_zip}")
            self.root.after(
                0,
                lambda: messagebox.showinfo(
                    "下载完成",
                    f"版本 {ref_name} 已下载为 zip。\n\nZIP:\n{dest_zip}",
                ),
            )

        self.run_in_thread(task)


def main() -> None:
    root = tk.Tk()
    app = VersionToolApp(root)
    app.append_log("工具已启动，请先登录 LDAP。")
    app.append_log(f"下载目录: {DOWNLOAD_ROOT}")
    root.mainloop()


if __name__ == "__main__":
    main()
