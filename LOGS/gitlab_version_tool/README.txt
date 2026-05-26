GitLab 版本下载工具使用说明

启动方式:
1. 推荐双击工具根目录下的“启动GitLab版本下载工具.vbs”，不会显示 cmd 窗口
2. 也可以双击“启动GitLab版本下载工具.bat”，它只负责隐藏启动并立刻退出
3. 或双击 gitlab_version_tool 目录里的“启动工具.bat”
4. macOS: 双击 launch_gitlab_version_tool.command，或在终端运行 bash launch_gitlab_version_tool.sh

macOS 依赖:
- 需要 python3
- 首次启动会在工具目录下创建 .venv
- 如果缺少 requests，会自动通过 pip 安装 requests/urllib3
- 如果缺少 tkinter，会自动降级到命令行模式；如需 GUI，请安装带 Tk 支持的 Python，例如 python.org Python 或 Homebrew python-tk

使用步骤:
1. 双击启动后会使用默认账号密码自动登录
2. 如自动登录失败，可修改 GitLab 地址、账号和密码后点击“登录 LDAP”
3. 选择项目（RMS/WMS/Talos 前后端）
4. 输入版本关键字，点击“搜索版本”
5. 在结果列表中双击某行，或选中后点击“下载选中版本”
6. 工具只下载 zip，不做解压
7. 下载完成后会自动打开 zip 保存目录，并高亮刚下载的文件

下载位置:
- zip 会保存到“工具所在目录的上一级/logs/version”
- 当前放在 D:\LOGS 时，下载位置为 D:\LOGS\logs\version

命名规则:
- RMS 后端示例: RMS_backend_athena-release-5.9.0.23.zip
- RMS 前端示例: RMS_frontend_版本号.zip
- WMS 后端示例: WMS_backend_版本号.zip
- WMS 前端示例: WMS_frontend_版本号.zip
- Talos 后端示例: Talos_backend_版本号.zip
- Talos 前端示例: Talos_frontend_版本号.zip

重复下载提醒:
- 下载前会在 logs/version 目录下递归检查同名 zip
- 如果检测到已存在的同名 zip，会自动打开目录、高亮已存在文件，并弹窗提醒后停止下载

可移植说明:
- 启动脚本和下载目录都使用相对路径，没有写死 D:\LOGS
- 需要移动时，把“启动GitLab版本下载工具.bat”和 gitlab_version_tool 目录一起移动即可
- macOS 移动时，把整个 gitlab_version_tool 目录一起移动即可；启动 .command 会按工具所在目录的上一级写入 logs/version

说明:
- 结果会同时包含 tag 和 branch，并按相关性排序
- 若内网证书为自签名，可勾选“忽略 SSL 证书校验”
