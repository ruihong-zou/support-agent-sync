Option Explicit

Dim fso, shell, scriptDir, exportScript, documentsDir, repoPath, logDir, logPath
Dim command, exitCode

Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")

scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
exportScript = fso.BuildPath(scriptDir, "export-support-agents-to-local-repo.ps1")

If Not fso.FileExists(exportScript) Then
    MsgBox "Export script not found:" & vbCrLf & exportScript, vbCritical, "Support Agent GitHub Desktop Export"
    WScript.Quit 1
End If

documentsDir = shell.SpecialFolders("MyDocuments")
repoPath = fso.BuildPath(documentsDir, "GitHub\support-agent-sync")
logDir = fso.BuildPath(documentsDir, "Codex\SupportAgentExports")
EnsureFolder logDir
logPath = fso.BuildPath(logDir, "export-support-agents-to-local-repo.log")

If Not fso.FolderExists(repoPath) Then
    MsgBox "Local GitHub Desktop repository was not found:" & vbCrLf & repoPath & vbCrLf & vbCrLf & _
        "Clone ruihong.zou/support-agent-sync in GitHub Desktop first, then run this launcher again.", _
        vbExclamation, "Support Agent GitHub Desktop Export"
    WScript.Quit 2
End If

command = "cmd.exe /c powershell.exe -NoProfile -ExecutionPolicy Bypass -File " & Quote(exportScript) & " -RepoPath " & Quote(repoPath) & " > " & Quote(logPath) & " 2>&1"
exitCode = shell.Run(command, 1, True)

If exitCode = 0 Then
    MsgBox "Support agents exported to local GitHub Desktop repository:" & vbCrLf & repoPath & vbCrLf & vbCrLf & _
        "Open GitHub Desktop, commit the changed files, then push.", _
        vbInformation, "Support Agent GitHub Desktop Export"
    shell.Run "explorer.exe " & Quote(repoPath), 1, False
Else
    MsgBox "Support agent export failed. Exit code: " & exitCode & vbCrLf & vbCrLf & _
        "Repository path:" & vbCrLf & repoPath & vbCrLf & vbCrLf & _
        "Log path:" & vbCrLf & logPath, _
        vbCritical, "Support Agent GitHub Desktop Export"
    If fso.FileExists(logPath) Then
        shell.Run "notepad.exe " & Quote(logPath), 1, False
    End If
End If

Sub EnsureFolder(ByVal folderPath)
    Dim parentPath

    If fso.FolderExists(folderPath) Then
        Exit Sub
    End If

    parentPath = fso.GetParentFolderName(folderPath)
    If Len(parentPath) > 0 And Not fso.FolderExists(parentPath) Then
        EnsureFolder parentPath
    End If

    fso.CreateFolder folderPath
End Sub

Function Quote(ByVal value)
    Quote = Chr(34) & value & Chr(34)
End Function
