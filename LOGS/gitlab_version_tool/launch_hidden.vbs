Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")

toolDir = fso.GetParentFolderName(WScript.ScriptFullName)
psScript = fso.BuildPath(toolDir, "GitLabVersionTool.ps1")
command = "powershell.exe -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File " & Chr(34) & psScript & Chr(34)

shell.Run command, 0, False
